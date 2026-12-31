/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { common } from '@kit.AbilityKit';
import { xiaomiDataService } from './XiaomiDataService';
import { FeedbackLogService } from './FeedbackLogService';
import { Logger } from '../utils/Logger';
import { isLightDevice, XiaomiDevice, XiaomiScene } from '../models/XiaomiHomeModels';
import {
  findPrimaryPower,
  switchState,
  PropertyControlDescriptor
} from '../components/CapabilityRenderer';
import { DeviceRemovalStore } from '../storage/DeviceRemovalStore';
import { DeviceOverrideStore } from '../storage/DeviceOverrideStore';
import { AppSettingsStore } from '../storage/AppSettingsStore';

export interface XiaoyiActionResult {
  ok: boolean;
  message: string;
  openDid?: string;
  openTab?: number;
}

export class ParsedMijiaQuery {
  host: string = '';
  params: Map<string, string> = new Map();
}

export function parseMijiaUri(uri: string): ParsedMijiaQuery | null {
  const trimmed = uri.trim();
  const lower = trimmed.toLowerCase();
  let prefixLen = 0;
  if (lower.startsWith('zhiju://')) {
    prefixLen = 'zhiju://'.length;
  } else if (lower.startsWith('mijia://')) {
    prefixLen = 'mijia://'.length;
  } else {
    return null;
  }
  const rest = trimmed.slice(prefixLen);
  const qIdx = rest.indexOf('?');
  const host = (qIdx >= 0 ? rest.slice(0, qIdx) : rest).replace(/^\/+|\/+$/g, '').toLowerCase();
  const result = new ParsedMijiaQuery();
  result.host = host;
  if (qIdx >= 0) {
    const query = rest.slice(qIdx + 1);
    const pairs = query.split('&');
    for (let i = 0; i < pairs.length; i++) {
      const pair = pairs[i];
      if (pair.length === 0) {
        continue;
      }
      const eq = pair.indexOf('=');
      const rawKey = eq >= 0 ? pair.slice(0, eq) : pair;
      const rawVal = eq >= 0 ? pair.slice(eq + 1) : '';
      try {
        result.params.set(decodeURIComponent(rawKey).trim().toLowerCase(), decodeURIComponent(rawVal).trim());
      } catch (_err) {
        result.params.set(rawKey.trim().toLowerCase(), rawVal.trim());
      }
    }
  }
  return result;
}

export class XiaoyiActionService {
  private ensureStoresReady(context: common.UIAbilityContext): void {
    try {
      AppSettingsStore.init(context);
    } catch (_err) {
    }
  }

  async executeUri(uri: string, context: common.UIAbilityContext): Promise<XiaoyiActionResult> {
    this.ensureStoresReady(context);
    const parsed = parseMijiaUri(uri);
    if (parsed === null) {
      return { ok: false, message: '不支持的指令链接' };
    }
    FeedbackLogService.recordOperation('XIAOYI', `执行指令 ${uri}`);
    if (parsed.host === 'lights-off' || parsed.host === 'lightsoff') {
      return this.turnOffAllLights(context);
    }
    if (parsed.host === 'scene') {
      const name = parsed.params.get('name') ?? '';
      const id = parsed.params.get('id') ?? '';
      return this.executeScene(name, id);
    }
    if (parsed.host === 'device' || parsed.host === 'toggle') {
      const name = parsed.params.get('name') ?? '';
      const did = parsed.params.get('did') ?? '';
      const power = parsed.params.get('power') ?? '';
      return this.controlDevice(name, did, power, context);
    }
    if (parsed.host === 'smart') {
      return { ok: true, message: '已打开智能场景', openTab: 1 };
    }
    return { ok: false, message: `未知指令：${parsed.host}` };
  }

  async executeIntent(
    intentName: string,
    param: Record<string, Object>,
    context: common.UIAbilityContext
  ): Promise<XiaoyiActionResult> {
    this.ensureStoresReady(context);
    FeedbackLogService.recordOperation('XIAOYI', `意图调用 ${intentName}`);
    if (intentName === 'TurnOffAllLights') {
      return this.turnOffAllLights(context);
    }
    if (intentName === 'ExecuteScene') {
      const name = typeof param['sceneName'] === 'string' ? (param['sceneName'] as string) : '';
      const id = typeof param['sceneId'] === 'string' ? (param['sceneId'] as string) : '';
      return this.executeScene(name, id);
    }
    if (intentName === 'ControlDevice') {
      const name = typeof param['deviceName'] === 'string' ? (param['deviceName'] as string) : '';
      const did = typeof param['did'] === 'string' ? (param['did'] as string) : '';
      const power = typeof param['power'] === 'string' ? (param['power'] as string) : '';
      return this.controlDevice(name, did, power, context);
    }
    return { ok: false, message: `不支持的意图：${intentName}` };
  }

  private async executeScene(sceneName: string, sceneId: string): Promise<XiaoyiActionResult> {
    try {
      const authed = await xiaomiDataService.isAuthenticated();
      if (!authed) {
        return { ok: false, message: '请先登录小米账号' };
      }
      const homes = await xiaomiDataService.getHomes();
      let matched: XiaomiScene | null = null;
      const targetName = sceneName.trim().toLowerCase();
      for (let i = 0; i < homes.length; i++) {
        const scenes = await xiaomiDataService.getScenes(homes[i].homeId);
        for (let j = 0; j < scenes.length; j++) {
          const s = scenes[j];
          if (sceneId.length > 0 && s.sceneId === sceneId) {
            matched = s;
            break;
          }
          if (targetName.length > 0 && s.name.trim().toLowerCase() === targetName) {
            matched = s;
            break;
          }
          if (matched === null && targetName.length > 0 && s.name.trim().toLowerCase().includes(targetName)) {
            matched = s;
          }
        }
        if (matched !== null && (sceneId.length > 0 || matched.name.trim().toLowerCase() === targetName)) {
          break;
        }
      }
      if (matched === null) {
        return { ok: false, message: `未找到场景：${sceneName || sceneId}` };
      }
      await xiaomiDataService.runScene(matched.sceneId, matched.homeId);
      return { ok: true, message: `已执行「${matched.name}」` };
    } catch (err) {
      const msg = err instanceof Error ? err.message : '执行场景失败';
      Logger.error('xiaoyi executeScene failed: %{public}s', msg);
      return { ok: false, message: `执行失败：${msg}` };
    }
  }

  private async controlDevice(
    deviceName: string,
    did: string,
    powerAction: string,
    context: common.UIAbilityContext
  ): Promise<XiaoyiActionResult> {
    try {
      const authed = await xiaomiDataService.isAuthenticated();
      if (!authed) {
        return { ok: false, message: '请先登录小米账号' };
      }
      const deviceMap = await xiaomiDataService.getDevices();
      if (did && DeviceRemovalStore.isRemoved(did)) return { ok: false, message: '设备已隐藏' };
      const allDevices = DeviceRemovalStore.filter(Object.values(deviceMap));
      const target = this.findMatchingDevice(allDevices, deviceName, did);
      if (target === null) {
        return { ok: false, message: `未找到设备：${deviceName || did}` };
      }
      const action = powerAction.trim().toLowerCase();
      if (action.length === 0) {
        return { ok: true, message: `正在打开 ${target.name}`, openDid: target.did };
      }
      if (!target.online) {
        return { ok: false, message: `${target.name} 当前离线` };
      }
      const powerProp = await this.findPrimaryPowerControl(target, context);
      if (powerProp === null) {
        return { ok: false, message: `${target.name} 不支持开关控制` };
      }
      const controller = await xiaomiDataService.getDeviceController(target);
      let nextState = true;
      if (action === 'off' || action === '0' || action === 'close' || action === 'false') {
        nextState = false;
      } else if (action === 'on' || action === '1' || action === 'open' || action === 'true') {
        nextState = true;
      } else if (action === 'toggle') {
        const current = await controller.getProperty(target.did, powerProp.siid, powerProp.piid);
        const isOn = switchState(current);
        if (isOn === undefined) {
          return { ok: false, message: '未读取到电源状态，请指定开启或关闭' };
        }
        nextState = !isOn;
      } else {
        return { ok: false, message: `不支持的开关参数：${powerAction}` };
      }
      if (DeviceRemovalStore.isRemoved(target.did)) return { ok: false, message: '设备已隐藏' };
      await controller.setProperty(target.did, powerProp.siid, powerProp.piid, nextState);
      return { ok: true, message: `已${nextState ? '开启' : '关闭'}「${target.name}」` };
    } catch (err) {
      const msg = err instanceof Error ? err.message : '控制设备失败';
      Logger.error('xiaoyi controlDevice failed: %{public}s', msg);
      return { ok: false, message: `控制失败：${msg}` };
    }
  }

  private async turnOffAllLights(context: common.UIAbilityContext): Promise<XiaoyiActionResult> {
    try {
      const authed = await xiaomiDataService.isAuthenticated();
      if (!authed) {
        return { ok: false, message: '请先登录小米账号' };
      }
      const deviceMap = await xiaomiDataService.getDevices();
      const lights = DeviceRemovalStore.filter(Object.values(deviceMap)).filter((d: XiaomiDevice): boolean => d.online && isLightDevice(d));
      if (lights.length === 0) {
        return { ok: false, message: '没有在线的灯光设备' };
      }
      let closed = 0;
      const batchSize = 5;
      for (let i = 0; i < lights.length; i += batchSize) {
        const batch = lights.slice(i, i + batchSize);
        const results = await Promise.all(batch.map(async (light: XiaomiDevice): Promise<boolean> => {
          try {
            const prop = await this.findPrimaryPowerControl(light, context);
            if (prop !== null) {
              const controller = await xiaomiDataService.getDeviceController(light);
              if (DeviceRemovalStore.isRemoved(light.did)) return false;
              await controller.setProperty(light.did, prop.siid, prop.piid, false);
              return true;
            }
          } catch (_err) {
          }
          return false;
        }));
        for (let j = 0; j < results.length; j++) {
          if (results[j]) {
            closed++;
          }
        }
      }
      return { ok: closed > 0, message: closed > 0 ? `已关闭 ${closed} 盏灯` : '未能关闭灯光设备' };
    } catch (err) {
      const msg = err instanceof Error ? err.message : '一键关灯失败';
      return { ok: false, message: `一键关灯失败：${msg}` };
    }
  }

  private findMatchingDevice(devices: XiaomiDevice[], name: string, did: string): XiaomiDevice | null {
    if (did.length > 0) {
      for (let i = 0; i < devices.length; i++) {
        if (devices[i].did === did) {
          return devices[i];
        }
      }
    }
    const target = name.trim().toLowerCase();
    if (target.length === 0) {
      return null;
    }
    let partial: XiaomiDevice | null = null;
    const overrides = DeviceOverrideStore.loadNameOverrides();
    for (let i = 0; i < devices.length; i++) {
      const override = overrides[devices[i].did];
      const displayName = override !== undefined && override.length > 0 ? override : devices[i].name;
      const display = displayName.trim().toLowerCase();
      const raw = devices[i].name.trim().toLowerCase();
      if (display === target || raw === target) {
        return devices[i];
      }
      if (partial === null && (display.includes(target) || raw.includes(target))) {
        partial = devices[i];
      }
    }
    return partial;
  }

  private async findPrimaryPowerControl(
    device: XiaomiDevice,
    context: common.UIAbilityContext
  ): Promise<PropertyControlDescriptor | null> {
    const spec = await xiaomiDataService.getDeviceSpecForDeviceCached(device, context);
    return findPrimaryPower(spec);
  }
}

export const xiaoyiActionService = new XiaoyiActionService();
