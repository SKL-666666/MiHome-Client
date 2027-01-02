/*
 * 米居（MiJu）摄像头 P2P 直播 — CS2 init_string 解码与 MISS 媒体包解析。
 * 参照 micam pppp/InitString.java 与 miss/MediaPacket.java。
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { chacha20Xor } from './SalsaCore';
import { readLe32 } from './P2pUtils';

/** CS2 init_string 解码：nibble 字母表 A-P，输出字节 XOR 54 字节表与运行 XOR。 */
export class InitStringDecode {
  /** LUT 0x36 字节，出自 PPPP_DecodeString。 */
  private static readonly LUT_HEX = '4959433db5bf6da347534f6165e371e9677f02030badb3892b2f35c16b8b95'
    + '9711e5a70deff1050783fb9d3bc5c713171d1f2529d3df';
  private static readonly LUT: Uint8Array = (() => {
    const hex = InitStringDecode.LUT_HEX;
    const out = new Uint8Array(hex.length / 2);
    for (let i = 0; i < out.length; i++) {
      out[i] = parseInt(hex.substr(i * 2, 2), 16);
    }
    return out;
  })();

  /** 解码为原始逗号分隔 IP 串。 */
  static decodeRaw(initString: string): string {
    const enc = initString.split(':')[0];
    const out = new Uint8Array(Math.floor(enc.length / 2));
    for (let i = 0; i < out.length; i++) {
      let running = 57;
      for (let j = 0; j < i; j++) {
        running ^= out[j] & 0xFF;
      }
      const hi = 16 * (enc.charCodeAt(2 * i) - 65);
      const lo = enc.charCodeAt(2 * i + 1) - 65;
      out[i] = (running ^ (InitStringDecode.LUT[i % InitStringDecode.LUT.length] & 0xFF) ^ (hi + lo)) & 0xFF;
    }
    let text = '';
    for (let i = 0; i < out.length; i++) {
      text += String.fromCharCode(out[i]);
    }
    return text;
  }

  /** 解码为会合服务器地址列表。 */
  static servers(initString: string): string[] {
    const raw = InitStringDecode.decodeRaw(initString);
    const out: string[] = [];
    const parts = raw.split(',');
    for (let i = 0; i < parts.length; i++) {
      const part = parts[i].trim();
      if (part.length > 0) {
        out.push(part);
      }
    }
    return out;
  }
}

export const MEDIA_HEADER_LEN = 32;
export const CODEC_H264 = 4;
export const CODEC_H265 = 5;
export const CODEC_PCMA = 1027;
export const CODEC_OPUS = 1032;

export interface MediaPacket {
  codecId: number;
  sequence: number;
  flags: number;
  timestampMs: number;
  payload: Uint8Array;
}

/** MISS 媒体包：32 字节明文头（小端）+ 密文载荷（8 字节 nonce tail + ChaCha20）。 */
export class MissMedia {
  static parse(message: Uint8Array, sessionKey: Uint8Array): MediaPacket {
    if (message.length < MEDIA_HEADER_LEN) {
      throw new Error('media message shorter than its header');
    }
    const cipher = message.slice(MEDIA_HEADER_LEN);
    if (cipher.length < 8) {
      throw new Error('payload too short to carry a nonce');
    }
    const nonce = new Uint8Array(12);
    nonce.set(cipher.slice(0, 8), 4);
    const plain = chacha20Xor(sessionKey, nonce, cipher.slice(8));
    return {
      codecId: readLe32(message, 4),
      sequence: readLe32(message, 8) >>> 0,
      flags: readLe32(message, 12),
      timestampMs: MissMedia.readLe64(message, 16),
      payload: plain
    };
  }

  static isKeyframe(packet: MediaPacket): boolean {
    return (packet.flags & 1) !== 0;
  }

  static isVideo(packet: MediaPacket): boolean {
    return packet.codecId === CODEC_H264 || packet.codecId === CODEC_H265;
  }

  static isAudio(packet: MediaPacket): boolean {
    return packet.codecId === CODEC_PCMA || packet.codecId === CODEC_OPUS;
  }

  private static readLe64(data: Uint8Array, offset: number): number {
    // 时间戳毫秒，u64；JS number 精度足够（毫秒级时间戳）。
    let value = 0;
    for (let i = 7; i >= 0; i--) {
      value = value * 256 + (data[offset + i] & 0xFF);
    }
    return value;
  }
}
