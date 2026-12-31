// SPDX-License-Identifier: GPL-3.0-or-later
import { RouterStatus, routerBytes, routerNumber, routerSpeeds } from '../utils/RouterStatus';

export interface MiWifiDevice {
  mac: string;
  name: string;
  ip: string;
  online: boolean;
  allowed?: boolean;
  speed: string;
  traffic: string;
}

export interface MiWifiRadio {
  id: string;
  name: string;
  on: boolean;
  guest: boolean;
  open: boolean;
}

export interface MiWifiData {
  status: RouterStatus;
  traffic: string;
  clients?: MiWifiDevice[];
  radios: MiWifiRadio[];
  led?: boolean;
  mesh?: string[];
}

export type MiWifiReply = Record<string, Object>;

function rows(value: Object | undefined): MiWifiReply[] {
  return Array.isArray(value) ? (value as MiWifiReply[]).filter(item => !!item && typeof item === 'object') : [];
}

function field(value: Object | undefined): string {
  return typeof value === 'string' ? value.trim() : '';
}

function flag(value: Object | undefined): boolean | undefined {
  if (value === 1 || value === '1' || value === true) return true;
  if (value === 0 || value === '0' || value === false) return false;
  return undefined;
}

function size(value: Object | undefined, suffix: string = ''): string | undefined {
  const bytes = routerNumber(value);
  return bytes === undefined ? undefined : routerBytes(bytes) + suffix;
}

function speeds(data: MiWifiReply): RouterStatus {
  return { down: size(data['downspeed'], '/s'), up: size(data['upspeed'], '/s') };
}

function traffic(data: MiWifiReply): string {
  return routerSpeeds({ down: size(data['download']), up: size(data['upload']) });
}

export function validClientMac(mac: string): boolean {
  return /^[0-9A-F][02468ACE](:[0-9A-F]{2}){5}$/.test(mac) && mac !== '00:00:00:00:00:00';
}

function clients(list: MiWifiReply, status: MiWifiReply): MiWifiDevice[] | undefined {
  if (!Array.isArray(list['list'])) return undefined;
  const result: MiWifiDevice[] = [];
  const usage = new Map<string, MiWifiReply>();
  for (const dev of rows(status['dev'])) usage.set(field(dev['mac']).toUpperCase(), dev);
  const self = field(list['mac']).toUpperCase();
  for (const dev of rows(list['list'])) {
    const mac = field(dev['mac']).toUpperCase();
    const online = flag(dev['online']) === true;
    const auth = dev['authority'] as MiWifiReply;
    const allowed = flag(auth?.['wan']);
    if (mac === self || (!online && allowed !== false)) continue;
    const ip = rows(dev['ip'])[0];
    const totals = usage.get(mac);
    const stats = dev['statistics'] as MiWifiReply;
    result.push({
      mac: mac, name: field(dev['name']) || field(dev['oname']) || mac || '未知设备',
      online: online, ip: field(ip?.['ip']),
      allowed: validClientMac(mac) && flag(dev['isap']) === false ? allowed : undefined,
      speed: online ? routerSpeeds(speeds(totals ?? stats ?? ip ?? {})) : '',
      traffic: totals ? traffic(totals) : ''
    });
  }
  return result;
}

function meshNodes(graph: MiWifiReply, depth: number, result: string[]): void {
  const name = field(graph['name']) || field(graph['hardware']);
  if (!name || depth > 12) return;
  const ip = field(graph['ip']);
  result.push((depth ? '  '.repeat(depth) + '↳ ' : '主节点 · ') + name + (ip ? '  ' + ip : ''));
  for (const child of rows(graph['leafs'])) meshNodes(child, depth + 1, result);
}

export function miWifiData(status: MiWifiReply, list: MiWifiReply, wifi: MiWifiReply,
  diag: MiWifiReply, led: MiWifiReply, topology: MiWifiReply): MiWifiData {
  const wan = (status['wan'] ?? {}) as MiWifiReply;
  const summary = speeds(wan);
  const connected = clients(list, status);
  const count = routerNumber((status['count'] as MiWifiReply)?.['online']);
  summary.count = count !== undefined && Number.isInteger(count) ? count : connected?.filter(c => c.online).length;
  const radios: MiWifiRadio[] = [];
  const main = rows(wifi['info']).filter(item => field(item['ifname']) !== 'wl14');
  const guests = rows(diag['info']).filter(item => field(item['ifname']) === 'wl14');
  for (const radio of main.concat(guests)) {
    const id = field(radio['ifname']);
    const on = flag(radio['status']);
    if (!/^[\w.-]{1,24}$/.test(id) || on === undefined) continue;
    const guest = id === 'wl14';
    const band = guest ? '访客网络' : id === 'wl1' ? '2.4 GHz' : id === 'wl0' ? '5 GHz' : id;
    const ssid = field(radio['ssid']);
    radios.push({ id: id, name: band + (ssid ? ' · ' + ssid : ''), on: on, guest: guest,
      open: !field(radio['encryption']) || radio['encryption'] === 'none' });
  }
  const mesh: string[] = [];
  if (topology['graph']) meshNodes(topology['graph'] as MiWifiReply, 0, mesh);
  return { status: summary, traffic: traffic(wan), clients: connected, radios: radios,
    led: flag(led['status']), mesh: mesh.length ? mesh : undefined };
}
