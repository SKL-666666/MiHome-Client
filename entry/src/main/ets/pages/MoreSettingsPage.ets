/*
 * 米居（MiJu）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 MiJu contributors
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HwColor, HwRadius, HwSpace, MijiaOverviewCardText } from '../utils/DesignTokens';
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

/**
 * 二级「更多设置」：收纳低频设置项。
 * 一级「设置」页只保留外观、首页显示、通知、桌面快捷等常用入口。
 */
@Entry
@Component
struct MoreSettingsPage {
  private scroller: Scroller = new Scroller();
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
  @StorageLink('fontMode') fontMode: string = 'system';
  @StorageLink('fontFamilyEn') fontFamilyEn: string = 'system';
  @StorageLink('fontFamilyZh') fontFamilyZh: string = 'system';
  @StorageLink('fontWeightMode') fontWeightMode: string = 'system';
  @StorageLink('fontWeightValue') fontWeightValue: number = 400;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('screenWidthVp') screenWidthVp: number = 0;
  @StorageProp('isLargeScreen') isLargeScreen: boolean = false;
  @StorageProp('is2in1') is2in1: boolean = false;
  @StorageLink('pcLayoutEnabled') pcLayoutEnabled: boolean = false;
  @StorageLink('preferLanControl') preferLanControl: boolean = false;
  @StorageLink('smartHoldingEnabled') smartHoldingEnabled: boolean = true;
  @StorageLink('harmonyShareEnabled') harmonyShareEnabled: boolean = true;
  @StorageProp('holdingHandStatusText') holdingHandStatusText: string = '自动识别中';
  @StorageLink('dualColumnMode') dualColumnMode: boolean = false;
  @StorageLink('autoMultiColumn') autoMultiColumn: boolean = false;
  @StorageLink('homeSmoothSwitch') homeSmoothSwitch: boolean = false;
  @StorageLink('temperatureShowUnit') temperatureShowUnit: boolean = false;
  @StorageLink('backgroundImage') wallpaperImage: string = '';
  @StorageLink('wallpaperPreset') wallpaperPreset: string = '';
  @State clearMessage: string = '';

  aboutToAppear(): void {
    FeedbackLogService.setCurrentPage('更多设置');
  }

  private appFontFamily(content: string): string {
    return resolveAppFontFamily(content, this.fontMode, this.fontFamilyZh, this.fontFamilyEn);
  }

  private appFontWeight(): number {
    return this.fontWeightMode === 'custom' ? this.fontWeightValue : 400;
  }

  private updateBoolean(key: string, on: boolean): void {
    AppStorage.setOrCreate(key, on);
    AppSettingsStore.setBoolean(key, on);
  }

  private go(url: string): void {
    this.getUIContext().getRouter().pushUrl({ url: url }).catch((): void => {
    });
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
    this.autoMultiColumn = false;
    try {
      WidgetSyncService.refreshAllWidgets(this.getUIContext().getHostContext() as common.UIAbilityContext);
    } catch (_err) {
    }
    this.temperatureShowUnit = false;
    this.preferLanControl = false;
    AppStorage.setOrCreate('deviceNotifyEnabled', true);
    AppSettingsStore.setBoolean('deviceNotifyEnabled', true);
    this.clearMessage = '已清空所有记住的设置项';
    try {
      this.getUIContext().getPromptAction().showToast({ message: this.clearMessage });
    } catch (_err) {
    }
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

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontFamily(this.appFontFamily(title))
      .fontWeight(this.appFontWeight())
      .fontSize(13)
      .fontColor(MijiaOverviewCardText)
      .width('100%')
      .padding({ left: 8, right: 8, top: 4, bottom: 2 })
  }

  @Builder
  rowIcon(symbol: Resource) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(symbol)
        .fontSize(18)
        .fontColor([HwColor.primary])
    }
    .width(34)
    .height(34)
    .borderRadius(10)
    .backgroundColor(HwColor.accentFill)
  }

  @Builder
  rowTexts(title: string, subtitle: string) {
    Column({ space: 3 }) {
      Text(title)
        .fontFamily(this.appFontFamily(title))
        .fontWeight(this.appFontWeight())
        .fontSize(16)
        .fontColor(HwColor.textPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(subtitle)
        .fontFamily(this.appFontFamily(subtitle))
        .fontWeight(this.appFontWeight())
        .fontSize(12)
        .fontColor(MijiaOverviewCardText)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)
  }

  build() {
    HdsNavigation() {
      Stack({ alignContent: Alignment.TopStart }) {
        AppBackground()
        Column() {
          Scroll(this.scroller) {
            Column({ space: 12 }) {
              Blank().height(56 + this.statusBarHeight)

              if (this.clearMessage.length > 0) {
                Text(this.clearMessage)
                  .fontFamily(this.appFontFamily(this.clearMessage))
                  .fontWeight(this.appFontWeight())
                  .fontSize(13)
                  .fontColor(HwColor.accentText)
                  .width('100%')
                  .padding({ left: 8, right: 8 })
              }

              // ── 连接与交互 ──
              this.sectionTitle('连接与交互')
              Column() {
                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.wifi_router'))
                  this.rowTexts('优先局域网控制', '同 Wi-Fi 下优先直连设备，失败自动回退云端')
                  Toggle({ type: ToggleType.Switch, isOn: this.preferLanControl })
                    .selectedColor(HwColor.primary)
                    .onChange((isOn: boolean) => {
                      this.updateBoolean('preferLanControl', isOn);
                    })
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.hand_tap'))
                  this.rowTexts('智感握姿单手适配', `左手握持时电源与执行钮自动靠左（当前：${this.holdingHandStatusText}）`)
                  Toggle({ type: ToggleType.Switch, isOn: this.smartHoldingEnabled })
                    .selectedColor(HwColor.primary)
                    .onChange((isOn: boolean) => {
                      this.smartHoldingEnabled = isOn;
                      AppSettingsStore.setBoolean('smartHoldingEnabled', isOn);
                      holdingHandService.setEnabled(isOn);
                    })
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.share'))
                  this.rowTexts('碰一碰与隔空传送', '在设备详情页碰一碰手机或隔空一抓，快速分享设备状态与快捷指令')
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
                .height(66)
                .padding({ left: 16, right: 16 })
              }
              .width('100%')
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // ── 显示细节 ──
              this.sectionTitle('显示细节')
              Column() {
                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.thermometer'))
                  this.rowTexts('温度额外显示单位', '温度数值后显示 °C / °F 单位')
                  Toggle({ type: ToggleType.Switch, isOn: this.temperatureShowUnit })
                    .selectedColor(HwColor.primary)
                    .onChange((isOn: boolean) => {
                      this.updateBoolean('temperatureShowUnit', isOn);
                    })
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
              }
              .width('100%')
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // ── 大屏布局 ──
              if (this.isLargeScreen || this.screenWidthVp >= 840) {
                this.sectionTitle('大屏布局')
                Column() {
                  Row({ space: 12 }) {
                    this.rowIcon($r('sys.symbol.rectangle_grid_2x1'))
                    this.rowTexts('自动多栏', this.pcLayoutEnabled ? '侧边导航布局下不可用' : '宽屏时在右侧打开设备详情')
                    Toggle({ type: ToggleType.Switch, isOn: this.autoMultiColumn })
                      .selectedColor(HwColor.primary)
                      .enabled(!this.pcLayoutEnabled)
                      .onChange((isOn: boolean) => {
                        this.setAutoMultiColumn(isOn);
                      })
                  }
                  .width('100%')
                  .height(66)
                  .padding({ left: 16, right: 16 })
                  Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                  Row({ space: 12 }) {
                    this.rowIcon($r('sys.symbol.rectangle_split_2x1'))
                    this.rowTexts('侧边导航布局', this.is2in1 ? 'PC 侧边导航样式（2in1 默认开启）' : 'PC 侧边导航样式（平板默认关闭）')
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
                  .height(66)
                  .padding({ left: 16, right: 16 })
                }
                .width('100%')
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

              // ── 数据与隐私 ──
              this.sectionTitle('数据与隐私')
              Column() {
                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.trash'))
                  this.rowTexts('清理缓存', '清理临时文件缓存，不影响账号、设备、场景与设置')
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([MijiaOverviewCardText])
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.confirmClearCache();
                })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.doc_text'))
                  this.rowTexts('隐私与权限说明', '查看米居申请的权限与数据存储边界')
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([MijiaOverviewCardText])
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.go('pages/PrivacyPermissionsPage');
                })
              }
              .width('100%')
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // ── 账号 ──
              this.sectionTitle('账号')
              Column() {
                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.lock'))
                  this.rowTexts('账号与安全', '查看登录账号、凭证状态与安全说明，或退出登录')
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([MijiaOverviewCardText])
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.go('pages/AccountSecurityPage');
                })
              }
              .width('100%')
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // ── 高级 ──
              this.sectionTitle('高级')
              Column() {
                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.bolt_fill'))
                  this.rowTexts('实验室功能', '实验性开关：优先局域网控制、宽屏自动多栏、信息页更多内容')
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([MijiaOverviewCardText])
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.go('pages/LaboratoryPage');
                })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.wrench_and_screwdriver'))
                  this.rowTexts('开发者诊断', '应用与设备信息、诊断日志开关、导出或复制日志')
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([MijiaOverviewCardText])
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.go('pages/DeveloperDiagnosticsPage');
                })
              }
              .width('100%')
              .borderRadius(HwRadius.card)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)

              // ── 重置 ──
              this.sectionTitle('重置')
              Column() {
                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.arrow_counterclockwise'))
                  this.rowTexts('清空所有记住的设置项', '包括排序、温度、字体、背景、外观等')
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([MijiaOverviewCardText])
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.showClearAllDialog();
                })
              }
              .width('100%')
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
            .width('100%')
            .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 32 })
            .constraintSize({ maxWidth: 720 })
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .align(Alignment.Top)
        }
        .width('100%')
        .height('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.isDarkMode ? HwColor.backgroundDark : HwColor.background)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      style: gradientBlurStyle(this.isDarkMode),
      content: {
        title: { mainTitle: '更多设置', subTitle: undefined },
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
    .hideToolBar(true, true)
    .bindToScrollable([this.scroller])
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
  }
}
