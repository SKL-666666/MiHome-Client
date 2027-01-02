/*
 * 米居（MiJu）摄像头 P2P 直播 — UDP 中继会话（CS2 relay handshake）。
 * 参照 micam pppp/RelaySession.java：发现 → 注册 → HELLO → 分配会话端口 → 呼叫设备加入。
 * 全程无 ACK 的 UDP，每一阶段都要重发。
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { socket } from '@kit.NetworkKit';
import { concatBytes } from './P2pUtils';
import { PpppFrameCodec, PpppMsg, PpppUid, PpppAddrBlock, PpppFrame, PpppEndpoint } from './PpppWire';

const SERVER_PORT = 32100;
const RELAY_PORT = 25000;
const DISCOVERY_REPEATS = 4;
const SESSION_REPEATS = 24;
const HELLO_ATTEMPTS = 4;
const PORT_ATTEMPTS = 4;
const JOIN_ATTEMPTS = 6;
const RX_BUFFER = 2048;

export interface RelayEstablished {
  relay: PpppEndpoint;
  sessionToken: Uint8Array;
  /** 保持打开并已绑定本地端口的 UDP socket（MISS 会话在其上运行）。 */
  socket: socket.UDPSocket;
  /** 本机地址（用于 0x28 应答）。 */
  localIp: string;
  localPort: number;
}

interface RxEvent {
  frame: PpppFrame;
  from: PpppEndpoint;
}

interface RxWaiter {
  resolve: (event: RxEvent | null) => void;
  fired: boolean;
}

export class RelaySession {
  private readonly uid: PpppUid;
  private readonly uidBytes: Uint8Array;
  private readonly servers: string[];
  private readonly sock: socket.UDPSocket;
  private readonly inbox: RxEvent[] = [];
  private readonly waiters: RxWaiter[] = [];
  private relay: PpppEndpoint | null = null;
  private sessionToken: Uint8Array | null = null;
  private localIp: string = '';
  private localPort: number = 0;
  private closed = false;

  constructor(uid: PpppUid, servers: string[], sock: socket.UDPSocket, localIp: string, localPort: number) {
    this.uid = uid;
    this.uidBytes = uid.encode();
    this.servers = servers.slice(0);
    this.sock = sock;
    this.localIp = localIp;
    this.localPort = localPort;
  }

  /** 接收一帧（由上层统一路由 socket message 事件）。 */
  handleDatagram(frame: PpppFrame, from: PpppEndpoint): void {
    if (this.closed) {
      return;
    }
    const event: RxEvent = { frame: frame, from: from };
    // 跳过已超时作废的 waiter（fired 但尚未从数组移除），否则事件会丢给死 waiter。
    let waiter = this.waiters.shift();
    while (waiter !== undefined && waiter.fired) {
      waiter = this.waiters.shift();
    }
    if (waiter !== undefined) {
      waiter.fired = true;
      waiter.resolve(event);
    } else {
      this.inbox.push(event);
    }
  }

  private async receive(deadlineMs: number): Promise<RxEvent | null> {
    if (this.inbox.length > 0) {
      return this.inbox.shift() as RxEvent;
    }
    const remaining = deadlineMs - Date.now();
    if (remaining <= 0) {
      return null;
    }
    return new Promise<RxEvent | null>((resolve: (v: RxEvent | null) => void) => {
      const waiter: RxWaiter = { resolve: resolve, fired: false };
      this.waiters.push(waiter);
      setTimeout(() => {
        if (waiter.fired) {
          return;
        }
        waiter.fired = true;
        const index = this.waiters.indexOf(waiter);
        if (index >= 0) {
          this.waiters.splice(index, 1);
        }
        resolve(null);
      }, remaining);
    });
  }

  private async sendTo(endpoint: PpppEndpoint, frame: Uint8Array): Promise<void> {
    const addr: socket.NetAddress = { address: endpoint.ip, port: endpoint.port };
    await this.sock.send({
      data: frame.buffer as Object as ArrayBuffer,
      address: addr
    });
  }

  /** RLY_PKT 注册体：token(4) + uid(20) + 4 零。 */
  private registration(token: Uint8Array): Uint8Array {
    const body = new Uint8Array(4 + PpppUid.WIRE_LEN + 4);
    body.set(token, 0);
    body.set(this.uidBytes, 4);
    return body;
  }

  /** 完整握手：成功返回 Established，失败抛错。 */
  async connect(timeoutMs: number): Promise<RelayEstablished> {
    const deadline = Date.now() + timeoutMs;
    let lastFailure = 'timed out before the first attempt';

    let round = 0;
    while (Date.now() < deadline) {
      round += 1;
      const candidates = await this.discoverRelays(deadline);
      if (candidates.size === 0) {
        lastFailure = 'no relay candidates returned - the camera may be offline';
        continue;
      }
      const chosen = await this.greetRelays(candidates, deadline);
      if (chosen === null) {
        lastFailure = 'no RLY_HELLO_ACK - relays did not accept our registration';
        continue;
      }
      const allocated = await this.allocateSessionPort(chosen, deadline);
      if (allocated === null) {
        lastFailure = 'no RLY_PORT_ACK from ' + chosen.ip;
        continue;
      }
      this.relay = allocated.relay;
      this.sessionToken = allocated.sessionToken;
      if (await this.awaitDeviceJoin(deadline)) {
        return {
          relay: this.relay,
          sessionToken: this.sessionToken,
          socket: this.sock,
          localIp: this.localIp,
          localPort: this.localPort
        };
      }
      lastFailure = 'no RLY_RDY - the camera never joined the relay';
    }
    throw new Error(lastFailure);
  }

  /** 步骤 1/2：向会合服务器询问可用 relay（每个 server 对每个 relay 发独立 token）。 */
  private async discoverRelays(deadlineMs: number): Promise<Map<string, RelayCandidate>> {
    const candidates = new Map<string, RelayCandidate>();
    for (let i = 0; i < this.servers.length; i++) {
      const server = this.servers[i];
      await this.sendTo(
        { ip: server, port: SERVER_PORT },
        PpppFrameCodec.encode(PpppMsg.LIST_REQ1, this.uidBytes));
    }
    const windowDeadline = Math.min(deadlineMs, Date.now() + 2500);
    while (Date.now() < windowDeadline) {
      const event = await this.receive(windowDeadline);
      if (event === null) {
        break;
      }
      if (event.frame.type !== PpppMsg.RLY_TO || event.frame.payload.length < 20) {
        continue;
      }
      const p = event.frame.payload;
      const endpoint = PpppAddrBlock.decode(p, 0);
      const token = PpppHex.hexOf(p, 16, 20);
      const key = endpoint.ip + ':' + endpoint.port;
      const existing = candidates.get(key);
      if (existing === undefined) {
        candidates.set(key, { endpoint: endpoint, tokens: [token] });
      } else if (existing.tokens.indexOf(token) < 0) {
        existing.tokens.push(token);
      }
    }
    return candidates;
  }

  /** 步骤 3：让每个 relay 知道我们的存在。 */
  private async registerWithRelays(candidates: Map<string, RelayCandidate>): Promise<void> {
    candidates.forEach((candidate: RelayCandidate) => {
      for (let t = 0; t < candidate.tokens.length; t++) {
        const body = this.registration(PpppHex.parseHex(candidate.tokens[t]));
        for (let i = 0; i < DISCOVERY_REPEATS; i++) {
          this.sendTo(candidate.endpoint, PpppFrameCodec.encode(PpppMsg.RLY_PKT, body));
        }
      }
    });
  }

  /** 步骤 4/5：选第一个应答的 relay。 */
  private async greetRelays(candidates: Map<string, RelayCandidate>, deadlineMs: number): Promise<PpppEndpoint | null> {
    for (let attempt = 1; attempt <= HELLO_ATTEMPTS && Date.now() < deadlineMs; attempt++) {
      await this.registerWithRelays(candidates);
      const keys = Array.from(candidates.keys());
      for (let i = 0; i < keys.length; i++) {
        const candidate = candidates.get(keys[i]) as RelayCandidate;
        this.sendTo(candidate.endpoint, PpppFrameCodec.encodeEmpty(PpppMsg.RLY_HELLO));
      }
      const ack = await this.awaitType(PpppMsg.RLY_HELLO_ACK, Math.min(deadlineMs, Date.now() + 2500));
      if (ack !== null) {
        return { ip: ack.from.ip, port: RELAY_PORT };
      }
    }
    return null;
  }

  /** 步骤 6/7：在该 relay 上申请会话端口。 */
  private async allocateSessionPort(chosen: PpppEndpoint, deadlineMs: number): Promise<RelayEstablished | null> {
    let ack: RxEvent | null = null;
    for (let attempt = 1; attempt <= PORT_ATTEMPTS && Date.now() < deadlineMs; attempt++) {
      await this.sendTo(chosen, PpppFrameCodec.encodeEmpty(PpppMsg.RLY_PORT));
      ack = await this.awaitType(PpppMsg.RLY_PORT_ACK, Math.min(deadlineMs, Date.now() + 2000));
      if (ack !== null && ack.frame.payload.length >= 6) {
        break;
      }
      ack = null;
    }
    if (ack === null) {
      return null;
    }
    const p = ack.frame.payload;
    const sessionToken = PpppHex.parseHex(PpppHex.hexOf(p, 0, 4));
    // 会话端口在这里是大端（与 AddrBlock 里的小端不同）。
    const port = ((p[4] & 0xFF) << 8) | (p[5] & 0xFF);
    const relay: PpppEndpoint = { ip: chosen.ip, port: port };
    return {
      relay: relay,
      sessionToken: sessionToken,
      socket: this.sock,
      localIp: this.localIp,
      localPort: this.localPort
    };
  }

  /** 步骤 8/9：请服务器呼叫摄像头加入 relay，然后等 RLY_RDY。 */
  private async awaitDeviceJoin(deadlineMs: number): Promise<boolean> {
    if (this.relay === null || this.sessionToken === null) {
      return false;
    }
    const request = concatBytes([
      this.uidBytes,
      PpppAddrBlock.encode(this.relay.ip, this.relay.port),
      this.sessionToken
    ]);
    const keepAlive = PpppFrameCodec.encode(PpppMsg.RLY_PKT, this.registration(this.sessionToken));

    let attempt = 0;
    while (Date.now() < deadlineMs && attempt < JOIN_ATTEMPTS) {
      attempt += 1;
      for (let i = 0; i < this.servers.length; i++) {
        await this.sendTo(
          { ip: this.servers[i], port: SERVER_PORT },
          PpppFrameCodec.encode(PpppMsg.RLY_REQ, request));
      }
      // 打开并保活 NAT 映射（对会话端口的出向流量）。
      for (let i = 0; i < SESSION_REPEATS; i++) {
        this.sendTo(this.relay, keepAlive);
      }
      const slice = Math.min(deadlineMs, Date.now() + 2000);
      while (Date.now() < slice) {
        const event = await this.receive(slice);
        if (event === null) {
          break;
        }
        if (event.frame.type === PpppMsg.RLY_RDY) {
          return true;
        }
      }
    }
    return false;
  }

  private async awaitType(type: number, deadlineMs: number): Promise<RxEvent | null> {
    while (Date.now() < deadlineMs) {
      const event = await this.receive(deadlineMs);
      if (event === null) {
        return null;
      }
      if (event.frame.type === type) {
        return event;
      }
    }
    return null;
  }

  close(): void {
    this.closed = true;
    const pending = this.waiters.slice(0);
    this.waiters.length = 0;
    for (let i = 0; i < pending.length; i++) {
      pending[i].fired = true;
      pending[i].resolve(null);
    }
  }
}

interface RelayCandidate {
  endpoint: PpppEndpoint;
  tokens: string[];
}

class PpppHex {
  static hexOf(data: Uint8Array, from: number, to: number): string {
    const chars = '0123456789abcdef';
    let out = '';
    for (let i = from; i < to; i++) {
      out += chars.charAt((data[i] >> 4) & 0x0F);
      out += chars.charAt(data[i] & 0x0F);
    }
    return out;
  }

  static parseHex(hex: string): Uint8Array {
    const out = new Uint8Array(hex.length / 2);
    for (let i = 0; i < out.length; i++) {
      out[i] = parseInt(hex.substr(i * 2, 2), 16);
    }
    return out;
  }
}

export { SERVER_PORT, RELAY_PORT };
