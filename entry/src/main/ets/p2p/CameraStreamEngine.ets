/*
 * 米居（MiJu）摄像头 P2P 直播 — 直播引擎：云端配对 → 中继握手 → MISS 认证 → TS 喂 AVPlayer。
 * 编排逻辑对齐 micam cli/Main.java；TS 通过 AVDataSrcDescriptor(fileSize=-1) 顺序供给。
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { socket } from '@kit.NetworkKit';
import { wifiManager } from '@kit.ConnectivityKit';
import { media } from '@kit.MediaKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { X25519, X25519KeyPair } from './X25519Kit';
import { InitStringDecode, MediaPacket, MissMedia, CODEC_H264, CODEC_H265 } from './MissMedia';
import { PpppFrameCodec, PpppUid } from './PpppWire';
import { RelaySession, RelayEstablished } from './RelaySession';
import { PpppConnection } from './PpppConnection';
import { MissClient } from './MissClient';
import { TsMuxer } from './TsMuxer';
import { bytesToUtf8 } from './P2pUtils';
import { xiaomiDataService } from '../services/XiaomiDataService';
import { XiaomiDevice } from '../models/XiaomiHomeModels';

export interface CameraStreamState {
  phase: string;
  message: string;
}

export type StreamStateListener = (state: CameraStreamState) => void;

/** TS 环形队列：dataSrc 顺序消费；不足时用 TS 空包补齐，溢出时丢最旧。 */
class TsQueue {
  private static readonly CAPACITY_BYTES = 4 * 1024 * 1024;
  private chunks: Uint8Array[] = [];
  private total = 0;
  private static readonly NULL_PACKET = TsQueue.buildNullPacket();
  /** 供播放侧补空包用。 */
  static readonly NULL_PACKET_BYTES: Uint8Array = TsQueue.buildNullPacket();

  private static buildNullPacket(): Uint8Array {
    const p = new Uint8Array(188);
    p[0] = 0x47;
    p[1] = 0x1F;
    p[2] = 0xFF;
    p[3] = 0x10;
    for (let i = 4; i < 188; i++) {
      p[i] = 0xFF;
    }
    return p;
  }

  push(data: Uint8Array): void {
    this.chunks.push(data);
    this.total += data.length;
    while (this.total > TsQueue.CAPACITY_BYTES && this.chunks.length > 1) {
      const oldest = this.chunks.shift() as Uint8Array;
      this.total -= oldest.length;
    }
  }

  /** 取至多 length 字节；不足时返回 null（由调用方决定补空包）。 */
  take(length: number): Uint8Array | null {
    if (this.total <= 0) {
      return null;
    }
    const out = new Uint8Array(length);
    let filled = 0;
    while (filled < length && this.chunks.length > 0) {
      const head = this.chunks[0];
      const take = Math.min(head.length, length - filled);
      out.set(head.subarray(0, take), filled);
      if (take === head.length) {
        this.chunks.shift();
      } else {
        this.chunks[0] = head.subarray(take);
      }
      filled += take;
      this.total -= take;
    }
    if (filled < length) {
      return null;
    }
    return out;
  }

  size(): number {
    return this.total;
  }
}

export class CameraStreamEngine {
  private static readonly NULL_PACKET: Uint8Array = TsQueue.NULL_PACKET_BYTES;

  private queue: TsQueue = new TsQueue();
  private player: media.AVPlayer | null = null;
  private relaySession: RelaySession | null = null;
  private pppp: PpppConnection | null = null;
  private miss: MissClient | null = null;
  private sock: socket.UDPSocket | null = null;
  private running = false;
  private listener: StreamStateListener | null = null;
  private devicePublicHex = '';
  private clientPublicHex = '';
  private clientPrivate: Uint8Array = new Uint8Array(0);
  private vendorId = -1;
  private p2pId = '';
  private serverList: string[] = [];
  private sessionId = '';
  private localPort = 0;

  setListener(listener: StreamStateListener | null): void {
    this.listener = listener;
  }

  private notify(phase: string, message: string): void {
    if (this.listener !== null) {
      this.listener({ phase: phase, message: message });
    }
  }

  /** 读取配置好的流地址信息（供 UI 显示诊断）。 */
  diagnostics(): string {
    const lines: string[] = [];
    lines.push('vendor=' + this.vendorId);
    lines.push('p2p=' + this.p2pId);
    lines.push('servers=' + this.serverList.join(','));
    lines.push('localPort=' + this.localPort);
    return lines.join('  ');
  }

  /**
   * 云端配对：POST /v2/device/miss_get_vendor。
   * data: {app_pubkey, did, support_vendors:"TUTK_CS2_MTP"}；缺 app_pubkey 云端回 code -6。
   */
  async provision(device: XiaomiDevice): Promise<void> {
    this.notify('provision', '正在向米家云端申请 P2P 配对…');
    const keys: X25519KeyPair = await X25519.generateKeyPair();
    this.clientPublicHex = keys.publicHex;
    this.clientPrivate = keys.privateScalar;

    const api = xiaomiDataService.getMijiaClient();
    const data: Record<string, Object> = {
      'app_pubkey': keys.publicHex,
      'did': device.did,
      'support_vendors': 'TUTK_CS2_MTP'
    };
    const result = await api.request('/v2/device/miss_get_vendor', data);

    // 客户端已解包标准信封：result 直接就是 result 节点 {vendor:{vendor,vendor_params}, public_key, sign}
    const resultNode = result as Record<string, Object>;
    if (resultNode['vendor'] === undefined) {
      throw new Error('miss_get_vendor 无 vendor 节点 ' + JSON.stringify(result));
    }
    // result.vendor = { vendor: <int>, vendor_params: {p2p_id, license, crc_key, init_string} }
    const vendorNode = resultNode['vendor'] as Record<string, Object>;
    const vendorParams = vendorNode['vendor_params'] as Record<string, Object>;
    this.vendorId = Number(vendorNode['vendor'] ?? -1);
    const initString = String(vendorParams['init_string'] ?? '');
    this.p2pId = String(vendorParams['p2p_id'] ?? '');
    this.devicePublicHex = String(resultNode['public_key'] ?? '');
    const signHex = String(resultNode['sign'] ?? '');
    this.serverList = initString.length > 0 ? InitStringDecode.servers(initString) : [];
    this.sessionId = signHex;
    if (this.vendorId !== 4) {
      throw new Error('当前仅支持 CS2 中继（vendor=4），本机返回 vendor=' + this.vendorId);
    }
    if (this.p2pId.length === 0 || this.devicePublicHex.length === 0 || this.sessionId.length === 0) {
      throw new Error('配对响应缺少 p2p_id/public_key/sign');
    }
    this.notify('provision', '配对成功 vendor=' + this.vendorId + ' p2p=' + this.p2pId
      + ' servers=' + this.serverList.length);
  }

  /** 完整连接并开始播放（AVPlayer 由页面预先创建并挂接到本引擎）。 */
  async start(context: common.UIAbilityContext, device: XiaomiDevice, quality: number): Promise<void> {
    this.running = true;
    try {
      await this.provision(device);
      await this.connectRelay();
      await this.runSession(context, quality);
    } catch (err) {
      this.running = false;
      throw err as Error;
    }
  }

  private async openSocket(): Promise<void> {
    this.notify('udp', '打开 UDP 通道…');
    const sock = socket.constructUDPSocketInstance();
    await sock.bind({ address: '0.0.0.0', port: 0, family: 1 });
    const local = await sock.getLocalAddress();
    this.localPort = local.port ?? 0;
    this.sock = sock;
    sock.on('message', (value: socket.SocketMessageInfo) => {
      const data = new Uint8Array(value.message);
      const frame = PpppFrameCodec.parse(data, data.length);
      if (frame === null) {
        return;
      }
      if (this.relaySession !== null && this.pppp === null) {
        this.relaySession.handleDatagram(frame,
          { ip: value.remoteInfo.address, port: value.remoteInfo.port });
      } else if (this.pppp !== null) {
        this.pppp.handleDatagram(data);
      }
    });
  }

  /** 本机局域网 IPv4（wifiManager）。 */
  private localIp(): string {
    try {
      const info = wifiManager.getIpInfo();
      const v = info.ipAddress >>> 0;
      return ((v >>> 24) & 0xFF) + '.' + ((v >>> 16) & 0xFF) + '.' + ((v >>> 8) & 0xFF) + '.' + (v & 0xFF);
    } catch (_err) {
      return '0.0.0.0';
    }
  }

  private async connectRelay(): Promise<void> {
    await this.openSocket();
    const ip = this.localIp();
    this.notify('relay', 'CS2 中继握手（本机 ' + ip + ':' + this.localPort + '）…');
    const relay = new RelaySession(PpppUid.parse(this.p2pId), this.serverList,
      this.sock as socket.UDPSocket, ip, this.localPort);
    this.relaySession = relay;
    const established: RelayEstablished = await relay.connect(90000);
    this.notify('relay', '中继会话建立 ' + established.relay.ip + ':' + established.relay.port);
    // 中继建立后，把后续消息交给 PPPP 会话处理。
    this.pppp = new PpppConnection(established);
  }

  private async runSession(context: common.UIAbilityContext, quality: number): Promise<void> {
    if (this.pppp === null) {
      throw new Error('relay session missing');
    }
    const miss = new MissClient(this.pppp);
    this.miss = miss;
    this.notify('auth', 'MISS 认证…');
    await miss.authenticate(this.clientPublicHex, this.sessionId, 15000);
    this.notify('auth', '认证通过，派生会话密钥…');
    const key = await X25519.sessionKey(this.clientPrivate, this.devicePublicHex);
    miss.useSessionKey(key);

    const muxerReady = new TsMuxer(CODEC_H264);
    let muxer: TsMuxer | null = null;
    this.notify('media', '请求视频流（quality=' + quality + '）…');
    miss.startVideo(quality, false);

    let quietMs = 0;
    let videoFrames = 0;
    let lastAudioNotice = 0;
    const debugChunks: Uint8Array[] = [];
    let debugBytes = 0;
    let debugWritten = false;
    while (this.running) {
      const packet: MediaPacket | null = await miss.nextMedia(1000);
      if (packet === null) {
        quietMs += 1000;
        if (quietMs >= 20000) {
          this.notify('media', '20 秒未收到媒体帧，停止（' + this.pppp.diagnostics() +
            ' | ' + this.firstFrameInfo + '）');
          break;
        }
        continue;
      }
      quietMs = 0;
      if (!MissMedia.isVideo(packet)) {
        if (MissMedia.isAudio(packet) && Date.now() - lastAudioNotice > 5000) {
          lastAudioNotice = Date.now();
          this.notify('media', '暂不支持音频（codecId=' + packet.codecId + '）');
        }
        continue;
      }
      if (muxer === null) {
        if (!MissMedia.isKeyframe(packet)) {
          continue; // 等 GOP 起始（VPS/SPS/PPS 在关键帧里）
        }
        muxer = packet.codecId === CODEC_H264 ? muxerReady : new TsMuxer(packet.codecId);
      }
      const packets = muxer.write(packet);
      for (let i = 0; i < packets.length; i++) {
        this.queue.push(packets[i]);
        if (debugBytes < 2 * 1024 * 1024) {
          debugChunks.push(packets[i]);
          debugBytes += packets[i].length;
          if (!debugWritten && debugBytes >= 2 * 1024 * 1024) {
            debugWritten = true;
            this.dumpDebug(context, debugChunks);
          }
        }
      }
      if (packets.length > 0 && !this.playerReady) {
        // 首帧已入队再建播放器：避免 dataSrc 起播时队列里全是 TS 空包导致格式嗅探失败。
        this.playerReady = true;
        try {
          await this.attachPlayer(context);
        } catch (err) {
          throw new Error('播放器创建失败: ' + ((err as Error).message ?? String(err)));
        }
      }
      videoFrames += 1;
      if (videoFrames === 1) {
        const head = packets.length > 0 ? CameraStreamEngine.hexHead(packets[0], 24) : '';
        this.firstFrameInfo = '首帧 codec=' + packet.codecId + ' key=' + MissMedia.isKeyframe(packet) + ' ts0=' + head;
        this.notify('media', this.firstFrameInfo);
      } else if (videoFrames % 100 === 0) {
        this.notify('media', '已收到 ' + videoFrames + ' 帧视频');
      }
    }
    this.dumpDebug(context, debugChunks);
  }

  /** 调试：把封装后的 TS 落盘到应用 files 目录，供宿主端解析封装问题。 */
  private dumpDebug(context: common.UIAbilityContext, chunks: Uint8Array[]): void {
    if (chunks.length === 0) {
      return;
    }
    try {
      const path = context.filesDir + '/camera_debug.ts';
      const f = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      for (let i = 0; i < chunks.length; i++) {
        const chunk = chunks[i];
        // subarray 视图的 buffer 比视图大，必须按视图范围拷出再写。
        const exact = chunk.byteOffset === 0 && chunk.byteLength === chunk.buffer.byteLength
          ? chunk
          : chunk.slice();
        fs.writeSync(f.fd, exact.buffer as Object as ArrayBuffer);
      }
      fs.closeSync(f);
    } catch (_err) {
    }
  }

  private async attachPlayer(context: common.UIAbilityContext): Promise<void> {
    this.notify('player', '创建播放器…');
    const player = await media.createAVPlayer();
    this.player = player;
    const queue = this.queue;
    const dataSrc: media.AVDataSrcDescriptor = {
      fileSize: -1,
      callback: (buffer: ArrayBuffer, length: number, pos?: number): number => {
        const view = new Uint8Array(buffer);
        const chunk = queue.take(length);
        if (chunk === null) {
          // 数据不足：填 TS 空包占位，避免播放器因饥饿退出。
          const packets = Math.floor(length / 188);
          for (let i = 0; i < packets; i++) {
            view.set(CameraStreamEngine.NULL_PACKET, i * 188);
          }
          for (let i = packets * 188; i < length; i++) {
            view[i] = 0xFF;
          }
        } else {
          view.set(chunk.subarray(0, length), 0);
        }
        return length;
      }
    };
    // AVPlayer：idle →（设置 dataSrc）→ initialized → prepare → prepared → play。
    const stateChange = (state: string): void => {
      this.notify('player', '播放器状态: ' + state);
    };
    player.on('stateChange', stateChange);
    player.on('error', (err: BusinessError): void => {
      this.notify('error', '播放器错误 ' + err.code + ': ' + err.message +
        (this.firstFrameInfo.length > 0 ? ' | ' + this.firstFrameInfo : ''));
    });
    player.surfaceId = this.surfaceId;
    try {
      player.dataSrc = dataSrc;
    } catch (err) {
      throw new Error('dataSrc 设置失败: ' + ((err as Error).message ?? String(err)));
    }
    try {
      await player.prepare();
    } catch (err) {
      throw new Error('prepare 失败: ' + ((err as Error).message ?? String(err)));
    }
    await player.play();
    this.notify('player', '播放器就绪');
  }

  /** 播放页把 XComponent 的 surfaceId 交给引擎。 */
  setSurfaceId(surfaceId: string): void {
    this.surfaceId = surfaceId;
    if (this.player !== null) {
      this.player.surfaceId = surfaceId;
    }
  }

  private surfaceId: string = '';
  private playerReady = false;
  private firstFrameInfo: string = '';

  private static hexHead(bytes: Uint8Array, n: number): string {
    let s = '';
    for (let i = 0; i < Math.min(n, bytes.length); i++) {
      const v = bytes[i].toString(16);
      s += (v.length < 2 ? '0' : '') + v;
    }
    return s;
  }

  async stop(): Promise<void> {
    this.running = false;
    try {
      if (this.miss !== null) {
        this.miss.stopVideo();
      }
    } catch (_err) {
    }
    try {
      if (this.pppp !== null) {
        this.pppp.close();
      }
    } catch (_err) {
    }
    try {
      if (this.relaySession !== null) {
        this.relaySession.close();
      }
    } catch (_err) {
    }
    try {
      if (this.player !== null) {
        await this.player.stop();
        await this.player.release();
      }
    } catch (_err) {
    }
    try {
      if (this.sock !== null) {
        await this.sock.close();
      }
    } catch (_err) {
    }
    this.player = null;
    this.pppp = null;
    this.relaySession = null;
    this.miss = null;
    this.sock = null;
    this.notify('stopped', '已停止');
  }
}
