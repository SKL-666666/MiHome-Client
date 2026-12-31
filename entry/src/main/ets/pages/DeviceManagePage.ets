/*
 * 米家（MiHome Harmony）— 设备管理页。
 *
 * 汇总当前所选家庭/全部家庭下的设备清单，提供：
 * - 全部 / 在线 / 离线 统计与点击联动筛选
 * - 按名称、房间、型号实时搜索
 * - 轻触设备进入详情页，轻触移除图标隐藏本地记录
 *
 * Copyright (C) 2026 VitoCoooper & upstream contributors
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { gradientBlurStyle } from '../utils/NavTitleBar';
import { deviceSymbol } from '../utils/DeviceSymbol';
import { userMessage } from '../models/XiaomiErrors';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HdsNavDestination, IconStyleMode } from '@kit.UIDesignKit';
import { common } from '@kit.AbilityKit';
import { HwColor, HwRadius, HwSpace } from '../utils/DesignTokens';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  pillMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';
import { AppBackground } from '../components/AppBackground';
import { IconCircleButton } from '../components/IconCircleButton';
import { XiaomiDevice, ALL_HOMES_ID } from '../models/XiaomiHomeModels';
import { xiaomiDataService } from '../services/XiaomiDataService';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { Logger } from '../utils/Logger';
import { WidgetSyncService } from '../services/WidgetSyncService';
import { DeviceRemovalStore } from '../storage/DeviceRemovalStore';
import { DeviceOverrideStore } from '../storage/DeviceOverrideStore';
import { DeviceDetailRouteParam } from '../models/NavRouteParams';
import { Haptic } from '../utils/Haptic';
import { deviceIconService } from '../services/DeviceIconService';

@Builder
export function DeviceManageBuilder(name: string, param: Object) {
  DeviceManagePage()
}

@Component
export struct DeviceManagePage {
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
  @StorageLink('cardsFromTop') cardsFromTop: boolean = true;
  @StorageLink('backgroundImage') wallpaperImage: string = '';
  @StorageLink('wallpaperPreset') wallpaperPreset: string = '';
  @StorageLink('fontMode') fontMode: string = 'system';
  @StorageLink('fontFamilyEn') fontFamilyEn: string = 'system';
  @StorageLink('fontFamilyZh') fontFamilyZh: string = 'system';

  private appFontFamily(content: string): string {
    return resolveAppFontFamily(content, this.fontMode, this.fontFamilyZh, this.fontFamilyEn);
  }
  @StorageLink('fontWeightMode') fontWeightMode: string = 'system';
  @StorageLink('fontWeightValue') fontWeightValue: number = 400;

  private appFontWeight(): number {
    return this.fontWeightMode === 'custom' ? this.fontWeightValue : 400;
  }

  @Consume('pageInfos') pageInfos: NavPathStack;
  @StorageLink('selectedHomeId') selectedHomeId: string = '';
  @StorageLink('selectedHomeName') selectedHomeName: string = '';
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navigationBarHeight') navigationBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  private scroller: Scroller = new Scroller();
  @State devices: XiaomiDevice[] = [];
  @State hiddenDevices: XiaomiDevice[] = [];
  @State showHiddenSection: boolean = false;
  @State deviceIconUrls: Record<string, string> = {};
  @State failedIconDids: string[] = [];
  @State filterMode: 'all' | 'online' | 'offline' = 'all';
  @State searchKeyword: string = '';
  @State loading: boolean = true;
  @State errorMessage: string = '';
  @State refreshing: boolean = false;

  private hasCustomBackground(): boolean {
    return this.wallpaperImage.length > 0 || this.wallpaperPreset.length > 0;
  }

  aboutToAppear(): void {
    FeedbackLogService.setCurrentPage('设备管理页');
    this.loadDevices();
  }

  async loadDevices(forceRefresh: boolean = false): Promise<void> {
    this.loading = true;
    this.errorMessage = '';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const snapshot = await xiaomiDataService.getHomeSnapshot(context, forceRefresh);
      const deviceMap = JSON.parse(snapshot.devicesJson) as Record<string, XiaomiDevice>;
      const allDevices: XiaomiDevice[] = [];
      const dids = Object.keys(deviceMap);
      for (let i = 0; i < dids.length; i++) {
        allDevices.push(deviceMap[dids[i]]);
      }
      let visibleDevices: XiaomiDevice[] = [];
      if (this.selectedHomeId.length === 0) {
        visibleDevices = [];
      } else if (this.selectedHomeId === ALL_HOMES_ID) {
        visibleDevices = allDevices;
      } else {
        visibleDevices = allDevices.filter((device: XiaomiDevice) => device.homeId === this.selectedHomeId);
      }
      this.sortDevices(visibleDevices);
      const removedSet = new Set<string>(DeviceRemovalStore.load());
      this.devices = visibleDevices.filter((device: XiaomiDevice): boolean => !removedSet.has(device.did));
      this.hiddenDevices = visibleDevices.filter((device: XiaomiDevice): boolean => removedSet.has(device.did));
      if (this.hiddenDevices.length === 0) {
        this.showHiddenSection = false;
      }
      this.loadDeviceIcons(visibleDevices, context);
      FeedbackLogService.recordOperation(
        'PAGE',
        '设备管理页: 共 ' + this.devices.length + ' 台设备，已隐藏 ' + this.hiddenDevices.length + ' 台'
      );
    } catch (err) {
      this.errorMessage = userMessage(err as Error, '加载设备失败');
      Logger.error('device manage load failed, %{public}s', this.errorMessage);
    } finally {
      this.loading = false;
      this.refreshing = false;
    }
  }

  private sortDevices(list: XiaomiDevice[]): void {
    list.sort((a: XiaomiDevice, b: XiaomiDevice) => {
      const aKey = (a.online ? '0' : '1') + '-' + a.roomName + '-' + a.name;
      const bKey = (b.online ? '0' : '1') + '-' + b.roomName + '-' + b.name;
      return aKey.localeCompare(bKey, 'zh-CN');
    });
  }

  private handleRefresh(): void {
    this.refreshing = true;
    this.loadDevices(true);
  }

  private onlineCount(): number {
    let count = 0;
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].online) {
        count++;
      }
    }
    return count;
  }

  private displayNameOf(device: XiaomiDevice): string {
    return DeviceOverrideStore.getDisplayName(device.did, device.name);
  }

  private filteredDevices(): XiaomiDevice[] {
    const keyword = this.searchKeyword.trim().toLowerCase();
    return this.devices.filter((device: XiaomiDevice): boolean => {
      if (this.filterMode === 'online' && !device.online) {
        return false;
      }
      if (this.filterMode === 'offline' && device.online) {
        return false;
      }
      if (keyword.length === 0) {
        return true;
      }
      const name = this.displayNameOf(device).toLowerCase();
      return name.includes(keyword) ||
        device.name.toLowerCase().includes(keyword) ||
        device.roomName.toLowerCase().includes(keyword) ||
        device.model.toLowerCase().includes(keyword);
    });
  }

  private resolvedDeviceIcon(device: XiaomiDevice): string {
    if (device.icon.length > 0) {
      return device.icon;
    }
    const cached = this.deviceIconUrls[device.model];
    return cached !== undefined ? cached : '';
  }

  private loadDeviceIcons(devices: XiaomiDevice[], context: common.UIAbilityContext): void {
    const nextUrls: Record<string, string> = {};
    const existingKeys = Object.keys(this.deviceIconUrls);
    for (let i = 0; i < existingKeys.length; i++) {
      nextUrls[existingKeys[i]] = this.deviceIconUrls[existingKeys[i]];
    }
    const toFetch: string[] = [];
    const seen = new Set<string>();
    let changed = false;
    for (let i = 0; i < devices.length; i++) {
      const device = devices[i];
      if (device.icon.length > 0 || device.model.length === 0 || seen.has(device.model)) {
        continue;
      }
      seen.add(device.model);
      const cached = deviceIconService.getCachedIconUrl(device.model, context);
      if (cached.length > 0) {
        if (nextUrls[device.model] !== cached) {
          nextUrls[device.model] = cached;
          changed = true;
        }
      } else if (!deviceIconService.hasCacheEntry(device.model, context)) {
        toFetch.push(device.model);
      }
    }
    if (changed) {
      this.deviceIconUrls = nextUrls;
    }
    if (toFetch.length === 0) {
      return;
    }
    Promise.all(toFetch.map(async (model: string): Promise<[string, string]> => {
      const url = await deviceIconService.resolveIconUrl(model, context);
      return [model, url];
    })).then((resolved: [string, string][]) => {
      const updated: Record<string, string> = {};
      const keys = Object.keys(this.deviceIconUrls);
      for (let i = 0; i < keys.length; i++) {
        updated[keys[i]] = this.deviceIconUrls[keys[i]];
      }
      let batchChanged = false;
      for (let i = 0; i < resolved.length; i++) {
        const model = resolved[i][0];
        const url = resolved[i][1];
        if (url.length > 0 && updated[model] !== url) {
          updated[model] = url;
          batchChanged = true;
        }
      }
      if (batchChanged) {
        this.deviceIconUrls = updated;
      }
    }).catch(() => {
    });
  }

  private roomLabel(device: XiaomiDevice): string {
    return device.roomName.length > 0 ? device.roomName : '未分配房间';
  }

  @Builder
  metricSegment(mode: 'all' | 'online' | 'offline', label: string, value: string, accent: ResourceColor) {
    Column({ space: 4 }) {
      Text(value)
        .fontFamily(this.appFontFamily(value))
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.filterMode === mode ? accent : HwColor.textPrimary)
      Row({ space: 4 }) {
        if (mode !== 'all') {
          Circle()
            .width(6)
            .height(6)
            .fill(accent)
        }
        Text(label)
          .fontFamily(this.appFontFamily(label))
          .fontSize(12)
          .fontWeight(this.filterMode === mode ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.filterMode === mode ? HwColor.textPrimary : HwColor.textSecondary)
      }
      .alignItems(VerticalAlign.Center)
    }
    .layoutWeight(1)
    .padding({ top: 10, bottom: 10 })
    .borderRadius(14)
    .backgroundColor(this.filterMode === mode
      ? (this.isDarkMode ? '#2B3A4A' : '#CCFFFFFF')
      : Color.Transparent)
    .shadow(this.filterMode === mode
      ? { radius: 8, color: this.isDarkMode ? '#33000000' : '#12000000', offsetX: 0, offsetY: 2 }
      : { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 })
    .animation({ duration: 160, curve: Curve.EaseOut })
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      Haptic.soft();
      this.filterMode = mode;
    })
  }

  @Builder
  deviceRow(device: XiaomiDevice) {
    Row({ space: 12 }) {
      // 直接呈现真实设备图或透明底矢量图标，去掉多余的套娃底框
      Stack({ alignContent: Alignment.Center }) {
        if (this.resolvedDeviceIcon(device).length > 0 && !this.failedIconDids.includes(device.did)) {
          Image(this.resolvedDeviceIcon(device))
            .width(44)
            .height(44)
            .objectFit(ImageFit.Contain)
            .opacity(device.online ? 1 : 0.45)
            .onError(() => {
              if (!this.failedIconDids.includes(device.did)) {
                this.failedIconDids = this.failedIconDids.concat([device.did]);
              }
            })
        } else {
          Image(deviceSymbol(device.model, device.name))
            .width(40)
            .height(40)
            .objectFit(ImageFit.Contain)
            .opacity(device.online ? 0.96 : 0.45)
        }
      }
      .width(44)
      .height(44)

      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(this.displayNameOf(device))
            .fontFamily(this.appFontFamily(this.displayNameOf(device)))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(device.online ? HwColor.textPrimary : HwColor.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Row({ space: 4 }) {
            Circle()
              .width(6)
              .height(6)
              .fill(device.online ? '#10B981' : '#F59E0B')
            Text(device.online ? '在线' : '离线')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(device.online
                ? (this.isDarkMode ? '#34D399' : '#059669')
                : (this.isDarkMode ? '#FBBF24' : '#D97706'))
          }
          .padding({ left: 7, right: 8, top: 2, bottom: 2 })
          .borderRadius(10)
          .backgroundColor(device.online
            ? (this.isDarkMode ? '#2410B981' : '#1810B981')
            : (this.isDarkMode ? '#24F59E0B' : '#1AF59E0B'))
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(this.roomLabel(device) + (device.model.length > 0 ? ` · ${device.model}` : ''))
          .fontFamily(this.appFontFamily(this.roomLabel(device)))
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // 克制的图标移除按钮，取代满屏刺眼的红色大块「删除」按钮
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.trash'))
          .fontSize(16)
          .fontColor([this.isDarkMode ? '#FCA5A5' : '#DC2626'])
      }
      .width(34)
      .height(34)
      .borderRadius(17)
      .backgroundColor(this.isDarkMode ? '#24EF4444' : '#14EF4444')
      .accessibilityText('隐藏设备 ' + this.displayNameOf(device))
      .onClick(() => {
        Haptic.soft();
        this.confirmDeleteDevice(device);
      })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .borderRadius(HwRadius.card)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, true))
    .clip(true)
    .onClick(() => {
      Haptic.soft();
      this.pageInfos.pushPathByName('deviceDetail', new DeviceDetailRouteParam(device.did));
    })
  }

  private visibilityChanged(): void {
    AppStorage.setOrCreate('deviceVisibilityVersion', (AppStorage.get<number>('deviceVisibilityVersion') ?? 0) + 1);
    WidgetSyncService.refreshAllWidgets(this.getUIContext().getHostContext() as common.UIAbilityContext);
  }

  confirmDeleteDevice(device: XiaomiDevice): void {
    const name = this.displayNameOf(device);
    this.getUIContext().showAlertDialog({
      title: '隐藏设备',
      message: `确定在米家中隐藏「${name}」吗？\n不会解绑米家账号，可随时在下方「已隐藏设备」中恢复。`,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '隐藏',
        fontColor: HwColor.danger,
        action: (): void => {
          DeviceRemovalStore.remove(device.did);
          this.visibilityChanged();
          this.devices = this.devices.filter((item: XiaomiDevice): boolean => item.did !== device.did);
          const nextHidden = this.hiddenDevices.concat([device]);
          this.sortDevices(nextHidden);
          this.hiddenDevices = nextHidden;
          this.getUIContext().getPromptAction().showToast({ message: `已隐藏「${name}」，可在底部恢复` });
          FeedbackLogService.recordOperation('UI', '设备管理: 隐藏设备 did=' + device.did);
        }
      }
    });
  }

  private restoreDevice(device: XiaomiDevice): void {
    const name = this.displayNameOf(device);
    DeviceRemovalStore.restore([device.did]);
    this.visibilityChanged();
    this.hiddenDevices = this.hiddenDevices.filter((item: XiaomiDevice): boolean => item.did !== device.did);
    const nextActive = this.devices.concat([device]);
    this.sortDevices(nextActive);
    this.devices = nextActive;
    if (this.hiddenDevices.length === 0) {
      this.showHiddenSection = false;
    }
    this.getUIContext().getPromptAction().showToast({ message: `已恢复「${name}」` });
    FeedbackLogService.recordOperation('UI', '设备管理: 恢复设备 did=' + device.did);
  }

  private confirmRestoreAll(): void {
    const count = this.hiddenDevices.length;
    if (count === 0) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '恢复全部已隐藏设备',
      message: `确定恢复当前列表中的 ${count} 台已隐藏设备吗？`,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '全部恢复',
        fontColor: HwColor.primary,
        action: (): void => {
          DeviceRemovalStore.restore(this.hiddenDevices.map((device: XiaomiDevice) => device.did));
          this.visibilityChanged();
          const nextActive = this.devices.concat(this.hiddenDevices);
          this.sortDevices(nextActive);
          this.devices = nextActive;
          this.hiddenDevices = [];
          this.showHiddenSection = false;
          this.getUIContext().getPromptAction().showToast({ message: `已恢复 ${count} 台设备` });
          FeedbackLogService.recordOperation('UI', '设备管理: 全部恢复 ' + count + ' 台设备');
        }
      }
    });
  }

  @Builder
  hiddenDeviceRow(device: XiaomiDevice) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.resolvedDeviceIcon(device).length > 0 && !this.failedIconDids.includes(device.did)) {
          Image(this.resolvedDeviceIcon(device))
            .width(38)
            .height(38)
            .objectFit(ImageFit.Contain)
            .opacity(0.65)
            .onError(() => {
              if (!this.failedIconDids.includes(device.did)) {
                this.failedIconDids = this.failedIconDids.concat([device.did]);
              }
            })
        } else {
          Image(deviceSymbol(device.model, device.name))
            .width(34)
            .height(34)
            .objectFit(ImageFit.Contain)
            .opacity(0.65)
        }
      }
      .width(38)
      .height(38)

      Column({ space: 3 }) {
        Text(this.displayNameOf(device))
          .fontFamily(this.appFontFamily(this.displayNameOf(device)))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.roomLabel(device) + (device.model.length > 0 ? ` · ${device.model}` : ''))
          .fontFamily(this.appFontFamily(this.roomLabel(device)))
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text('恢复')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(HwColor.primary)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .borderRadius(14)
        .backgroundColor(this.isDarkMode ? '#280A59F7' : '#180A59F7')
        .onClick(() => {
          Haptic.soft();
          this.restoreDevice(device);
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius(16)
    .backgroundColor(this.isDarkMode ? '#14FFFFFF' : '#40FFFFFF')
  }

  @Builder
  hiddenDevicesSection() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.eye_slash'))
          .fontSize(16)
          .fontColor([HwColor.textSecondary])
        Text(`已隐藏设备（${this.hiddenDevices.length}）`)
          .fontFamily(this.appFontFamily('已隐藏设备'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
          .layoutWeight(1)
        if (this.showHiddenSection) {
          Text('全部恢复')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(HwColor.primary)
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .borderRadius(12)
            .backgroundColor(this.isDarkMode ? '#240A59F7' : '#140A59F7')
            .onClick(() => {
              Haptic.soft();
              this.confirmRestoreAll();
            })
        }
        SymbolGlyph(this.showHiddenSection ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
          .fontSize(14)
          .fontColor([HwColor.textSecondary])
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        Haptic.soft();
        this.showHiddenSection = !this.showHiddenSection;
      })

      if (this.showHiddenSection) {
        Column({ space: 8 }) {
          ForEach(this.hiddenDevices, (device: XiaomiDevice) => {
            this.hiddenDeviceRow(device)
          }, (device: XiaomiDevice) => `hidden_${device.did}`)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .borderRadius(HwRadius.card)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .clip(true)
    .margin({ top: 4 })
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.TopStart }) {
        AppBackground()

        Refresh({ refreshing: $$this.refreshing }) {
          Scroll(this.scroller) {
            Column({ space: 12 }) {
              Blank().height(56 + this.statusBarHeight)

              if (this.loading) {
                Row({ space: 8 }) {
                  LoadingProgress().width(18).height(18).color(HwColor.primary)
                  Text('加载设备清单…')
                    .fontFamily(this.appFontFamily('加载设备清单…'))
                    .fontSize(14)
                    .fontColor(HwColor.textSecondary)
                }
                .padding({ top: 48, bottom: 48 })
              } else if (this.errorMessage.length > 0) {
                Text(this.errorMessage)
                  .fontFamily(this.appFontFamily(this.errorMessage))
                  .fontSize(14)
                  .fontColor(HwColor.danger)
                  .padding({ top: 24, bottom: 24 })
              } else {
                // 可点击筛选的三栏统计胶囊卡
                Row({ space: 6 }) {
                  this.metricSegment('all', '全部', `${this.devices.length}`, HwColor.primary)
                  this.metricSegment('online', '在线', `${this.onlineCount()}`, this.isDarkMode ? '#34D399' : '#059669')
                  this.metricSegment('offline', '离线', `${this.devices.length - this.onlineCount()}`, this.isDarkMode ? '#FBBF24' : '#D97706')
                }
                .width('100%')
                .padding(5)
                .borderRadius(HwRadius.card)
                .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)

                Search({ value: this.searchKeyword, placeholder: '搜索设备名称、房间或型号' })
                  .width('100%')
                  .height(48)
                  .textFont({ size: 14 })
                  .placeholderFont({ size: 14 })
                  .fontColor(HwColor.textPrimary)
                  .placeholderColor(HwColor.textSecondary)
                  .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                  .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                  .border({
                    width: cardGlassBorderWidth(this.glassCardEnabled),
                    color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                  })
                  .borderRadius(24)
                  .clip(true)
                  .attributeModifier(pillMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode))
                  .onChange((value: string) => {
                    this.searchKeyword = value;
                  })

                if (this.filteredDevices().length === 0) {
                  Column({ space: 8 }) {
                    SymbolGlyph($r('sys.symbol.square_grid_2x2')).fontSize(34).opacity(0.6).fontColor([HwColor.primary])
                    Text(this.devices.length === 0
                      ? (this.selectedHomeId === ALL_HOMES_ID ? '没有设备' : '当前家庭没有设备')
                      : '没有匹配的设备')
                      .fontSize(14)
                      .fontColor(HwColor.textSecondary)
                  }
                  .width('100%')
                  .padding({ top: 44, bottom: 44 })
                } else {
                  Column({ space: 10 }) {
                    ForEach(this.filteredDevices(), (device: XiaomiDevice) => {
                      this.deviceRow(device)
                    }, (device: XiaomiDevice) => `${device.did}_${device.online}_${device.roomName}`)
                  }
                  .width('100%')
                }
                if (this.hiddenDevices.length > 0) {
                  this.hiddenDevicesSection()
                }
              }

              Blank().height(this.navigationBarHeight + 28)
            }
            .width('100%')
            .padding({ left: HwSpace.lg, right: HwSpace.lg, top: 8 })
          }
          .width('100%')
          .height('100%')
          .align(this.cardsFromTop ? Alignment.Top : Alignment.Center)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
        .width('100%')
        .height('100%')
        .onRefreshing(() => {
          this.handleRefresh();
        })

        // 通透顶栏（修复浅色模式下白色标题隐形的问题）
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .hideTitleBar(false)
    .hideBackButton(false)
    .hideToolBar(true, true)
    .titleBar({
      avoidLayoutSafeArea: true,
      style: gradientBlurStyle(this.isDarkMode),
      content: {
        title: {
          mainTitle: '设备管理',
          subTitle: this.selectedHomeName.length > 0 ? this.selectedHomeName : undefined
        },
        menu: {
          value: [{
            content: {
              label: '刷新',
              icon: $r('sys.symbol.arrow_counterclockwise'),
              isEnabled: true,
              action: () => {
                this.handleRefresh();
              }
            }
          }]
        },
        backIcon: {
          label: '返回',
          icon: $r('sys.symbol.chevron_backward'),
          type: IconStyleMode.NORMAL,
          isEnabled: true,
          action: () => {
            this.pageInfos.pop();
          }
        }
      }
    })
    .bindToScrollable([this.scroller])
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .keyboardShortcut(FunctionKey.ESC, [], () => {
      this.pageInfos.pop();
    })
  }
}
