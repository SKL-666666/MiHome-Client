/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { XiaomiAuthError } from '../models/XiaomiErrors';
import { DataSourceState, XiaomiHomeSnapshot } from '../models/CacheState';
import { MijiaApiClient } from '../cloud/MijiaApiClient';
import { JsonCache } from '../storage/JsonCache';
import { Logger } from '../utils/Logger';
import { cloneXiaomiDevice, XiaomiDevice } from '../models/XiaomiHomeModels';

const CACHE_KEY = 'home_snapshot_v1';
const CACHED_MAX_AGE_MS = 10 * 60 * 1000;
const STALE_MAX_AGE_MS = 60 * 60 * 1000;

export class XiaomiHomeRepository {
  private readonly dataSource: MijiaApiClient;
  private readonly cache: JsonCache;

  constructor(dataSource: MijiaApiClient, cache: JsonCache) {
    this.dataSource = dataSource;
    this.cache = cache;
  }

  async loadSnapshot(forceRefresh: boolean = false): Promise<XiaomiHomeSnapshot> {
    try {
      const homes = await this.dataSource.getHomes();
      const devices = await this.dataSource.getDevicesForHomes(homes);
      const snapshot: XiaomiHomeSnapshot = {
        state: DataSourceState.ONLINE,
        uid: '',
        homesJson: JSON.stringify(homes),
        devicesJson: JSON.stringify(snapshotDevices(devices)),
        updatedAt: Date.now()
      };
      try {
        this.cache.set(CACHE_KEY, JSON.stringify(snapshot));
      } catch (err) {
        Logger.warn('家庭缓存写入失败，继续显示在线数据');
      }
      return snapshot;
    } catch (err) {
      if (err instanceof XiaomiAuthError) throw err;
      const message = err instanceof Error ? err.message : String(err);
      Logger.warn('cloud snapshot failed, use cache, %{public}s', message);
      const cached = this.readCachedSnapshot();
      if (cached === null) {
        throw err instanceof Error ? err : new Error(message);
      }
      return cached;
    }
  }

  readCachedSnapshot(): XiaomiHomeSnapshot | null {
    const raw = this.cache.get(CACHE_KEY);
    if (raw.length === 0) {
      return null;
    }
    try {
      const parsed = JSON.parse(raw) as XiaomiHomeSnapshot;
      if (parsed.devicesJson.length > 0) {
        try {
          const cachedDevices = JSON.parse(parsed.devicesJson) as Record<string, XiaomiDevice>;
          parsed.devicesJson = JSON.stringify(snapshotDevices(cachedDevices));
        } catch (err) {
          parsed.devicesJson = '{}';
        }
      }
      const age = Date.now() - parsed.updatedAt;
      if (age > STALE_MAX_AGE_MS) {
        parsed.state = DataSourceState.STALE;
      } else if (age > CACHED_MAX_AGE_MS) {
        parsed.state = DataSourceState.CACHED;
      } else {
        parsed.state = DataSourceState.CACHED;
      }
      return parsed;
    } catch (err) {
      Logger.warn('invalid cached snapshot');
      return null;
    }
  }
}

export function snapshotDevices(devices: Record<string, XiaomiDevice>): Record<string, XiaomiDevice> {
  const sanitized: Record<string, XiaomiDevice> = {};
  const ids = Object.keys(devices);
  for (let i = 0; i < ids.length; i++) {
    const source = devices[ids[i]];
    // 旧缓存可能包含米家拆出的 .sN 按键，只在同一家庭有原设备时去掉副本。
    const suffix = /\.s\d+$/.exec(source.did);
    if (suffix) {
      const parent = devices[source.did.slice(0, -suffix[0].length)];
      if (parent && parent.homeId === source.homeId) {
        const kind = parent.urn?.split(':')[3] || parent.model?.split('.')[1];
        if (['switch', 'wall-switch', 'switch-panel', 'control-panel', 'smart-panel', 'panel'].includes(kind)) continue;
      }
    }
    const copy = cloneXiaomiDevice(source);
    copy.token = '';
    copy.subDevices = {};
    sanitized[ids[i]] = copy;
  }
  return sanitized;
}
