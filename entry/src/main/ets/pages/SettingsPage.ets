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
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HwColor, HwRadius, HwSpace, MijiaOverviewCardText } from '../utils/DesignTokens';
import { AppBackground } from '../components/AppBackground';
import { AppSettingsStore } from '../storage/AppSettingsStore';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { WidgetSyncService } from '../services/WidgetSyncService';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

/**
 * 设置首页：只放高频设置（外观、首页显示、通知、桌面快捷）。
 * 局域网、握姿、碰一碰、大屏布局、缓存/隐私、账号、实验室、诊断与重置等低频项
 * 统一收纳到二级页「更多设置」。
 */
@Entry
@Component
struct SettingsPage {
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
  @StorageLink('pcLayoutEnabled') pcLayoutEnabled: boolean = false;
  @StorageLink('showOverviewCards') showOverviewCards: boolean = true;
  @StorageLink('homeSmoothSwitch') homeSmoothSwitch: boolean = false;
  @StorageLink('temperatureFahrenheit') temperatureFahrenheit: boolean = false;
  @StorageLink('sortDevicesByRoom') sortDevicesByRoom: boolean = false;
  @StorageLink('hideOfflineDevices') hideOfflineDevices: boolean = false;
  @StorageLink('infoShowMoreContent') infoShowMoreContent: boolean = true;
  @StorageLink('infoRefreshInterval') infoRefreshInterval: string = '30';
  @StorageLink('defaultHomeTab') defaultHomeTab: string = 'home';
  @StorageLink('deviceNotifyEnabled') deviceNotifyEnabled: boolean = true;

  aboutToAppear(): void {
    FeedbackLogService.setCurrentPage('设置页');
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
    if (key === 'temperatureFahrenheit') {
      try {
        WidgetSyncService.refreshAllWidgets(this.getUIContext().getHostContext() as common.UIAbilityContext);
      } catch (_err) {
      }
    }
  }

  private refreshIntervalLabel(value: string): string {
    const seconds = Number.parseInt(value, 10);
    if (Number.isNaN(seconds) || seconds < 60) {
      return '30秒';
    }
    if (seconds % 60 === 0) {
      return `${seconds / 60}分钟`;
    }
    return `${seconds}秒`;
  }

  private cycleRefreshInterval(): void {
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

  private defaultHomeTabLabel(): string {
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

  private cycleDefaultHomeTab(): void {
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

  private go(url: string): void {
    this.getUIContext().getRouter().pushUrl({ url: url }).catch((): void => {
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

  @Builder
  valueChip(text: string, onTap: () => void) {
    Text(text)
      .fontFamily(this.appFontFamily(text))
      .fontWeight(this.appFontWeight())
      .fontSize(14)
      .fontColor(HwColor.accentText)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(14)
      .backgroundColor(HwColor.accentFill)
      .onClick(() => {
        onTap();
      })
  }

  build() {
    HdsNavigation() {
      Stack({ alignContent: Alignment.TopStart }) {
        AppBackground()
        Column() {
          Scroll(this.scroller) {
            Column({ space: 12 }) {
              Blank().height(56 + this.statusBarHeight)

              // ── 外观与显示（常用，一级） ──
              this.sectionTitle('外观与显示')
              Column() {
                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.picture'))
                  this.rowTexts('背景与外观', '背景、字体、字号、深浅色、主题色与材质')
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([MijiaOverviewCardText])
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.go('pages/AppearanceSettingsPage');
                })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.square_grid_2x2'))
                  this.rowTexts('显示概览卡片', '首页顶部显示温度、湿度、PM2.5 等概览')
                  Toggle({ type: ToggleType.Switch, isOn: this.showOverviewCards })
                    .selectedColor(HwColor.primary)
                    .onChange((isOn: boolean) => {
                      this.updateBoolean('showOverviewCards', isOn);
                    })
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.slider_horizontal_2'))
                  this.rowTexts('平滑切换', this.pcLayoutEnabled ? '侧边导航布局下不可用' : '底栏切换带平滑动效')
                  Toggle({ type: ToggleType.Switch, isOn: this.homeSmoothSwitch })
                    .selectedColor(HwColor.primary)
                    .enabled(!this.pcLayoutEnabled)
                    .onChange((isOn: boolean) => {
                      this.updateBoolean('homeSmoothSwitch', isOn);
                    })
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.house'))
                  this.rowTexts('默认打开页面', '启动应用后默认进入的页签，点击右侧切换')
                  this.valueChip(this.defaultHomeTabLabel(), () => {
                    this.cycleDefaultHomeTab();
                  })
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.thermometer'))
                  this.rowTexts('温度以华氏度℉', '所有温度以华氏度显示')
                  Toggle({ type: ToggleType.Switch, isOn: this.temperatureFahrenheit })
                    .selectedColor(HwColor.primary)
                    .onChange((isOn: boolean) => {
                      this.updateBoolean('temperatureFahrenheit', isOn);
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

              // ── 首页与设备 ──
              this.sectionTitle('首页与设备')
              Column() {
                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.list_bullet'))
                  this.rowTexts('按房间排序', '首页设备按本地房间分组排序')
                  Toggle({ type: ToggleType.Switch, isOn: this.sortDevicesByRoom })
                    .selectedColor(HwColor.primary)
                    .onChange((isOn: boolean) => {
                      this.updateBoolean('sortDevicesByRoom', isOn);
                    })
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.eye_slash'))
                  this.rowTexts('隐藏离线设备', '首页不显示离线设备')
                  Toggle({ type: ToggleType.Switch, isOn: this.hideOfflineDevices })
                    .selectedColor(HwColor.primary)
                    .onChange((isOn: boolean) => {
                      this.updateBoolean('hideOfflineDevices', isOn);
                    })
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.display'))
                  this.rowTexts('信息页显示更多内容', '卡片显示设备数与平均值')
                  Toggle({ type: ToggleType.Switch, isOn: this.infoShowMoreContent })
                    .selectedColor(HwColor.primary)
                    .onChange((isOn: boolean) => {
                      this.updateBoolean('infoShowMoreContent', isOn);
                    })
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.arrow_counterclockwise'))
                  this.rowTexts('自动刷新间隔', '首页与信息页数据自动刷新周期，点击右侧切换')
                  this.valueChip(this.refreshIntervalLabel(this.infoRefreshInterval), () => {
                    this.cycleRefreshInterval();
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

              // ── 通知与提醒 ──
              this.sectionTitle('通知与提醒')
              Column() {
                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.bell'))
                  this.rowTexts('设备通知提醒', '设备离线/上线与事件变化时通过系统通知提醒，点击可直达设备')
                  Toggle({ type: ToggleType.Switch, isOn: this.deviceNotifyEnabled })
                    .selectedColor(HwColor.primary)
                    .onChange((isOn: boolean) => {
                      this.updateBoolean('deviceNotifyEnabled', isOn);
                    })
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.envelope'))
                  this.rowTexts('通知管理', '在线/离线、设备事件、操作结果分类通知，并可发送测试通知')
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([MijiaOverviewCardText])
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.go('pages/NotificationSettingsPage');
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

              // ── 桌面与扩展 ──
              this.sectionTitle('桌面与扩展')
              Column() {
                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.square_on_square_fill'))
                  this.rowTexts('桌面卡片与小艺指令', '自定义卡片固定设备/场景，复制小艺与 NFC 快捷指令')
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([MijiaOverviewCardText])
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.go('pages/WidgetManagePage');
                })
                Divider().color(this.isDarkMode ? '#1FFFFFFF' : '#FFE6ECF3').margin({ left: 16, right: 16 })

                Row({ space: 12 }) {
                  this.rowIcon($r('sys.symbol.gearshape'))
                  this.rowTexts('更多设置', '局域网直连、握姿与碰一碰、大屏布局、缓存与隐私、账号、实验室、诊断、重置')
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([MijiaOverviewCardText])
                }
                .width('100%')
                .height(66)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.go('pages/MoreSettingsPage');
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

              Text('常用设置放在这一页；更多低频选项收纳在「更多设置」。')
                .fontFamily(this.appFontFamily('常用设置放在这一页；更多低频选项收纳在「更多设置」。'))
                .fontWeight(this.appFontWeight())
                .fontSize(12)
                .fontColor(MijiaOverviewCardText)
                .width('100%')
                .padding({ left: 8, right: 8, top: 4 })
                .textAlign(TextAlign.Center)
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
        title: { mainTitle: '设置', subTitle: undefined },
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
