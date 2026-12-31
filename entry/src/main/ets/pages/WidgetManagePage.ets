/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import {
  HwColor,
  HwRadius,
  HwSpace,
  MijiaOverviewCard,
  MijiaOverviewCardText
} from '../utils/DesignTokens';
import { AppBackground } from '../components/AppBackground';
import { IconCircleButton } from '../components/IconCircleButton';
import { AppSettingsStore } from '../storage/AppSettingsStore';
import { DeviceRemovalStore } from '../storage/DeviceRemovalStore';
import { DeviceOverrideStore } from '../storage/DeviceOverrideStore';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { xiaomiDataService } from '../services/XiaomiDataService';
import {
  CachedWidgetScene,
  widgetPinKey,
  WIDGET_PINNED_SCENES_KEY,
  WidgetSyncService
} from '../services/WidgetSyncService';
import { widgetDevices, visiblePins } from '../utils/WidgetSensorUtils';
import { XiaomiHome, XiaomiDevice } from '../models/XiaomiHomeModels';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { Haptic } from '../utils/Haptic';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

@Entry
@Component
struct WidgetManagePage {
  private scroller: Scroller = new Scroller();
  @StorageLink('fontMode') fontMode: string = 'system';
  @StorageLink('fontFamilyEn') fontFamilyEn: string = 'system';
  @StorageLink('fontFamilyZh') fontFamilyZh: string = 'system';
  @StorageLink('fontWeightMode') fontWeightMode: string = 'system';
  @StorageLink('fontWeightValue') fontWeightValue: number = 400;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navigationBarHeight') navigationBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;

  @State devices: XiaomiDevice[] = [];
  @State scenes: CachedWidgetScene[] = [];
  @State editingCompact: boolean = true;
  @State formIds: string[] = [];
  @State selectedForm: string = '';
  @State devicePins: Record<string, string[]> = {};
  @State pinnedScenes: string[] = [];
  @State nameOverrides: Record<string, string> = {};
  @State sensorSummaries: Record<string, string> = {};
  @State loading: boolean = true;

  private appFontFamily(content: string): string {
    return resolveAppFontFamily(content, this.fontMode, this.fontFamilyZh, this.fontFamilyEn);
  }

  private appFontWeight(): number {
    return this.fontWeightMode === 'custom' ? this.fontWeightValue : 400;
  }

  aboutToAppear(): void {
    FeedbackLogService.setCurrentPage('桌面卡片与小艺指令');
    this.pinnedScenes = AppSettingsStore.getStringArray(WIDGET_PINNED_SCENES_KEY, []);
    this.nameOverrides = DeviceOverrideStore.loadNameOverrides();
    this.loadChoices();
  }

  private async loadChoices(): Promise<void> {
    this.loading = true;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.scenes = WidgetSyncService.loadCachedManualScenes(context);
    this.sensorSummaries = WidgetSyncService.getCachedSensorSummaries(context);
    try {
      await WidgetSyncService.syncPublishedForms(context);
      const snapshot = await xiaomiDataService.getHomeSnapshot(context, false);
      const map = JSON.parse(snapshot.devicesJson || '{}') as Record<string, XiaomiDevice>;
      const homes = JSON.parse(snapshot.homesJson || '[]') as XiaomiHome[];
      const homeId = AppSettingsStore.getString('selectedHomeId', '') || homes[0]?.homeId || '';
      const list = widgetDevices(Object.values(map), homeId, DeviceRemovalStore.load());
      list.sort((a: XiaomiDevice, b: XiaomiDevice): number => {
        if (a.online !== b.online) {
          return a.online ? -1 : 1;
        }
        return this.deviceName(a).localeCompare(this.deviceName(b));
      });
      this.devices = list;
      this.selectSize(this.editingCompact);
    } catch (_err) {
      this.devices = [];
    } finally {
      this.loading = false;
    }
  }

  private selectSize(compact: boolean): void {
    const context = this.getUIContext().getHostContext() as common.Context;
    const ids = WidgetSyncService.deviceFormIds(context, compact);
    const pins: Record<string, string[]> = {};
    for (const id of ids.length ? ids : ['']) {
      pins[id] = visiblePins(WidgetSyncService.devicePins(context, id, compact), this.devices);
    }
    this.devicePins = pins;
    this.formIds = ids;
    this.selectedForm = ids[0] ?? '';
    this.editingCompact = compact;
  }

  private formLabel(id: string, index: number): string {
    const names = this.devices.filter((device: XiaomiDevice) => this.devicePins[id]?.includes(device.did))
      .map((device: XiaomiDevice) => this.deviceName(device));
    return `卡片 ${index + 1} · ${names.join('、') || '自动推荐'}`;
  }

  private deviceStatusText(device: XiaomiDevice): string {
    if (!device.online) {
      return '离线';
    }
    const summary = this.sensorSummaries[device.did] ?? '';
    return summary.length > 0 ? `在线 · ${summary}` : '在线';
  }

  private deviceName(device: XiaomiDevice): string {
    const custom = this.nameOverrides[device.did];
    return custom !== undefined && custom.length > 0 ? custom : device.name;
  }

  private togglePinnedDevice(did: string): void {
    Haptic.soft();
    const next = (this.devicePins[this.selectedForm] ?? []).slice();
    const idx = next.indexOf(did);
    if (idx >= 0) {
      next.splice(idx, 1);
    } else if (this.editingCompact) {
      next.splice(0, next.length, did);
    } else if (next.length < 2) {
      next.push(did);
    } else {
      this.showToast('请先取消一台已选设备');
      return;
    }
    this.devicePins[this.selectedForm] = next;
    const key = widgetPinKey(this.selectedForm, this.editingCompact);
    if (this.editingCompact) AppSettingsStore.setString(key, next[0] ?? '');
    else AppSettingsStore.setStringArray(key, next);
    this.refreshDevices();
  }

  private refreshDevices(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    WidgetSyncService.refreshAllWidgets(context);
    WidgetSyncService.refreshWidgetSensors(context).then(() => {
      this.sensorSummaries = WidgetSyncService.getCachedSensorSummaries(context);
    });
  }

  private togglePinnedScene(sceneId: string): void {
    Haptic.soft();
    const next = this.pinnedScenes.slice();
    const idx = next.indexOf(sceneId);
    if (idx >= 0) {
      next.splice(idx, 1);
    } else {
      if (next.length >= 4) {
        this.showToast('场景卡片最多固定 4 个手动场景');
        return;
      }
      next.push(sceneId);
    }
    this.pinnedScenes = next;
    AppSettingsStore.setStringArray(WIDGET_PINNED_SCENES_KEY, next);
    WidgetSyncService.refreshAllWidgets(this.getUIContext().getHostContext() as common.UIAbilityContext);
  }

  private resetPinned(): void {
    Haptic.soft();
    const context = this.getUIContext().getHostContext() as common.Context;
    for (const compact of [true, false]) {
      for (const id of WidgetSyncService.deviceFormIds(context, compact)) AppSettingsStore.delete(widgetPinKey(id, compact));
      AppSettingsStore.delete(widgetPinKey('', compact));
    }
    this.selectSize(this.editingCompact);
    this.pinnedScenes = [];
    AppSettingsStore.setStringArray(WIDGET_PINNED_SCENES_KEY, []);
    this.refreshDevices();
    this.showToast('已恢复卡片自动推荐');
  }

  private copyShortcutUri(uri: string, label: string): void {
    Haptic.soft();
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, uri);
      pasteboard.getSystemPasteboard().setData(data).then((): void => {
        this.showToast(`已复制「${label}」指令，可粘贴到小艺或 NFC 贴纸`);
      }).catch((): void => {
        this.showToast('复制失败，请重试');
      });
    } catch (_err) {
      this.showToast('复制失败，请重试');
    }
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_err) {
    }
  }

  @Builder
  sectionTitle(title: string, subtitle: string) {
    Column({ space: 3 }) {
      Text(title)
        .fontFamily(this.appFontFamily(title))
        .fontWeight(FontWeight.Bold)
        .fontSize(16)
        .fontColor(HwColor.textPrimary)
      Text(subtitle)
        .fontFamily(this.appFontFamily(subtitle))
        .fontWeight(this.appFontWeight())
        .fontSize(12)
        .fontColor(MijiaOverviewCardText)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 4, right: 4, top: 8, bottom: 2 })
  }

  build() {
    HdsNavigation() {
    Stack({ alignContent: Alignment.TopStart }) {
      AppBackground()
      Column() {
        Scroll(this.scroller) {
          Column({ space: 12 }) {
            Blank().height(56 + this.statusBarHeight)

            // 顶部快捷操作栏
            Row({ space: 10 }) {
              Button('刷新所有桌面卡片')
                .layoutWeight(1)
                .height(42)
                .fontSize(14)
                .fontColor(Color.White)
                .backgroundColor(HwColor.primary)
                .borderRadius(21)
                .onClick(() => {
                  Haptic.soft();
                  this.refreshDevices();
                  this.showToast('已推送刷新所有桌面卡片');
                })

              Button('恢复自动推荐')
                .height(42)
                .padding({ left: 16, right: 16 })
                .fontSize(14)
                .fontColor(HwColor.textPrimary)
                .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .borderRadius(21)
                .onClick(() => {
                  this.resetPinned();
                })
            }
            .width('100%')

            Row({ space: 8 }) {
              ForEach(['2×2', '2×4'], (size: string, index: number) => {
                Button(size)
                  .layoutWeight(1)
                  .height(38)
                  .backgroundColor(this.editingCompact === (index === 0) ? HwColor.primary : HwColor.accentFill)
                  .fontColor(this.editingCompact === (index === 0) ? Color.White : HwColor.textPrimary)
                  .onClick(() => { if (this.editingCompact !== (index === 0)) this.selectSize(index === 0); })
              })
            }
            .width('100%')
            if (!this.loading) {
              if (!this.editingCompact) {
                this.sectionTitle('2×4 卡片固定设备', '可选两台设备。两台温湿度计有读数时，会并排显示。')
              } else if (this.formIds.length > 1) {
                this.sectionTitle('2×2 卡片显示的设备', '按桌面左上角的编号选择卡片，再勾选设备。')
              } else if (this.formIds.length === 1) {
                this.sectionTitle('2×2 卡片显示的设备', '选择一台设备。取消勾选后跟随第一张大卡片的首台设备。')
              } else {
                this.sectionTitle('2×2 卡片显示的设备', '先选一台设备，再到桌面添加 2×2「米居 家庭概览」。')
              }
            }

            if (this.formIds.length > 1) {
              Column({ space: 6 }) {
                ForEach(this.formIds, (id: string, index: number) => {
                  Button(this.formLabel(id, index))
                    .width('100%')
                    .height(40)
                    .fontSize(14)
                    .backgroundColor(this.selectedForm === id ? HwColor.primary : HwColor.accentFill)
                    .fontColor(this.selectedForm === id ? Color.White : HwColor.textPrimary)
                    .onClick(() => { this.selectedForm = id; })
                }, (id: string) => id + this.formLabel(id, this.formIds.indexOf(id)))
              }
            }

            if (this.loading) {
              Text('加载设备中…')
                .fontSize(14)
                .fontColor(MijiaOverviewCardText)
                .padding(12)
            } else if (this.devices.length === 0) {
              Text('暂无可用设备，请先返回首页刷新')
                .fontSize(14)
                .fontColor(MijiaOverviewCardText)
                .padding(12)
            } else {
              Column({ space: 8 }) {
                ForEach(this.devices, (device: XiaomiDevice) => {
                  Row({ space: 10 }) {
                    Column({ space: 2 }) {
                      Text(this.deviceName(device))
                        .fontFamily(this.appFontFamily(this.deviceName(device)))
                        .fontWeight(FontWeight.Medium)
                        .fontSize(14)
                        .fontColor(HwColor.textPrimary)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(this.deviceStatusText(device))
                        .fontSize(12)
                        .fontColor(device.online ? HwColor.primary : MijiaOverviewCardText)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    Text('复制指令')
                      .fontSize(12)
                      .fontColor(HwColor.primary)
                      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                      .borderRadius(12)
                      .backgroundColor(HwColor.accentFill)
                      .onClick(() => {
                        this.copyShortcutUri(
                          `zhiju://device?did=${encodeURIComponent(device.did)}&power=toggle`,
                          `开关 ${this.deviceName(device)}`
                        );
                      })

                    Checkbox()
                      .select(this.devicePins[this.selectedForm]?.includes(device.did) ?? false)
                      .accessibilityText(this.deviceName(device) + (this.editingCompact ? '固定到 2×2 卡片' : '固定到 2×4 卡片'))
                      .selectedColor(HwColor.primary)
                      .onClick(() => {
                        this.togglePinnedDevice(device.did);
                      })
                  }
                  .width('100%')
                  .padding({ left: 14, right: 12, top: 10, bottom: 10 })
                  .borderRadius(HwRadius.card)
                  .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                  .alignItems(VerticalAlign.Center)
                }, (device: XiaomiDevice) => device.did)
              }
              .width('100%')
            }

            // 快捷场景卡片固定场景
            this.sectionTitle(
              `快捷场景卡片（${this.pinnedScenes.length}/4）`,
              '只固定一个场景时，2×2 卡片会显示一个大按钮。也可以复制指令绑定小艺或 NFC。'
            )

            if (this.scenes.length === 0) {
              Text('暂未缓存手动场景，请先进入「智能」页刷新一次')
                .fontSize(14)
                .fontColor(MijiaOverviewCardText)
                .padding(12)
            } else {
              Column({ space: 8 }) {
                ForEach(this.scenes, (scene: CachedWidgetScene) => {
                  Row({ space: 10 }) {
                    Text(scene.name)
                      .fontFamily(this.appFontFamily(scene.name))
                      .fontWeight(FontWeight.Medium)
                      .fontSize(14)
                      .fontColor(HwColor.textPrimary)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)

                    Text('复制指令')
                      .fontSize(12)
                      .fontColor(HwColor.primary)
                      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                      .borderRadius(12)
                      .backgroundColor(HwColor.accentFill)
                      .onClick(() => {
                        this.copyShortcutUri(
                          `zhiju://scene?id=${encodeURIComponent(scene.sceneId)}`,
                          scene.name
                        );
                      })

                    Checkbox()
                      .select(this.pinnedScenes.includes(scene.sceneId))
                      .selectedColor(HwColor.primary)
                      .onClick(() => {
                        this.togglePinnedScene(scene.sceneId);
                      })
                  }
                  .width('100%')
                  .padding({ left: 14, right: 12, top: 10, bottom: 10 })
                  .borderRadius(HwRadius.card)
                  .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                  .alignItems(VerticalAlign.Center)
                }, (scene: CachedWidgetScene) => scene.sceneId)
              }
              .width('100%')
            }

            // 常用小艺 / NFC 系统指令
            this.sectionTitle('常用小艺 / NFC 快捷指令', '复制到系统「快捷指令」或 NFC 标签，一碰即可触发')
            Row({ space: 10 }) {
              Button('复制「一键关灯」')
                .layoutWeight(1)
                .height(40)
                .fontSize(14)
                .fontColor(HwColor.accentText)
                .backgroundColor(HwColor.accentFill)
                .borderRadius(20)
                .onClick(() => {
                  this.copyShortcutUri('zhiju://lights-off', '一键关灯');
                })
              Button('复制「打开智能页」')
                .layoutWeight(1)
                .height(40)
                .fontSize(14)
                .fontColor(HwColor.accentText)
                .backgroundColor(HwColor.accentFill)
                .borderRadius(20)
                .onClick(() => {
                  this.copyShortcutUri('zhiju://smart', '打开智能页');
                })
            }
            .width('100%')

            Blank().height(24 + this.navigationBarHeight)
          }
          .width('100%')
          .padding({ left: HwSpace.lg, right: HwSpace.lg })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      style: gradientBlurStyle(this.isDarkMode),
      content: {
        title: { mainTitle: '桌面卡片与小艺指令' },
        backIcon: {
          label: '返回',
          icon: $r('sys.symbol.chevron_backward'),
          type: IconStyleMode.NORMAL,
          isEnabled: true,
          action: () => {
            this.getUIContext().getRouter().back();
          }
        }
      }
    })
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(false)
    .bindToScrollable([this.scroller])
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
  }
}
