// 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
// SPDX-License-Identifier: GPL-3.0-or-later
import { UserRoom } from '../storage/RoomStore';

export interface RoomDeviceEntry {
  model: string;
  did: string;
  name: string;
  online: boolean;
  location: string;
  homeId: string;
}

export function filterRooms(rooms: UserRoom[], devices: RoomDeviceEntry[], keyword: string): UserRoom[] {
  const query = keyword.trim().toLowerCase();
  if (!query) return rooms;
  const matches = new Set(devices.filter(device => device.name.toLowerCase().includes(query)).map(device => device.did));
  return rooms.filter(room => `${room.homeName} ${room.floor ? room.floor + '楼' : ''} ${room.name}`.toLowerCase().includes(query) ||
    room.dids.some(did => matches.has(did)));
}

export function roomSummary(rooms: UserRoom[], devices: RoomDeviceEntry[]): string {
  const ids = new Set<string>();
  for (const room of rooms) {
    for (const did of room.dids) ids.add(did);
  }
  const listed = devices.filter(device => ids.has(device.did));
  return `${rooms.length} 个房间 · ${listed.length} 台设备 · ${listed.filter(device => device.online).length} 台在线`;
}
