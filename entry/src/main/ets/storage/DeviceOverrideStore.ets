/*
 * 鸿米家（miha）— 设备本地管理（显示名覆盖 + 收藏）。
 *
 * 米家 API 不提供设备改名接口，因此在本地保存「显示名覆盖」，
 * 首页、详情页、搜索均优先展示覆盖名；收藏列表用于首页置顶排序。
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { AppSettingsStore } from './AppSettingsStore';

const NAME_OVERRIDES_KEY: string = 'device_name_overrides_v1';
const ROOM_OVERRIDES_KEY: string = 'device_room_overrides_v1';
const FAVORITES_KEY: string = 'favorite_device_dids_v1';

export class DeviceOverrideStore {
  static loadNameOverrides(): Record<string, string> {
    const raw = AppSettingsStore.getString(NAME_OVERRIDES_KEY, '');
    if (raw.length === 0) {
      return {} as Record<string, string>;
    }
    try {
      return JSON.parse(raw) as Record<string, string>;
    } catch (err) {
      return {} as Record<string, string>;
    }
  }

  /** 返回设备显示名：本地覆盖名优先，其次云端名称 */
  static getDisplayName(did: string, cloudName: string): string {
    const overrides = DeviceOverrideStore.loadNameOverrides();
    const override = overrides[did];
    if (override !== undefined && override.length > 0) {
      return override;
    }
    return cloudName;
  }

  /** 只覆盖本次修改的名称，空字符串恢复默认名称。 */
  static setNameOverrides(changes: Record<string, string>): void {
    const names = DeviceOverrideStore.loadNameOverrides();
    const next: Record<string, string> = {};
    for (const key of Object.keys(names)) {
      if (changes[key] === undefined) next[key] = names[key];
    }
    for (const key of Object.keys(changes)) {
      const name = changes[key].trim();
      if (name) next[key] = name;
    }
    AppSettingsStore.setString(NAME_OVERRIDES_KEY, JSON.stringify(next));
    AppStorage.setOrCreate('deviceNameVersion', (AppStorage.get<number>('deviceNameVersion') ?? 0) + 1);
  }

  static loadRoomOverrides(): Record<string, string> {
    const raw = AppSettingsStore.getString(ROOM_OVERRIDES_KEY, '');
    if (raw.length === 0) {
      return {} as Record<string, string>;
    }
    try {
      return JSON.parse(raw) as Record<string, string>;
    } catch (_err) {
      return {} as Record<string, string>;
    }
  }

  /** 按键的本地房间覆盖；空字符串表示恢复跟随设备所在房间。 */
  static setRoomOverrides(changes: Record<string, string>): void {
    const rooms = DeviceOverrideStore.loadRoomOverrides();
    const next: Record<string, string> = {};
    for (const key of Object.keys(rooms)) {
      if (changes[key] === undefined) next[key] = rooms[key];
    }
    for (const key of Object.keys(changes)) {
      const room = changes[key].trim();
      if (room) next[key] = room;
    }
    AppSettingsStore.setString(ROOM_OVERRIDES_KEY, JSON.stringify(next));
    AppStorage.setOrCreate('deviceNameVersion', (AppStorage.get<number>('deviceNameVersion') ?? 0) + 1);
  }

  static loadFavorites(): string[] {
    return AppSettingsStore.getStringArray(FAVORITES_KEY, []);
  }

  static isFavorite(did: string): boolean {
    return DeviceOverrideStore.loadFavorites().indexOf(did) >= 0;
  }

  /** 切换收藏状态，返回切换后是否处于收藏 */
  static toggleFavorite(did: string): boolean {
    const list = DeviceOverrideStore.loadFavorites();
    const idx = list.indexOf(did);
    if (idx >= 0) {
      list.splice(idx, 1);
      AppSettingsStore.setStringArray(FAVORITES_KEY, list);
      AppStorage.setOrCreate('favoriteVersion', (AppStorage.get<number>('favoriteVersion') ?? 0) + 1);
      return false;
    }
    list.push(did);
    AppSettingsStore.setStringArray(FAVORITES_KEY, list);
    AppStorage.setOrCreate('favoriteVersion', (AppStorage.get<number>('favoriteVersion') ?? 0) + 1);
    return true;
  }
}
