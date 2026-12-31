// SPDX-License-Identifier: GPL-3.0-or-later
import { describe, expect, it } from '@ohos/hypium';
import { parseXiaomiDevice } from '../main/ets/models/XiaomiHomeModels';
import { homeSections, isAirer, isTank, validLayout } from '../main/ets/utils/HomeLayout';
import { HOME_WALLPAPERS, wallpaperSource } from '../main/ets/utils/HomeWallpaper';
import { HOME_LAYOUTS, homePhotoName, homePhotoScale, isHomePhoto, wallpaperKey } from '../main/ets/storage/HomeWallpaperStore';
import { HomeCard } from '../main/ets/utils/HomeSwitch';

export default function homeLayoutTest() {
  describe('HomeLayouts', () => {
    const tank: HomeCard = {
      key: 'a', device: parseXiaomiDevice({ 'did': 'a', 'model': 'hfjh.fishbowl.m100', 'isOnline': true })
    };
    const lamp: HomeCard = {
      key: 'b', device: parseXiaomiDevice({ 'did': 'b', 'name': '鱼缸灯', 'model': 'yeelink.light.a', 'isOnline': true })
    };
    it('existingAndInvalidSettingsStayClassic', 0, () => {
      expect(validLayout('')).assertEqual('classic');
      expect(validLayout('unknown')).assertEqual('classic');
      expect(validLayout('rooms')).assertEqual('rooms');
      expect(validLayout('scenes')).assertEqual('scenes');
      expect(homeSections([lamp, tank], false, false).regular[1].key).assertEqual('a');
    });
    it('wallpaperChoicesAreIndependentOfLayoutAndEachOther', 0, () => {
      const ids = new Set<string>();
      const settings: Record<string, string> = {};
      for (const preset of HOME_WALLPAPERS) {
        ids.add(preset.id);
        if (preset.id) expect(preset.image !== undefined).assertTrue();
      }
      expect(ids.size).assertEqual(9);
      settings[wallpaperKey('classic')] = 'garden';
      settings[wallpaperKey('rooms')] = 'mist';
      settings[wallpaperKey('scenes')] = 'aurora';
      settings[wallpaperKey('rooms')] = '';
      expect(settings[wallpaperKey('classic')]).assertEqual('garden');
      expect(settings[wallpaperKey('scenes')]).assertEqual('aurora');
      expect(wallpaperSource('', 'classic', false) === '').assertTrue();
      expect(wallpaperSource('missing', 'rooms', true) !== '').assertTrue();
      expect(wallpaperSource('file:///test.jpg', 'scenes', true) === 'file:///test.jpg').assertTrue();
    });
    it('eachPresetFollowsThemeWithoutChangingTheSelection', 0, () => {
      for (const preset of HOME_WALLPAPERS) {
        if (!preset.id) continue;
        expect(preset.night !== undefined).assertTrue();
        expect(wallpaperSource(preset.id, 'scenes', true) === preset.night).assertTrue();
        expect(wallpaperSource(preset.id, 'rooms', false) === preset.image).assertTrue();
      }
    });
    it('homePhotosAreScopedToTheirOwnLayout', 0, () => {
      for (const layout of HOME_LAYOUTS) {
        const photo = homePhotoName(layout);
        expect(isHomePhoto(layout, photo)).assertTrue();
        expect(photo.startsWith('background_image')).assertFalse();
        for (const other of HOME_LAYOUTS) {
          if (other !== layout) expect(isHomePhoto(other, photo)).assertFalse();
        }
        expect(isHomePhoto(layout, '../' + photo)).assertFalse();
        expect(isHomePhoto(layout, photo + '/other')).assertFalse();
      }
    });
    it('homePhotosShrinkWithoutUpscaling', 0, () => {
      expect(homePhotoScale('classic', 2160, 4320)).assertEqual(0.5);
      expect(homePhotoScale('scenes', 2560, 1280)).assertEqual(0.5);
      expect(homePhotoScale('rooms', 640, 360)).assertEqual(1);
    });
    it('tankToggleIsIndependentAndDoesNotDuplicate', 0, () => {
      expect(isTank(lamp.device)).assertFalse();
      expect(isTank(parseXiaomiDevice({ 'spec_type': 'urn:miot-spec-v2:device:fish-tank:0000' }))).assertTrue();
      for (const layout of ['classic', 'rooms', 'scenes']) {
        const result = homeSections([lamp, tank], true, layout === 'scenes');
        expect(result.featured.length).assertEqual(1);
        expect(result.featured[0].key).assertEqual('a');
        expect(result.regular.length).assertEqual(1);
        expect(result.regular[0].key).assertEqual('b');
        expect(homeSections([lamp, tank], false, layout === 'scenes').regular.length).assertEqual(2);
        expect(homeSections([lamp], true, layout === 'scenes').featured.length).assertEqual(0);
      }
    });
    it('changingHomeWithLargeCardEnabledLeavesNoTankPlaceholder', 0, () => {
      const devices = [tank.device, lamp.device];
      expect(devices.some(isTank)).assertTrue();
      const anotherHome = [lamp.device];
      expect(anotherHome.some(isTank)).assertFalse();
      const sections = homeSections([lamp], true, false);
      expect(sections.featured.length).assertEqual(0);
      expect(sections.regular[0].key).assertEqual(lamp.key);
      expect(homeSections([], true, true).deviceCount).assertEqual(0);
    });
    it('offlineGroupPreservesSwitchKeysAndCountsDevicesOnce', 0, () => {
      const panel = parseXiaomiDevice({ 'did': 'p', 'isOnline': false });
      const cards: HomeCard[] = [{ device: panel, key: 'p#2.1' }, lamp, { device: panel, key: 'p#3.1' }];
      const result = homeSections(cards, false, true);
      expect(result.deviceCount).assertEqual(2);
      expect(result.offlineCount).assertEqual(1);
      expect(result.offline.length).assertEqual(2);
      expect(result.offline[1].key).assertEqual('p#3.1');
      expect(result.regular[0].key).assertEqual('b');
      expect(homeSections(cards, false, false).regular.length).assertEqual(3);
    });
    it('offlineTankOnlyAppearsOnce', 0, () => {
      const card: HomeCard = { key: 't', device: parseXiaomiDevice({ 'did': 't', 'model': 'hfjh.fishbowl.m100' }) };
      const result = homeSections([card], true, true);
      expect(result.featured.length).assertEqual(1);
      expect(result.offline.length).assertEqual(0);
      expect(result.regular.length).assertEqual(0);
      expect(homeSections([card], false, true).offlineCount).assertEqual(1);
    });
    it('airerStaysInOriginalRegularOrder', 0, () => {
      const card: HomeCard = {
        key: 'airer',
        device: parseXiaomiDevice({ 'did': 'airer', 'model': 'xiaomi.airer.0002', 'isOnline': false })
      };
      expect(isAirer(card.device)).assertTrue();
      const sections = homeSections([card], false, false);
      expect(sections.regular.length).assertEqual(1);
      expect(sections.regular[0].key).assertEqual('airer');
      expect(sections.featured.length).assertEqual(0);
      expect(sections.offline.length).assertEqual(0);
      expect(sections.deviceCount).assertEqual(1);
    });
  });
}
