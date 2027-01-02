/*
 * 米居（MiJu）摄像头 P2P 直播 — PPPP 线格式（Frame / Msg / AddrBlock / Uid / MissSetup）。
 * 参照 micam pppp/*.java（github.com/eugeneRover/micam）。
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { readBe32, writeBe32, readLe16, writeLe16 } from './P2pUtils';

/** PPPP 消息类型（命名沿用公开的 CS2 dissector）。 */
export class PpppMsg {
  static readonly HELLO = 0x00;
  static readonly HELLO_ACK = 0x01;
  static readonly QUERY_DID = 0x08;
  static readonly QUERY_DID_ACK = 0x09;
  static readonly P2P_REQ = 0x20;
  static readonly P2P_REQ_ACK = 0x21;
  static readonly P2P_REQ_DSK = 0x26;
  /** 小米的 MISS 会话链接步骤，在 relay 会话内进行。 */
  static readonly MISS_SETUP = 0x28;
  static readonly LAN_SEARCH = 0x30;
  static readonly PUNCH_TO = 0x40;
  static readonly PUNCH_PKT = 0x41;
  static readonly P2P_RDY = 0x42;
  static readonly LIST_REQ1 = 0x67;
  static readonly LIST_REQ = 0x68;
  static readonly LIST_REQ_ACK = 0x69;
  static readonly RLY_HELLO = 0x70;
  static readonly RLY_HELLO_ACK = 0x71;
  static readonly RLY_PORT = 0x72;
  static readonly RLY_PORT_ACK = 0x73;
  static readonly RLY_REQ = 0x80;
  static readonly RLY_REQ_ACK = 0x81;
  static readonly RLY_TO = 0x82;
  /** 兼作 relay 注册与中转数据。 */
  static readonly RLY_PKT = 0x83;
  static readonly RLY_RDY = 0x84;
  static readonly DRW = 0xD0;
  static readonly DRW_ACK = 0xD1;
  static readonly ALIVE = 0xE0;
  static readonly ALIVE_ACK = 0xE1;
  static readonly CLOSE = 0xF0;
}

export interface PpppFrame {
  type: number;
  payload: Uint8Array;
}

const FRAME_MAGIC = 0xF1;
const FRAME_HEADER_LEN = 4;

export class PpppFrameCodec {
  static encode(type: number, payload: Uint8Array): Uint8Array {
    const out = new Uint8Array(FRAME_HEADER_LEN + payload.length);
    out[0] = FRAME_MAGIC;
    out[1] = type & 0xFF;
    out[2] = (payload.length >>> 8) & 0xFF;
    out[3] = payload.length & 0xFF;
    out.set(payload, FRAME_HEADER_LEN);
    return out;
  }

  static encodeEmpty(type: number): Uint8Array {
    return PpppFrameCodec.encode(type, new Uint8Array(0));
  }

  static parse(buf: Uint8Array, length: number): PpppFrame | null {
    if (length < FRAME_HEADER_LEN || (buf[0] & 0xFF) !== FRAME_MAGIC) {
      return null;
    }
    const declared = ((buf[2] & 0xFF) << 8) | (buf[3] & 0xFF);
    const available = Math.min(declared, length - FRAME_HEADER_LEN);
    return {
      type: buf[1] & 0xFF,
      payload: buf.slice(FRAME_HEADER_LEN, FRAME_HEADER_LEN + available)
    };
  }
}

/** 16 字节 IPv4 地址块：family 0002 BE、port LE、IPv4 字节反序、8 零。 */
export class PpppAddrBlock {
  static readonly WIRE_LEN = 16;

  static encode(ip: string, port: number): Uint8Array {
    const octets = ip.split('.');
    if (octets.length !== 4) {
      throw new Error('not an IPv4 address: ' + ip);
    }
    const out = new Uint8Array(PpppAddrBlock.WIRE_LEN);
    out[0] = 0x00;
    out[1] = 0x02;
    out[2] = port & 0xFF;
    out[3] = (port >>> 8) & 0xFF;
    for (let i = 0; i < 4; i++) {
      out[4 + i] = parseInt(octets[3 - i], 10) & 0xFF;
    }
    return out;
  }

  static decode(b: Uint8Array, offset: number): PpppEndpoint {
    const port = readLe16(b, offset + 2);
    const ip = (b[offset + 7] & 0xFF) + '.' + (b[offset + 6] & 0xFF) + '.'
      + (b[offset + 5] & 0xFF) + '.' + (b[offset + 4] & 0xFF);
    return { ip: ip, port: port };
  }
}

export interface PpppEndpoint {
  ip: string;
  port: number;
}

/** 摄像头 P2P id（ABCDEF-123456-GHIJK）→ 20 字节线上格式。 */
export class PpppUid {
  static readonly WIRE_LEN = 20;
  private readonly bytes: Uint8Array;

  private constructor(bytes: Uint8Array) {
    this.bytes = bytes;
  }

  static parse(text: string): PpppUid {
    const parts = text.trim().split('-');
    if (parts.length !== 3) {
      throw new Error('expected PREFIX-SERIAL-CHECK, got: ' + text);
    }
    const out = new Uint8Array(PpppUid.WIRE_LEN);
    const prefix = parts[0];
    for (let i = 0; i < prefix.length && i < 8; i++) {
      out[i] = prefix.charCodeAt(i) & 0xFF;
    }
    const serial = parseInt(parts[1], 10) >>> 0;
    out[8] = (serial >>> 24) & 0xFF;
    out[9] = (serial >>> 16) & 0xFF;
    out[10] = (serial >>> 8) & 0xFF;
    out[11] = serial & 0xFF;
    const check = parts[2];
    for (let i = 0; i < check.length && i < 8; i++) {
      out[12 + i] = check.charCodeAt(i) & 0xFF;
    }
    return new PpppUid(out);
  }

  encode(): Uint8Array {
    return this.bytes.slice(0);
  }
}

/** 0x28 MISS 链接交换（小米私有，在 relay 会话内）。 */
export class PpppMissSetup {
  static readonly LENGTH = 88;
  private static readonly TYPE_OFFSET = 1;
  private static readonly TYPE_REPLY = 0x02;
  private static readonly SESSION_ID_OFFSET = 4;
  private static readonly MARKER_OFFSET = 56;
  private static readonly LOCAL_ADDR_OFFSET = 64;
  private static readonly COMPACT_ADDR_OFFSET = 80;

  static isRequest(payload: Uint8Array): boolean {
    return payload.length >= PpppMissSetup.LENGTH
      && (payload[0] & 0xFF) === 0xA1
      && (payload[PpppMissSetup.TYPE_OFFSET] & 0xFF) === 0x01;
  }

  static externalAddress(request: Uint8Array): PpppEndpoint {
    return PpppAddrBlock.decode(request, 40);
  }

  static reply(request: Uint8Array, localIp: string, localPort: number): Uint8Array {
    if (request.length < PpppMissSetup.LENGTH) {
      throw new Error('0x28 request too short: ' + request.length);
    }
    const out = request.slice(0);
    out[PpppMissSetup.TYPE_OFFSET] = PpppMissSetup.TYPE_REPLY;

    out[PpppMissSetup.MARKER_OFFSET] = 0xFE;
    out[PpppMissSetup.MARKER_OFFSET + 1] = 0xFF;
    out[PpppMissSetup.MARKER_OFFSET + 2] = 0xFF;
    out[PpppMissSetup.MARKER_OFFSET + 3] = 0xFF;
    for (let i = 0; i < 4; i++) {
      out[PpppMissSetup.MARKER_OFFSET + 4 + i] = request[PpppMissSetup.SESSION_ID_OFFSET + 3 - i];
    }

    const localBlock = PpppAddrBlock.encode(localIp, localPort);
    out.set(localBlock, PpppMissSetup.LOCAL_ADDR_OFFSET);

    const external = PpppMissSetup.externalAddress(request);
    out.set(PpppMissSetup.compact(external), PpppMissSetup.COMPACT_ADDR_OFFSET);
    return out;
  }

  /** 8 字节紧凑形式：family、port、地址全部大端。 */
  private static compact(endpoint: PpppEndpoint): Uint8Array {
    const octets = endpoint.ip.split('.');
    const out = new Uint8Array(8);
    out[0] = 0x02;
    out[1] = 0x00;
    out[2] = (endpoint.port >>> 8) & 0xFF;
    out[3] = endpoint.port & 0xFF;
    for (let i = 0; i < 4; i++) {
      out[4 + i] = parseInt(octets[i], 10) & 0xFF;
    }
    return out;
  }
}

/** 一条解析完成的命令消息。 */
export interface CommandMessage {
  command: number;
  body: Uint8Array;
}

/** DRW 通道写入器（供 PpppConnection 发送侧复用的长度头工具）。 */
export class PpppData {
  /** 命令消息：<u32 BE total><u32 BE command><body>。 */
  static buildCommandMessage(command: number, body: Uint8Array): Uint8Array {
    const out = new Uint8Array(8 + body.length);
    writeBe32(out, 0, 4 + body.length);
    writeBe32(out, 4, command);
    out.set(body, 8);
    return out;
  }

  /** 解析一条完整消息为命令 id + body。 */
  static splitCommandMessage(message: Uint8Array): CommandMessage {
    if (message.length < 4) {
      return { command: 0, body: new Uint8Array(0) };
    }
    return {
      command: readBe32(message, 0),
      body: message.slice(4)
    };
  }
}
