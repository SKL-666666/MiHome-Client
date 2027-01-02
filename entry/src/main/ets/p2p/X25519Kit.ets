/*
 * 米居（MiJu）摄像头 P2P 直播 — X25519 密钥协商（HarmonyOS cryptoFramework）。
 *
 * 语义对齐 micam miss/MissCrypto.java：
 * - 公钥在线上恒为 32 字节小端 u 坐标；
 * - 会话密钥 = HSalsa20(rawSharedSecret, 16 字节零)，即 NaCl crypto_box_beforenm。
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { hsalsa20Core } from './SalsaCore';
import { bigIntToLeBytes, bytesToHex, hexToBytes, leBytesToBigInt } from './P2pUtils';

export interface X25519KeyPair {
  /** 32 字节公钥的小端 hex（发给云端 app_pubkey 的值）。 */
  publicHex: string;
  /** 32 字节私标量的小端字节（本地保存，用于协商）。 */
  privateScalar: Uint8Array;
}

export class X25519 {
  /** 生成 X25519 keypair 并按线上格式导出。 */
  static async generateKeyPair(): Promise<X25519KeyPair> {
    const generator = cryptoFramework.createAsyKeyGenerator('X25519');
    const pair = await generator.generateKeyPair();
    const skBn = pair.priKey.getAsyKeySpec(cryptoFramework.AsyKeySpecItem.X25519_SK_BN) as bigint;
    const pkBn = pair.pubKey.getAsyKeySpec(cryptoFramework.AsyKeySpecItem.X25519_PK_BN) as bigint;
    return {
      publicHex: bytesToHex(bigIntToLeBytes(pkBn, 32)),
      privateScalar: bigIntToLeBytes(skBn, 32)
    };
  }

  /** 由 32 字节小端公钥还原 cryptoFramework PubKey。 */
  static async publicKeyFromLe(le: Uint8Array): Promise<cryptoFramework.PubKey> {
    const spec: cryptoFramework.X25519PubKeySpec = {
      algName: 'X25519',
      specType: cryptoFramework.AsyKeySpecType.PUBLIC_KEY_SPEC,
      pk: leBytesToBigInt(le)
    };
    const generator = cryptoFramework.createAsyKeyGeneratorBySpec(spec);
    return generator.generatePubKey();
  }

  /** 原始 X25519 共享密钥（不是最终会话密钥）。 */
  static async rawSharedSecret(privateScalar: Uint8Array, devicePublicHex: string): Promise<Uint8Array> {
    const priSpec: cryptoFramework.X25519PriKeySpec = {
      algName: 'X25519',
      specType: cryptoFramework.AsyKeySpecType.PRIVATE_KEY_SPEC,
      sk: leBytesToBigInt(privateScalar)
    };
    const generator = cryptoFramework.createAsyKeyGeneratorBySpec(priSpec);
    const priKey = await generator.generatePriKey();
    const peer = await X25519.publicKeyFromLe(hexToBytes(devicePublicHex));
    const agreement = cryptoFramework.createKeyAgreement('X25519');
    const secret = await agreement.generateSecret(priKey, peer);
    return new Uint8Array(secret.data);
  }

  /** MISS 会话密钥：X25519 → HSalsa20(零 nonce)。 */
  static async sessionKey(privateScalar: Uint8Array, devicePublicHex: string): Promise<Uint8Array> {
    const raw = await X25519.rawSharedSecret(privateScalar, devicePublicHex);
    const zero = new Uint8Array(16);
    return hsalsa20Core(raw, zero);
  }
}
