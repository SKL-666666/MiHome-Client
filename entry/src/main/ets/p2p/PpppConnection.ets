/*
 * 米居（MiJu）摄像头 P2P 直播 — DRW 数据通道重组与 PPPP 会话。
 * 参照 micam pppp/DataChannel.java 与 pppp/PpppConnection.java。
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { concatBytes } from './P2pUtils';
import { socket } from '@kit.NetworkKit';
import {
  PpppFrameCodec,
  PpppMsg,
  PpppMissSetup,
  PpppData
} from './PpppWire';
import { RelayEstablished } from './RelaySession';

const DRW_MAGIC = 0xD1;
const CHANNEL_COMMAND = 0;
const CHANNEL_MEDIA = 2;

/** DRW 可靠有序流：16 位 seq 回绕比较 + 乱序暂存 + <u32 BE 长度>消息重组。 */
class DrwChannel {
  private static readonly SEQ_MASK = 0xFFFF;
  private static readonly SEQ_WINDOW = 0x8000;

  readonly id: number;
  private readonly pending = new Map<number, Uint8Array>();
  private readonly messages: Uint8Array[] = [];
  private expected = 0;
  private chunks: Uint8Array[] = [];
  private head = 0;
  private available = 0;

  constructor(id: number) {
    this.id = id;
  }

  /** 接收一个片段；重复片段返回 false 但仍需 ACK。 */
  push(seq: number, data: Uint8Array): boolean {
    seq = seq & DrwChannel.SEQ_MASK;
    if (DrwChannel.isBefore(seq, this.expected)) {
      return false;
    }
    if (seq !== this.expected) {
      if (!this.pending.has(seq)) {
        this.pending.set(seq, data);
      }
      return false;
    }
    this.append(data);
    this.expected = (this.expected + 1) & DrwChannel.SEQ_MASK;
    let next: Uint8Array | undefined = this.pending.get(this.expected);
    while (next !== undefined) {
      this.pending.delete(this.expected);
      this.append(next);
      this.expected = (this.expected + 1) & DrwChannel.SEQ_MASK;
      next = this.pending.get(this.expected);
    }
    this.extractMessages();
    return true;
  }

  poll(): Uint8Array | null {
    return this.messages.length > 0 ? this.messages.shift() as Uint8Array : null;
  }

  drain(): Uint8Array[] {
    const out = this.messages.splice(0, this.messages.length);
    return out;
  }

  pendingCount(): number {
    return this.pending.size;
  }

  private static isBefore(a: number, b: number): boolean {
    return ((b - a) & DrwChannel.SEQ_MASK) < DrwChannel.SEQ_WINDOW && a !== b;
  }

  private append(data: Uint8Array): void {
    if (data.length > 0) {
      this.chunks.push(data);
      this.available += data.length;
    }
  }

  private extractMessages(): void {
    while (this.available >= 4) {
      const length = this.peekInt();
      if (length < 0 || this.available < 4 + length) {
        return;
      }
      this.skip(4);
      this.messages.push(this.read(length));
    }
  }

  private peekInt(): number {
    let value = 0;
    let remaining = 4;
    let offset = this.head;
    for (let i = 0; i < this.chunks.length && remaining > 0; i++) {
      const chunk = this.chunks[i];
      for (let j = offset; j < chunk.length && remaining > 0; j++, remaining--) {
        value = ((value << 8) | (chunk[j] & 0xFF)) >>> 0;
      }
      offset = 0;
    }
    return value | 0;
  }

  private skip(n: number): void {
    let left = n;
    while (left > 0) {
      const chunk = this.chunks[0];
      const inChunk = chunk.length - this.head;
      if (inChunk > left) {
        this.head += left;
        this.available -= left;
        return;
      }
      this.chunks.shift();
      this.head = 0;
      this.available -= inChunk;
      left -= inChunk;
    }
  }

  private read(n: number): Uint8Array {
    const out = new Uint8Array(n);
    let written = 0;
    while (written < n) {
      const chunk = this.chunks[0];
      const inChunk = chunk.length - this.head;
      const take = Math.min(inChunk, n - written);
      out.set(chunk.subarray(this.head, this.head + take), written);
      written += take;
      this.available -= take;
      if (take === inChunk) {
        this.chunks.shift();
        this.head = 0;
      } else {
        this.head += take;
      }
    }
    return out;
  }
}

export interface PpppInbox {
  commands: Uint8Array[];
  media: Uint8Array[];
}

/**
 * 在已建立的 relay 会话上传送应用数据：持有接收循环与对端期望的保活。
 * DRW ACK、保活、0x28 链接应答缺一不可——漏了不会报错，只是流悄悄停止。
 */
export class PpppConnection {
  private readonly established: RelayEstablished;
  private readonly commandChannel = new DrwChannel(CHANNEL_COMMAND);
  private readonly mediaChannel = new DrwChannel(CHANNEL_MEDIA);
  private commands: Uint8Array[] = [];
  private media: Uint8Array[] = [];
  private running = true;
  private linked = false;
  private commandSeq = 0;
  private ch0Count = 0;
  private ch2Count = 0;
  private lastCh0Hex: string = '';

  constructor(established: RelayEstablished) {
    this.established = established;
  }

  isLinked(): boolean {
    return this.linked;
  }

  /** 诊断：通道 0/2 累计 DRW 帧数与未续上的乱序片段数。 */
  diagnostics(): string {
    const pending = this.commandChannel.pendingCount() + this.mediaChannel.pendingCount();
    return 'ch0=' + this.ch0Count + ' ch2=' + this.ch2Count +
      ' pending=' + pending + ' linked=' + this.linked + ' ch0Last=' + this.lastCh0Hex;
  }

  /** 接收一个 PPPP 帧并派发（由上层把 socket message 事件喂进来）。 */
  handleDatagram(data: Uint8Array): void {
    if (!this.running) {
      return;
    }
    const frame = PpppFrameCodec.parse(data, data.length);
    if (frame === null) {
      return;
    }
    if (frame.type === PpppMsg.DRW) {
      this.onData(frame.payload);
    } else if (frame.type === PpppMsg.ALIVE) {
      this.sendRaw(PpppFrameCodec.encodeEmpty(PpppMsg.ALIVE_ACK));
    } else if (frame.type === PpppMsg.MISS_SETUP) {
      this.onSetup(frame.payload);
    } else if (frame.type === PpppMsg.CLOSE) {
      this.running = false;
    }
  }

  /** 同步发送一条通道 0 命令（DRW 封装）。 */
  sendCommand(command: number, body: Uint8Array): void {
    const message = PpppData.buildCommandMessage(command, body);
    const payload = new Uint8Array(4 + message.length);
    payload[0] = DRW_MAGIC;
    payload[1] = CHANNEL_COMMAND;
    payload[2] = (this.commandSeq >>> 8) & 0xFF;
    payload[3] = this.commandSeq & 0xFF;
    payload.set(message, 4);
    this.commandSeq = (this.commandSeq + 1) & 0xFFFF;
    this.sendRaw(PpppFrameCodec.encode(PpppMsg.DRW, payload));
  }

  sendRaw(frame: Uint8Array): void {
    const addr: socket.NetAddress = { address: this.established.relay.ip, port: this.established.relay.port };
    this.established.socket.send({
      data: frame.buffer as Object as ArrayBuffer,
      address: addr
    });
  }

  private onData(payload: Uint8Array): void {
    if (payload.length < 4 || (payload[0] & 0xFF) !== DRW_MAGIC) {
      return;
    }
    const channel = payload[1] & 0xFF;
    const seq = ((payload[2] & 0xFF) << 8) | (payload[3] & 0xFF);
    const data = payload.slice(4);

    // 重复片段也要 ACK：重复说明我们上一次的 ACK 丢了。
    this.sendRaw(PpppConnection.ack(channel, seq));

    const target = channel === CHANNEL_COMMAND ? this.commandChannel
      : (channel === CHANNEL_MEDIA ? this.mediaChannel : null);
    if (target === null) {
      return;
    }
    target.push(seq, data);
    const drained = target.drain();
    if (channel === CHANNEL_COMMAND) {
      this.ch0Count += drained.length;
      for (let i = 0; i < drained.length; i++) {
        const m = drained[i];
        const n = Math.min(m.length, 40);
        let hex = '';
        for (let j = 0; j < n; j++) {
          const h = m[j].toString(16);
          hex += (h.length < 2 ? '0' : '') + h;
        }
        this.lastCh0Hex = hex;
      }
      this.commands = this.commands.concat(drained);
    } else {
      this.ch2Count += drained.length;
      this.media = this.media.concat(drained);
    }
  }

  private onSetup(payload: Uint8Array): void {
    if (!PpppMissSetup.isRequest(payload)) {
      return;
    }
    this.sendRaw(PpppFrameCodec.encode(PpppMsg.MISS_SETUP,
      PpppMissSetup.reply(payload, this.established.localIp, this.established.localPort)));
    this.linked = true;
  }

  /** DRW_ACK：magic、channel、count、然后是 BE 序列号。 */
  private static ack(channel: number, seq: number): Uint8Array {
    const payload = new Uint8Array(6);
    payload[0] = DRW_MAGIC;
    payload[1] = channel & 0xFF;
    payload[2] = 0;
    payload[3] = 1;
    payload[4] = (seq >>> 8) & 0xFF;
    payload[5] = seq & 0xFF;
    return PpppFrameCodec.encode(PpppMsg.DRW_ACK, payload);
  }

  /** 取下一条命令消息（<u32 cmd><body>），或 null。 */
  nextCommand(): Uint8Array | null {
    return this.commands.length > 0 ? this.commands.shift() as Uint8Array : null;
  }

  /** 取下一条媒体消息，或 null。 */
  nextMedia(): Uint8Array | null {
    return this.media.length > 0 ? this.media.shift() as Uint8Array : null;
  }

  close(): void {
    this.running = false;
    try {
      this.sendRaw(PpppFrameCodec.encodeEmpty(PpppMsg.CLOSE));
    } catch (_err) {
      // 关闭路径上的失败忽略
    }
  }
}

export { CHANNEL_COMMAND, CHANNEL_MEDIA, DRW_MAGIC };
export { concatBytes };
