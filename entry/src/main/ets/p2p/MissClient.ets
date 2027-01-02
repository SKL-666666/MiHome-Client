/*
 * 米居（MiJu）摄像头 P2P 直播 — MISS 会话客户端（认证/视频控制/媒体解密）。
 * 参照 micam miss/MissClient.java。认证是明文 JSON 命令；认证后命令与媒体均加密。
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { utf8ToBytes, bytesToUtf8, concatBytes, writeBe32 } from './P2pUtils';
import { chacha20Xor } from './SalsaCore';
import { randomBytes } from './P2pUtils';
import { MediaPacket, MissMedia } from './MissMedia';
import { CommandMessage } from './PpppWire';
import { PpppConnection } from './PpppConnection';

export const CMD_AUTH_REQ = 0x100;
export const CMD_AUTH_RES = 0x101;
export const CMD_VIDEO_START = 0x102;
export const CMD_VIDEO_STOP = 0x103;
export const CMD_AUDIO_START = 0x104;
export const CMD_AUDIO_STOP = 0x105;
export const CMD_STREAM_CTRL_REQ = 0x109;
export const CMD_PLAYBACK_REQ = 0x10D;
export const CMD_DEV_INFO_REQ = 0x110;
/** 认证后命令的信封：真实命令 id 与 body 一起加密后包在 CMD_ENCODED 里。 */
export const CMD_ENCODED = 0x1001;

/** miha v1.1.9 MissProtocol.buildAuthRequest 实测固定发 0，uuid 为空串。 */
const SUPPORT_ENCRYPT = 0;

export class MissClient {
  private readonly conn: PpppConnection;
  private sessionKey: Uint8Array | null = null;

  constructor(conn: PpppConnection) {
    this.conn = conn;
  }

  useSessionKey(key: Uint8Array): void {
    this.sessionKey = key;
  }

  /** 认证：明文 JSON；UDP 可能丢包，2s 超时重发直至收到 AUTH_RES。 */
  async authenticate(clientPublicHex: string, signHex: string, timeoutMs: number): Promise<string> {
    const json = '{"public_key":"' + clientPublicHex + '","sign":"' + signHex
      + '","uuid":"","support_encrypt":' + SUPPORT_ENCRYPT + '}';
    const body = utf8ToBytes(json);
    const deadline = Date.now() + timeoutMs;
    let attempts = 0;
    while (Date.now() < deadline) {
      attempts += 1;
      this.conn.sendCommand(CMD_AUTH_REQ, body);
      const res = await this.awaitResponse(2000);
      if (res === null) {
        continue;
      }
      if (res.command === CMD_AUTH_RES) {
        const text = bytesToUtf8(res.body);
        if (text.indexOf('"result":"success"') < 0) {
          throw new Error('camera rejected authentication: ' + text);
        }
        return text;
      }
    }
    throw new Error('no authentication response after ' + attempts + ' attempt(s)');
  }

  /** 认证后的加密信封：真实命令 id（BE u32）+ body 一起加密。 */
  private sendEncrypted(command: number, json: string): void {
    const key = this.sessionKey;
    if (key === null) {
      throw new Error('session key not set - call useSessionKey first');
    }
    const body = utf8ToBytes(json);
    const inner = new Uint8Array(4 + body.length);
    writeBe32(inner, 0, command);
    inner.set(body, 4);
    this.conn.sendCommand(CMD_ENCODED, MissClient.encrypt(key, inner));
  }

  /**
   * 请求开始视频（quality "0" auto / "1" sd / "2" hd / "3" hd3）。
   * miha v1.1.9 MissProtocol.buildVideoStart 用字符串：
   * {"videoquality":"2","enableaudio":"0"}，数字值会被相机忽略导致不发媒体帧。
   */
  startVideo(quality: number, audio: boolean): void {
    this.sendEncrypted(CMD_VIDEO_START,
      '{"videoquality":"' + quality + '","enableaudio":"' + (audio ? '1' : '0') + '"}');
  }

  stopVideo(): void {
    this.sendEncrypted(CMD_VIDEO_STOP, '');
  }

  /**
   * 等待下一条命令并解出（诊断用）：
   * - CMD_ENCODED：解密后 inner = <BE32 命令id><JSON 文本>；
   * - 明文命令直接返回。
   * 返回 null 表示超时无命令。
   */
  async awaitDecoded(timeoutMs: number): Promise<CommandMessage | null> {
    const key = this.sessionKey;
    if (key === null) {
      return null;
    }
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      const remaining = deadline - Date.now();
      const res = await this.awaitResponse(Math.max(200, remaining));
      if (res === null) {
        return null;
      }
      if (res.command === CMD_ENCODED && res.body.length > 8) {
        const nonce = new Uint8Array(12);
        nonce.set(res.body.subarray(0, 8), 4);
        let inner: Uint8Array;
        try {
          inner = chacha20Xor(key, nonce, res.body.subarray(8));
        } catch (_err) {
          return { command: -1, body: res.body };
        }
        if (inner.length < 4) {
          return { command: -2, body: res.body };
        }
        let command = 0;
        for (let i = 0; i < 4; i++) {
          command = ((command << 8) | (inner[i] & 0xFF)) >>> 0;
        }
        return { command: command, body: inner.subarray(4) };
      }
      return res;
    }
    return null;
  }

  /** 下一条媒体帧（已解密），无则 null。 */
  nextMedia(timeoutMs: number): Promise<MediaPacket | null> {
    if (this.sessionKey === null) {
      return Promise.reject(new Error('session key not set'));
    }
    return new Promise<MediaPacket | null>((resolve: (v: MediaPacket | null) => void) => {
      const deadline = Date.now() + timeoutMs;
      const pump = (): void => {
        while (Date.now() < deadline) {
          const message = this.conn.nextMedia();
          if (message === null) {
            setTimeout(pump, 20);
            return;
          }
          const packet = MissMedia.parse(message, this.sessionKey as Uint8Array);
          resolve(packet);
          return;
        }
        resolve(null);
      };
      pump();
    });
  }

  private async awaitResponse(timeoutMs: number): Promise<CommandMessage | null> {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      const message = this.conn.nextCommand();
      if (message === null) {
        await new Promise<void>((resolve: (v: void) => void) => {
          setTimeout(resolve, 20);
        });
        continue;
      }
      if (message.length < 4) {
        return null;
      }
      let command = 0;
      for (let i = 0; i < 4; i++) {
        command = ((command << 8) | (message[i] & 0xFF)) >>> 0;
      }
      return { command: command, body: message.slice(4) };
    }
    return null;
  }

  /** MISS 加密：8 字节随机 nonce tail 前缀 + ChaCha20 密文。 */
  private static encrypt(key: Uint8Array, plaintext: Uint8Array): Uint8Array {
    const tail = randomBytes(8);
    const nonce = new Uint8Array(12);
    nonce.set(tail, 4);
    const body = chacha20Xor(key, nonce, plaintext);
    return concatBytes([tail, body]);
  }
}
