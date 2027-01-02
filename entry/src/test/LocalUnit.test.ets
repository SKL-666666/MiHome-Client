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

import { describe, beforeAll, beforeEach, afterEach, afterAll, it, expect } from '@ohos/hypium';
import { parseMIoTSpecInstance, parseMijiaSpecPageJson } from '../main/ets/models/MIotSpecModels';
import { snapshotDevices } from '../main/ets/repositories/XiaomiHomeRepository';
import { MijiaApiClient, MijiaAuthData } from '../main/ets/cloud/MijiaApiClient';
import { pumpWarnings, TankPlanWarning, TankTimerKind, TankPlan, timerRequest, planTime, readTankPlans, tankPlanConflict, changeTankPlan } from '../main/ets/cloud/TankTimer';
import { tankDays, tankRangeValid, tankColorChannel, tankFilterText, tankTempSaveOrder, tankWarningBits, tankReading, validTankPeriod } from '../main/ets/utils/TankDisplay';
import { routerAddress, isLightDevice, parseXiaomiDevice, parseXiaomiHome } from '../main/ets/models/XiaomiHomeModels';
import { calcGroupId } from '../main/ets/utils/CryptoUtils';
import {
  tankModes, actionInput, buildServiceActions, buildServiceControls, CapabilityControlType,
  findPrimaryPower, numericInput, switchState, translateMiotText, translateMiotUnit
} from '../main/ets/components/CapabilityRenderer';
import { DeviceEventBus, DeviceEvent } from '../main/ets/events/DeviceEventBus';
import { DeviceController, checkDeviceReply } from '../main/ets/controllers/DeviceController';
import {
  DevicePropertyParam,
  DevicePropertyResult,
  SelectableDeviceTransport
} from '../main/ets/controllers/DeviceTransport';
import { XiaomiMqttClient, MqttConnectionState } from '../main/ets/mqtt/MqttClient';
import { LanDeviceTransport } from '../main/ets/lan/LanDeviceTransport';
import { LanDeviceSession } from '../main/ets/models/LanDeviceSession';
import { filterRooms, roomSummary, RoomDeviceEntry } from '../main/ets/utils/RoomSummary';
import { UserRoom } from '../main/ets/storage/RoomStore';
import { FeedbackLogService } from '../main/ets/services/FeedbackLogService';
import { verifySessionExpired } from '../main/ets/services/XiaomiDataService';
import { userMessage, XiaomiError, XiaomiCloudError, XiaomiNetworkError, XiaomiTokenExpiredError, XiaomiDeviceOfflineError,
  LanConnectionError } from '../main/ets/models/XiaomiErrors';
import { mijiaParamsToForm, rc4 } from '../main/ets/utils/MijiaCrypto';
import { bytesToHex, stringToBytes } from '../main/ets/utils/CryptoUtils';
import { parseQuickLinkUri } from '../main/ets/services/QuickLinkService';
import { extractProductIconUrl, isIconMissExpired } from '../main/ets/services/DeviceIconService';
import { isRetryableReadUri } from '../main/ets/cloud/MijiaApiClient';
import { hasCjkText, resolveAppFontFamily } from '../main/ets/utils/CustomFonts';
import { resolveHoldingHandState, resolveOperatingHandState } from '../main/ets/services/HoldingHandService';
import {
  widgetReadout, widgetDeviceOrder, widgetDevices, visiblePins, widgetSensorTargets,
  widgetWaterTemperature,
  mergeSensorReading,
  formatWidgetSensorSummary,
  formatWidgetSensorValue,
  parseFiniteSensorNumber,
  resolveWidgetDeviceSub
} from '../main/ets/utils/WidgetSensorUtils';

interface RawHome {
  id: string;
  name: string;
  uid: string;
  roomlist: RawRoom[];
}

interface RawRoom {
  id: string;
  name: string;
  dids: string[];
}

interface RawDevice {
  did: string;
  name: string;
  spec_type: string;
  model: string;
  isOnline: boolean;
  pid: number;
}

interface RawSpec {
  type: string;
  description: string;
  services: RawService[];
}

interface RawService {
  iid: number;
  type: string;
  description: string;
  properties: RawProperty[];
}

interface RawProperty {
  iid: number;
  type: string;
  description: string;
  format: string;
  access: string[];
  unit: string;
}

interface TestPayload {
  value: boolean;
}

class SessionFixture extends MijiaApiClient {
  failure: XiaomiError | null = null;
  async request(uri: string, data: Object): Promise<Record<string, Object>> {
    if (this.failure) throw this.failure;
    return JSON.parse('{"homelist":[]}') as Record<string, Object>;
  }
}

class PanelFixture extends MijiaApiClient {
  async request(uri: string, data: Object): Promise<Record<string, Object>> {
    expect((data as Record<string, Object>)['get_split_device']).assertEqual(true);
    return JSON.parse('{"device_info":[{"did":"panel.s1"},{"did":"panel.s2"},{"did":"panel.s3"},{"did":"panel","model":"xiaomi.panel.test"},' +
      '{"did":"wall","spec_type":"urn:miot-spec-v2:device:switch:01:test:1"},{"did":"wall.s1"},{"did":"wall.s2"}]}') as Record<string, Object>;
  }
}

class FeedFixture extends MijiaApiClient {
  writes: number = 0;
  async request(uri: string, data: Object): Promise<Record<string, Object>> {
    const row = timerRequest('tank', { id: 8, hour: 8, minute: 0, days: 21, amount: 1, enabled: true });
    row['us_id'] = 8;
    const other: Record<string, Object> = { 'identify': 'light' };
    return { '0': row, '1': other };
  }
  async getProperties(params: Object[]): Promise<Object[]> {
    const props: Record<string, Object>[] = [
      { 'did': 'tank', 'siid': 7, 'piid': 1, 'value': false },
      { 'did': 'tank', 'siid': 6, 'piid': 3, 'value': true },
      { 'did': 'tank', 'siid': 6, 'piid': 11, 'value': 5 }
    ];
    return props;
  }
  async requestResult(uri: string, data: Object): Promise<Object> {
    this.writes++;
    return true;
  }
}

class MessageFixture extends MijiaApiClient {
  async request(uri: string, data: Object): Promise<Record<string, Object>> {
    return JSON.parse('{"messages":[{"id":"1","title":"电池不足","time":100},' +
      '{"list":[{"message_id":"2","content":{"title":"清洁完成"}},' +
      '{"time":101,"did":"fan","desc":"已关闭"}]}]}') as Record<string, Object>;
  }
}

class WorkingTransport implements SelectableDeviceTransport {
  readonly kind: string = 'working';
  actionCalls: number = 0;
  async isAvailable(): Promise<boolean> {
    return true;
  }
  async getProperty(did: string, siid: number, piid: number): Promise<Object | undefined> {
    return 'ok';
  }
  async getProperties(did: string, params: DevicePropertyParam[]): Promise<DevicePropertyResult[]> {
    const result: DevicePropertyResult[] = [];
    for (let i = 0; i < params.length; i++) {
      result.push({
        did: params[i].did,
        siid: params[i].siid,
        piid: params[i].piid,
        value: 'ok'
      });
    }
    return result;
  }
  async setProperty(did: string, siid: number, piid: number, value: Object): Promise<Object | undefined> {
    const reply: Record<string, Object> = { 'code': 0 };
    return reply;
  }
  async callAction(did: string, siid: number, aiid: number, inList: Object[]): Promise<Record<string, Object> | undefined> {
    this.actionCalls++;
    return undefined;
  }
}

class LocalTransport extends WorkingTransport {
  readonly kind: string = 'lan';
}

class DelayedSwitchTransport extends WorkingTransport {
  reads: number = 0;
  writes: number = 0;
  async getProperty(did: string, siid: number, piid: number): Promise<Object | undefined> {
    this.reads++;
    return this.reads === 1 ? 0 : 1;
  }
  async setProperty(did: string, siid: number, piid: number, value: Object): Promise<Object | undefined> {
    this.writes++;
    return super.setProperty(did, siid, piid, value);
  }
}

class FailingTransport implements SelectableDeviceTransport {
  readonly kind: string = 'failing';
  async isAvailable(): Promise<boolean> {
    return true;
  }
  async getProperty(did: string, siid: number, piid: number): Promise<Object | undefined> {
    throw new Error('mock failure');
  }
  async getProperties(did: string, params: DevicePropertyParam[]): Promise<DevicePropertyResult[]> {
    throw new Error('mock failure');
  }
  async setProperty(did: string, siid: number, piid: number, value: Object): Promise<Object | undefined> {
    throw new Error('mock failure');
  }
  async callAction(did: string, siid: number, aiid: number, inList: Object[]): Promise<Record<string, Object> | undefined> {
    throw new Error('mock failure');
  }
}

export default function localUnitTest() {
  describe('XiaomiHomeHarmonyLocalUnit', () => {
    beforeAll(() => {
    });
    beforeEach(() => {
    });
    afterEach(() => {
    });
    afterAll(() => {
    });

    it('unsupportedTimerIsIsolated', 0, () => {
      const plan: TankPlan = { id: 1, hour: 8, minute: 0, days: 21, enabled: true, amount: 1 };
      const normal = timerRequest('tank', plan);
      normal['us_id'] = 1;
      const special = timerRequest('tank', plan);
      special['us_id'] = 2;
      const setting = special['setting'] as Record<string, Object>;
      setting['on_filter'] = 'cn_workday';
      const broken: Record<string, Object> = { 'identify': 'feeder-timers', 'name': '缺少参数' };
      const rows: Record<string, Object> = { 'a': special, 'b': normal, 'c': broken };
      const list = readTankPlans('tank', rows);
      expect(list.plans.length).assertEqual(1);
      expect(list.plans[0].id).assertEqual(1);
      expect(list.readOnly.length).assertEqual(2);
      expect(list.readOnly[1]).assertEqual('缺少参数');
    });

    it('pumpDndAndFeedOverlap', 0, () => {
      const pump: TankPlan = { id: 1, hour: 0, minute: 2, days: 1, enabled: true, pump: { off: 120, level: 0 } };
      const feed: TankPlan = { id: 2, hour: 23, minute: 59, days: 64, enabled: true, amount: 1 };
      const values: Record<string, Object> = {
        '7.1': true, '7.2': '22:00:00-01:00:00', '8.3': 64, '6.3': true, '6.11': 5
      };
      expect(pumpWarnings([pump], [feed], values).length).assertEqual(2);
      values['8.3'] = 1;
      values['6.11'] = 1;
      expect(pumpWarnings([pump], [feed], values).length).assertEqual(0);
      values['7.1'] = false;
      values['6.11'] = 10;
      feed.enabled = false;
      expect(pumpWarnings([pump], [feed], values).length).assertEqual(0);
      pump.enabled = false;
      expect(pumpWarnings([pump], [feed], {}).length).assertEqual(0);
    });

    it('pumpConflictStopsBeforeWrite', 0, async () => {
      const client = new FeedFixture({
        userId: '', cUserId: '', passToken: '', ssecurity: '', serviceToken: '',
        deviceId: '', passO: '', userAgent: '', locale: 'zh_CN'
      });
      const plan: TankPlan = { id: 0, hour: 8, minute: 1, days: 1, enabled: true, pump: { off: 1200, level: 1 } };
      let warned = false;
      try {
        await changeTankPlan(client, 'tank', null, plan);
      } catch (e) {
        warned = e instanceof TankPlanWarning && e.message.includes('08:00');
      }
      expect(warned).assertTrue();
      expect(client.writes).assertEqual(0);
    });

    it('tankPumpTimer', 0, () => {
      const pump: TankPlan = { id: 12, hour: 23, minute: 30, days: 64, enabled: false,
        pump: { off: 45, level: 0 } };
      const row = timerRequest('tank', pump);
      row['us_id'] = 12;
      const rows: Record<string, Object> = { '0': row };
      const setting = row['setting'] as Record<string, Object>;
      expect(setting['enable_timer']).assertEqual('0');
      expect(setting['off_time']).assertEqual('45 0 * * 1');
      const on = setting['on_param'] as Record<string, Object>[];
      const off = setting['off_param'] as Record<string, Object>[];
      expect(on[0]['siid']).assertEqual(2);
      expect(on[0]['piid']).assertEqual(2);
      expect(on[0]['value']).assertTrue();
      expect(on[1]['piid']).assertEqual(3);
      expect(on[1]['value']).assertEqual(0);
      expect(off[0]['piid']).assertEqual(2);
      expect(off[0]['value']).assertFalse();
      expect(readTankPlans('tank', rows, TankTimerKind.Light).plans.length).assertEqual(0);
      expect(readTankPlans('tank', rows).plans.length).assertEqual(0);
      const plans = readTankPlans('tank', rows, TankTimerKind.Pump).plans;
      expect(plans[0].pump?.level).assertEqual(0);
      expect(planTime(plans[0])).assertEqual('23:30–次日 00:45');
      const next: TankPlan = { id: 0, hour: 0, minute: 30, days: 1, enabled: true,
        pump: { off: 90, level: 2 } };
      expect(tankPlanConflict(plans, next)).assertFalse();
      plans[0].enabled = true;
      expect(tankPlanConflict(plans, next)).assertTrue();
      off[0]['piid'] = 1;
      expect(readTankPlans('tank', rows, TankTimerKind.Pump).readOnly.length).assertEqual(1);
    });

    it('tankLightTimer', 0, () => {
      const light: TankPlan = { id: 7, hour: 8, minute: 0, days: 127, enabled: true,
        light: { off: 720, mode: 3, brightness: 60 } };
      const row = timerRequest('tank', light);
      row['us_id'] = 7;
      const feed = timerRequest('tank', { id: 8, hour: 8, minute: 0, days: 21, amount: 1, enabled: true });
      feed['us_id'] = 8;
      const rows: Record<string, Object> = { '0': row, '1': feed };
      const plans = readTankPlans('tank', rows, TankTimerKind.Light).plans;
      expect(plans.length).assertEqual(1);
      expect(readTankPlans('tank', rows).plans[0].id).assertEqual(8);
      expect(planTime(plans[0])).assertEqual('08:00–12:00');
      expect(plans[0].light?.mode).assertEqual(3);
      expect(plans[0].light?.brightness).assertEqual(60);
      const setting = row['setting'] as Record<string, Object>;
      expect(setting['on_method']).assertEqual('set_properties');
      const off = setting['off_param'] as Record<string, Object>[];
      expect(off[0]['value']).assertEqual(false);
      off[0]['siid'] = 2;
      expect(readTankPlans('tank', rows, TankTimerKind.Light).readOnly.length).assertEqual(1);
    });

    it('tankLightSundayOvernight', 0, () => {
      const night: TankPlan = { id: 1, hour: 22, minute: 30, days: 64, enabled: true,
        light: { off: 60, mode: 7, brightness: 10 } };
      const row = timerRequest('tank', night);
      row['us_id'] = 1;
      const setting = row['setting'] as Record<string, Object>;
      expect(setting['off_time']).assertEqual('0 1 * * 1');
      const rows: Record<string, Object> = { '0': row };
      const plans = readTankPlans('tank', rows, TankTimerKind.Light).plans;
      expect(planTime(plans[0])).assertEqual('22:30–次日 01:00');
      const next: TankPlan = { id: 0, hour: 0, minute: 15, days: 1, enabled: true,
        light: { off: 120, mode: 0, brightness: 80 } };
      expect(tankPlanConflict(plans, next)).assertTrue();
      expect(tankPlanConflict([next], night)).assertTrue();
      next.minute = 1;
      next.hour = 1;
      expect(tankPlanConflict(plans, next)).assertFalse();
    });

    it('feedPlanWeekAndAmount', 0, () => {
      const draft: TankPlan = { id: 0, hour: 8, minute: 5, days: 85, amount: 3, enabled: false };
      const row = timerRequest('tank', draft);
      expect(row['us_id'] === undefined).assertTrue();
      const setting = row['setting'] as Record<string, Object>;
      expect(setting['on_time']).assertEqual('5 8 * * 1,3,5,0');
      expect(setting['enable_timer']).assertEqual('0');
      row['us_id'] = 42;
      const rows: Record<string, Object> = { '0': row };
      const plan = readTankPlans('tank', rows).plans[0];
      expect(planTime(plan)).assertEqual('08:05');
      expect(plan.days).assertEqual(85);
      expect(plan.amount).assertEqual(3);
      expect(plan.enabled).assertFalse();
      expect(tankPlanConflict([plan], draft)).assertFalse();
      plan.enabled = true;
      expect(tankPlanConflict([plan], draft)).assertTrue();
      draft.days = 2;
      expect(tankPlanConflict([plan], draft)).assertFalse();
      expect(readTankPlans('other', rows).readOnly.length).assertEqual(1);
    });

    it('feedPlanGuard', 0, async () => {
      const client = new FeedFixture({
        userId: '', cUserId: '', passToken: '', ssecurity: '', serviceToken: '',
        deviceId: '', passO: '', userAgent: '', locale: 'zh_CN'
      });
      const stale: TankPlan = { id: 8, hour: 8, minute: 0, days: 21, amount: 2, enabled: true };
      let reason = '';
      try {
        await changeTankPlan(client, 'tank', stale, null);
      } catch (e) {
        reason = (e as Error).message;
      }
      expect(reason).assertEqual('changed');
      stale.id = 0;
      try {
        await changeTankPlan(client, 'tank', null, stale);
      } catch (e) {
        reason = (e as Error).message;
      }
      expect(reason).assertEqual('conflict');
      expect(client.writes).assertEqual(0);
      expect(isRetryableReadUri('/scene/edit')).assertFalse();
      expect(isRetryableReadUri('/scene/delete')).assertFalse();
    });

    it('tankMaintenance', 0, () => {
      expect(tankWarningBits(384, 0).join(',')).assertEqual('7,8');
      expect(tankWarningBits(384, 128).join(',')).assertEqual('8');
      expect(tankWarningBits(512, 0).join(',')).assertEqual('9');
      expect(tankWarningBits(undefined, 0).length).assertEqual(0);
      expect(tankFilterText(0, 0, true)).assertEqual('已过期');
      expect(tankFilterText(12, 49, false)).assertEqual('剩余 12% · 2天1小时');
      expect(tankFilterText(undefined, 65535, false)).assertEqual('暂未读取');
    });

    it('tankEditGuard', 0, () => {
      expect(tankDays(127)).assertEqual('每天');
      expect(tankDays(65)).assertEqual('周一、日');
      expect(tankDays(0)).assertEqual('未选择日期');
      expect(tankDays(undefined)).assertEqual('暂未读取');
      expect(tankRangeValid('9.4', 15, 25)).assertTrue();
      expect(tankRangeValid('9.4', 25, 25)).assertFalse();
      expect(tankRangeValid('9.5', 10, 20)).assertFalse();
      expect(tankRangeValid('9.5', 41, 20)).assertFalse();
      expect(tankRangeValid('9.5', 25, undefined)).assertFalse();
      expect(tankTempSaveOrder(26, 30, 20, 26).join(',')).assertEqual('9.5,9.4');
      expect(tankTempSaveOrder(20, 41, 20, 26).length).assertEqual(0);
      expect(tankTempSaveOrder(27, 30, 20, 26).join(',')).assertEqual('9.5,9.4');
      expect(tankTempSaveOrder(15, 19, 20, 26).join(',')).assertEqual('9.4,9.5');
      expect(tankTempSaveOrder(21, 26, 20, 26).join(',')).assertEqual('9.4');
      expect(tankTempSaveOrder(20, 28, 20, 26).join(',')).assertEqual('9.5');
      expect(tankTempSaveOrder(20, 26, 20, 26).length).assertEqual(0);
      expect(tankTempSaveOrder(28, 26, 20, 26).length).assertEqual(0);
    });

    it('tankSettings', 0, () => {
      expect(tankReading('5.3', 'pumpCurrent:0, time:26-12-18-5,4:2:38!')).assertEqual('0');
      expect(tankReading('5.4', 376)).assertEqual('15天16小时');
      expect(tankReading('17.1', 0)).assertEqual('暂未读取');
      expect(validTankPeriod('22:00:00-07:00:00')).assertTrue();
      expect(validTankPeriod('25:00:00-07:00:00')).assertFalse();
      expect(tankColorChannel(0x123456, 1, 255)).assertEqual(0x12ff56);
    });

    it('tankLightModes', 0, () => {
      const ids = [0, 1, 2, 3, 4, 5, 6, 7, 8];
      const modes = tankModes('15116202-%E5%8D%88%E5%A4%9C-6-100,16724753-hfjh_nmg-4,14279679-hfjh_xlg-5,16777215-hfjh_white-3,7,0,1,2,3,99', ids);
      expect(modes.map(m => m.id).join(',')).assertEqual('6,4,5,3,7,0,1,2');
      expect(modes[0].name).assertEqual('午夜');
      expect(modes[0].color).assertEqual('#e6a7aa');
      expect(modes[3].name).assertEqual('白光');
      expect(tankModes(undefined, [0, 8]).length).assertEqual(1);
    });

    it('routerAddress', 0, () => {
      expect(routerAddress('192.168.31.1')).assertEqual('192.168.31.1');
      expect(routerAddress('172.16.1.1')).assertEqual('172.16.1.1');
      expect(routerAddress('192.168.1.1@example.org')).assertEqual('');
      expect(routerAddress('172.32.1.1')).assertEqual('');
      expect(routerAddress('10.0.0.256')).assertEqual('');
      expect(routerAddress('')).assertEqual('');
    });

    it('parseHome', 0, () => {
      const rawHome: RawHome = {
        id: 'home_1',
        name: '客厅家庭',
        uid: 'user_1',
        roomlist: [{
          id: 'room_1',
          name: '客厅',
          dids: ['did_1']
        }]
      };
      const home = parseXiaomiHome(rawHome as Object as Record<string, Object>, 'homelist', 'group_1');
      expect(home.homeId).assertEqual('home_1');
      expect(home.name).assertEqual('客厅家庭');
      expect(home.roomList.length).assertEqual(1);
      expect(home.roomList[0].dids[0]).assertEqual('did_1');
    });

    it('parseDevice', 0, () => {
      const rawDevice: RawDevice = {
        did: 'did_1',
        name: '智能灯',
        spec_type: 'urn:miot-spec-v2:device:light:0000A001:yeelink:1',
        model: 'yeelink.light.lamp1',
        isOnline: true,
        pid: 6
      };
      const device = parseXiaomiDevice(rawDevice as Object as Record<string, Object>);
      expect(device.did).assertEqual('did_1');
      expect(device.model).assertEqual('yeelink.light.lamp1');
      expect(device.online).assertEqual(true);
      expect(device.manufacturer).assertEqual('yeelink');
      expect(isLightDevice(device)).assertTrue();
      device.name = '客厅鱼缸灯';
      device.urn = 'urn:miot-spec-v2:device:fish-tank:0000A0A2:vendor:1';
      expect(isLightDevice(device)).assertFalse();
    });

    it('flatAndGroupedCloudMessages', 0, async () => {
      const auth: MijiaAuthData = {
        userId: '', cUserId: '', passToken: '', ssecurity: '', serviceToken: '',
        deviceId: '', passO: '', userAgent: '', locale: 'zh_CN'
      };
      const client = new MessageFixture(auth);
      const items = await client.getMessageList('1');
      expect(items.length).assertEqual(3);
      expect(items[0].title).assertEqual('电池不足');
      expect(items[1].messageId).assertEqual('2');
      expect(items[2].title).assertEqual('已关闭');
      expect(items[2].messageId.length > 0).assertTrue();
    });

    it('parseMiotSpec', 0, () => {
      const rawSpec: RawSpec = {
        type: 'urn:miot-spec-v2:device:light:0000A001:yeelink:1',
        description: 'Light',
        services: [{
          iid: 2,
          type: 'urn:miot-spec-v2:service:light:00007802:yeelink:1',
          description: 'Light service',
          properties: [{
            iid: 1,
            type: 'urn:miot-spec-v2:property:on:00000001:yeelink:1',
            description: 'On',
            format: 'bool',
            access: ['read', 'write', 'notify'],
            unit: 'none'
          }]
        }]
      };
      const spec = parseMIoTSpecInstance(rawSpec as Object as Record<string, Object>);
      expect(spec.urn).assertEqual(rawSpec.type);
      expect(spec.services.length).assertEqual(1);
      expect(spec.services[0].properties.length).assertEqual(1);
      expect(spec.services[0].properties[0].writable).assertEqual(true);
    });

    it('localizedSpecSurvivesCacheAndKeepsActionInputs', 0, () => {
      const raw = JSON.parse('{"props":{"product":{"model":"demo.tank"},"tree":{"services":[' +
        '{"iid":2,"type":"fish-tank","properties":[' +
        '{"iid":1,"type":"on","format":"bool","access":["read","write"]},' +
        '{"iid":2,"type":"mode","format":"uint8","access":["write"],"valueList":[{"value":7,"description":"Day"}]},' +
        '{"iid":3,"type":"temperature","unit":"celsius","access":["read"]},' +
        '{"iid":5,"type":"feeding-measure","format":"uint8","access":[],"valueRange":[1,3,1]}],' +
        '"actions":[{"iid":1,"type":"pet-food-out","in":[5]}]}]},' +
        '"i18n":{"zh_cn":{"service:002":"鱼缸","service:002:property:002":"模式",' +
        '"service:002:property:002:valuelist:000":"日光","service:002:action:001":"喂食"}}}}') as Record<string, Object>;
      const page = parseMijiaSpecPageJson(raw);
      const spec = parseMIoTSpecInstance(JSON.parse(JSON.stringify(page)) as Record<string, Object>);
      const service = spec.services[0];
      const controls = buildServiceControls(service);
      expect(service.description).assertEqual('鱼缸');
      expect(controls.length).assertEqual(3);
      expect(controls[1].label).assertEqual('模式');
      expect(controls[1].options[0]).assertEqual('日光');
      expect(controls[1].optionValues[0]).assertEqual(7);
      expect(controls[2].unit).assertEqual('°C');
      const action = buildServiceActions(service)[0];
      expect(action.label).assertEqual('喂食');
      expect(action.argumentPiids[0]).assertEqual(5);
      const arg = action.arguments[0];
      expect(arg.options.join(',')).assertEqual('1份,2份,3份');
      expect(actionInput(arg, 2)).assertEqual(2);
      expect(actionInput(arg, 4) === undefined).assertTrue();
      expect(actionInput(arg, undefined) === undefined).assertTrue();
      arg.format = 'float';
      arg.min = -3;
      arg.max = 3;
      arg.step = 0.5;
      arg.options = [];
      arg.optionValues = [];
      expect(actionInput(arg, '-2.5')).assertEqual(-2.5);
      expect(actionInput(arg, '-1.75') === undefined).assertTrue();
      expect(actionInput(arg, '3.5') === undefined).assertTrue();
    });

    it('powerUsesRealServiceAndUnknownIsNotOff', 0, () => {
      const raw = JSON.parse('{"type":"urn:miot-spec-v2:device:light:01:vendor:9","services":[' +
        '{"iid":4,"type":"indicator-light","properties":[{"iid":1,"type":"on","format":"bool","access":["write"]}]},' +
        '{"iid":2,"type":"urn:miot-spec-v2:service:light:02:vendor:1","properties":[' +
        '{"iid":3,"type":"urn:miot-spec-v2:property:on:03:vendor:1","format":"bool","access":["read","write"]}]}]}') as Record<string, Object>;
      const spec = parseMIoTSpecInstance(raw);
      expect(spec.services[1].properties[0].name).assertEqual('on');
      expect(findPrimaryPower(spec)?.siid).assertEqual(2);
      spec.services.pop();
      expect(findPrimaryPower(spec) === null).assertTrue();
      expect(switchState('1')).assertTrue();
      expect(switchState(0)).assertFalse();
      expect(switchState(undefined) === undefined).assertTrue();
    });

    it('numericAndUnitFallbacks', 0, () => {
      expect(numericInput('-1.25', 'float')).assertEqual(-1.25);
      expect(numericInput('1.1', 'int') === undefined).assertTrue();
      expect(numericInput(' ', 'int') === undefined).assertTrue();
      expect(translateMiotText('fanLevel')).assertEqual(translateMiotText('fan-level'));
      expect(translateMiotText('Level3')).assertEqual('3 挡');
      expect(translateMiotUnit('kelvin')).assertEqual('K');
    });

    it('roomSearchAndUniqueCounts', 0, () => {
      const rooms: UserRoom[] = [
        { id: '1', name: '客厅', homeId: 'a', homeName: '新家', floor: '2', dids: ['a', 'hidden'] },
        { id: '2', name: '书房', homeId: 'a', homeName: '新家', floor: '', dids: ['a', 'b'] }
      ];
      const devices: RoomDeviceEntry[] = [
        { did: 'a', model: '', name: '台灯', homeId: 'a', online: true, location: '' },
        { did: 'b', model: '', name: 'M100', homeId: 'a', online: false, location: '' }
      ];
      expect(filterRooms(rooms, devices, ' m100 ')[0].id).assertEqual('2');
      expect(filterRooms(rooms, devices, '2楼')[0].id).assertEqual('1');
      expect(filterRooms(rooms, devices, '厨房').length).assertEqual(0);
      expect(roomSummary(filterRooms(rooms, devices, '新家'), devices)).assertEqual('2 个房间 · 2 台设备 · 1 台在线');
    });

    it('controlReplyUsesSuccessfulTransportOnly', 0, async () => {
      const bus = new DeviceEventBus();
      const controller = new DeviceController(new FailingTransport(), bus, new LocalTransport());
      await controller.setProperty('a', 2, 1, true);
      expect(bus.lastReply('a').includes('局域网')).assertTrue();
      expect(bus.lastReply('a').includes('ms')).assertTrue();
      expect(bus.lastReply('b')).assertEqual('');
      const cloud = new DeviceController(new WorkingTransport(), bus);
      try { await cloud.callAction('b', 2, 1, []); } catch (_err) {}
      expect(bus.lastReply('b')).assertEqual('');
      await cloud.setProperty('b', 2, 1, false);
      expect(bus.lastReply('b').includes('云端')).assertTrue();
    });

    it('loginRequiresConfirmedExpiry', 0, async () => {
      const auth: MijiaAuthData = {
        userId: '', cUserId: '', passToken: '', ssecurity: '', serviceToken: '',
        deviceId: '', passO: '', userAgent: '', locale: 'zh_CN'
      };
      const client = new SessionFixture(auth);
      expect(await verifySessionExpired(client)).assertFalse();
      client.failure = new XiaomiNetworkError('timeout');
      expect(await verifySessionExpired(client)).assertFalse();
      client.failure = new XiaomiCloudError('forbidden', 403);
      expect(await verifySessionExpired(client)).assertFalse();
      client.failure = new XiaomiTokenExpiredError();
      expect(await verifySessionExpired(client)).assertTrue();
    });

    it('controlErrorRecoveryHints', 0, () => {
      expect(userMessage(new XiaomiNetworkError('timed out'), '').includes('超时')).assertTrue();
      expect(userMessage(new XiaomiCloudError('denied', 403), '').includes('共享')).assertTrue();
      expect(userMessage(new XiaomiDeviceOfflineError('sample'), '').includes('电源')).assertTrue();
      expect(userMessage(new XiaomiTokenExpiredError(), '').includes('扫码')).assertTrue();
    });

    it('feedbackMasksIdentifiersAndOldHttpBodies', 0, () => {
      const safe = FeedbackLogService.redactText('did=blt.abc siid=2 {"deviceId":"widgetA","uid":12345} ' +
        'mac=AA:BB:CC:DD:EE:FF alice@example.org 192.168.0.1 zhiju://device?did=lamp');
      for (const secret of ['blt.abc', 'widgetA', '12345', 'AA:BB', 'alice', '192.168', 'lamp']) {
        expect(safe.includes(secret)).assertFalse();
      }
      expect(safe.includes('siid=2')).assertTrue();
      expect(FeedbackLogService.redactText('[HTTP] GET status=200 body=hidden').includes('hidden')).assertFalse();
    });

    it('switchWaitsForReportWithoutRepeatingCommand', 0, async () => {
      const bus = new DeviceEventBus();
      const reports: DevicePropertyResult[] = [];
      bus.subscribe('property_changed', (event: DeviceEvent) => { reports.push(event.payload as DevicePropertyResult); });
      const transport = new DelayedSwitchTransport();
      const controller = new DeviceController(transport, bus);
      expect(await controller.setReadableSwitch('switch', 2, 1, true)).assertTrue();
      expect(transport.writes).assertEqual(1);
      expect(transport.reads).assertEqual(2);
      expect(reports.length).assertEqual(1);
      expect(reports[0].value).assertEqual(true);
      expect(await controller.setReadableSwitch('switch', 2, 1, false)).assertTrue();
      expect(reports[1].value).assertEqual(true);
    });

    it('commandRequiresConfirmation', 0, async () => {
      const accepted: Record<string, Object> = { 'code': 1 };
      checkDeviceReply(accepted);
      const rejected: Record<string, Object> = { 'code': -1 };
      let errors = 0;
      try {
        checkDeviceReply(rejected);
      } catch (err) {
        errors++;
      }
      const bus = new DeviceEventBus();
      let changes = 0;
      bus.subscribe('property_changed', () => { changes++; });
      const controller = new DeviceController(new WorkingTransport(), bus);
      await controller.setProperty('did_1', 2, 1, true);
      try {
        await controller.callAction('did_1', 2, 1, []);
      } catch (err) {
        errors++;
      }
      expect(changes).assertEqual(1);
      expect(errors).assertEqual(2);
    });

    it('calcGroupId', 0, () => {
      expect(calcGroupId('user_1', 'home_1').length).assertEqual(16);
    });

    it('capabilityRenderer', 0, () => {
      const rawSpec: RawSpec = {
        type: 'urn:miot-spec-v2:device:light:0000A001:yeelink:1',
        description: 'Light',
        services: [{
          iid: 2,
          type: 'urn:miot-spec-v2:service:light:00007802:yeelink:1',
          description: 'Light service',
          properties: [{
            iid: 1,
            type: 'urn:miot-spec-v2:property:on:00000001:yeelink:1',
            description: 'On',
            format: 'bool',
            access: ['read', 'write', 'notify'],
            unit: 'none'
          }]
        }]
      };
      const spec = parseMIoTSpecInstance(rawSpec as Object as Record<string, Object>);
      const controls = buildServiceControls(spec.services[0]);
      expect(controls.length).assertEqual(1);
      expect(controls[0].siid).assertEqual(2);
      expect(controls[0].piid).assertEqual(1);
      expect(controls[0].type).assertEqual(CapabilityControlType.TOGGLE);
    });

    it('deviceEventBus', 0, () => {
      const bus = new DeviceEventBus();
      let count = 0;
      const unsubscribe = bus.subscribe('property_changed', (event: DeviceEvent) => {
        count += 1;
        expect(event.did).assertEqual('did_1');
      });
      const firstPayload: TestPayload = { value: true };
      const secondPayload: TestPayload = { value: false };
      bus.publish('property_changed', 'did_1', firstPayload);
      unsubscribe();
      bus.publish('property_changed', 'did_1', secondPayload);
      expect(count).assertEqual(1);
    });

    it('doNotRepeatAnActionAfterTimeout', 0, async () => {
      const fallback = new WorkingTransport();
      const controller = new DeviceController(new FailingTransport(), new DeviceEventBus(), fallback);
      let failed = false;
      try {
        await controller.callAction('fish', 2, 1, [2]);
      } catch (err) {
        failed = true;
      }
      expect(failed).assertTrue();
      expect(fallback.actionCalls).assertEqual(0);
    });

    it('deviceControllerFallback', 0, async () => {
      const controller = new DeviceController(new FailingTransport(), new DeviceEventBus(), new WorkingTransport());
      const value = await controller.getProperty('did_1', 2, 1);
      expect(value).assertEqual('ok');
    });

    it('deviceControllerGetPropertiesFallback', 0, async () => {
      const controller = new DeviceController(new FailingTransport(), new DeviceEventBus(), new WorkingTransport());
      const values = await controller.getProperties('did_1', [{
        did: 'did_1',
        siid: 2,
        piid: 1
      }]);
      expect(values.length).assertEqual(1);
      expect(values[0].value).assertEqual('ok');
    });

    it('mqttMockState', 0, () => {
      const client = new XiaomiMqttClient();
      let delivered = 0;
      client.subscribe('topic/1', (topic: string, payload: Uint8Array) => {
        delivered += 1;
        expect(topic).assertEqual('topic/1');
      });
      client.markConnectedForMock();
      expect(client.getState()).assertEqual(MqttConnectionState.CONNECTED);
      client.deliverMockMessage('topic/1', new Uint8Array([1, 2, 3]));
      expect(delivered).assertEqual(1);
    });

    it('lanTransportUnverified', 0, async () => {
      const transport = new LanDeviceTransport();
      const session: LanDeviceSession = {
        did: 'did_1',
        address: '127.0.0.1',
        port: 54321,
        tokenHex: '00'.repeat(16),
        keyHex: '00'.repeat(16),
        ivHex: '00'.repeat(16)
      };
      transport.connect(session);
      expect(await transport.isAvailable()).assertEqual(true);
      let failed = false;
      try {
        await transport.getProperty('did_1', 2, 1);
      } catch (err) {
        failed = err instanceof LanConnectionError;
      }
      expect(failed).assertEqual(true);
    });

    it('rc4KnownVector', 0, () => {
      const key = new Uint8Array([0x4b, 0x65, 0x79]);
      const plaintext = new Uint8Array([0x50, 0x6c, 0x61, 0x69, 0x6e, 0x74, 0x65, 0x78, 0x74]);
      const output = rc4(key, plaintext, 0);
      expect(bytesToHex(output)).assertEqual('bbf316e8d940af0ad3');
    });

    it('mijiaFormEncoding', 0, () => {
      const form = mijiaParamsToForm([
        { key: 'a', value: '1 2' },
        { key: 'b', value: 'x/y' }
      ]);
      expect(form).assertEqual('a=1%202&b=x%2Fy');
    });

    it('deviceControllerPreferLanAndFallback', 0, async () => {
      const cloud = new WorkingTransport();
      const lan = new FailingTransport();
      const controller = new DeviceController(cloud, new DeviceEventBus(), lan, undefined, true);
      const val = await controller.getProperty('did_1', 2, 1);
      expect(val).assertEqual('ok');
    });

    it('quickLinkUriParsing', 0, () => {
      const smart = parseQuickLinkUri('mijia://smart');
      expect(smart !== null).assertTrue();
      expect(smart?.host).assertEqual('smart');

      const zhijuSmart = parseQuickLinkUri('zhiju://lights-off');
      expect(zhijuSmart !== null).assertTrue();
      expect(zhijuSmart?.host).assertEqual('lights-off');

      const dev = parseQuickLinkUri('zhiju://device?did=12345&power=toggle&name=%E5%90%B8%E9%A1%B6%E7%81%AF');
      expect(dev !== null).assertTrue();
      expect(dev?.host).assertEqual('device');
      expect(dev?.params.get('did')).assertEqual('12345');
      expect(dev?.params.get('power')).assertEqual('toggle');
      expect(dev?.params.get('name')).assertEqual('吸顶灯');

      expect(parseQuickLinkUri('https://example.com') === null).assertTrue();
    });

    it('deviceIconExtractionAndMissTtl', 0, () => {
      const sampleHtml = '<script data-page="app" type="application/json">{"props":{"product":{"icon":"https://cdn.example.com/lamp.png"}}}</script>';
      expect(extractProductIconUrl(sampleHtml)).assertEqual('https://cdn.example.com/lamp.png');
      expect(extractProductIconUrl('<html></html>')).assertEqual('');

      const now = 1_800_000_000_000;
      expect(isIconMissExpired('__none__', now)).assertTrue();
      expect(isIconMissExpired(`__none__:${now - 60_000}`, now)).assertFalse();
      expect(isIconMissExpired(`__none__:${now - 25 * 60 * 60 * 1000}`, now)).assertTrue();
      expect(isIconMissExpired('https://cdn.example.com/lamp.png', now)).assertFalse();
    });

    it('retryableReadUriWhitelist', 0, () => {
      expect(isRetryableReadUri('/v2/homeroom/gethome_merged')).assertTrue();
      expect(isRetryableReadUri('/miotspec/prop/get')).assertTrue();
      expect(isRetryableReadUri('/miotspec/prop/set')).assertFalse();
      expect(isRetryableReadUri('/miotspec/action')).assertFalse();
      expect(isRetryableReadUri('/appgateway/miot/appsceneservice/AppSceneService/RunScene')).assertFalse();
    });

    it('customFontResolution', 0, () => {
      expect(hasCjkText('米家智能鱼缸')).assertTrue();
      expect(hasCjkText('MiHome 123')).assertFalse();
      expect(resolveAppFontFamily('吸顶灯', 'system', 'MyZh', 'MyEn')).assertEqual('');
      expect(resolveAppFontFamily('吸顶灯', 'custom', 'MyZh', 'MyEn')).assertEqual('MyZh');
      expect(resolveAppFontFamily('Lamp', 'custom', 'MyZh', 'MyEn')).assertEqual('MyEn');
    });

    it('smartHoldingHandMapping', 0, () => {
      expect(resolveHoldingHandState(1).side).assertEqual('left');
      expect(resolveHoldingHandState(1).statusText).assertEqual('左手握持');
      expect(resolveHoldingHandState(2).side).assertEqual('right');
      expect(resolveHoldingHandState(3).side).assertEqual('right');
      expect(resolveHoldingHandState(0).side).assertEqual('right');
      expect(resolveOperatingHandState(1).side).assertEqual('left');
      expect(resolveOperatingHandState(2).side).assertEqual('right');
    });

    it('widgetIndependentExpiry', 0, () => {
      const old = mergeSensorReading(undefined, { tempValue: 21, humValue: 58, tempUpdatedAt: 1, humUpdatedAt: 1 });
      const next = mergeSensorReading(old, { tempValue: 21, tempUpdatedAt: 3600001 });
      expect(formatWidgetSensorSummary(next, false, 3600001)).assertEqual('21°C');
      expect(formatWidgetSensorSummary(next, false, 7200001)).assertEqual('');
      const hum = mergeSensorReading(next, { humValue: 45, humUpdatedAt: 7200001 });
      expect(formatWidgetSensorSummary(hum, false, 7200001)).assertEqual('45%');
      expect(formatWidgetSensorSummary({ tempValue: 25 }, false)).assertEqual('');
    });

    it('widgetFishWaterTemperature', 0, () => {
      const water = widgetWaterTemperature('hfjh.fishbowl.m100');
      expect(water?.siid).assertEqual(2);
      expect(water?.piid).assertEqual(4);
      expect(widgetWaterTemperature('other.model') === null).assertTrue();
      const reading = formatWidgetSensorSummary({ tempValue: 22, tempUnit: water?.unit, tempUpdatedAt: Date.now() }, false);
      expect(resolveWidgetDeviceSub(true, '客厅', true, reading)).assertEqual('已开启 · 22°C');
      expect(resolveWidgetDeviceSub(true, '客厅', false, reading)).assertEqual('已关闭 · 22°C');
      expect(resolveWidgetDeviceSub(false, '客厅', true, reading)).assertEqual('离线 · 客厅');
      expect(formatWidgetSensorSummary({ tempValue: 22, tempUnit: water?.unit, tempUpdatedAt: Date.now() }, true)).assertEqual('71.6°F');
    });

    it('homeShowsOnlyOriginalPanelAndDoubleSwitch', 0, async () => {
      const client = new PanelFixture({
        userId: '', cUserId: '', passToken: '', ssecurity: '', serviceToken: '',
        deviceId: '', passO: '', userAgent: '', locale: 'zh_CN'
      });
      const devices = await client.getDevicesForHomes([parseXiaomiHome(JSON.parse('{"id":"1","uid":"2"}'), 'homelist', 'group_1')]);
      expect(Object.keys(snapshotDevices(devices)).sort().join(',')).assertEqual('panel,wall');
      devices['panel.s1'].homeId = 'other';
      devices['wall'].homeId = 'other';
      devices['solo.s1'] = parseXiaomiDevice(JSON.parse('{"did":"solo.s1"}'));
      expect(Object.keys(snapshotDevices(devices)).sort().join(',')).assertEqual('panel,panel.s1,solo.s1,wall,wall.s1,wall.s2');
    });

    it('widgetScopesDevicesAndKeepsIndependentOutlets', 0, () => {
      const strip = parseXiaomiDevice(JSON.parse('{"did":"p","model":"cuco.plug.cp5","home_id":"a"}'));
      const socket = parseXiaomiDevice(JSON.parse('{"did":"p.s1","home_id":"a"}'));
      const sensor = parseXiaomiDevice(JSON.parse('{"did":"t","home_id":"b"}'));
      const available = Object.values(snapshotDevices({ 'p': strip, 'p.s1': socket, 't': sensor }));
      expect(available.length).assertEqual(3);
      const list = widgetDevices(available, 'a', ['p']);
      expect(visiblePins(['old.s1', 't', 'p', 'p.s1'], list).join(',')).assertEqual('p.s1');
      expect(visiblePins(['p.s1', 'p'], widgetDevices(available, 'b', [])).length).assertEqual(0);
    });

    it('widgetDiscoversUncachedTemperatureAndHumidity', 0, () => {
      const spec = parseMIoTSpecInstance(JSON.parse('{"type":"sensor","services":[{"iid":3,"type":"environment","properties":[' +
        '{"iid":1,"type":"target-temperature","format":"float","access":["read"]},' +
        '{"iid":2,"type":"temperature","format":"float","access":["read"],"unit":"celsius"},' +
        '{"iid":3,"type":"relative-humidity","format":"uint8","access":["read"]}]}]}'));
      const targets = widgetSensorTargets('test.sensor', spec, true);
      expect(targets.temperature?.piid).assertEqual(2);
      expect(targets.humidity?.piid).assertEqual(3);
    });

    it('compactWidgetHasIndependentDeviceAndFallback', 0, () => {
      const large = ['speaker', 'sensor'];
      expect(widgetDeviceOrder(large, 'sensor', true).join(',')).assertEqual('sensor,speaker');
      expect(widgetDeviceOrder(large, 'sensor', false).join(',')).assertEqual('speaker,sensor');
      expect(widgetDeviceOrder(large, '', true)[0]).assertEqual('speaker');
      expect(widgetDeviceOrder([], 'sensor', true)[0]).assertEqual('sensor');
    });

    it('readOnlyModesUseShortChineseCommentsWhenLabelsAreMissing', 0, () => {
      const raw: Record<string, Object> = JSON.parse('{"type":"vacuum","services":[{"iid":2,"type":"vacuum","properties":[' +
        '{"iid":1,"type":"status","format":"uint8","access":["read"],"value-list":[' +
        '{"value":2,"description":"Idle","comment":"休眠"},{"value":3,"description":"Idle","comment":"等待指令"}]}]}]}');
      const spec = parseMIoTSpecInstance(raw);
      const status = buildServiceControls(spec.services[0])[0];
      expect(status.options.join(',')).assertEqual('休眠,等待指令');
      expect(status.optionValues.join(',')).assertEqual('2,3');
      const labels: Record<string, Object> = { 'service:002:property:001:valuelist:001': '待命' };
      expect(parseMIoTSpecInstance(raw, labels).services[0].properties[0].valueList[1].description).assertEqual('待命');
    });

    it('commonSensorReadingsAreVisibleAndRemainReadOnly', 0, () => {
      for (const key of ['door-state', 'presence-state', 'illumination', 'co2-density', 'pm10-density', 'power-consumption']) {
        const spec = parseMIoTSpecInstance(JSON.parse('{"type":"sensor","services":[{"iid":2,"type":"environment","properties":[' +
          '{"iid":1,"type":"' + key + '","format":"uint16","access":["read","notify"]}]}]}'));
        const control = buildServiceControls(spec.services[0])[0];
        expect(control.isCommon).assertTrue();
        expect(control.writable).assertFalse();
        expect(control.type).assertEqual(CapabilityControlType.READOUT);
      }
    });

    it('widgetPrioritizesMeasuredEnvironmentValues', 0, () => {
      const spec = parseMIoTSpecInstance(JSON.parse('{"type":"air-purifier","services":[{"iid":2,"type":"environment","properties":[' +
        '{"iid":1,"type":"target-temperature","description":"温度","format":"float","access":["read"]},' +
        '{"iid":2,"type":"temperature","unit":"kelvin","format":"float","access":["read"]},' +
        '{"iid":3,"type":"humidity","format":"uint8","access":["read","write"]},' +
        '{"iid":4,"type":"indoor_temperature","format":"float","access":["read"]},' +
        '{"iid":5,"type":"custom","description":"相对湿度","format":"uint8","access":["read"]}]}]}'));
      const targets = widgetSensorTargets('test.purifier', spec, false);
      expect(targets.temperature?.piid).assertEqual(4);
      expect(targets.humidity?.piid).assertEqual(5);
      const now = new Date(2026, 11, 24, 8, 30).getTime();
      const reading = widgetReadout({ tempValue: 0, tempUpdatedAt: now, humValue: 48, humUpdatedAt: now - 60000 }, true, now);
      expect(reading.temperature).assertEqual('32°F');
      expect(reading.humidity).assertEqual('48%');
      expect(reading.updated).assertEqual('08:30 / 08:29');
      expect(widgetReadout({ tempValue: 20, tempUpdatedAt: now - 3600000 }, false, now).updated).assertEqual('');
    });

    it('widgetSensorDisplay', 0, () => {
      expect(parseFiniteSensorNumber(24.5)).assertEqual(24.5);
      expect(parseFiniteSensorNumber('52')).assertEqual(52);
      expect(parseFiniteSensorNumber(null) === undefined).assertTrue();
      expect(parseFiniteSensorNumber('') === undefined).assertTrue();
      expect(parseFiniteSensorNumber('  ') === undefined).assertTrue();
      expect(parseFiniteSensorNumber(false) === undefined).assertTrue();
      expect(parseFiniteSensorNumber(true) === undefined).assertTrue();
      expect(parseFiniteSensorNumber(undefined) === undefined).assertTrue();

      expect(formatWidgetSensorValue(24.5, 'celsius', false, true)).assertEqual('24.5°C');
      expect(formatWidgetSensorValue(24, 'celsius', false, true)).assertEqual('24°C');
      expect(formatWidgetSensorValue(25, 'celsius', true, true)).assertEqual('77°F');
      expect(formatWidgetSensorValue(52, 'percentage', false, false)).assertEqual('52%');
      expect(formatWidgetSensorValue(23.4, '', false, true)).assertEqual('23.4°C');
      expect(formatWidgetSensorValue(48, '', false, false)).assertEqual('48%');

      const summary = formatWidgetSensorSummary(
        { tempValue: 24.5, tempUnit: 'celsius', tempUpdatedAt: Date.now(), humValue: 52, humUnit: 'percentage', humUpdatedAt: Date.now() },
        false
      );
      expect(summary).assertEqual('24.5°C · 52%');
      expect(formatWidgetSensorSummary({ tempValue: 24.5, tempUnit: 'celsius', tempUpdatedAt: Date.now() }, false)).assertEqual('24.5°C');
      expect(formatWidgetSensorSummary({ humValue: 52, humUnit: 'percentage', humUpdatedAt: Date.now() }, false)).assertEqual('52%');
      expect(formatWidgetSensorSummary(undefined, false)).assertEqual('');

      expect(resolveWidgetDeviceSub(true, '客厅', undefined, summary)).assertEqual('24.5°C · 52%');
      expect(resolveWidgetDeviceSub(true, '客厅', undefined, '')).assertEqual('客厅');
      expect(resolveWidgetDeviceSub(true, '', undefined, '')).assertEqual('在线');
      expect(resolveWidgetDeviceSub(true, '客厅', true, summary)).assertEqual('已开启 · 24.5°C · 52%');
      expect(resolveWidgetDeviceSub(true, '客厅', false, '')).assertEqual('已关闭 · 客厅');
      expect(resolveWidgetDeviceSub(false, '客厅', undefined, summary)).assertEqual('离线 · 客厅');
    });
  });
}
