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

import { switchState } from '../components/CapabilityRenderer';
import { DeviceEventBus, DeviceEventName, DeviceEventListener } from '../events/DeviceEventBus';
import { XiaomiDeviceOfflineError } from '../models/XiaomiErrors';
import { XiaomiCloudClient } from '../cloud/XiaomiCloudClient';
import { CloudDeviceTransport } from './CloudDeviceTransport';
import { FeedbackLogService } from '../services/FeedbackLogService';
import {
  DevicePropertyParam,
  DevicePropertyResult,
  SelectableDeviceTransport
} from './DeviceTransport';

// 在传输回退结束后检查回执，避免设备明确拒绝的动作经其他通道再执行一次。
export function checkDeviceReply(result: Object | undefined): void {
  const reply = result as Record<string, Object> | undefined;
  const code = reply?.['code'];
  if (code === 0 || code === 1 || code === '0' || code === '1') {
    return;
  }
  if (code === undefined || code === null || code === '') {
    throw new Error('未收到设备确认，请刷新后核对');
  }
  if (Number(code) === -704010000 || Number(code) === -704042011) {
    throw new Error('设备离线或已移除，请刷新设备列表');
  }
  throw new Error('设备未接受指令（' + String(code) + '）');
}

export class DeviceController {
  private readonly transports: SelectableDeviceTransport[];
  private readonly eventBus: DeviceEventBus;

  constructor(
    cloudTransport: SelectableDeviceTransport,
    eventBus: DeviceEventBus = new DeviceEventBus(),
    lanTransport?: SelectableDeviceTransport,
    mqttTransport?: SelectableDeviceTransport,
    preferLan: boolean = false
  ) {
    if (preferLan && lanTransport !== undefined) {
      this.transports = [lanTransport, cloudTransport];
    } else {
      this.transports = [cloudTransport];
      if (lanTransport !== undefined) {
        this.transports.push(lanTransport);
      }
    }
    if (mqttTransport !== undefined) {
      this.transports.push(mqttTransport);
    }
    this.eventBus = eventBus;
  }

  static fromCloudClient(
    cloudClient: XiaomiCloudClient
  ): DeviceController {
    return new DeviceController(new CloudDeviceTransport(cloudClient));
  }

  async getProperty(did: string, siid: number, piid: number): Promise<Object | undefined> {
    FeedbackLogService.recordOperation('DEVICE', `读取属性 did=${did} siid=${siid} piid=${piid}`);
    const result = await this.runWithFallback<Object | undefined>(async (transport: SelectableDeviceTransport) => {
      return transport.getProperty(did, siid, piid);
    });
    FeedbackLogService.recordOperation('DEVICE',
      `读取属性结果 did=${did} siid=${siid} piid=${piid} value=${result === undefined ? 'undefined' : JSON.stringify(result)}`);
    return result;
  }

  async getProperties(did: string, params: DevicePropertyParam[]): Promise<DevicePropertyResult[]> {
    FeedbackLogService.recordOperation('DEVICE', `批量读取属性 did=${did} count=${params.length}`);
    const result = await this.runWithFallback<DevicePropertyResult[]>(async (transport: SelectableDeviceTransport) => {
      return transport.getProperties(did, params);
    });
    FeedbackLogService.recordOperation('DEVICE',
      `批量读取属性结果 did=${did} count=${result.length} values=${JSON.stringify(result)}`);
    return result;
  }

  private async writeProperty(
    did: string,
    siid: number,
    piid: number,
    value: Object
  ): Promise<Object | undefined> {
    FeedbackLogService.recordOperation('DEVICE', `设置属性 did=${did} siid=${siid} piid=${piid}`);
    const start = Date.now();
    let route = '';
    const result = await this.runWithFallback<Object | undefined>(async (transport: SelectableDeviceTransport) => {
      route = transport.kind;
      return transport.setProperty(did, siid, piid, value);
    });
    checkDeviceReply(result);
    this.eventBus.recordReply(did, route, Date.now() - start);
    FeedbackLogService.recordOperation('DEVICE',
      `设置属性结果 did=${did} siid=${siid} piid=${piid} result=${result === undefined ? 'undefined' : JSON.stringify(result)}`);
    return result;
  }

  async setReadableSwitch(did: string, siid: number, piid: number, expected: boolean): Promise<boolean | undefined> {
    await this.writeProperty(did, siid, piid, expected);
    let actual: boolean | undefined = undefined;
    // 部分固件/云端先确认收到指令，稍后才更新属性：按 500ms 间隔最多回读 5 次，绝不重复写入。
    for (let attempt = 0; attempt < 5; attempt++) {
      await new Promise<void>((resolve) => { setTimeout(resolve, 500); });
      try {
        actual = switchState(await this.getProperty(did, siid, piid));
        if (actual === expected) break;
      } catch (_err) {
        actual = undefined;
      }
    }
    const change: DevicePropertyResult = { did, siid, piid, value: actual };
    this.eventBus.publish('property_changed', did, change);
    return actual;
  }

  async setProperty(did: string, siid: number, piid: number, value: Object): Promise<Object | undefined> {
    const result = await this.writeProperty(did, siid, piid, value);
    const change: DevicePropertyResult = { did: did, siid: siid, piid: piid, value: value };
    this.eventBus.publish('property_changed', did, change);
    return result;
  }

  async callAction(
    did: string,
    siid: number,
    aiid: number,
    inList: Object[],
    allowRejectFallback: boolean = false
  ): Promise<Record<string, Object> | undefined> {
    FeedbackLogService.recordOperation('DEVICE', `调用动作 did=${did} siid=${siid} aiid=${aiid}`);
    const start = Date.now();
    if (allowRejectFallback) {
      return this.callActionWithRejectFallback(did, siid, aiid, inList, start);
    }
    let route = '';
    const result = await this.runWithFallback<Record<string, Object> | undefined>(async (transport: SelectableDeviceTransport) => {
      route = transport.kind;
      return transport.callAction(did, siid, aiid, inList);
    }, false);
    checkDeviceReply(result);
    this.eventBus.recordReply(did, route, Date.now() - start);
    FeedbackLogService.recordOperation('DEVICE',
      `调用动作结果 did=${did} siid=${siid} aiid=${aiid} result=${result === undefined ? 'undefined' : JSON.stringify(result)}`);
    return result;
  }

  /**
   * 部分无线开关的单击动作云端会返回“不支持/已拒绝”，局域网通道仍可执行。
   * 只在设备明确拒绝或已离线时尝试下一个通道；网络超时/未收到确认不回退，避免重复触发。
   */
  private async callActionWithRejectFallback(
    did: string,
    siid: number,
    aiid: number,
    inList: Object[],
    start: number
  ): Promise<Record<string, Object> | undefined> {
    let lastError: Error | undefined = undefined;
    for (let i = 0; i < this.transports.length; i++) {
      const transport = this.transports[i];
      let attempted = false;
      let result: Record<string, Object> | undefined = undefined;
      try {
        if (!(await transport.isAvailable())) {
          continue;
        }
        attempted = true;
        result = await transport.callAction(did, siid, aiid, inList);
      } catch (err) {
        lastError = err instanceof Error ? err : new Error(String(err));
        FeedbackLogService.recordError('DEVICE', `动作通道 ${transport.kind} 失败: ${lastError.message}`);
        if (attempted) {
          throw lastError;
        }
        continue;
      }
      try {
        checkDeviceReply(result);
      } catch (err) {
        lastError = err instanceof Error ? err : new Error(String(err));
        FeedbackLogService.recordError('DEVICE', `动作通道 ${transport.kind} 被拒绝: ${lastError.message}`);
        const safeFallback = lastError.message.includes('设备未接受指令') ||
          lastError.message.includes('离线或已移除');
        if (safeFallback && i < this.transports.length - 1) {
          continue;
        }
        throw lastError;
      }
      this.eventBus.recordReply(did, transport.kind, Date.now() - start);
      FeedbackLogService.recordOperation('DEVICE',
        `调用动作结果 did=${did} siid=${siid} aiid=${aiid} result=${result === undefined ? 'undefined' : JSON.stringify(result)}`);
      return result;
    }
    if (lastError !== undefined) {
      throw lastError;
    }
    throw new Error('no available device transport');
  }

  subscribeEvent(type: DeviceEventName, listener: DeviceEventListener): () => void {
    return this.eventBus.subscribe(type, listener);
  }

  publishEvent(type: DeviceEventName, did: string, payload: Record<string, Object>): void {
    this.eventBus.publish(type, did, payload);
  }

  async ensureOnline(did: string, online: boolean): Promise<void> {
    if (!online) {
      throw new XiaomiDeviceOfflineError(did);
    }
  }

  private async runWithFallback<T>(
    operation: (transport: SelectableDeviceTransport) => Promise<T>,
    retryAfterSend: boolean = true
  ): Promise<T> {
    let lastError: Error | undefined = undefined;
    for (let i = 0; i < this.transports.length; i++) {
      const transport = this.transports[i];
      let attempted = false;
      try {
        if (await transport.isAvailable()) {
          attempted = true;
          return await operation(transport);
        }
      } catch (err) {
        lastError = err instanceof Error ? err : new Error(String(err));
        FeedbackLogService.recordError('DEVICE', `传输通道 ${transport.kind} 失败: ${lastError.message}`);
        const payload = new TransportErrorPayload(lastError.message, transport.kind);
        this.eventBus.publish('error', '', payload, transport.kind);
        // 喂食等动作可能已执行，丢失回执时不能换通道重发。
        if (attempted && !retryAfterSend) {
          throw lastError;
        }
      }
    }
    if (lastError !== undefined) {
      throw lastError;
    }
    throw new Error('no available device transport');
  }
}

class TransportErrorPayload {
  readonly message: string;
  readonly transport: string;

  constructor(message: string, transport: string) {
    this.message = message;
    this.transport = transport;
  }
}
