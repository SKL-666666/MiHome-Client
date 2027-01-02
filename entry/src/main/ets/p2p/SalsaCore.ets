/*
 * 米居（MiJu）摄像头 P2P 直播 — Salsa20 家族核心函数。
 *
 * HSalsa20 即 NaCl crypto_box_beforenm 的密钥派生步骤（micam miss/HSalsa20.java）。
 * ChaCha20 为 RFC 8439 原始流（非 AEAD），MISS 媒体载荷用它解密。
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

const SIGMA_0 = 0x61707865;
const SIGMA_1 = 0x3320646E;
const SIGMA_2 = 0x79622D32;
const SIGMA_3 = 0x6B206574;

function rotl(v: number, n: number): number {
  return ((v << n) | (v >>> (32 - n))) | 0;
}

function readLe(b: Uint8Array, off: number): number {
  return (b[off] & 0xFF)
    | ((b[off + 1] & 0xFF) << 8)
    | ((b[off + 2] & 0xFF) << 16)
    | ((b[off + 3] & 0xFF) << 24);
}

function writeLe(b: Uint8Array, off: number, v: number): void {
  b[off] = v & 0xFF;
  b[off + 1] = (v >>> 8) & 0xFF;
  b[off + 2] = (v >>> 16) & 0xFF;
  b[off + 3] = (v >>> 24) & 0xFF;
}

/**
 * HSalsa20 核心：32 字节 key + 16 字节 input（密钥派生时全零）→ 32 字节。
 * 无 feed-forward，输出词序 [x0, x5, x10, x15, x6, x7, x8, x9]。
 */
export function hsalsa20Core(key: Uint8Array, input: Uint8Array): Uint8Array {
  const x0 = SIGMA_0;
  const x1 = readLe(key, 0);
  const x2 = readLe(key, 4);
  const x3 = readLe(key, 8);
  const x4 = readLe(key, 12);
  const x5 = SIGMA_1;
  const x6 = readLe(input, 0);
  const x7 = readLe(input, 4);
  const x8 = readLe(input, 8);
  const x9 = readLe(input, 12);
  const x10 = SIGMA_2;
  const x11 = readLe(key, 16);
  const x12 = readLe(key, 20);
  const x13 = readLe(key, 24);
  const x14 = readLe(key, 28);
  const x15 = SIGMA_3;

  let a0 = x0, a1 = x1, a2 = x2, a3 = x3, a4 = x4, a5 = x5, a6 = x6, a7 = x7;
  let a8 = x8, a9 = x9, a10 = x10, a11 = x11, a12 = x12, a13 = x13, a14 = x14, a15 = x15;

  for (let i = 0; i < 20; i += 2) {
    // column round
    a4 = a4 ^ rotl((a0 + a12) | 0, 7);
    a8 = a8 ^ rotl((a4 + a0) | 0, 9);
    a12 = a12 ^ rotl((a8 + a4) | 0, 13);
    a0 = a0 ^ rotl((a12 + a8) | 0, 18);

    a9 = a9 ^ rotl((a5 + a1) | 0, 7);
    a13 = a13 ^ rotl((a9 + a5) | 0, 9);
    a1 = a1 ^ rotl((a13 + a9) | 0, 13);
    a5 = a5 ^ rotl((a1 + a13) | 0, 18);

    a14 = a14 ^ rotl((a10 + a6) | 0, 7);
    a2 = a2 ^ rotl((a14 + a10) | 0, 9);
    a6 = a6 ^ rotl((a2 + a14) | 0, 13);
    a10 = a10 ^ rotl((a6 + a2) | 0, 18);

    a3 = a3 ^ rotl((a15 + a11) | 0, 7);
    a7 = a7 ^ rotl((a3 + a15) | 0, 9);
    a11 = a11 ^ rotl((a7 + a3) | 0, 13);
    a15 = a15 ^ rotl((a11 + a7) | 0, 18);

    // row round
    a1 = a1 ^ rotl((a0 + a3) | 0, 7);
    a2 = a2 ^ rotl((a1 + a0) | 0, 9);
    a3 = a3 ^ rotl((a2 + a1) | 0, 13);
    a0 = a0 ^ rotl((a3 + a2) | 0, 18);

    a6 = a6 ^ rotl((a5 + a4) | 0, 7);
    a7 = a7 ^ rotl((a6 + a5) | 0, 9);
    a4 = a4 ^ rotl((a7 + a6) | 0, 13);
    a5 = a5 ^ rotl((a4 + a7) | 0, 18);

    a11 = a11 ^ rotl((a10 + a9) | 0, 7);
    a8 = a8 ^ rotl((a11 + a10) | 0, 9);
    a9 = a9 ^ rotl((a8 + a11) | 0, 13);
    a10 = a10 ^ rotl((a9 + a8) | 0, 18);

    a12 = a12 ^ rotl((a15 + a14) | 0, 7);
    a13 = a13 ^ rotl((a12 + a15) | 0, 9);
    a14 = a14 ^ rotl((a13 + a12) | 0, 13);
    a15 = a15 ^ rotl((a14 + a13) | 0, 18);
  }

  const out = new Uint8Array(32);
  writeLe(out, 0, a0);
  writeLe(out, 4, a5);
  writeLe(out, 8, a10);
  writeLe(out, 12, a15);
  writeLe(out, 16, a6);
  writeLe(out, 20, a7);
  writeLe(out, 24, a8);
  writeLe(out, 28, a9);
  return out;
}

const CHACHA_CONST = new Uint8Array([
  0x65, 0x78, 0x70, 0x61, // "expa"
  0x6E, 0x64, 0x20, 0x33, // "nd 3"
  0x32, 0x2D, 0x62, 0x79, // "2-by"
  0x74, 0x65, 0x20, 0x6B  // "te k"
]);

function chachaBlock(key: Uint8Array, counter: number, nonce: Uint8Array): Uint8Array {
  const state = new Uint8Array(64);
  const words = new Int32Array(16);
  // 常量
  for (let i = 0; i < 4; i++) {
    words[i] = readLe(CHACHA_CONST, i * 4);
  }
  // key
  for (let i = 0; i < 8; i++) {
    words[4 + i] = readLe(key, i * 4);
  }
  // counter + nonce(12)
  words[12] = counter | 0;
  words[13] = readLe(nonce, 0);
  words[14] = readLe(nonce, 4);
  words[15] = readLe(nonce, 8);

  const w0 = words[0], w1 = words[1], w2 = words[2], w3 = words[3];
  const w4 = words[4], w5 = words[5], w6 = words[6], w7 = words[7];
  const w8 = words[8], w9 = words[9], w10 = words[10], w11 = words[11];
  const w12 = words[12], w13 = words[13], w14 = words[14], w15 = words[15];

  let x0 = w0, x1 = w1, x2 = w2, x3 = w3, x4 = w4, x5 = w5, x6 = w6, x7 = w7;
  let x8 = w8, x9 = w9, x10 = w10, x11 = w11, x12 = w12, x13 = w13, x14 = w14, x15 = w15;

  for (let i = 0; i < 10; i++) {
    x0 = (x0 + x4) | 0; x4 = x4 ^ rotl(x0, 16);
    x8 = (x8 + x12) | 0; x12 = x12 ^ rotl(x8, 7);
    x4 = (x4 + x8) | 0; x8 = x8 ^ rotl(x4, 9);
    x12 = (x12 + x0) | 0; x0 = x0 ^ rotl(x12, 12);
    x4 = (x4 + x8) | 0; x8 = x8 ^ rotl(x4, 8);

    x1 = (x1 + x5) | 0; x5 = x5 ^ rotl(x1, 16);
    x9 = (x9 + x13) | 0; x13 = x13 ^ rotl(x9, 7);
    x5 = (x5 + x9) | 0; x9 = x9 ^ rotl(x5, 9);
    x13 = (x13 + x1) | 0; x1 = x1 ^ rotl(x13, 12);
    x5 = (x5 + x9) | 0; x9 = x9 ^ rotl(x5, 8);

    x2 = (x2 + x6) | 0; x6 = x6 ^ rotl(x2, 16);
    x10 = (x10 + x14) | 0; x14 = x14 ^ rotl(x10, 7);
    x6 = (x6 + x10) | 0; x10 = x10 ^ rotl(x6, 9);
    x14 = (x14 + x2) | 0; x2 = x2 ^ rotl(x14, 12);
    x6 = (x6 + x10) | 0; x10 = x10 ^ rotl(x6, 8);

    x3 = (x3 + x7) | 0; x7 = x7 ^ rotl(x3, 16);
    x11 = (x11 + x15) | 0; x15 = x15 ^ rotl(x11, 7);
    x7 = (x7 + x11) | 0; x11 = x11 ^ rotl(x7, 9);
    x15 = (x15 + x3) | 0; x3 = x3 ^ rotl(x15, 12);
    x7 = (x7 + x11) | 0; x11 = x11 ^ rotl(x7, 8);

    x0 = (x0 + x5) | 0; x5 = x5 ^ rotl(x0, 16);
    x10 = (x10 + x15) | 0; x15 = x15 ^ rotl(x10, 7);
    x5 = (x5 + x10) | 0; x10 = x10 ^ rotl(x5, 9);
    x15 = (x15 + x0) | 0; x0 = x0 ^ rotl(x15, 12);
    x5 = (x5 + x10) | 0; x10 = x10 ^ rotl(x5, 8);

    x6 = (x6 + x11) | 0; x11 = x11 ^ rotl(x6, 16);
    x12 = (x12 + x1) | 0; x1 = x1 ^ rotl(x12, 7);
    x11 = (x11 + x12) | 0; x12 = x12 ^ rotl(x11, 9);
    x1 = (x1 + x6) | 0; x6 = x6 ^ rotl(x1, 12);
    x11 = (x11 + x12) | 0; x12 = x12 ^ rotl(x11, 8);

    x2 = (x2 + x7) | 0; x7 = x7 ^ rotl(x2, 16);
    x8 = (x8 + x13) | 0; x13 = x13 ^ rotl(x8, 7);
    x7 = (x7 + x8) | 0; x8 = x8 ^ rotl(x7, 9);
    x13 = (x13 + x2) | 0; x2 = x2 ^ rotl(x13, 12);
    x7 = (x7 + x8) | 0; x8 = x8 ^ rotl(x7, 8);

    x3 = (x3 + x4) | 0; x4 = x4 ^ rotl(x3, 16);
    x9 = (x9 + x14) | 0; x14 = x14 ^ rotl(x9, 7);
    x4 = (x4 + x9) | 0; x9 = x9 ^ rotl(x4, 9);
    x14 = (x14 + x3) | 0; x3 = x3 ^ rotl(x14, 12);
    x4 = (x4 + x9) | 0; x9 = x9 ^ rotl(x4, 8);
  }

  // feed-forward
  words[0] = (x0 + w0) | 0;
  words[1] = (x1 + w1) | 0;
  words[2] = (x2 + w2) | 0;
  words[3] = (x3 + w3) | 0;
  words[4] = (x4 + w4) | 0;
  words[5] = (x5 + w5) | 0;
  words[6] = (x6 + w6) | 0;
  words[7] = (x7 + w7) | 0;
  words[8] = (x8 + w8) | 0;
  words[9] = (x9 + w9) | 0;
  words[10] = (x10 + w10) | 0;
  words[11] = (x11 + w11) | 0;
  words[12] = (x12 + w12) | 0;
  words[13] = (x13 + w13) | 0;
  words[14] = (x14 + w14) | 0;
  words[15] = (x15 + w15) | 0;

  for (let i = 0; i < 16; i++) {
    writeLe(state, i * 4, words[i]);
  }
  return state;
}

/**
 * 原始 ChaCha20 流（密钥 32B + 12 字节 nonce，block counter 从 0 起）。
 * 与 JDK ChaCha20ParameterSpec(nonce, 0) 语义一致。
 */
export function chacha20Xor(key: Uint8Array, nonce: Uint8Array, data: Uint8Array): Uint8Array {
  const out = new Uint8Array(data.length);
  let counter = 0;
  for (let offset = 0; offset < data.length; offset += 64) {
    const block = chachaBlock(key, counter, nonce);
    const chunk = Math.min(64, data.length - offset);
    for (let i = 0; i < chunk; i++) {
      out[offset + i] = data[offset + i] ^ block[i];
    }
    counter = (counter + 1) | 0;
  }
  return out;
}
