// 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
// SPDX-License-Identifier: GPL-3.0-or-later
import { describe, expect, it } from '@ohos/hypium';
import { parseMIoTSpecInstance } from '../../main/ets/models/MIotSpecModels';
import { parseXiaomiDevice } from '../../main/ets/models/XiaomiHomeModels';
import { buildServiceActions, buildServiceControls, findPrimaryPower, resolveServiceDisplayNames }
  from '../../main/ets/components/CapabilityRenderer';
import { isEnvironmentSensorDevice, widgetSensorTargets } from '../../main/ets/utils/WidgetSensorUtils';
import { DeviceController } from '../../main/ets/controllers/DeviceController';
import { DeviceEventBus, DeviceEvent } from '../../main/ets/events/DeviceEventBus';
import { DevicePropertyParam, DevicePropertyResult, SelectableDeviceTransport } from '../../main/ets/controllers/DeviceTransport';
import { homeCardName, homeCards, reportedKey, selectedChannels, switchChannels, switchTarget, toggleHomeSwitch }
  from '../../main/ets/utils/HomeSwitch';
import { specs } from './Specs';
import { expected } from './Expected';

interface RawProperty {
  iid: number;
  access?: string[];
}

interface RawAction {
  iid: number;
  in?: number[];
}

interface RawService {
  iid: number;
  properties?: RawProperty[];
  actions?: RawAction[];
}

function address(siid?: number, piid?: number): string {
  return siid === undefined ? '-' : `${siid}.${piid}`;
}

function checkModel(model: string): void {
  const raw = JSON.parse(specs[model]) as Record<string, Object>;
  const services = raw['services'] as RawService[];
  const spec = parseMIoTSpecInstance(raw);
  expect(spec.urn).assertEqual(raw['type']);
  expect(spec.name).assertEqual(spec.urn.split(':')[3]);
  expect(spec.services.length).assertEqual(services.length);
  expect(switchChannels(spec).map(channel => channel.id).join(',')).assertEqual(splitModels[model] ?? '');
  const names = resolveServiceDisplayNames(spec.services);
  const controls: string[] = [];
  const actions: string[] = [];
  const powers: string[] = [];
  const readings: string[] = [];
  for (const service of spec.services) {
    const source = services.find(item => item.iid === service.iid)!;
    for (const control of buildServiceControls(service, names, model)) {
      expect(control.siid).assertEqual(source.iid);
      const property = source.properties!.find(item => item.iid === control.piid)!;
      const access = property.access ?? [];
      expect(control.readable).assertEqual(access.includes('read'));
      expect(control.writable).assertEqual(access.includes('write'));
      expect(control.readable || control.writable).assertTrue();
      const key = address(control.siid, control.piid);
      controls.push(key + ':' + control.type);
      if (control.isPower) {
        expect(control.writable).assertTrue();
        powers.push(key);
      }
      if (control.readable && !control.writable) readings.push(key);
    }
    for (const action of buildServiceActions(service, names)) {
      expect(action.siid).assertEqual(source.iid);
      const input = source.actions!.find(item => item.iid === action.aiid)!.in ?? [];
      expect(action.argumentPiids.join(',')).assertEqual(input.join(','));
      expect(action.arguments.map(arg => arg.piid).join(',')).assertEqual(input.join(','));
      actions.push(address(action.siid, action.aiid));
    }
  }
  if (model === 'lumi.remote.b286opcn01') {
    expect(spec.services.map(service => service.events.length).join(',')).assertEqual('0,4,3');
  } else {
    expect(controls.length + actions.length > 0).assertTrue();
  }
  const power = findPrimaryPower(spec);
  const device = parseXiaomiDevice({ 'model': model } as Record<string, Object>);
  const targets = widgetSensorTargets(model, spec, isEnvironmentSensorDevice(device) || !power);
  const temp = address(targets.temperature?.siid, targets.temperature?.piid);
  const humidity = address(targets.humidity?.siid, targets.humidity?.piid);
  if (temp !== '-') expect(readings.includes(temp)).assertTrue();
  if (humidity !== '-') expect(readings.includes(humidity)).assertTrue();
  const actual = [controls.join(',') || '-', actions.join(',') || '-', address(power?.siid, power?.piid),
    temp, humidity, powers.join(',') || '-'].join('|');
  expect(actual).assertEqual(expected[model]);
}

const splitModels: Record<string, string> = {
  'chuangmi.switch.725c02': '2.1,3.1,4.1',
  'opple.switch.00101e': '11.1,12.1,13.1',
  'viomi.switch.nm2': '2.1,3.1',
  'xiaomi.controller.86v1': '10.1,11.1,12.1',
  'xiaomi.controller.oh10p': '10.1,11.1,12.1',
  'xiaomi.controller.oh4w': '14.1,15.1,16.1',
  'xiaomi.switch.w3': '2.1,3.1,4.1',
  'xiaomi.switch.w3b': '2.1,3.1,4.1',
  'yeelink.controller.v2': '2.1,3.1',
  'yeelink.switch.sw32': '2.1,3.1,4.1',
  'zimi.switch.dhkg05': '2.1,3.1,4.1'
};

class PanelTransport implements SelectableDeviceTransport {
  readonly kind: string = 'panel';
  values: Map<string, Object> = new Map();
  writes: string[] = [];

  async isAvailable(): Promise<boolean> { return true; }
  async getProperty(did: string, siid: number, piid: number): Promise<Object> {
    return this.values.get(`${did}:${siid}.${piid}`) ?? false;
  }
  async getProperties(did: string, params: DevicePropertyParam[]): Promise<DevicePropertyResult[]> {
    throw new Error('按键回读只应读取当前通道');
  }
  async setProperty(did: string, siid: number, piid: number, value: Object): Promise<Object> {
    const key = `${did}:${siid}.${piid}`;
    this.writes.push(key);
    this.values.set(key, value);
    return { 'code': 0 } as Record<string, Object>;
  }
  async callAction(did: string, siid: number, aiid: number, inList: Object[]): Promise<Record<string, Object>> {
    throw new Error('开关不应执行动作');
  }
}

async function checkSplit(model: string): Promise<void> {
  const spec = parseMIoTSpecInstance(JSON.parse(specs[model]) as Record<string, Object>);
  const device = parseXiaomiDevice({ 'did': 'panel', 'model': model, 'name': '面板' } as Record<string, Object>);
  const channels = switchChannels(spec);
  const ids = splitModels[model].split(',');
  const cards = homeCards(device, channels);
  expect(cards.length).assertEqual(ids.length);
  expect(new Set<string>(channels.map(item => item.label)).size).assertEqual(ids.length);
  const primary = channels[0];
  const names: Record<string, string> = {};
  expect(homeCardName(cards[0], names)).assertEqual(primary.label + ' · 面板');
  names[cards[0].key] = '吊灯';
  names[device.did] = '客厅';
  expect(homeCardName(cards[0], names)).assertEqual('吊灯');
  expect(homeCardName(cards[1], names)).assertEqual(channels[1].label + ' · 客厅');
  names[cards[1].key] = '壁灯';
  const other = parseXiaomiDevice({ 'did': 'other', 'model': model, 'name': '卧室' } as Record<string, Object>);
  expect(homeCardName(homeCards(other, channels)[0], names)).assertEqual(primary.label + ' · 卧室');
  const bus = new DeviceEventBus();
  const reports: string[] = [];
  bus.subscribe('property_changed', (event: DeviceEvent) => {
    reports.push(reportedKey(event.payload as DevicePropertyResult, channels, primary) ?? '-');
  });
  const transport = new PanelTransport();
  const controller = new DeviceController(transport, bus);
  for (let i = 0; i < cards.length; i++) {
    const target = switchTarget(cards[i], primary)!;
    expect(await toggleHomeSwitch(controller, target, false)).assertTrue();
    expect(transport.writes[i]).assertEqual('panel:' + ids[i]);
    expect(reports[i]).assertEqual(cards[i].key);
    expect(cards[i].key).assertEqual('panel#' + ids[i]);
  }
  const visible = selectedChannels(spec, ids.slice(1).concat(['99.99']));
  expect(selectedChannels(spec, ids.slice().reverse()).map(item => item.id).join(',')).assertEqual(splitModels[model]);
  const remaining = homeCards(device, visible);
  expect(remaining.length).assertEqual(ids.length - 1);
  expect(homeCardName(remaining[0], names)).assertEqual('壁灯');
  expect(reportedKey(switchTarget(cards[0], primary)!, visible, primary) === undefined).assertTrue();
  expect(await toggleHomeSwitch(controller, switchTarget(remaining[0], primary)!, true)).assertFalse();
  expect(transport.writes.length).assertEqual(ids.length + 1);
  expect(transport.writes[ids.length]).assertEqual('panel:' + ids[1]);
  for (let i = 0; i < ids.length; i++) {
    expect(transport.values.get('panel:' + ids[i])).assertEqual(i !== 1);
  }
  const pending = homeCards(device, []);
  expect(switchTarget(pending[0], primary) === undefined).assertTrue();
  const merged = homeCards(device);
  expect(merged.length).assertEqual(1);
  expect(merged[0].key).assertEqual('panel');
  expect(homeCardName(merged[0], names)).assertEqual('客厅');
  expect(switchTarget(merged[0], primary)!.siid).assertEqual(primary.siid);
  const splitAgain = homeCards(device, selectedChannels(spec, ids));
  expect(homeCardName(splitAgain[0], names)).assertEqual('吊灯');
  names[cards[0].key] = '';
  expect(homeCardName(splitAgain[0], names)).assertEqual(primary.label + ' · 客厅');
  expect(homeCardName(splitAgain[1], names)).assertEqual('壁灯');
  expect(homeCardName(merged[0], names)).assertEqual('客厅');
}

export default function deviceCompatibility() {
  describe('MIoTCompatibility', () => {
    it('modelCoverage', 0, () => {
      expect(Object.keys(specs).sort().join(',')).assertEqual(Object.keys(expected).sort().join(','));
      expect(Object.keys(specs).length >= 299).assertTrue();
      const categories = new Set<string>();
      for (const model of Object.keys(specs)) {
        const raw = JSON.parse(specs[model]) as Record<string, string>;
        categories.add(raw['type'].split(':')[3]);
      }
      expect(categories.size >= 60).assertTrue();
    });
    for (const model of Object.keys(splitModels)) {
      it('split_' + model.replace(/\./g, '_'), 0, async () => {
        await checkSplit(model);
      });
    }
    for (const model of Object.keys(specs)) {
      it(model.replace(/\./g, '_'), 0, () => {
        checkModel(model);
      });
    }
  });
}
