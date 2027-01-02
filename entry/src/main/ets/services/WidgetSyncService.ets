/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { deviceInfo } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { formBindingData, formProvider } from '@kit.FormKit';
import { DataSourceState } from '../models/CacheState';
import { isRouterDevice, ALL_HOMES_ID, XiaomiHome, XiaomiDevice, XiaomiScene } from '../models/XiaomiHomeModels';
import { DevicePropertyParam } from '../controllers/DeviceTransport';
import { xiaomiDataService } from './XiaomiDataService';
import { snapshotDevices } from '../repositories/XiaomiHomeRepository';
import { findPrimaryPower, switchState } from '../components/CapabilityRenderer';
import { REMOVED_KEY } from '../storage/DeviceRemovalStore';
import { Logger } from '../utils/Logger';
import {
  widgetDeviceOrder, widgetDevices, visiblePins, widgetSensorTargets, isEnvironmentSensorDevice,
  widgetWaterTemperature,
  StoredSensorProp,
  StoredSensorReading,
  mergeSensorReading,
  formatWidgetSensorSummary, widgetReadout,
  parseFiniteSensorNumber,
  resolveWidgetDeviceSub
} from '../utils/WidgetSensorUtils';

const WIDGET_STORE_NAME = 'miha_widget_forms';
const WIDGET_FORMS_KEY = 'registered_forms_v1';
const SETTINGS_STORE_NAME = 'miha_settings';
const CACHE_STORE_NAME = 'xiaomi_home_cache';
const HOME_SNAPSHOT_KEY = 'home_snapshot_v1';
const FAVORITES_KEY = 'favorite_device_dids_v1';
const NAME_OVERRIDES_KEY = 'device_name_overrides_v1';
const QUICK_POWER_PROPS_KEY = 'quick_power_props_v2';
const QUICK_POWER_STATES_KEY = 'quick_power_states_v2';
const TEMPERATURE_FAHRENHEIT_KEY = 'temperatureFahrenheit';

export function widgetPinKey(formId: string, compact: boolean): string {
  const key = compact ? 'widget_compact_did_v1' : 'widget_pinned_dids_v1';
  return formId ? key + '_' + formId : key;
}

/** 1×2 细条卡片（单台设备）的固定设备 key */
export function widgetStripPinKey(formId: string): string {
  return formId ? 'widget_strip_did_v1_' + formId : 'widget_strip_did_v1';
}
export const WIDGET_PINNED_SCENES_KEY = 'widget_pinned_scenes_v1';
export const WIDGET_CACHED_SCENES_KEY = 'widget_cached_scenes_v1';
export const WIDGET_SENSOR_PROPS_KEY = 'widget_sensor_props_v1';
export const WIDGET_SENSOR_READINGS_KEY = 'widget_sensor_readings_v1';
/** 首页长按「添加到卡片选择器」保存的设备池（最近添加的在前） */
export const WIDGET_DEVICE_POOL_KEY = 'widget_device_pool_v1';

export const FORM_NAME_HOME = 'home_widget';
export const FORM_NAME_SCENE = 'scene_widget';

/** ArkTS 卡片 1x2 尺寸枚举值为 1，2x2 为 2，2x4 为 3 */
export const FORM_DIMENSION_1X2 = 1;
export const FORM_DIMENSION_2X2 = 2;
export const FORM_DIMENSION_2X4 = 3;

export interface CachedWidgetScene {
  sceneId: string;
  homeId: string;
  name: string;
}

export interface WidgetEditDeviceOption {
  did: string;
  name: string;
  statusText: string;
  online: boolean;
}

export interface WidgetEditState {
  formId: string;
  selectedDid: string;
  devices: WidgetEditDeviceOption[];
  /** 首页长按「添加到卡片选择器」加入的设备，按最近添加排序 */
  poolDids: string[];
  /** 场景卡片已勾选的场景（按显示顺序） */
  selectedIds: string[];
  /** 当前卡片尺寸最多能展示的场景数量：1×2=1，2×2=2，2×4=4 */
  maxSceneCount: number;
}

export interface WidgetPayload {
  homeName: string;
  onlineCount: number;
  totalCount: number;
  isCompact: boolean;
  isStrip: boolean;
  dev1Did: string;
  dev1Name: string;
  dev1Sub: string;
  dev1Room: string;
  dev1CanToggle: boolean;
  dev1IsOn: boolean;
  dev1Known: boolean;
  dev1HasSensor: boolean;
  sensorTemp: string;
  sensorHum: string;
  sensorTime: string;
  dev2Did: string;
  dev2Name: string;
  dev2Sub: string;
  dev2CanToggle: boolean;
  dev2IsOn: boolean;
  dev2Known: boolean;
  dev2HasSensor: boolean;
}

export interface SceneWidgetPayload {
  homeName: string;
  isCompact: boolean;
  isStrip: boolean;
  statusText: string;
  s1Id: string;
  s1HomeId: string;
  s1Name: string;
  s2Id: string;
  s2HomeId: string;
  s2Name: string;
  s3Id: string;
  s3HomeId: string;
  s3Name: string;
  s4Id: string;
  s4HomeId: string;
  s4Name: string;
}

interface StoredFormEntry {
  formId: string;
  formName: string;
  dimension: number;
}

interface StoredQuickPowerProp {
  siid: number;
  piid: number;
  used: boolean;
}

export class WidgetSyncService {
  private static pendingSwitches: Set<string> = new Set<string>();
  private static switchErrors: Map<string, string> = new Map();
  private static powerReads: Set<string> = new Set();
  private static refreshingForms: Set<string> = new Set();
  private static sensorRefresh: Promise<void> | null = null;

  static async syncPublishedForms(context: common.Context): Promise<void> {
    if (deviceInfo.sdkApiVersion < 20) return;
    try {
      const forms = await formProvider.getPublishedRunningFormInfos();
      const entries: StoredFormEntry[] = [];
      for (const form of forms) {
        if (form.formName !== FORM_NAME_HOME && form.formName !== FORM_NAME_SCENE) continue;
        if (!form.formId || entries.some((item: StoredFormEntry) => item.formId === form.formId)) continue;
        entries.push({ formId: form.formId, formName: form.formName, dimension: form.dimension });
      }
      if (entries.length) {
        const order = WidgetSyncService.loadForms(context).map((entry: StoredFormEntry) => entry.formId);
        entries.sort((a: StoredFormEntry, b: StoredFormEntry) => {
          const left = order.indexOf(a.formId);
          const right = order.indexOf(b.formId);
          return (left < 0 ? order.length : left) - (right < 0 ? order.length : right);
        });
        WidgetSyncService.saveForms(context, entries);
      }
    } catch (_err) {
      // 系统查询不可用时，保留卡片生命周期回调登记的记录。
    }
  }

  static deviceFormIds(context: common.Context, compact: boolean): string[] {
    const dimension = compact ? FORM_DIMENSION_2X2 : FORM_DIMENSION_2X4;
    return WidgetSyncService.deviceFormIdsByDimension(context, dimension);
  }

  static deviceFormIdsByDimension(context: common.Context, dimension: number): string[] {
    return WidgetSyncService.loadForms(context)
      .filter((form: StoredFormEntry) => form.formName === FORM_NAME_HOME && form.dimension === dimension)
      .map((form: StoredFormEntry) => form.formId);
  }

  /** 按卡片尺寸读取固定设备：1×2 为单值，2×2 为单值，2×4 为数组 */
  static devicePinsForDimension(context: common.Context, formId: string, dimension: number): string[] {
    if (dimension === FORM_DIMENSION_1X2) {
      try {
        const prefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
        const fallback = prefs.getSync(widgetStripPinKey(''), '');
        const value = prefs.getSync(widgetStripPinKey(formId), fallback);
        return typeof value === 'string' && value.length > 0 ? [value] : [];
      } catch (_err) {
        return [];
      }
    }
    return WidgetSyncService.devicePins(context, formId, dimension === FORM_DIMENSION_2X2);
  }

  static devicePins(context: common.Context, formId: string, compact: boolean): string[] {
    const prefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
    const fallback = prefs.getSync(widgetPinKey('', compact), '');
    const value = prefs.getSync(widgetPinKey(formId, compact), fallback);
    if (compact) return typeof value === 'string' && value ? [value] : [];
    return WidgetSyncService.parseStringArray(value);
  }

  static saveSensorSnapshot(
    context: common.Context,
    propsPatch: Record<string, StoredSensorProp>,
    readingsPatch: Record<string, StoredSensorReading>
  ): void {
    try {
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      const propKeys = Object.keys(propsPatch);
      const readingKeys = Object.keys(readingsPatch);
      if (propKeys.length === 0 && readingKeys.length === 0) {
        return;
      }
      let changed = false;
      if (propKeys.length > 0) {
        const mergedProps = WidgetSyncService.parseSensorProps(settingsPrefs.getSync(WIDGET_SENSOR_PROPS_KEY, ''));
        let propsChanged = false;
        for (let i = 0; i < propKeys.length; i++) {
          const did = propKeys[i];
          const incoming = propsPatch[did];
          const prev = mergedProps[did];
          if (prev === undefined ||
            prev.tempSiid !== incoming.tempSiid ||
            prev.tempPiid !== incoming.tempPiid ||
            prev.tempUnit !== incoming.tempUnit ||
            prev.humSiid !== incoming.humSiid ||
            prev.humPiid !== incoming.humPiid ||
            prev.humUnit !== incoming.humUnit) {
            mergedProps[did] = incoming;
            propsChanged = true;
          }
        }
        if (propsChanged) {
          settingsPrefs.putSync(WIDGET_SENSOR_PROPS_KEY, JSON.stringify(mergedProps));
          changed = true;
        }
      }
      if (readingKeys.length > 0) {
        const mergedReadings = WidgetSyncService.parseSensorReadings(settingsPrefs.getSync(WIDGET_SENSOR_READINGS_KEY, ''));
        for (const did of readingKeys) {
          mergedReadings[did] = mergeSensorReading(mergedReadings[did], readingsPatch[did]);
        }
        settingsPrefs.putSync(WIDGET_SENSOR_READINGS_KEY, JSON.stringify(mergedReadings));
        changed = true;
      }
      if (!changed) {
        return;
      }
      settingsPrefs.flush().catch((): void => {
      });
      WidgetSyncService.refreshAllWidgets(context);
    } catch (_err) {
    }
  }

  static getCachedSensorSummaries(context: common.Context): Record<string, string> {
    const result: Record<string, string> = {};
    try {
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      const readings = WidgetSyncService.parseSensorReadings(settingsPrefs.getSync(WIDGET_SENSOR_READINGS_KEY, ''));
      const useFahrenheit = settingsPrefs.getSync(TEMPERATURE_FAHRENHEIT_KEY, false) === true;
      const dids = Object.keys(readings);
      for (let i = 0; i < dids.length; i++) {
        const did = dids[i];
        const summary = formatWidgetSensorSummary(readings[did], useFahrenheit);
        if (summary.length > 0) {
          result[did] = summary;
        }
      }
    } catch (_err) {
    }
    return result;
  }

  static async refreshFromWidget(context: common.Context, formId: string): Promise<void> {
    if (WidgetSyncService.refreshingForms.has(formId)) return;
    WidgetSyncService.refreshingForms.add(formId);
    let online = false;
    try {
      WidgetSyncService.updateSingleForm(context, formId, '刷新中…');
      try {
        const snapshot = await xiaomiDataService.getHomeSnapshot(context, true);
        online = snapshot.state === DataSourceState.ONLINE;
      } catch {
        // 家庭列表失败时，仍尝试按缓存的设备标识读取状态。
      }
      await WidgetSyncService.refreshWidgetSensors(context, formId);
    } finally {
      WidgetSyncService.refreshingForms.delete(formId);
      WidgetSyncService.updateSingleForm(context, formId, online ? '' : '列表未更新');
    }
  }

  /** 读取卡片上展示的电源和传感器状态。 */
  static async refreshWidgetSensors(context: common.Context, formId: string = ''): Promise<void> {
    // 正在刷新时合并后续请求，下一轮按最新卡片配置重新取数。
    if (WidgetSyncService.sensorRefresh) {
      await WidgetSyncService.sensorRefresh;
      if (WidgetSyncService.sensorRefresh) return WidgetSyncService.sensorRefresh;
      formId = '';
    }
    WidgetSyncService.sensorRefresh = WidgetSyncService.readWidgetSensors(context, formId);
    try {
      await WidgetSyncService.sensorRefresh;
    } finally {
      WidgetSyncService.sensorRefresh = null;
    }
  }

  private static async readWidgetSensors(context: common.Context, formId: string): Promise<void> {
    try {
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      const sensorProps = WidgetSyncService.parseSensorProps(settingsPrefs.getSync(WIDGET_SENSOR_PROPS_KEY, ''));
      const targetFormIds: StoredFormEntry[] = formId.length > 0
        ? [WidgetSyncService.getFormEntry(context, formId)]
        : WidgetSyncService.loadForms(context);
      const targetDidSet = new Set<string>();
      for (let i = 0; i < targetFormIds.length; i++) {
        const entry = targetFormIds[i];
        if (entry.formName === FORM_NAME_SCENE) {
          continue;
        }
        const payload = WidgetSyncService.buildPayload(context, entry.dimension, entry.formId);
        if (payload.dev1Did.length > 0) {
          targetDidSet.add(payload.dev1Did);
        }
        if (payload.dev2Did.length > 0) {
          targetDidSet.add(payload.dev2Did);
        }
      }
      if (targetDidSet.size === 0) {
        return;
      }

      const devices = WidgetSyncService.loadCachedDevices(context);
      const powers = WidgetSyncService.parseQuickPowerProps(settingsPrefs.getSync(QUICK_POWER_PROPS_KEY, ''));
      const targetDids = Array.from(targetDidSet);
      const propsPatch: Record<string, StoredSensorProp> = {};
      const controller = await xiaomiDataService.getDeviceController();
      const readingsPatch: Record<string, StoredSensorReading> = {};
      let updated = false;

      for (let i = 0; i < targetDids.length; i++) {
        const did = targetDids[i];
        const device = devices[did];
        if (!device?.online || isRouterDevice(device)) continue;
        let power = powers[did];
        const water = widgetWaterTemperature(device.model);
        if (water) {
          propsPatch[did] = { tempSiid: water.siid, tempPiid: water.piid, tempUnit: water.unit };
        } else if (!sensorProps[did] && !power?.used) {
          try {
            const spec = await xiaomiDataService.getDeviceSpecForDeviceCached(device, context);
            const primary = findPrimaryPower(spec);
            if (!power && primary?.readable && primary.writable) {
              const current = WidgetSyncService.parseQuickPowerProps(settingsPrefs.getSync(QUICK_POWER_PROPS_KEY, ''));
              power = current[did] ?? { siid: primary.siid, piid: primary.piid, used: true };
              current[did] = power;
              settingsPrefs.putSync(QUICK_POWER_PROPS_KEY, JSON.stringify(current));
              settingsPrefs.flush().catch((): void => {});
            }
            const targets = widgetSensorTargets(device.model, spec, isEnvironmentSensorDevice(device) || !primary);
            if (targets.temperature || targets.humidity) {
              propsPatch[did] = {
                tempSiid: targets.temperature?.siid, tempPiid: targets.temperature?.piid, tempUnit: targets.temperature?.unit,
                humSiid: targets.humidity?.siid, humPiid: targets.humidity?.piid, humUnit: targets.humidity?.unit
              };
            }
          } catch (_err) {
            continue;
          }
        }
        if (power?.used && !WidgetSyncService.pendingSwitches.has(did)) {
          WidgetSyncService.powerReads.add(did);
          let actual: boolean | undefined = undefined;
          try {
            actual = switchState(await controller.getProperty(did, power.siid, power.piid));
          } catch {
            actual = undefined;
          }
          // 点击开关会取消旧读数，避免慢响应覆盖操作结果。
          if (WidgetSyncService.powerReads.delete(did)) {
            WidgetSyncService.saveSwitchResult(settingsPrefs, did, actual, actual === undefined ? '读取失败，请重试' : '');
            WidgetSyncService.refreshAllWidgets(context);
          }
        }
        const prop = propsPatch[did] ?? sensorProps[did];
        if (!prop) continue;
        const params: DevicePropertyParam[] = [];
        const hasTemp = typeof prop.tempSiid === 'number' && typeof prop.tempPiid === 'number';
        const hasHum = typeof prop.humSiid === 'number' && typeof prop.humPiid === 'number';
        if (hasTemp) {
          params.push({ did: did, siid: prop.tempSiid as number, piid: prop.tempPiid as number });
        }
        if (hasHum) {
          params.push({ did: did, siid: prop.humSiid as number, piid: prop.humPiid as number });
        }
        if (params.length === 0) {
          continue;
        }
        try {
          const results = await controller.getProperties(did, params);
          let tempVal: number | undefined = undefined;
          let humVal: number | undefined = undefined;
          for (let j = 0; j < results.length; j++) {
            const item = results[j];
            if (hasTemp && item.siid === prop.tempSiid && item.piid === prop.tempPiid) {
              tempVal = parseFiniteSensorNumber(item.value);
            } else if (hasHum && item.siid === prop.humSiid && item.piid === prop.humPiid) {
              humVal = parseFiniteSensorNumber(item.value);
            }
          }
          if (tempVal !== undefined || humVal !== undefined) {
            readingsPatch[did] = {
              tempValue: tempVal,
              tempUnit: prop.tempUnit,
              humValue: humVal,
              humUnit: prop.humUnit,
              tempUpdatedAt: tempVal !== undefined ? Date.now() : undefined,
              humUpdatedAt: humVal !== undefined ? Date.now() : undefined
            };
            updated = true;
          }
        } catch (err) {
          const msg = err instanceof Error ? err.message : String(err);
          Logger.warn('widget sensor refresh failed did=%{public}s err=%{public}s', did, msg);
        }
      }

      if (updated || Object.keys(propsPatch).length > 0) {
        WidgetSyncService.saveSensorSnapshot(context, propsPatch, readingsPatch);
      }
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      Logger.warn('widget refreshWidgetSensors error err=%{public}s', msg);
    }
  }

  static registerForm(
    context: common.Context,
    formId: string,
    dimension: number,
    formName: string = FORM_NAME_HOME
  ): void {
    if (formId.length === 0) {
      return;
    }
    try {
      const entries = WidgetSyncService.loadForms(context);
      let updated = false;
      for (let i = 0; i < entries.length; i++) {
        if (entries[i].formId === formId) {
          entries[i].dimension = dimension;
          entries[i].formName = formName;
          updated = true;
          break;
        }
      }
      if (!updated) {
        entries.push({ formId: formId, formName: formName, dimension: dimension });
      }
      WidgetSyncService.saveForms(context, entries);
      if (!updated && formName === FORM_NAME_HOME) {
        for (const item of entries) {
          if (item.formId !== formId && item.dimension === dimension && item.formName === FORM_NAME_HOME) {
            WidgetSyncService.updateSingleForm(context, item.formId);
          }
        }
      }
    } catch (_err) {
    }
  }

  static unregisterForm(context: common.Context, formId: string): void {
    if (formId.length === 0) {
      return;
    }
    try {
      const entries = WidgetSyncService.loadForms(context).filter(
        (item: StoredFormEntry): boolean => item.formId !== formId
      );
      WidgetSyncService.saveForms(context, entries);
      const prefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      prefs.deleteSync(widgetPinKey(formId, true));
      prefs.deleteSync(widgetPinKey(formId, false));
      prefs.deleteSync(widgetStripPinKey(formId));
      WidgetSyncService.refreshAllWidgets(context);
      prefs.flush().catch((): void => {});
    } catch (_err) {
    }
  }

  static getFormEntry(context: common.Context, formId: string): StoredFormEntry {
    try {
      const entries = WidgetSyncService.loadForms(context);
      for (let i = 0; i < entries.length; i++) {
        if (entries[i].formId === formId) {
          return entries[i];
        }
      }
    } catch (_err) {
    }
    return { formId: formId, formName: FORM_NAME_HOME, dimension: FORM_DIMENSION_2X4 };
  }

  /** 读取首页长按「添加到卡片选择器」保存的设备池 */
  static loadDevicePool(context: common.Context): string[] {
    try {
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      return WidgetSyncService.parseStringArray(settingsPrefs.getSync(WIDGET_DEVICE_POOL_KEY, ''));
    } catch (_err) {
      return [];
    }
  }

  /** 把设备加入卡片选择器（设备池），最近添加的排最前，上限 24 台，并刷新所有卡片 */
  static addDeviceToPool(context: common.Context, did: string): void {
    if (did.length === 0) {
      return;
    }
    try {
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      const pool = WidgetSyncService.parseStringArray(settingsPrefs.getSync(WIDGET_DEVICE_POOL_KEY, ''));
      const updated: string[] = [did];
      for (let i = 0; i < pool.length; i++) {
        if (pool[i] !== did && updated.length < 24) {
          updated.push(pool[i]);
        }
      }
      settingsPrefs.putSync(WIDGET_DEVICE_POOL_KEY, JSON.stringify(updated));
      settingsPrefs.flush().catch((): void => {
      });
      WidgetSyncService.refreshAllWidgets(context);
    } catch (_err) {
    }
  }

  /** 从设备池中移除一台设备 */
  static removeDeviceFromPool(context: common.Context, did: string): void {
    if (did.length === 0) {
      return;
    }
    try {
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      const pool = WidgetSyncService.parseStringArray(settingsPrefs.getSync(WIDGET_DEVICE_POOL_KEY, ''));
      const updated: string[] = [];
      for (let i = 0; i < pool.length; i++) {
        if (pool[i] !== did) {
          updated.push(pool[i]);
        }
      }
      settingsPrefs.putSync(WIDGET_DEVICE_POOL_KEY, JSON.stringify(updated));
      settingsPrefs.flush().catch((): void => {
      });
      WidgetSyncService.refreshAllWidgets(context);
    } catch (_err) {
    }
  }

  /** 把设备固定到指定桌面卡片（按卡片尺寸写入对应的 pin 并刷新该卡片） */
  static pinDeviceToForm(context: common.Context, formId: string, did: string): void {
    const entry = WidgetSyncService.getFormEntry(context, formId);
    const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
    if (entry.dimension === FORM_DIMENSION_1X2) {
      settingsPrefs.putSync(widgetStripPinKey(formId), did);
    } else if (entry.dimension === FORM_DIMENSION_2X2) {
      settingsPrefs.putSync(widgetPinKey(formId, true), did);
    } else {
      settingsPrefs.putSync(widgetPinKey(formId, false), JSON.stringify(did.length > 0 ? [did] : []));
    }
    settingsPrefs.flush().catch((): void => {
    });
    WidgetSyncService.updateSingleForm(context, formId);
  }

  /** 把场景放到桌面场景卡片的最前面并刷新所有卡片 */
  static pinSceneToWidget(context: common.Context, sceneId: string): void {
    if (sceneId.length === 0) {
      return;
    }
    const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
    const pinned = WidgetSyncService.parseStringArray(settingsPrefs.getSync(WIDGET_PINNED_SCENES_KEY, ''));
    const updated: string[] = [sceneId];
    for (let i = 0; i < pinned.length; i++) {
      if (pinned[i] !== sceneId && updated.length < 12) {
        updated.push(pinned[i]);
      }
    }
    settingsPrefs.putSync(WIDGET_PINNED_SCENES_KEY, JSON.stringify(updated));
    settingsPrefs.flush().catch((): void => {
    });
    WidgetSyncService.refreshAllWidgets(context);
  }

  /** 缓存当前家庭的云端场景列表（手动 + 自动化），供桌面「快捷场景」卡片使用 */
  static cacheManualScenes(context: common.Context, scenes: XiaomiScene[]): void {
    try {
      const manual: CachedWidgetScene[] = [];
      for (let i = 0; i < scenes.length; i++) {
        if (scenes[i].sceneId.length > 0) {
          manual.push({
            sceneId: scenes[i].sceneId,
            homeId: scenes[i].homeId,
            name: scenes[i].name
          });
        }
      }
      const cachePrefs = preferences.getPreferencesSync(context, { name: CACHE_STORE_NAME });
      cachePrefs.putSync(WIDGET_CACHED_SCENES_KEY, JSON.stringify(manual));
      cachePrefs.flush().catch((): void => {
      });
      WidgetSyncService.refreshAllWidgets(context);
    } catch (_err) {
    }
  }

  static loadCachedManualScenes(context: common.Context): CachedWidgetScene[] {
    try {
      const cachePrefs = preferences.getPreferencesSync(context, { name: CACHE_STORE_NAME });
      const raw = cachePrefs.getSync(WIDGET_CACHED_SCENES_KEY, '');
      if (typeof raw !== 'string' || raw.length === 0) {
        return [];
      }
      const parsed = JSON.parse(raw) as Object;
      if (!(parsed instanceof Array)) {
        return [];
      }
      const list: CachedWidgetScene[] = [];
      for (let i = 0; i < parsed.length; i++) {
        const item = parsed[i] as Record<string, Object>;
        if (item !== undefined && typeof item['sceneId'] === 'string' && typeof item['name'] === 'string') {
          list.push({
            sceneId: item['sceneId'] as string,
            homeId: typeof item['homeId'] === 'string' ? (item['homeId'] as string) : '',
            name: item['name'] as string
          });
        }
      }
      return list;
    } catch (_err) {
      return [];
    }
  }

  static buildScenePayload(
    context: common.Context,
    dimension: number = FORM_DIMENSION_2X4,
    statusText: string = ''
  ): SceneWidgetPayload {
    const isStrip = dimension === FORM_DIMENSION_1X2;
    const isCompact = dimension === FORM_DIMENSION_2X2;
    const maxCount = isStrip ? 1 : (isCompact ? 2 : 4);
    let homeName = '快捷场景';
    const picked: CachedWidgetScene[] = [];
    try {
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      const selectedNameRaw = settingsPrefs.getSync('selectedHomeName', '');
      if (typeof selectedNameRaw === 'string' && selectedNameRaw.length > 0) {
        homeName = `${selectedNameRaw} · 场景`;
      }
      const pinnedIds = WidgetSyncService.parseStringArray(settingsPrefs.getSync(WIDGET_PINNED_SCENES_KEY, ''));
      const cached = WidgetSyncService.loadCachedManualScenes(context);
      const added = new Set<string>();
      if (pinnedIds.length > 0) {
        // 用户已在「选择卡片场景」里挑好场景：只显示所选（按选择顺序），不足的槽位由卡片显示「添加场景」
        for (let i = 0; i < pinnedIds.length && picked.length < maxCount; i++) {
          const target = cached.find((s: CachedWidgetScene): boolean => s.sceneId === pinnedIds[i]);
          if (target !== undefined && !added.has(target.sceneId)) {
            picked.push(target);
            added.add(target.sceneId);
          }
        }
      } else {
        // 还没挑过：自动取缓存里最前面的场景
        for (let i = 0; i < cached.length && picked.length < maxCount; i++) {
          if (!added.has(cached[i].sceneId)) {
            picked.push(cached[i]);
            added.add(cached[i].sceneId);
          }
        }
      }
    } catch (_err) {
    }
    const s1 = picked.length > 0 ? picked[0] : undefined;
    const s2 = maxCount > 1 && picked.length > 1 ? picked[1] : undefined;
    const s3 = maxCount > 2 && picked.length > 2 ? picked[2] : undefined;
    const s4 = maxCount > 3 && picked.length > 3 ? picked[3] : undefined;
    return {
      homeName: homeName,
      isCompact: isCompact,
      isStrip: isStrip,
      statusText: statusText,
      s1Id: s1 !== undefined ? s1.sceneId : '',
      s1HomeId: s1 !== undefined ? s1.homeId : '',
      s1Name: s1 !== undefined ? s1.name : '打开 米居 加载场景',
      s2Id: s2 !== undefined ? s2.sceneId : '',
      s2HomeId: s2 !== undefined ? s2.homeId : '',
      s2Name: s2 !== undefined ? s2.name : '',
      s3Id: s3 !== undefined ? s3.sceneId : '',
      s3HomeId: s3 !== undefined ? s3.homeId : '',
      s3Name: s3 !== undefined ? s3.name : '',
      s4Id: s4 !== undefined ? s4.sceneId : '',
      s4HomeId: s4 !== undefined ? s4.homeId : '',
      s4Name: s4 !== undefined ? s4.name : ''
    };
  }

  static buildPayload(context: common.Context, dimension: number, formId: string): WidgetPayload {
    const isStrip = dimension === FORM_DIMENSION_1X2;
    const isCompact = dimension === FORM_DIMENSION_2X2;
    const fallback: WidgetPayload = {
      homeName: '我的家庭',
      onlineCount: 0,
      totalCount: 0,
      isCompact: isCompact,
      isStrip: isStrip,
      dev1Did: '',
      dev1Name: '打开 米居 查看设备',
      dev1Sub: '点击进入应用',
      dev1Room: '',
      dev1CanToggle: false,
      dev1IsOn: false,
      dev1Known: false,
      dev1HasSensor: false,
      sensorTemp: '',
      sensorHum: '',
      sensorTime: '',
      dev2Did: '',
      dev2Name: '',
      dev2Sub: '',
      dev2CanToggle: false,
      dev2IsOn: false,
      dev2Known: false,
      dev2HasSensor: false
    };
    try {
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      const selectedHomeIdRaw = settingsPrefs.getSync('selectedHomeId', '');
      const selectedHomeId = typeof selectedHomeIdRaw === 'string' ? selectedHomeIdRaw : '';
      const selectedHomeNameRaw = settingsPrefs.getSync('selectedHomeName', '');
      const selectedHomeName = typeof selectedHomeNameRaw === 'string' ? selectedHomeNameRaw : '';
      const compactDid = isCompact ? WidgetSyncService.devicePins(context, formId, true)[0] ?? '' : '';
      const stripDid = isStrip ? WidgetSyncService.devicePinsForDimension(context, formId, FORM_DIMENSION_1X2)[0] ?? '' : '';
      const wideId = isCompact ? WidgetSyncService.deviceFormIds(context, false)[0] ?? '' : formId;
      const pins = isStrip ? [] : WidgetSyncService.devicePins(context, wideId, false);
      const favoriteDids = WidgetSyncService.parseStringArray(settingsPrefs.getSync(FAVORITES_KEY, ''));
      const nameOverrides = WidgetSyncService.parseStringMap(settingsPrefs.getSync(NAME_OVERRIDES_KEY, ''));
      const powerProps = WidgetSyncService.parseQuickPowerProps(settingsPrefs.getSync(QUICK_POWER_PROPS_KEY, ''));
      const powerStates = WidgetSyncService.parseQuickPowerStates(settingsPrefs.getSync(QUICK_POWER_STATES_KEY, ''));
      const sensorReadings = WidgetSyncService.parseSensorReadings(settingsPrefs.getSync(WIDGET_SENSOR_READINGS_KEY, ''));
      const useFahrenheit = settingsPrefs.getSync(TEMPERATURE_FAHRENHEIT_KEY, false) === true;

      const cachePrefs = preferences.getPreferencesSync(context, { name: CACHE_STORE_NAME });
      const raw = cachePrefs.getSync(HOME_SNAPSHOT_KEY, '');
      if (typeof raw !== 'string' || raw.length === 0) {
        if (selectedHomeName.length > 0) {
          fallback.homeName = selectedHomeName;
        }
        return fallback;
      }

      const snapshot = JSON.parse(raw) as Record<string, Object>;
      const homesRaw = snapshot['homesJson'];
      const devicesRaw = snapshot['devicesJson'];

      const homes = JSON.parse(String(homesRaw || '[]')) as XiaomiHome[];
      const homeId = selectedHomeId || homes[0]?.homeId || '';
      const home = homes.find((item: XiaomiHome) => item.homeId === homeId);
      let homeName = homeId === ALL_HOMES_ID ? '全部家庭' : home?.name || selectedHomeName || '我的家庭';
      const ids = WidgetSyncService.deviceFormIdsByDimension(context, dimension);
      const index = ids.indexOf(formId);
      if (ids.length > 1 && index >= 0) homeName = `${index + 1} · ${homeName}`;
      const devices = snapshotDevices(JSON.parse(String(devicesRaw || '{}')) as Record<string, XiaomiDevice>);
      const hidden = WidgetSyncService.parseStringArray(settingsPrefs.getSync(REMOVED_KEY, ''));
      const available = widgetDevices(Object.values(devices), homeId, hidden);
      let pinnedDids = visiblePins(
        widgetDeviceOrder(pins, compactDid.length > 0 ? compactDid : stripDid, isCompact || isStrip), available);
      if (pinnedDids.length === 0) {
        // 这张卡片还没有显式固定设备：优先使用首页长按「添加到卡片选择器」加入的设备（最近添加的在前）
        const pool = WidgetSyncService.loadDevicePool(context);
        const poolInHome: string[] = [];
        for (let i = 0; i < pool.length; i++) {
          if (available.some((item: XiaomiDevice): boolean => item.did === pool[i])) {
            poolInHome.push(pool[i]);
          }
        }
        pinnedDids = visiblePins(poolInHome, available);
      }
      const online = available.filter((device: XiaomiDevice) => device.online);
      const onlineCount = online.length;
      const totalCount = available.length;
      const ordered = pinnedDids.map((did: string) => devices[did]);
      const favorites: XiaomiDevice[] = [];
      const switches: XiaomiDevice[] = [];
      const others: XiaomiDevice[] = [];
      for (const device of online) {
        if (pinnedDids.includes(device.did)) continue;
        if (favoriteDids.includes(device.did)) favorites.push(device);
        else if (powerProps[device.did]?.used) switches.push(device);
        else others.push(device);
      }
      ordered.push(...favorites, ...switches, ...others);

      const dev1 = ordered.length > 0 ? ordered[0] : undefined;

      const dev1Did = dev1?.did ?? '';
      const dev1Online = dev1?.online === true;
      const dev1Prop = dev1Did.length > 0 ? powerProps[dev1Did] : undefined;
      const dev1CanToggle = dev1Online && !isRouterDevice(dev1!) && dev1Prop !== undefined && dev1Prop.used;
      const dev1State = dev1CanToggle ? powerStates[dev1Did] : undefined;
      const reading = widgetReadout(dev1Online ? sensorReadings[dev1Did] : undefined, useFahrenheit);
      const dev1SensorSummary = [reading.temperature, reading.humidity].filter((v: string) => v.length > 0).join(' · ');

      // 2x4 家庭概览已改为单张大设备卡片：不再选择第二台设备，dev2 字段保持接口兼容但固定为空。
      return {
        homeName: homeName,
        onlineCount: onlineCount,
        totalCount: totalCount,
        isCompact: isCompact,
        isStrip: isStrip,
        dev1Did: dev1Did,
        dev1Name: WidgetSyncService.resolveDeviceName(dev1, nameOverrides, '暂无在线设备'),
        dev1Sub: WidgetSyncService.resolveDeviceSub(dev1, dev1State, dev1SensorSummary),
        dev1Room: dev1?.roomName ?? '',
        dev1CanToggle: dev1CanToggle,
        dev1IsOn: dev1State === true,
        dev1Known: dev1State !== undefined,
        dev1HasSensor: dev1SensorSummary.length > 0,
        sensorTemp: reading.temperature,
        sensorHum: reading.humidity,
        sensorTime: reading.updated,
        dev2Did: '',
        dev2Name: '',
        dev2Sub: '',
        dev2CanToggle: false,
        dev2IsOn: false,
        dev2Known: false,
        dev2HasSensor: false
      };
    } catch (_err) {
      return fallback;
    }
  }

  /**
   * 系统卡片编辑页的数据：读取缓存快照中的可选设备，以及当前卡片显式固定的设备。
   * 未固定设备时 selectedDid 为空，表示跟随自动推荐。
   */
  static loadWidgetEditState(context: common.Context, formId: string): WidgetEditState {
    const result: WidgetEditState = { formId: formId, selectedDid: '', devices: [], poolDids: [], selectedIds: [], maxSceneCount: 0 };
    if (formId.length === 0) {
      return result;
    }
    try {
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      const cachePrefs = preferences.getPreferencesSync(context, { name: CACHE_STORE_NAME });
      const raw = cachePrefs.getSync(HOME_SNAPSHOT_KEY, '');
      if (typeof raw !== 'string' || raw.length === 0) {
        return result;
      }
      const snapshot = JSON.parse(raw) as Record<string, Object>;
      const homes = JSON.parse(String(snapshot['homesJson'] || '[]')) as XiaomiHome[];
      const selectedHomeRaw = settingsPrefs.getSync('selectedHomeId', '');
      const selectedHomeId = typeof selectedHomeRaw === 'string' ? selectedHomeRaw : '';
      const homeId = selectedHomeId || homes[0]?.homeId || '';
      const allDevices = WidgetSyncService.loadCachedDevices(context);
      const hidden = WidgetSyncService.parseStringArray(settingsPrefs.getSync(REMOVED_KEY, ''));
      const available = widgetDevices(Object.values(allDevices), homeId, hidden);
      const entry = WidgetSyncService.getFormEntry(context, formId);
      const compact = entry.dimension === FORM_DIMENSION_2X2;
      const pins = entry.dimension === FORM_DIMENSION_1X2
        ? WidgetSyncService.devicePinsForDimension(context, formId, FORM_DIMENSION_1X2)
        : WidgetSyncService.devicePins(context, formId, compact);
      if (pins.length > 0 && available.some((device: XiaomiDevice): boolean => device.did === pins[0])) {
        result.selectedDid = pins[0];
      }
      const summaries = WidgetSyncService.getCachedSensorSummaries(context);
      let nameOverrides: Record<string, string> = {};
      const namesRaw = settingsPrefs.getSync(NAME_OVERRIDES_KEY, '');
      if (typeof namesRaw === 'string' && namesRaw.length > 0) {
        try {
          nameOverrides = JSON.parse(namesRaw) as Record<string, string>;
        } catch (_nameErr) {
        }
      }
      const options: WidgetEditDeviceOption[] = [];
      for (let i = 0; i < available.length; i++) {
        const device = available[i];
        const customName = nameOverrides[device.did];
        const name = customName !== undefined && customName.length > 0 ? customName : device.name;
        const summary = summaries[device.did] ?? '';
        let statusText = '离线';
        if (device.online) {
          statusText = summary.length > 0 ? `在线 · ${summary}` : '在线';
        }
        options.push({ did: device.did, name: name, statusText: statusText, online: device.online });
      }
      options.sort((a: WidgetEditDeviceOption, b: WidgetEditDeviceOption): number => {
        if (a.online !== b.online) {
          return a.online ? -1 : 1;
        }
        return a.name.localeCompare(b.name);
      });
      result.devices = options;
      const pool = WidgetSyncService.loadDevicePool(context);
      const poolDids: string[] = [];
      for (let i = 0; i < pool.length; i++) {
        if (options.some((item: WidgetEditDeviceOption): boolean => item.did === pool[i])) {
          poolDids.push(pool[i]);
        }
      }
      result.poolDids = poolDids;
    } catch (_err) {
    }
    return result;
  }

  /**
   * 系统卡片编辑页选择设备：写入该卡片的固定设备并即时刷新被编辑卡片与预览卡片。
   * did 为空时恢复自动推荐。
   */
  static async applyWidgetEditDevice(
    context: common.Context,
    formId: string,
    previewFormId: string,
    did: string
  ): Promise<boolean> {
    if (formId.length === 0) {
      return false;
    }
    try {
      const entry = WidgetSyncService.getFormEntry(context, formId);
      const compact = entry.dimension === FORM_DIMENSION_2X2;
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      if (entry.dimension === FORM_DIMENSION_1X2) {
        settingsPrefs.putSync(widgetStripPinKey(formId), did);
      } else if (compact) {
        settingsPrefs.putSync(widgetPinKey(formId, true), did);
      } else {
        settingsPrefs.putSync(widgetPinKey(formId, false),
          JSON.stringify(did.length > 0 ? [did] : []));
      }
      if (previewFormId.length > 0 && previewFormId !== formId) {
        // 预览卡片可能在编辑期间刷新，写入同样的临时固定值以保持一致。
        settingsPrefs.putSync(widgetStripPinKey(previewFormId), did);
        settingsPrefs.putSync(widgetPinKey(previewFormId, true), did);
        settingsPrefs.putSync(widgetPinKey(previewFormId, false),
          JSON.stringify(did.length > 0 ? [did] : []));
      }
      await settingsPrefs.flush();
      const payload = WidgetSyncService.buildPayload(context, entry.dimension, formId);
      const data = formBindingData.createFormBindingData(payload);
      try {
        await formProvider.updateForm(formId, data);
      } catch (_updateErr) {
        return false;
      }
      if (previewFormId.length > 0) {
        try {
          await formProvider.updateForm(previewFormId, data);
        } catch (_previewErr) {
        }
      }
      return true;
    } catch (_err) {
      return false;
    }
  }

  /** 当前被编辑的卡片是否为「快捷场景」卡片 */
  static isSceneForm(context: common.Context, formId: string): boolean {
    const entry = WidgetSyncService.getFormEntry(context, formId);
    return entry.formName === FORM_NAME_SCENE;
  }

  /**
   * 场景卡片的系统编辑数据：返回已缓存的云端场景列表，以及当前固定（置顶）的场景。
   * selectedDid 复用设备编辑字段语义，存放 sceneId。
   */
  static loadSceneEditState(context: common.Context, formId: string): WidgetEditState {
    const result: WidgetEditState = { formId: formId, selectedDid: '', devices: [], poolDids: [], selectedIds: [], maxSceneCount: 4 };
    if (formId.length === 0) {
      return result;
    }
    try {
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      const pinnedIds = WidgetSyncService.parseStringArray(settingsPrefs.getSync(WIDGET_PINNED_SCENES_KEY, ''));
      const cached = WidgetSyncService.loadCachedManualScenes(context);
      const sceneEntry = WidgetSyncService.getFormEntry(context, formId);
      const maxCount: number = sceneEntry.dimension === 1 ? 1 : (sceneEntry.dimension === 2 ? 2 : 4);
      result.maxSceneCount = maxCount;
      const pinnedValid: string[] = [];
      for (let i = 0; i < pinnedIds.length && pinnedValid.length < maxCount; i++) {
        if (cached.some((scene: CachedWidgetScene): boolean => scene.sceneId === pinnedIds[i]) &&
          !pinnedValid.includes(pinnedIds[i])) {
          pinnedValid.push(pinnedIds[i]);
        }
      }
      result.selectedIds = pinnedValid;
      if (pinnedValid.length > 0) {
        result.selectedDid = pinnedValid[0];
      }
      const options: WidgetEditDeviceOption[] = [];
      // 已选场景排在列表最前面（按已选顺序），其余场景按缓存顺序跟在后面
      for (let i = 0; i < pinnedValid.length; i++) {
        const scene = cached.find((item: CachedWidgetScene): boolean => item.sceneId === pinnedValid[i]);
        if (scene !== undefined) {
          options.push({
            did: scene.sceneId,
            name: scene.name,
            statusText: '点击卡片立即执行',
            online: true
          });
        }
      }
      for (let i = 0; i < cached.length; i++) {
        if (pinnedValid.includes(cached[i].sceneId)) {
          continue;
        }
        options.push({
          did: cached[i].sceneId,
          name: cached[i].name,
          statusText: '点击卡片立即执行',
          online: true
        });
      }
      result.devices = options;
    } catch (_err) {
    }
    return result;
  }

  /**
   * 场景卡片编辑：点选后立即把该场景置顶（传入唯一固定场景），并刷新卡片与预览。
   * sceneId 为空时清除固定场景，回到默认顺序。
   */
  static async applySceneEdit(
    context: common.Context,
    formId: string,
    previewFormId: string,
    sceneId: string
  ): Promise<boolean> {
    return WidgetSyncService.applySceneSelection(
      context, formId, previewFormId, sceneId.length > 0 ? [sceneId] : []);
  }

  /**
   * 场景卡片编辑（多选）：按传入顺序显示所选场景（最多 4 个）；传入空数组恢复自动选择。
   */
  static async applySceneSelection(
    context: common.Context,
    formId: string,
    previewFormId: string,
    sceneIds: string[]
  ): Promise<boolean> {
    if (formId.length === 0) {
      return false;
    }
    try {
      const entry = WidgetSyncService.getFormEntry(context, formId);
      const settingsPrefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      const pinned: string[] = [];
      for (let i = 0; i < sceneIds.length && pinned.length < 4; i++) {
        if (sceneIds[i].length > 0 && !pinned.includes(sceneIds[i])) {
          pinned.push(sceneIds[i]);
        }
      }
      settingsPrefs.putSync(WIDGET_PINNED_SCENES_KEY, JSON.stringify(pinned));
      await settingsPrefs.flush();
      const data = formBindingData.createFormBindingData(
        WidgetSyncService.buildScenePayload(context, entry.dimension, ''));
      try {
        await formProvider.updateForm(formId, data);
      } catch (_updateErr) {
        return false;
      }
      if (previewFormId.length > 0) {
        try {
          await formProvider.updateForm(previewFormId, data);
        } catch (_previewErr) {
        }
      }
      return true;
    } catch (_err) {
      return false;
    }
  }

  /** 从桌面「快捷场景」卡片直接执行手动场景并回显执行状态 */
  static async runSceneFromWidget(
    context: common.Context,
    sceneId: string,
    homeId: string,
    sceneName: string,
    formId: string
  ): Promise<void> {
    if (sceneId.length === 0) {
      return;
    }
    const entry = WidgetSyncService.getFormEntry(context, formId);
    const label = sceneName.length > 0 ? sceneName : '场景';
    const runningPayload = WidgetSyncService.buildScenePayload(context, entry.dimension, `正在执行「${label}」…`);
    formProvider.updateForm(formId, formBindingData.createFormBindingData(runningPayload)).catch((): void => {
    });
    try {
      await xiaomiDataService.runScene(sceneId, homeId);
      const okPayload = WidgetSyncService.buildScenePayload(context, entry.dimension, `已执行「${label}」`);
      formProvider.updateForm(formId, formBindingData.createFormBindingData(okPayload)).catch((): void => {
      });
    } catch (err) {
      const msg = err instanceof Error ? err.message : '执行失败';
      Logger.warn('widget runScene failed sceneId=%{public}s err=%{public}s', sceneId, msg);
      const failPayload = WidgetSyncService.buildScenePayload(context, entry.dimension, '执行失败，请重试');
      formProvider.updateForm(formId, formBindingData.createFormBindingData(failPayload)).catch((): void => {
      });
    }
  }

  private static canToggle(context: common.Context, formId: string, did: string): boolean {
    const entry = WidgetSyncService.loadForms(context).find((form: StoredFormEntry) => form.formId === formId);
    if (!entry || entry.formName !== FORM_NAME_HOME) return false;
    const card = WidgetSyncService.buildPayload(context, entry.dimension, formId);
    return (card.dev1Did === did && card.dev1CanToggle) || (card.dev2Did === did && card.dev2CanToggle);
  }

  private static saveSwitchResult(prefs: preferences.Preferences, did: string,
    actual: boolean | undefined, error: string): void {
    if (error) WidgetSyncService.switchErrors.set(did, error);
    else WidgetSyncService.switchErrors.delete(did);
    const states = WidgetSyncService.parseQuickPowerStates(prefs.getSync(QUICK_POWER_STATES_KEY, ''));
    states[did] = actual;
    WidgetSyncService.savePowerStates(prefs, states);
  }

  static async toggleDeviceFromWidget(context: common.Context, did: string, formId: string): Promise<void> {
    if (!did || WidgetSyncService.pendingSwitches.has(did)) return;
    WidgetSyncService.pendingSwitches.add(did);
    WidgetSyncService.powerReads.delete(did);
    try {
      if (!WidgetSyncService.canToggle(context, formId, did)) {
        await WidgetSyncService.syncPublishedForms(context);
        if (!WidgetSyncService.canToggle(context, formId, did)) return;
      }
      const prefs = preferences.getPreferencesSync(context, { name: SETTINGS_STORE_NAME });
      const prop = WidgetSyncService.parseQuickPowerProps(prefs.getSync(QUICK_POWER_PROPS_KEY, ''))[did];
      if (!prop?.used) return;
      WidgetSyncService.refreshAllWidgets(context);
      let actual: boolean | undefined = undefined;
      let error = '读取失败，未切换';
      try {
        const controller = await xiaomiDataService.getDeviceController();
        const current = switchState(await controller.getProperty(did, prop.siid, prop.piid));
        if (current !== undefined && WidgetSyncService.canToggle(context, formId, did)) {
          error = '未确认，请刷新';
          actual = await controller.setReadableSwitch(did, prop.siid, prop.piid, !current);
          if (actual !== undefined) error = actual === current ? '未切换，请刷新' : '';
        }
      } catch {
        // 回读失败不重复发送开关指令。
      }
      WidgetSyncService.saveSwitchResult(prefs, did, actual, error);
    } finally {
      WidgetSyncService.pendingSwitches.delete(did);
      WidgetSyncService.refreshAllWidgets(context);
    }
  }

  static updateSingleForm(context: common.Context, formId: string, hint: string = ''): void {
    const entry = WidgetSyncService.getFormEntry(context, formId);
    if (entry.formName === FORM_NAME_SCENE) {
      const sceneData = WidgetSyncService.buildScenePayload(context, entry.dimension);
      formProvider.updateForm(formId, formBindingData.createFormBindingData(sceneData)).catch((): void => {
      });
      return;
    }
    const data = WidgetSyncService.buildPayload(context, entry.dimension, entry.formId);
    if (hint) data.homeName = hint;
    formProvider.updateForm(formId, formBindingData.createFormBindingData(data)).catch((): void => {
    });
  }

  static refreshAllWidgets(context: common.Context): void {
    try {
      const entries = WidgetSyncService.loadForms(context);
      if (entries.length === 0) {
        return;
      }
      for (let i = 0; i < entries.length; i++) {
        const entry = entries[i];
        if (entry.formName === FORM_NAME_SCENE) {
          const scenePayload = WidgetSyncService.buildScenePayload(context, entry.dimension);
          formProvider.updateForm(entry.formId, formBindingData.createFormBindingData(scenePayload))
            .catch((): void => {
            });
        } else {
          const payload = WidgetSyncService.buildPayload(context, entry.dimension, entry.formId);
          formProvider.updateForm(entry.formId, formBindingData.createFormBindingData(payload))
            .catch((): void => {
            });
        }
      }
    } catch (_err) {
    }
  }

  private static resolveDeviceName(
    device: XiaomiDevice | undefined,
    overrides: Record<string, string>,
    emptyFallback: string
  ): string {
    return device ? overrides[device.did] || device.name || emptyFallback : emptyFallback;
  }

  private static resolveDeviceSub(
    device: XiaomiDevice | undefined,
    powerOn: boolean | undefined,
    sensorSummary: string
  ): string {
    if (device && WidgetSyncService.pendingSwitches.has(device.did)) return '同步中…';
    const error = device?.online ? WidgetSyncService.switchErrors.get(device.did) : undefined;
    if (error) return error;
    return device ? resolveWidgetDeviceSub(device.online, device.roomName || '', powerOn, sensorSummary) : '点击打开 米居';
  }

  static loadCachedDevices(context: common.Context): Record<string, XiaomiDevice> {
    try {
      const cachePrefs = preferences.getPreferencesSync(context, { name: CACHE_STORE_NAME });
      const raw = cachePrefs.getSync(HOME_SNAPSHOT_KEY, '');
      if (typeof raw !== 'string' || !raw) return {};
      const snapshot = JSON.parse(raw) as Record<string, Object>;
      const devices = snapshot['devicesJson'];
      if (typeof devices === 'string' && devices) return snapshotDevices(JSON.parse(devices) as Record<string, XiaomiDevice>);
    } catch (_err) {
    }
    return {};
  }

  private static loadForms(context: common.Context): StoredFormEntry[] {
    const prefs = preferences.getPreferencesSync(context, { name: WIDGET_STORE_NAME });
    const raw = prefs.getSync(WIDGET_FORMS_KEY, '');
    if (typeof raw !== 'string' || raw.length === 0) {
      return [];
    }
    try {
      const parsed = JSON.parse(raw) as Object;
      if (!(parsed instanceof Array)) {
        return [];
      }
      const list: StoredFormEntry[] = [];
      for (let i = 0; i < parsed.length; i++) {
        const item = parsed[i] as Record<string, Object>;
        if (item !== undefined && typeof item['formId'] === 'string' && (item['formId'] as string).length > 0) {
          const dim = typeof item['dimension'] === 'number' ? (item['dimension'] as number) : FORM_DIMENSION_2X4;
          const name = typeof item['formName'] === 'string' && (item['formName'] as string).length > 0
            ? (item['formName'] as string) : FORM_NAME_HOME;
          list.push({ formId: item['formId'] as string, formName: name, dimension: dim });
        }
      }
      return list;
    } catch (_err) {
      return [];
    }
  }

  private static saveForms(context: common.Context, entries: StoredFormEntry[]): void {
    const prefs = preferences.getPreferencesSync(context, { name: WIDGET_STORE_NAME });
    prefs.putSync(WIDGET_FORMS_KEY, JSON.stringify(entries));
    prefs.flush().catch((): void => {
    });
  }

  private static savePowerStates(prefs: preferences.Preferences, states: Record<string, boolean | undefined>): void {
    prefs.putSync(QUICK_POWER_STATES_KEY, JSON.stringify(states));
    prefs.flush().catch((): void => {
    });
  }

  private static parseQuickPowerProps(raw: Object): Record<string, StoredQuickPowerProp> {
    if (typeof raw !== 'string' || raw.length === 0) {
      return {} as Record<string, StoredQuickPowerProp>;
    }
    try {
      return JSON.parse(raw) as Record<string, StoredQuickPowerProp>;
    } catch (_err) {
      return {} as Record<string, StoredQuickPowerProp>;
    }
  }

  private static parseQuickPowerStates(raw: Object): Record<string, boolean | undefined> {
    if (typeof raw !== 'string' || raw.length === 0) {
      return {} as Record<string, boolean | undefined>;
    }
    try {
      return JSON.parse(raw) as Record<string, boolean | undefined>;
    } catch (_err) {
      return {} as Record<string, boolean | undefined>;
    }
  }

  private static parseSensorProps(raw: Object): Record<string, StoredSensorProp> {
    if (typeof raw !== 'string' || raw.length === 0) {
      return {} as Record<string, StoredSensorProp>;
    }
    try {
      return JSON.parse(raw) as Record<string, StoredSensorProp>;
    } catch (_err) {
      return {} as Record<string, StoredSensorProp>;
    }
  }

  private static parseSensorReadings(raw: Object): Record<string, StoredSensorReading> {
    if (typeof raw !== 'string' || raw.length === 0) {
      return {} as Record<string, StoredSensorReading>;
    }
    try {
      return JSON.parse(raw) as Record<string, StoredSensorReading>;
    } catch (_err) {
      return {} as Record<string, StoredSensorReading>;
    }
  }

  private static parseStringArray(raw: Object): string[] {
    if (typeof raw !== 'string' || raw.length === 0) {
      return [];
    }
    try {
      const parsed = JSON.parse(raw) as Object;
      if (parsed instanceof Array) {
        return parsed.map((item: Object): string => String(item));
      }
    } catch (_err) {
    }
    return [];
  }

  private static parseStringMap(raw: Object): Record<string, string> {
    if (typeof raw !== 'string' || raw.length === 0) {
      return {} as Record<string, string>;
    }
    try {
      return JSON.parse(raw) as Record<string, string>;
    } catch (_err) {
      return {} as Record<string, string>;
    }
  }
}
