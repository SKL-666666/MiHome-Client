// SPDX-License-Identifier: GPL-3.0-or-later
import { rcp } from '@kit.RemoteCommunicationKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { routerAddress } from '../models/XiaomiHomeModels';
import { bytesToHex, stringToBytes, sha1Hex } from '../utils/CryptoUtils';
import { MijiaParam, mijiaParamsToForm } from '../utils/MijiaCrypto';
import { MiWifiData, MiWifiDevice, MiWifiRadio, MiWifiReply, miWifiData, validClientMac } from './MiWifiData';

function digest(text: string, modern: boolean): string {
  if (!modern) return sha1Hex(text);
  const md = cryptoFramework.createMd('SHA256');
  md.updateSync({ data: stringToBytes(text) });
  return bytesToHex(md.digestSync().data);
}

export class MiWifiClient {
  private readonly base: string;
  private sessionId: string = '';

  constructor(host: string) {
    if (!routerAddress(host)) throw new Error('请输入内网 IPv4 地址');
    this.base = 'http://' + host + '/cgi-bin/luci/';
  }

  // 管理地址携带临时会话，禁止代理、跳转和业务日志。
  private async request(path: string, form?: MijiaParam[]): Promise<string> {
    const session = rcp.createSession({ requestConfiguration: {
      proxy: 'no-proxy', transfer: { autoRedirect: false, timeout: { connectMs: 3500, transferMs: 7500 } }
    } });
    try {
      const req = form ? new rcp.Request(this.base + path, 'POST',
        { 'Content-Type': 'application/x-www-form-urlencoded' }, mijiaParamsToForm(form))
        : new rcp.Request(this.base + path, 'GET');
      const response = await session.fetch(req);
      if (response.statusCode !== 200) throw new Error();
      return response.toString() ?? '';
    } finally {
      session.close();
    }
  }

  async login(password: string): Promise<void> {
    const page = await this.request('web');
    const key = /\bkey\s*:\s*['"]([A-Za-z0-9]{16,64})['"]/.exec(page)?.[1];
    if (!key || !password) throw new Error('管理页不兼容');
    const id = /\bdeviceId\s*[=:]\s*['"]([\w:-]+)['"]/.exec(page)?.[1] ?? '0';
    const modern = /\b(?:newEncryptMode|encryptmode)\b['"]?\s*[:=]\s*['"]?1\b/i.test(page);
    const random = cryptoFramework.createRandom().generateRandomSync(4).data;
    const nonce = '0_' + id + '_' + Math.floor(Date.now() / 1000) + '_' + (parseInt(bytesToHex(random), 16) % 10000000);
    const response = await this.request('api/xqsystem/login', [
      { key: 'username', value: 'admin' }, { key: 'logtype', value: '2' }, { key: 'nonce', value: nonce },
      { key: 'password', value: digest(nonce + digest(password + key, modern), modern) }
    ]);
    const data = JSON.parse(response) as MiWifiReply;
    const token = data['token'];
    if (data['code'] !== 0 || typeof token !== 'string' || !/^[a-zA-Z0-9_-]+$/.test(token)) {
      throw new Error('登录未成功');
    }
    this.sessionId = token;
  }

  async logout(): Promise<void> {
    const id = this.sessionId;
    this.sessionId = '';
    if (!id) return;
    try {
      await this.request(';stok=' + id + '/web/logout');
    } catch {
      // 路由器重启或无线断开后，本地仍须立即清除会话。
    }
  }

  private async api(path: string, form?: MijiaParam[]): Promise<MiWifiReply> {
    if (!this.sessionId) throw new Error('请重新连接');
    const response = await this.request(';stok=' + this.sessionId + '/api/' + path, form);
    const data = JSON.parse(response) as MiWifiReply;
    if (data['code'] !== 0) throw new Error('请求未成功');
    return data;
  }

  private async read(path: string): Promise<MiWifiReply> {
    try {
      return await this.api(path);
    } catch {
      return {};
    }
  }

  async snapshot(): Promise<MiWifiData> {
    const replies = await Promise.all([
      this.read('misystem/status'), this.read('misystem/devicelist'), this.read('xqnetwork/wifi_detail_all'),
      this.read('xqnetwork/wifi_diag_detail_all'), this.read('misystem/led'), this.read('misystem/topo_graph')
    ]);
    if (replies.every(reply => reply['code'] !== 0)) throw new Error('无法读取路由器');
    return miWifiData(replies[0], replies[1], replies[2], replies[3], replies[4], replies[5]);
  }

  async setAccess(device: MiWifiDevice, allowed: boolean): Promise<void> {
    if (!validClientMac(device.mac) || device.allowed === undefined) throw new Error('无法管理此设备');
    await this.api('xqnetwork/set_mac_filter', [
      { key: 'mac', value: device.mac }, { key: 'wan', value: allowed ? '1' : '0' }
    ]);
  }

  async setRadio(radio: MiWifiRadio, on: boolean): Promise<void> {
    if (radio.guest && radio.id === 'wl14') {
      await this.api('xqnetwork/set_wifi_without_restart?wifiIndex=3&on=' + (on ? '1' : '0'));
    } else {
      await this.api('xqnetwork/' + (on ? 'wifi_up' : 'wifi_down'), [{ key: 'ifname', value: radio.id }]);
    }
  }

  async setLed(on: boolean): Promise<void> {
    await this.api('misystem/led?on=' + (on ? '1' : '0'));
  }

  async reboot(): Promise<void> {
    await this.api('xqsystem/reboot');
    this.sessionId = '';
  }
}
