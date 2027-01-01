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

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { deviceInfo } from '@kit.BasicServicesKit';
import { HwColor, HwRadius, HwSpace, MijiaOverviewCard, MijiaOverviewCardText, MijiaOverviewCardValue } from '../utils/DesignTokens';
import { IconCircleButton } from '../components/IconCircleButton';
import { AppBackground } from '../components/AppBackground';
import { HOME_LAYOUTS, saveHomeWallpaper } from '../storage/HomeWallpaperStore';
import { AppSettingsStore } from '../storage/AppSettingsStore';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { holdingHandService } from '../services/HoldingHandService';
import { HarmonyShareService } from '../services/HarmonyShareService';
import { WidgetSyncService } from '../services/WidgetSyncService';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

@Entry
@Component
struct SettingsPage {
  private scroller: Scroller = new Scroller();
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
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
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('screenWidthVp') screenWidthVp: number = 0;
  @StorageProp('isLargeScreen') isLargeScreen: boolean = false;
  @StorageProp('is2in1') is2in1: boolean = false;
  @StorageLink('pcLayoutEnabled') pcLayoutEnabled: boolean = false;
  @StorageProp('currentWidthBreakpoint') @Watch('onBreakpointChange')
  widthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;
  @State isWideScreen: boolean = false;
  @StorageLink('hideOfflineDevices') hideOfflineDevices: boolean = false;
  @StorageLink('showOverviewCards') showOverviewCards: boolean = true;
  @StorageLink('preferLanControl') preferLanControl: boolean = false;
  @StorageLink('deviceNotifyEnabled') deviceNotifyEnabled: boolean = true;
  @StorageLink('smartHoldingEnabled') smartHoldingEnabled: boolean = true;
  @StorageLink('harmonyShareEnabled') harmonyShareEnabled: boolean = true;
  @StorageProp('holdingHandStatusText') holdingHandStatusText: string = '自动识别中';
  @StorageLink('dualColumnMode') dualColumnMode: boolean = false;
  @StorageLink('autoMultiColumn') autoMultiColumn: boolean = false;
  @StorageLink('homeSmoothSwitch') homeSmoothSwitch: boolean = false;
  @StorageLink('temperatureFahrenheit') temperatureFahrenheit: boolean = false;
  @StorageLink('temperatureShowUnit') temperatureShowUnit: boolean = false;
  @StorageLink('backgroundImage') wallpaperImage: string = '';
  @StorageLink('wallpaperPreset') wallpaperPreset: string = '';
  @StorageLink('infoShowMoreContent') infoShowMoreContent: boolean = true;
  @StorageLink('infoRefreshInterval') infoRefreshInterval: string = '30';
  @StorageLink('defaultHomeTab') defaultHomeTab: string = 'home';
  @StorageLink('sortDevicesByRoom') sortDevicesByRoom: boolean = false;
  @State clearMessage: string = '';

  aboutToAppear(): void {
    FeedbackLogService.setCurrentPage('设置页');
    this.onBreakpointChange();
    FeedbackLogService.recordOperation('PAGE',
      `设置项: 隐藏离线=${this.hideOfflineDevices} 分栏=${this.dualColumnMode} 自动多栏=${this.autoMultiColumn} ` +
      `平滑切换=${this.homeSmoothSwitch} 华氏温度=${this.temperatureFahrenheit} 显示单位=${this.temperatureShowUnit} ` +
      `显示更多内容=${this.infoShowMoreContent} 按房间排序=${this.sortDevicesByRoom}`);
  }

  onBreakpointChange(): void {
    this.isWideScreen = this.widthBp === WidthBreakpoint.WIDTH_LG ||
      this.widthBp === WidthBreakpoint.WIDTH_XL;
  }

  clearAllSettings(): void {
    AppSettingsStore.delete('hideOfflineDevices');
    AppSettingsStore.delete('selectedHomeId');
    AppSettingsStore.delete('selectedHomeName');
    AppSettingsStore.delete('dualColumnMode');
    AppSettingsStore.delete('autoMultiColumn');
    AppSettingsStore.delete('temperatureFahrenheit');
    AppSettingsStore.delete('temperatureShowUnit');
    AppSettingsStore.delete('dualColumnRestore');
    AppSettingsStore.delete('infoExcludedDevices');
    AppSettingsStore.delete('infoShowMoreContent');
    AppSettingsStore.delete('sortDevicesByRoom');
    AppSettingsStore.delete('backgroundImage');
    AppSettingsStore.delete('wallpaperPreset');
    AppSettingsStore.delete('wallpaperBlur');
    AppSettingsStore.delete('wallpaperDim');
    AppSettingsStore.delete('defaultHomeTab');
    AppSettingsStore.delete('infoRefreshInterval');
    AppSettingsStore.delete('fontMode');
    AppSettingsStore.delete('fontFamilyEn');
    AppSettingsStore.delete('fontFamilyZh');
    AppSettingsStore.delete('fontSizeMode');
    AppSettingsStore.delete('fontSizeValue');
    AppSettingsStore.delete('fontWeightMode');
    AppSettingsStore.delete('fontWeightValue');
    AppSettingsStore.delete('immersiveLightEnabled');
    const filesDir = this.getUIContext().getHostContext()!.filesDir;
    for (const layout of HOME_LAYOUTS) {
      saveHomeWallpaper(filesDir, layout, '');
    }
    AppSettingsStore.delete('homeLayout');
    AppSettingsStore.delete('tankLargeCard');
    AppSettingsStore.delete('cardsFromTop');
    AppSettingsStore.delete('homeSmoothSwitch');
    AppSettingsStore.delete('pcLayoutEnabled');
    AppSettingsStore.delete('darkModeEnabled');
    AppSettingsStore.delete('preferLanControl');
    AppSettingsStore.delete('glassCardEnabled');
    AppSettingsStore.delete('smartHoldingEnabled');
    AppStorage.setOrCreate('hideOfflineDevices', false);
    AppStorage.setOrCreate('selectedHomeId', '');
    AppStorage.setOrCreate('selectedHomeName', '');
    AppStorage.setOrCreate('dualColumnMode', false);
    AppStorage.setOrCreate('autoMultiColumn', false);
    AppStorage.setOrCreate('temperatureFahrenheit', false);
    AppStorage.setOrCreate('temperatureShowUnit', false);
    AppStorage.setOrCreate('infoExcludedDevices', []);
    AppStorage.setOrCreate('infoShowMoreContent', true);
    AppStorage.setOrCreate('sortDevicesByRoom', false);
    AppStorage.setOrCreate('backgroundImage', '');
    AppStorage.setOrCreate('wallpaperPreset', '');
    AppStorage.setOrCreate('wallpaperBlur', 24);
    AppStorage.setOrCreate('wallpaperDim', 38);
    AppStorage.setOrCreate('defaultHomeTab', 'home');
    AppStorage.setOrCreate('infoRefreshInterval', '30');
    AppStorage.setOrCreate('fontMode', 'system');
    AppStorage.setOrCreate('fontFamilyEn', 'system');
    AppStorage.setOrCreate('fontFamilyZh', 'system');
    AppStorage.setOrCreate('fontSizeMode', 'system');
    AppStorage.setOrCreate('fontSizeValue', 16);
    AppStorage.setOrCreate('fontWeightMode', 'system');
    AppStorage.setOrCreate('fontWeightValue', 400);
    AppStorage.setOrCreate('immersiveLightEnabled', true);
    AppStorage.setOrCreate('homeLayout', 'classic');
    AppStorage.setOrCreate('tankLargeCard', false);
    AppStorage.setOrCreate('cardsFromTop', true);
    AppStorage.setOrCreate('homeSmoothSwitch', false);
    AppStorage.setOrCreate('pcLayoutEnabled', deviceInfo.deviceType === '2in1');
    AppStorage.setOrCreate('preferLanControl', false);
    AppStorage.setOrCreate('glassCardEnabled', true);
    AppStorage.setOrCreate('smartHoldingEnabled', true);
    holdingHandService.setEnabled(true);
    this.hideOfflineDevices = false;
    this.dualColumnMode = false;
    this.autoMultiColumn = false;
    this.temperatureFahrenheit = false;
    try {
      WidgetSyncService.refreshAllWidgets(this.getUIContext().getHostContext() as common.UIAbilityContext);
    } catch (_err) {
    }
    this.temperatureShowUnit = false;
    this.infoShowMoreContent = true;
    this.infoRefreshInterval = '30';
    this.sortDevicesByRoom = false;
    this.preferLanControl = false;
    AppStorage.setOrCreate('deviceNotifyEnabled', true);
    AppSettingsStore.setBoolean('deviceNotifyEnabled', true);
    this.deviceNotifyEnabled = true;
    this.wallpaperImage = '';
    this.clearMessage = '已清空所有记住的设置项';
  }

  /** 清理应用缓存目录中的临时文件（不影响账号、设备、场景与设置） */
  private confirmClearCache(): void {
    this.getUIContext().showAlertDialog({
      title: '清理缓存',
      message: '将清理临时文件缓存（如已下载的图片与临时数据），不会影响账号登录、设备、场景与偏好设置。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '清理',
        fontColor: HwColor.primary,
        action: () => {
          this.clearAppCache();
        }
      }
    });
  }

  private clearAppCache(): void {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const cacheDir = context.cacheDir;
      let removed = 0;
      let names: string[] = [];
      try {
        names = fs.listFileSync(cacheDir);
      } catch (_err) {
        names = [];
      }
      for (let i = 0; i < names.length; i++) {
        const path = `${cacheDir}/${names[i]}`;
        try {
          if (fs.statSync(path).isDirectory()) {
            fs.rmdirSync(path);
          } else {
            fs.unlinkSync(path);
          }
          removed++;
        } catch (_err) {
        }
      }
      this.clearMessage = removed > 0 ? `已清理 ${removed} 项缓存` : '没有可清理的缓存';
      try {
        this.getUIContext().getPromptAction().showToast({ message: this.clearMessage });
      } catch (_err) {
      }
      FeedbackLogService.recordOperation('UI', `清理缓存 ${removed} 项`);
    } catch (err) {
      this.clearMessage = '清理缓存失败，请稍后重试';
    }
  }

  refreshIntervalLabel(value: string): string {
    const seconds = Number.parseInt(value, 10);
    if (Number.isNaN(seconds) || seconds < 60) {
      return '30秒';
    }
    if (seconds % 60 === 0) {
      return `${seconds / 60}分钟`;
    }
    return `${seconds}秒`;
  }

  cycleRefreshInterval(): void {
    const options: string[] = ['30', '60', '120', '300', '600'];
    const current = AppStorage.get<string>('infoRefreshInterval') ?? '30';
    let index = options.indexOf(current);
    if (index < 0) {
      index = 0;
    }
    const next = options[(index + 1) % options.length];
    AppStorage.setOrCreate('infoRefreshInterval', next);
    AppSettingsStore.setString('infoRefreshInterval', next);
    this.infoRefreshInterval = next;
    FeedbackLogService.recordOperation('UI', `自动刷新间隔改为 ${this.refreshIntervalLabel(next)}`);
  }

  defaultHomeTabLabel(): string {
    if (this.defaultHomeTab === 'smart') {
      return '智能';
    }
    if (this.defaultHomeTab === 'info') {
      return '信息';
    }
    if (this.defaultHomeTab === 'mine') {
      return '我的';
    }
    return '首页';
  }

  cycleDefaultHomeTab(): void {
    const options: string[] = ['home', 'smart', 'info', 'mine'];
    const current = AppStorage.get<string>('defaultHomeTab') ?? 'home';
    let index = options.indexOf(current);
    if (index < 0) {
      index = 0;
    }
    const next = options[(index + 1) % options.length];
    AppStorage.setOrCreate('defaultHomeTab', next);
    AppSettingsStore.setString('defaultHomeTab', next);
    this.defaultHomeTab = next;
    FeedbackLogService.recordOperation('UI', `默认打开页面改为 ${this.defaultHomeTabLabel()}`);
  }

  setAutoMultiColumn(isOn: boolean): void {
    if (isOn === this.autoMultiColumn) {
      return;
    }
    if (isOn) {
      AppSettingsStore.setBoolean('dualColumnRestore', this.dualColumnMode);
      this.dualColumnMode = false;
      AppSettingsStore.setBoolean('dualColumnMode', false);
    } else {
      if (AppSettingsStore.getBoolean('dualColumnRestore', false)) {
        this.dualColumnMode = true;
        AppSettingsStore.setBoolean('dualColumnMode', true);
      }
      AppSettingsStore.delete('dualColumnRestore');
    }
    this.autoMultiColumn = isOn;
    AppSettingsStore.setBoolean('autoMultiColumn', isOn);
  }

  showClearAllDialog(): void {
    this.getUIContext().showAlertDialog({
      title: '清空所有记住的设置项',
      message: '确定要清空所有记住的设置项吗？包括排序、温度、字体、背景、外观等。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '清空',
        fontColor: HwColor.danger,
        action: () => {
          this.clearAllSettings();
        }
      }
    });
  }

  private updateBoolean(key: string, on: boolean): void {
    AppStorage.setOrCreate(key, on);
    AppSettingsStore.setBoolean(key, on);
    if (key === 'temperatureFahrenheit') {
      try {
        WidgetSyncService.refreshAllWidgets(this.getUIContext().getHostContext() as common.UIAbilityContext);
      } catch (_err) {
      }
    }
  }

  build() {
    HdsNavigation() {
    Stack({ alignContent: Alignment.TopStart }) {
      AppBackground()
      Column() {
        Scroll(this.scroller) {
          Column({ space: 0 }) {
            Blank().height(56 + this.statusBarHeight)
            Column({ space: 12 }) {
              if (this.clearMessage.length > 0) {
                Text(this.clearMessage)
                  .fontFamily(this.appFontFamily(this.clearMessage))
                  .fontWeight(this.appFontWeight())
                  .fontSize(14)
                  .fontColor(HwColor.primary)
                  .width('100%')
                  .padding({ left: 4, right: 4 })
              }

              // 桌面卡片与小艺指令
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('桌面卡片与小艺指令')
                    .fontFamily(this.appFontFamily('桌面卡片与小艺指令'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('自定义卡片固定设备/场景，复制小艺与 NFC 快捷指令')
                    .fontFamily(this.appFontFamily('自定义卡片固定设备/场景，复制小艺与 NFC 快捷指令'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(16)
                  .fontColor([MijiaOverviewCardText])
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)
              .onClick(() => {
                this.getUIContext().getRouter().pushUrl({ url: 'pages/WidgetManagePage' }).catch((): void => {
                });
              })

              // 设备通知提醒
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('设备通知提醒')
                    .fontFamily(this.appFontFamily('设备通知提醒'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('设备离线/上线与事件变化时通过系统通知提醒，点击通知可直达设备详情')
                    .fontFamily(this.appFontFamily('设备通知提醒说明'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.deviceNotifyEnabled })
                  .selectedColor(HwColor.primary)
                  .onChange((isOn: boolean) => {
                    this.updateBoolean('deviceNotifyEnabled', isOn);
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 通知管理
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('通知管理')
                    .fontFamily(this.appFontFamily('通知管理'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('在线/离线、设备事件、操作结果分类通知，并可发送测试通知')
                    .fontFamily(this.appFontFamily('通知管理说明'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(16)
                  .fontColor([MijiaOverviewCardText])
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)
              .onClick(() => {
                this.getUIContext().getRouter().pushUrl({ url: 'pages/NotificationSettingsPage' }).catch((): void => {
                });
              })

              // 隐藏离线设备
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('隐藏离线设备')
                    .fontFamily(this.appFontFamily('隐藏离线设备'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('首页不显示离线设备')
                    .fontFamily(this.appFontFamily('首页不显示离线设备'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.hideOfflineDevices })
                  .selectedColor(HwColor.primary)
                  .onChange((isOn: boolean) => {
                    this.updateBoolean('hideOfflineDevices', isOn);
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 智感握姿单手适配
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('智感握姿单手适配')
                    .fontFamily(this.appFontFamily('智感握姿单手适配'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text(`左手握持时电源与执行钮自动靠左（当前：${this.holdingHandStatusText}）`)
                    .fontFamily(this.appFontFamily(`左手握持时电源与执行钮自动靠左（当前：${this.holdingHandStatusText}）`))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.smartHoldingEnabled })
                  .selectedColor(HwColor.primary)
                  .onChange((isOn: boolean) => {
                    this.smartHoldingEnabled = isOn;
                    AppSettingsStore.setBoolean('smartHoldingEnabled', isOn);
                    holdingHandService.setEnabled(isOn);
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 碰一碰与隔空传送（HarmonyOS ShareKit 原生能力）
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('碰一碰与隔空传送')
                    .fontFamily(this.appFontFamily('碰一碰与隔空传送'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('在设备详情页碰一碰手机或隔空一抓，快速分享设备状态与快捷指令')
                    .fontFamily(this.appFontFamily('在设备详情页碰一碰手机或隔空一抓，快速分享设备状态与快捷指令'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.harmonyShareEnabled })
                  .selectedColor(HwColor.primary)
                  .onChange((isOn: boolean) => {
                    this.harmonyShareEnabled = isOn;
                    AppSettingsStore.setBoolean('harmonyShareEnabled', isOn);
                    if (isOn) {
                      HarmonyShareService.startListening();
                    } else {
                      HarmonyShareService.stopListening();
                    }
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 优先局域网控制
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('优先局域网控制')
                    .fontFamily(this.appFontFamily('优先局域网控制'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('同 Wi-Fi 下优先直连设备，失败自动回退云端')
                    .fontFamily(this.appFontFamily('同 Wi-Fi 下优先直连设备，失败自动回退云端'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.preferLanControl })
                  .selectedColor(HwColor.primary)
                  .onChange((isOn: boolean) => {
                    this.updateBoolean('preferLanControl', isOn);
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 显示概览卡片
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('显示概览卡片')
                    .fontFamily(this.appFontFamily('显示概览卡片'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('关闭后首页不显示温度/湿度等概览卡片')
                    .fontFamily(this.appFontFamily('关闭后首页不显示温度/湿度等概览卡片'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.showOverviewCards })
                  .selectedColor(HwColor.primary)
                  .onChange((isOn: boolean) => {
                    this.updateBoolean('showOverviewCards', isOn);
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 按房间排序
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('按房间排序')
                    .fontFamily(this.appFontFamily('按房间排序'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('首页设备按本地房间分组排序')
                    .fontFamily(this.appFontFamily('首页设备按本地房间分组排序'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.sortDevicesByRoom })
                  .selectedColor(HwColor.primary)
                  .onChange((isOn: boolean) => {
                    this.updateBoolean('sortDevicesByRoom', isOn);
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 平滑切换
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('平滑切换')
                    .fontFamily(this.appFontFamily('平滑切换'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(this.pcLayoutEnabled ? HwColor.textSecondary : HwColor.textPrimary)
                  Text(this.pcLayoutEnabled ? '侧边导航布局下不可用' : '底栏切换带平滑动效')
                    .fontFamily(this.appFontFamily(this.pcLayoutEnabled ? '侧边导航布局下不可用' : '底栏切换带平滑动效'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.homeSmoothSwitch })
                  .selectedColor(HwColor.primary)
                  .enabled(!this.pcLayoutEnabled)
                  .onChange((isOn: boolean) => {
                    this.updateBoolean('homeSmoothSwitch', isOn);
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 默认打开页面
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('默认打开页面')
                    .fontFamily(this.appFontFamily('默认打开页面'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('每次启动应用后默认进入的页签，点击切换')
                    .fontFamily(this.appFontFamily('每次启动应用后默认进入的页签，点击切换'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Text(this.defaultHomeTabLabel())
                  .fontFamily(this.appFontFamily(this.defaultHomeTabLabel()))
                  .fontWeight(this.appFontWeight())
                  .fontSize(14)
                  .fontColor(MijiaOverviewCardValue)
                  .padding({ left: 14, right: 14, top: 6, bottom: 6 })
                  .borderRadius(HwRadius.control)
                  .backgroundColor('#1AFFFFFF')
                  .onClick(() => {
                    this.cycleDefaultHomeTab();
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 华氏度
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('温度以华氏度℉')
                    .fontFamily(this.appFontFamily('温度以华氏度℉'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('所有温度以华氏度显示')
                    .fontFamily(this.appFontFamily('所有温度以华氏度显示'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.temperatureFahrenheit })
                  .selectedColor(HwColor.primary)
                  .onChange((isOn: boolean) => {
                    this.updateBoolean('temperatureFahrenheit', isOn);
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 温度额外显示单位
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('温度额外显示单位')
                    .fontFamily(this.appFontFamily('温度额外显示单位'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('温度数值后显示°C/°F单位')
                    .fontFamily(this.appFontFamily('温度数值后显示°C/°F单位'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.temperatureShowUnit })
                  .selectedColor(HwColor.primary)
                  .onChange((isOn: boolean) => {
                    this.updateBoolean('temperatureShowUnit', isOn);
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 信息页显示更多内容
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('信息页显示更多内容')
                    .fontFamily(this.appFontFamily('信息页显示更多内容'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('卡片显示设备数与平均值')
                    .fontFamily(this.appFontFamily('卡片显示设备数与平均值'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.infoShowMoreContent })
                  .selectedColor(HwColor.primary)
                  .onChange((isOn: boolean) => {
                    this.updateBoolean('infoShowMoreContent', isOn);
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 自动刷新间隔
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('自动刷新间隔')
                    .fontFamily(this.appFontFamily('自动刷新间隔'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('首页与信息页数据自动刷新周期，点击切换')
                    .fontFamily(this.appFontFamily('首页与信息页数据自动刷新周期，点击切换'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Text(this.refreshIntervalLabel(this.infoRefreshInterval))
                  .fontFamily(this.appFontFamily(this.refreshIntervalLabel(this.infoRefreshInterval)))
                  .fontWeight(this.appFontWeight())
                  .fontSize(14)
                  .fontColor(MijiaOverviewCardValue)
                  .padding({ left: 14, right: 14, top: 6, bottom: 6 })
                  .borderRadius(HwRadius.control)
                  .backgroundColor('#1AFFFFFF')
                  .onClick(() => {
                    this.cycleRefreshInterval();
                  })
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // 背景与外观（自定义背景、字体等）
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('背景与外观')
                    .fontFamily(this.appFontFamily('背景与外观'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text(this.wallpaperImage.length > 0 ? '已设置自定义背景' : '选择图片作为应用背景')
                    .fontFamily(this.appFontFamily(this.wallpaperImage.length > 0 ? '已设置自定义背景' : '选择图片作为应用背景'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.picture')).fontSize(22).fontColor([HwColor.primary])
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)
              .onClick(() => {
                this.getUIContext().getRouter().pushUrl({ url: 'pages/AppearanceSettingsPage' });
              })

              // 清空所有记住的设置项
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('清空所有记住的设置项')
                    .fontFamily(this.appFontFamily('清空所有记住的设置项'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.danger)
                  Text('包括排序、温度、字体、背景、外观等')
                    .fontFamily(this.appFontFamily('包括背景、家庭选择、默认页面、更新频率等'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(16)
                  .fontColor([MijiaOverviewCardText])
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)
              .onClick(() => {
                this.showClearAllDialog();
              })

              // 大屏布局
              if (this.isLargeScreen || this.screenWidthVp >= 840) {
                Row({ space: 12 }) {
                  Column({ space: 4 }) {
                    Text('自动多栏')
                      .fontFamily(this.appFontFamily('自动多栏'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(16)
                      .fontColor(this.pcLayoutEnabled ? HwColor.textSecondary : HwColor.textPrimary)
                    Text(this.pcLayoutEnabled ? '侧边导航布局下不可用' : '宽屏时在右侧打开设备详情')
                      .fontFamily(this.appFontFamily('宽屏时在右侧打开设备详情'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(MijiaOverviewCardText)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.autoMultiColumn })
                    .selectedColor(HwColor.primary)
                    .enabled(!this.pcLayoutEnabled)
                    .onChange((isOn: boolean) => {
                      this.setAutoMultiColumn(isOn);
                    })
                }
                .width('100%')
                .padding(HwSpace.lg)
                .borderRadius(HwRadius.card)
                .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)

                Row({ space: 12 }) {
                  Column({ space: 4 }) {
                    Text('侧边导航布局')
                      .fontFamily(this.appFontFamily('侧边导航布局'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(16)
                      .fontColor(HwColor.textPrimary)
                    Text(this.is2in1 ? 'PC 侧边导航样式（2in1 默认开启）' : 'PC 侧边导航样式（平板默认关闭）')
                      .fontFamily(this.appFontFamily('PC 侧边导航样式'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(MijiaOverviewCardText)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.pcLayoutEnabled })
                    .selectedColor(HwColor.primary)
                    .onChange((isOn: boolean) => {
                      this.pcLayoutEnabled = isOn;
                      this.updateBoolean('pcLayoutEnabled', isOn);
                      if (isOn && this.autoMultiColumn) {
                        this.setAutoMultiColumn(false);
                      }
                      if (isOn && this.homeSmoothSwitch) {
                        this.homeSmoothSwitch = false;
                        this.updateBoolean('homeSmoothSwitch', false);
                      }
                    })
                }
                .width('100%')
                .padding(HwSpace.lg)
                .borderRadius(HwRadius.card)
                .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)
              }

              // 清理缓存
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('清理缓存')
                    .fontFamily(this.appFontFamily('清理缓存'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('清理临时文件缓存，不影响账号、设备、场景与设置')
                    .fontFamily(this.appFontFamily('清理临时文件缓存'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.trash'))
                  .fontSize(18)
                  .fontColor([HwColor.primary])
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)
              .onClick(() => {
                this.confirmClearCache();
              })

              // 账号与安全
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('账号与安全')
                    .fontFamily(this.appFontFamily('账号与安全'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('查看登录账号、凭证状态与安全说明，或退出登录')
                    .fontFamily(this.appFontFamily('账号与安全说明'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(16)
                  .fontColor([MijiaOverviewCardText])
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)
              .onClick(() => {
                this.getUIContext().getRouter().pushUrl({ url: 'pages/AccountSecurityPage' }).catch((): void => {
                });
              })

              // 隐私与权限说明
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('隐私与权限说明')
                    .fontFamily(this.appFontFamily('隐私与权限说明'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('查看米居申请的权限与数据存储边界')
                    .fontFamily(this.appFontFamily('查看米居申请的权限与数据存储边界'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.lock'))
                  .fontSize(18)
                  .fontColor([HwColor.primary])
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)
              .onClick(() => {
                this.getUIContext().getRouter().pushUrl({ url: 'pages/PrivacyPermissionsPage' }).catch((): void => {
                });
              })

              // 实验室功能
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('实验室功能')
                    .fontFamily(this.appFontFamily('实验室功能'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('实验性开关：优先局域网控制、宽屏自动多栏、信息页更多内容')
                    .fontFamily(this.appFontFamily('实验性开关'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.lightbulb'))
                  .fontSize(18)
                  .fontColor([HwColor.primary])
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)
              .onClick(() => {
                this.getUIContext().getRouter().pushUrl({ url: 'pages/LaboratoryPage' }).catch((): void => {
                });
              })

              // 开发者诊断
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('开发者诊断')
                    .fontFamily(this.appFontFamily('开发者诊断'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('应用与设备信息、诊断日志开关、导出或复制日志')
                    .fontFamily(this.appFontFamily('应用与设备信息、诊断日志开关、导出或复制日志'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.wrench_and_screwdriver'))
                  .fontSize(18)
                  .fontColor([HwColor.primary])
              }
              .width('100%')
              .padding(HwSpace.lg)
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)
              .onClick(() => {
                this.getUIContext().getRouter().pushUrl({ url: 'pages/DeveloperDiagnosticsPage' }).catch((): void => {
                });
              })
            }
            .width('100%')
            .constraintSize({
              maxWidth: this.isWideScreen ? 1080 : '100%'
            })
            .padding({ left: HwSpace.lg, right: HwSpace.lg, top: HwSpace.lg, bottom: HwSpace.xl })
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)

    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.isDarkMode ? HwColor.backgroundDark : HwColor.background)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .keyboardShortcut(FunctionKey.ESC, [], () => {
      this.getUIContext().getRouter().back();
    })
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      style: gradientBlurStyle(this.isDarkMode),
      content: {
        title: { mainTitle: '设置' },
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
