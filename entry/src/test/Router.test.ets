// SPDX-License-Identifier: GPL-3.0-or-later
import { describe, expect, it } from '@ohos/hypium';
import { parseMIoTSpecInstance } from '../main/ets/models/MIotSpecModels';
import { isRouterDevice, parseXiaomiDevice } from '../main/ets/models/XiaomiHomeModels';
import { DevicePropertyResult } from '../main/ets/controllers/DeviceTransport';
import { routerMetrics, routerStatus } from '../main/ets/utils/RouterStatus';
import { miWifiData, MiWifiReply } from '../main/ets/lan/MiWifiData';
import { widgetParams, widgetTab } from '../main/ets/utils/WidgetAction';
import { specs } from './compat/Specs';

function reply(json: string): MiWifiReply {
  return JSON.parse(json) as MiWifiReply;
}

export default function routerTest() {
  describe('RouterAndCards', () => {
    it('identifyByTypeNotName', 0, () => {
      expect(isRouterDevice(parseXiaomiDevice(reply('{"model":"chuangmi.plug.hmi208","name":"路由器插座"}')))).assertFalse();
      expect(isRouterDevice(parseXiaomiDevice(reply('{"did":"miwifi.123"}')))).assertTrue();
      expect(isRouterDevice(parseXiaomiDevice(reply('{"model":"xiaomi.router.rn09","name":"客厅"}')))).assertTrue();
    });
    for (const model of ['xiaomi.router.rd03v2', 'xiaomi.router.rn09', 'xiaomi.router.rp09']) {
      it('status_' + model.split('.')[2], 0, () => {
        const spec = parseMIoTSpecInstance(reply(specs[model]));
        const metrics = routerMetrics(spec, 'r');
        expect(metrics.length).assertEqual(3);
        const results: DevicePropertyResult[] = [
          { did: 'other', siid: 2, piid: 1, value: 99 },
          { did: 'r', siid: 2, piid: 3, value: '0' },
          { did: 'r', siid: 2, piid: 2, value: -1 },
          { did: 'r', siid: 2, piid: 1, value: 1536 }
        ];
        const status = routerStatus(metrics, results);
        expect(status.down).assertEqual(model.endsWith('rp09') ? '1.5MB/s' : '1536');
        expect(status.count).assertEqual(0);
        expect(status.up === undefined).assertTrue();
        expect(routerStatus(metrics, []).count === undefined).assertTrue();
      });
    }
    it('localUsageAndPermission', 0, () => {
      const status = reply('{"wan":{"download":"2048","upspeed":0},"dev":[{"mac":"02:00:00:00:00:0a","downspeed":"1024"}]}');
      const list = reply('{"mac":"02:00:00:00:00:01","list":[' +
        '{"mac":"02:00:00:00:00:01","online":1,"authority":{"wan":1}},' +
        '{"mac":"02:00:00:00:00:0A","isap":0,"online":1,"authority":{"wan":1}},' +
        '{"mac":"02:00:00:00:00:0B","isap":0,"online":0,"authority":{"wan":0}},' +
        '{"mac":"02:00:00:00:00:0C","isap":1,"online":1,"authority":{"wan":1}},' +
        '{"mac":"bad","isap":0,"online":1,"authority":{"wan":1}}]}');
      const data = miWifiData(status, list, {}, {}, {}, {});
      expect(data.traffic).assertEqual('↓ 2KB');
      expect(data.status.up).assertEqual('0B/s');
      expect(data.clients!.length).assertEqual(4);
      expect(data.clients![0].speed).assertEqual('↓ 1KB/s');
      expect(data.clients![0].allowed).assertTrue();
      expect(data.clients![1].allowed).assertFalse();
      expect(data.clients![2].allowed === undefined).assertTrue();
      expect(data.clients![3].allowed === undefined).assertTrue();
    });
    it('localCapabilities', 0, () => {
      const wifi = reply('{"info":[{"ifname":"wl1","status":"1","ssid":"test","password":"discard"}]}');
      const guest = reply('{"info":[{"ifname":"wl1","status":"1"},{"ifname":"wl14","status":0,"encryption":"none"}]}');
      const graph = reply('{"graph":{"name":"a","leafs":[{"name":"b","leafs":[{"hardware":"c"}]}]}}');
      const data = miWifiData({}, {}, wifi, guest, reply('{"status":0}'), graph);
      expect(data.led).assertFalse();
      expect(data.mesh!.length).assertEqual(3);
      expect(data.radios.length).assertEqual(2);
      expect(data.radios[1].guest).assertTrue();
      expect(data.radios[1].open).assertTrue();
      expect(data.radios[1].on).assertFalse();
      expect(JSON.stringify(data).includes('discard')).assertFalse();
      expect(data.clients === undefined).assertTrue();
      expect(data.status.count === undefined).assertTrue();
    });
    it('widgetRoutesAndEvents', 0, () => {
      expect(widgetTab(widgetParams(reply('{"message":"open_home"}')))).assertEqual(0);
      expect(widgetTab(widgetParams(reply('{"params":{"message":"open_smart"}}')))).assertEqual(1);
      expect(widgetTab(widgetParams(reply('{"openTab":0}')))).assertEqual(0);
      expect(widgetTab(widgetParams(reply('{"openTab":9}')))).assertEqual(-1);
      const nested: Record<string, Object> = { 'params': '{"deviceDid":"r","message":"open_device"}' };
      expect(widgetParams(nested)['deviceDid']).assertEqual('r');
      expect(widgetParams(reply('{"params":{"action":"toggle","deviceDid":"lamp"}}'))['action']).assertEqual('toggle');
    });
  });
}
