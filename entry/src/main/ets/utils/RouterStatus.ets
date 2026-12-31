// SPDX-License-Identifier: GPL-3.0-or-later
import { DevicePropertyParam, DevicePropertyResult } from '../controllers/DeviceTransport';
import { MIoTSpecInstance } from '../models/MIotSpecModels';

export interface RouterMetric extends DevicePropertyParam {
  name: string;
  unit: string;
}

export interface RouterStatus {
  down?: string;
  up?: string;
  count?: number;
  rawSpeed?: boolean;
}

export function routerMetrics(spec: MIoTSpecInstance, did: string): RouterMetric[] {
  const targets: RouterMetric[] = [];
  for (const service of spec.services) {
    if (service.name !== 'router') continue;
    for (const prop of service.properties) {
      if (prop.readable && ['download-speed', 'upload-speed', 'connected-device-number'].includes(prop.name)) {
        targets.push({ did: did, siid: service.iid, piid: prop.iid, name: prop.name, unit: prop.unit });
      }
    }
  }
  return targets;
}

export function routerBytes(value: number): string {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  let index = 0;
  while (value >= 1024 && index < units.length - 1) {
    value /= 1024;
    index++;
  }
  return Number(value.toFixed(1)) + units[index];
}

export function routerNumber(raw: Object | undefined): number | undefined {
  if (typeof raw !== 'number' && !(typeof raw === 'string' && /^\d+(\.\d+)?$/.test(raw))) return undefined;
  const value = Number(raw);
  return Number.isFinite(value) && value >= 0 ? value : undefined;
}

export function routerStatus(targets: RouterMetric[], results: DevicePropertyResult[]): RouterStatus {
  const status: RouterStatus = {};
  for (const target of targets) {
    const value = routerNumber(results.find(item => item.did === target.did &&
      item.siid === target.siid && item.piid === target.piid)?.value);
    if (value === undefined) continue;
    if (target.name === 'connected-device-number') {
      if (Number.isInteger(value)) status.count = value;
      continue;
    }
    const unit = target.unit === 'none' ? '' : target.unit;
    const speed = unit === 'KByte/s' || unit === 'KB/s' ? routerBytes(value * 1024) + '/s'
      : unit === 'B/s' || unit === 'Byte/s' ? routerBytes(value) + '/s' : Number(value.toFixed(2)) + unit;
    if (!unit) status.rawSpeed = true;
    if (target.name === 'download-speed') status.down = speed;
    else status.up = speed;
  }
  return status;
}

export function routerSpeeds(status: RouterStatus): string {
  return [status.down ? '↓ ' + status.down : '', status.up ? '↑ ' + status.up : ''].filter(s => !!s).join('  ');
}
