/*
 * 米居（MiJu）摄像头 P2P 直播 — 通用字节工具。
 *
 * 协议参照 micam（github.com/eugeneRover/micam）与 miha v1.1.9 ets/p2p 实现。
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

export function bytesToHex(data: Uint8Array): string {
  const chars = '0123456789abcdef';
  let out = '';
  for (let i = 0; i < data.length; i++) {
    out += chars.charAt((data[i] >> 4) & 0x0F);
    out += chars.charAt(data[i] & 0x0F);
  }
  return out;
}

export function hexToBytes(hex: string): Uint8Array {
  const clean = hex.length % 2 === 0 ? hex : '0' + hex;
  const out = new Uint8Array(clean.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(clean.substr(i * 2, 2), 16);
  }
  return out;
}

export function utf8ToBytes(text: string): Uint8Array {
  const buf = new ArrayBuffer(text.length * 4);
  const view = new Uint8Array(buf);
  // TextEncoder 在 ArkTS 基础库可用；退回手写 UTF-8 编码。
  let written = 0;
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if (code < 0x80) {
      view[written++] = code;
    } else if (code < 0x800) {
      view[written++] = 0xC0 | (code >> 6);
      view[written++] = 0x80 | (code & 0x3F);
    } else {
      view[written++] = 0xE0 | (code >> 12);
      view[written++] = 0x80 | ((code >> 6) & 0x3F);
      view[written++] = 0x80 | (code & 0x3F);
    }
  }
  return view.slice(0, written);
}

export function bytesToUtf8(data: Uint8Array): string {
  let out = '';
  let i = 0;
  while (i < data.length) {
    const b = data[i];
    if (b < 0x80) {
      out += String.fromCharCode(b);
      i += 1;
    } else if (b < 0xE0) {
      out += String.fromCharCode(((b & 0x1F) << 6) | (data[i + 1] & 0x3F));
      i += 2;
    } else {
      out += String.fromCharCode(((b & 0x0F) << 12) | ((data[i + 1] & 0x3F) << 6) | (data[i + 2] & 0x3F));
      i += 3;
    }
  }
  return out;
}

export function concatBytes(parts: Uint8Array[]): Uint8Array {
  let total = 0;
  for (let i = 0; i < parts.length; i++) {
    total += parts[i].length;
  }
  const out = new Uint8Array(total);
  let offset = 0;
  for (let i = 0; i < parts.length; i++) {
    out.set(parts[i], offset);
    offset += parts[i].length;
  }
  return out;
}

export function readLe16(data: Uint8Array, offset: number): number {
  return (data[offset] & 0xFF) | ((data[offset + 1] & 0xFF) << 8);
}

export function readLe32(data: Uint8Array, offset: number): number {
  return (data[offset] & 0xFF)
    | ((data[offset + 1] & 0xFF) << 8)
    | ((data[offset + 2] & 0xFF) << 16)
    | ((data[offset + 3] & 0xFF) << 24);
}

export function writeLe16(out: Uint8Array, offset: number, value: number): void {
  out[offset] = value & 0xFF;
  out[offset + 1] = (value >>> 8) & 0xFF;
}

export function writeLe32(out: Uint8Array, offset: number, value: number): void {
  out[offset] = value & 0xFF;
  out[offset + 1] = (value >>> 8) & 0xFF;
  out[offset + 2] = (value >>> 16) & 0xFF;
  out[offset + 3] = (value >>> 24) & 0xFF;
}

export function readBe32(data: Uint8Array, offset: number): number {
  return ((data[offset] & 0xFF) << 24)
    | ((data[offset + 1] & 0xFF) << 16)
    | ((data[offset + 2] & 0xFF) << 8)
    | (data[offset + 3] & 0xFF);
}

export function writeBe32(out: Uint8Array, offset: number, value: number): void {
  out[offset] = (value >>> 24) & 0xFF;
  out[offset + 1] = (value >>> 16) & 0xFF;
  out[offset + 2] = (value >>> 8) & 0xFF;
  out[offset + 3] = value & 0xFF;
}

/** 32 字节小端字节序转 bigint（X25519 u 坐标，按 RFC 7748 掩掉最高位）。 */
export function leBytesToBigInt(le: Uint8Array): bigint {
  let hex = '';
  for (let i = le.length - 1; i >= 0; i--) {
    hex += ('0' + (le[i] & 0xFF).toString(16)).slice(-2);
  }
  const value = BigInt('0x' + hex);
  // 掩掉最高位（RFC 7748 要求忽略 u 坐标最高位）。
  return value & ((BigInt(1) << BigInt(255)) - BigInt(1));
}

/** bigint 转 32 字节小端。 */
export function bigIntToLeBytes(value: bigint, length: number): Uint8Array {
  let hex = value.toString(16);
  if (hex.length % 2 === 1) {
    hex = '0' + hex;
  }
  const be = hexToBytes(hex);
  const out = new Uint8Array(length);
  for (let i = 0; i < be.length && i < length; i++) {
    out[i] = be[be.length - 1 - i];
  }
  return out;
}

export function randomBytes(length: number): Uint8Array {
  const out = new Uint8Array(length);
  for (let i = 0; i < length; i++) {
    out[i] = Math.floor(Math.random() * 256) & 0xFF;
  }
  return out;
}

export function bytesEqual(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) {
    return false;
  }
  for (let i = 0; i < a.length; i++) {
    if (a[i] !== b[i]) {
      return false;
    }
  }
  return true;
}

export function randomHex(lengthBytes: number): string {
  return bytesToHex(randomBytes(lengthBytes));
}

/** RFC 4122 风格随机 uuid（v4 格式）。 */
export function randomUuid(): string {
  const b = randomBytes(16);
  b[6] = (b[6] & 0x0F) | 0x40;
  b[8] = (b[8] & 0x3F) | 0x80;
  const hex = bytesToHex(b);
  return hex.substr(0, 8) + '-' + hex.substr(8, 4) + '-' + hex.substr(12, 4)
    + '-' + hex.substr(16, 4) + '-' + hex.substr(20, 12);
}

export function sleepMs(ms: number): Promise<void> {
  return new Promise<void>((resolve: (v: void) => void) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}
