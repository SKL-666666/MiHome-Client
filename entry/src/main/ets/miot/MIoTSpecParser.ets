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

import {
  MIoTSpecInstance,
  parseMIoTSpecInstance
} from '../models/MIotSpecModels';
import { MIoTParseError } from '../models/XiaomiErrors';
import { XiaomiHttpClient } from '../network/XiaomiHttpClient';

const MIOT_SPEC_INSTANCE_URL = 'https://miot-spec.org/miot-spec-v2/instance';

export class MIoTSpecParser {
  private readonly pending: Map<string, Promise<MIoTSpecInstance>> = new Map();
  private readonly cache: Map<string, MIoTSpecInstance> = new Map();

  async parse(urn: string, skipCache: boolean = false): Promise<MIoTSpecInstance> {
    const normalizedUrn = urn.trim();
    if (normalizedUrn.length === 0) {
      throw new MIoTParseError('empty miot spec urn');
    }
    if (!skipCache) {
      const cached = this.cache.get(normalizedUrn);
      if (cached !== undefined) {
        return cached;
      }
    }
    const pending = this.pending.get(normalizedUrn);
    if (pending !== undefined) {
      return pending;
    }
    const request = this.loadInstance(normalizedUrn);
    this.pending.set(normalizedUrn, request);
    try {
      return await request;
    } finally {
      this.pending.delete(normalizedUrn);
    }
  }

  private async loadInstance(urn: string): Promise<MIoTSpecInstance> {
    const data = await Promise.all([this.fetchInstance(urn), this.fetchLabels(urn)]);
    const instance = parseMIoTSpecInstance(data[0], data[1]);
    if (instance.urn !== urn || instance.services.length === 0) {
      throw new MIoTParseError('设备规格不匹配或为空');
    }
    this.cache.set(urn, instance);
    return instance;
  }

  private async fetchLabels(urn: string): Promise<Record<string, Object>> {
    try {
      const response = await XiaomiHttpClient.get(
        'https://miot-spec.org/instance/v2/multiLanguage?urn=' + encodeURIComponent(urn), { timeoutMs: 3000 });
      if (response.status === 200) {
        const json = JSON.parse(response.body) as Record<string, Object>;
        const data = json['data'] as Record<string, Object>;
        const labels = data['zh_cn'] as Record<string, Object>;
        if (labels) {
          return labels;
        }
      }
    } catch (err) {
      // 缺少语言包时继续使用内置词典。
    }
    return {};
  }

  async refresh(urnList: string[]): Promise<number> {
    let successCount = 0;
    for (let i = 0; i < urnList.length; i++) {
      try {
        await this.parse(urnList[i], true);
        successCount += 1;
      } catch (err) {
        const message = err instanceof Error ? err.message : String(err);
        throw new MIoTParseError(`spec refresh failed: ${message}`);
      }
    }
    return successCount;
  }

  clearCache(): void {
    this.cache.clear();
  }

  private async fetchInstance(urn: string): Promise<Record<string, Object>> {
    const url = `${MIOT_SPEC_INSTANCE_URL}?type=${encodeURIComponent(urn)}`;
    const response = await XiaomiHttpClient.get(url, { timeoutMs: 8000 });
    if (response.status !== 200) {
      throw new MIoTParseError(`miot spec status ${response.status}`);
    }
    let parsed: Object;
    try {
      parsed = JSON.parse(response.body) as Object;
    } catch (err) {
      throw new MIoTParseError('invalid miot spec json');
    }
    if (parsed === null || parsed === undefined) {
      throw new MIoTParseError('empty miot spec response');
    }
    return parsed as Record<string, Object>;
  }
}
