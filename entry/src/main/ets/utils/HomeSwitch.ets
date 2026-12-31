// 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
// SPDX-License-Identifier: GPL-3.0-or-later
import { buildServiceControls, resolveServiceDisplayNames } from '../components/CapabilityRenderer';
import { DevicePropertyParam } from '../controllers/DeviceTransport';
import { DeviceController } from '../controllers/DeviceController';
import { XiaomiDevice } from '../models/XiaomiHomeModels';
import { MIoTSpecInstance } from '../models/MIotSpecModels';
import { AlertPropertyInfo } from '../models/HomePageModels';

export interface SwitchChannel extends AlertPropertyInfo {
  id: string;
  label: string;
}

export interface HomeCard {
  device: XiaomiDevice;
  key: string;
  channel?: SwitchChannel;
}

export function switchChannels(spec: MIoTSpecInstance): SwitchChannel[] {
  if (!['switch', 'wall-switch', 'switch-panel', 'control-panel', 'smart-panel', 'panel'].includes(spec.name)) return [];
  const names = resolveServiceDisplayNames(spec.services);
  const channels: SwitchChannel[] = [];
  for (const service of spec.services) {
    if (service.name !== 'switch') continue;
    for (const control of buildServiceControls(service, names)) {
      if (!control.isPower || !control.readable || !control.writable) continue;
      const id = `${control.siid}.${control.piid}`;
      if (channels.some(item => item.id === id)) continue;
      channels.push({ id, label: names.get(service.iid) ?? control.label, siid: control.siid, piid: control.piid, used: true });
    }
  }
  return channels.length >= 2 ? channels : [];
}

export function selectedChannels(spec: MIoTSpecInstance, ids: string[]): SwitchChannel[] {
  return ids.length ? switchChannels(spec).filter(channel => ids.includes(channel.id)) : [];
}

export function splitSetting(did: string): string {
  return 'homeSwitchKeys.' + did;
}

export function channelKey(did: string, id: string): string {
  return `${did}#${id}`;
}

export function homeCardName(card: HomeCard, names: Record<string, string>): string {
  const name = names[card.device.did] || card.device.name;
  return card.channel ? names[card.key] || (card.channel.label + ' · ' + name) : name;
}

export function homeCards(device: XiaomiDevice, channels?: SwitchChannel[]): HomeCard[] {
  if (!channels) return [{ device, key: device.did }];
  if (!channels.length) return [{ device, key: device.did + '#pending' }];
  return channels.map((channel: SwitchChannel): HomeCard => {
    return { device, key: channelKey(device.did, channel.id), channel };
  });
}

export function switchTarget(card: HomeCard, primary?: AlertPropertyInfo): DevicePropertyParam | undefined {
  if (!card.channel && card.key !== card.device.did) return undefined;
  const power = card.channel ?? primary;
  if (!power?.used) return undefined;
  return { did: card.device.did, siid: power.siid, piid: power.piid };
}

export async function toggleHomeSwitch(controller: DeviceController, target: DevicePropertyParam,
  current: boolean): Promise<boolean | undefined> {
  return controller.setReadableSwitch(target.did, target.siid, target.piid, !current);
}

export function reportedKey(result: DevicePropertyParam, channels: SwitchChannel[] | undefined,
  primary?: AlertPropertyInfo): string | undefined {
  if (!channels) {
    return primary?.siid === result.siid && primary.piid === result.piid ? result.did : undefined;
  }
  const id = `${result.siid}.${result.piid}`;
  return channels.some(channel => channel.id === id) ? channelKey(result.did, id) : undefined;
}
