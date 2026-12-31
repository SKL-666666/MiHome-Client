// SPDX-License-Identifier: GPL-3.0-or-later
import { XiaomiDevice } from '../models/XiaomiHomeModels';
import { HomeCard } from './HomeSwitch';

export function validLayout(value: string): string {
  return value === 'rooms' || value === 'scenes' ? value : 'classic';
}

export function layoutTitle(layout: string): string {
  return layout === 'rooms' ? '房间列表' : (layout === 'scenes' ? '场景大卡' : '经典网格');
}

export function isTank(device: XiaomiDevice): boolean {
  return device.model.includes('.fishbowl.') || device.urn.includes(':device:fish-tank:');
}

export function isAirer(device: XiaomiDevice): boolean {
  const text = `${device.model} ${device.urn}`.toLowerCase();
  return text.includes('airer') || text.includes(':device:airer:');
}

export interface HomeSections {
  featured: HomeCard[];
  regular: HomeCard[];
  offline: HomeCard[];
  deviceCount: number;
  offlineCount: number;
}

export function homeSections(cards: HomeCard[], largeTank: boolean, groupOffline: boolean): HomeSections {
  const featured: HomeCard[] = [];
  const regular: HomeCard[] = [];
  const offline: HomeCard[] = [];
  const devices = new Set<string>();
  const offlineDevices = new Set<string>();
  for (const card of cards) {
    const device = card.device;
    devices.add(device.did);
    if (largeTank && isTank(device)) {
      featured.push(card);
    } else if (groupOffline && !device.online) {
      offline.push(card);
      offlineDevices.add(device.did);
    } else {
      regular.push(card);
    }
  }
  return { featured, regular, offline, deviceCount: devices.size, offlineCount: offlineDevices.size };
}
