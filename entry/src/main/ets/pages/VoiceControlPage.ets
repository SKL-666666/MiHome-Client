/*
 * 米居 MiJu — HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 米居 MiJu 项目开发者
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * 语音控制页：说明米居支持的小艺语音/快捷指令能力 & 展示当前家庭可被语音控制的设备。
 * 完整语音助手、唤醒词与训练能力依赖系统小艺与米家官方服务，米居只提供入口与指令示例。
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HwColor, HwSpace } from '../utils/DesignTokens';
import { AppBackground } from '../components/AppBackground';
import { xiaomiDataService } from '../services/XiaomiDataService';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { XiaomiDevice } from '../models/XiaomiHomeModels';
import { Logger } from '../utils/Logger';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

interface VoiceExample {
  title: string;
  hint: string;
}

@Entry
@Component
struct VoiceControlPage {
  private scroller: Scroller = new Scroller();
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
  @StorageLink('cardsFromTop') cardsFromTop: boolean = true;
  @StorageLink('fontMode') fontMode: string = 'system';
  @StorageLink('fontFamilyEn') fontFamilyEn: string = 'system';
  @StorageLink('fontFamilyZh') fontFamilyZh: string = 'system';
  @StorageLink('fontWeightMode') fontWeightMode: string = 'system';
  @StorageLink('fontWeightValue') fontWeightValue: number = 400;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;

  @State deviceNames: string[] = [];
  @State loading: boolean = true;

  private examples: VoiceExample[] = [
    { title: '打开 / 关闭设备', hint: '“小艺小艺，打开客厅的灯” · “关闭空气净化器”' },
    { title: '调节数值', hint: '“把空调调到 26 度” · “风速调高一档”' },
    { title: '执行场景', hint: '“小艺小艺，执行回家模式”' }
  ];

  private appFontFamily(content: string): string {
    return resolveAppFontFamily(content, this.fontMode, this.fontFamilyZh, this.fontFamilyEn);
  }

  private appFontWeight(): number {
    return this.fontWeightMode === 'custom' ? this.fontWeightValue : 400;
  }

  private topOffset(): number {
    return 56 + this.statusBarHeight;
  }

  aboutToAppear(): void {
    FeedbackLogService.setCurrentPage('语音控制');
    this.loadDevices();
  }

  private async loadDevices(): Promise<void> {
    this.loading = true;
    const names: string[] = [];
    try {
      const map: Record<string, XiaomiDevice> = await xiaomiDataService.getDevices();
      const keys: string[] = Object.keys(map);
      for (let i = 0; i < keys.length; i++) {
        const device: XiaomiDevice = map[keys[i]];
        if (device.name.length > 0) {
          names.push(device.name);
        }
      }
      names.sort();
    } catch (err) {
      Logger.error('load voice devices failed, %{public}s',
        err instanceof Error ? err.message : String(err));
    }
    this.deviceNames = names;
    this.loading = false;
  }

  build() {
    HdsNavigation() {
      Stack({ alignContent: Alignment.TopStart }) {
        AppBackground()
        Column() {
          Scroll(this.scroller) {
            Column({ space: 0 }) {
              Blank().height(this.topOffset())
              Column({ space: 12 }) {
                // 概览卡
                Column({ space: 8 }) {
                  Row({ space: 10 }) {
                    Stack() {
                      SymbolGlyph($r('sys.symbol.mic'))
                        .fontSize(24)
                        .fontColor(['#FFFFFF'])
                    }
                    .width(44)
                    .height(44)
                    .borderRadius(22)
                    .backgroundColor(this.isDarkMode ? '#2F4A6A' : '#4A90D9')

                    Column({ space: 2 }) {
                      Text('小艺语音与快捷指令')
                        .fontFamily(this.appFontFamily('小艺语音与快捷指令'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(HwColor.textPrimary)
                      Text('米居已接入小艺意图与快捷指令入口')
                        .fontFamily(this.appFontFamily('米居已接入小艺意图与快捷指令入口'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(12)
                        .fontColor(HwColor.textSecondary)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)

                  Text('通过手机对麦克风说“小艺小艺 + 指令”，或在小艺 App 的快捷指令中使用米居提供的指令，即可控制米家设备与执行智能场景。唤醒词、语音识别与训练由系统小艺及米家官方服务提供，米居不采集也不上传你的语音。')
                    .fontFamily(this.appFontFamily('语音说明'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(13)
                    .lineHeight(20)
                    .fontColor(HwColor.textSecondary)
                    .width('100%')
                }
                .width('100%')
                .padding({ left: 18, right: 18, top: 18, bottom: 18 })
                .alignItems(HorizontalAlign.Start)
                .borderRadius(20)
                .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)

                // 指令示例
                Column({ space: 0 }) {
                  ForEach(this.examples, (item: VoiceExample, index: number) => {
                    Column() {
                      Row({ space: 12 }) {
                        Stack() {
                          SymbolGlyph($r('sys.symbol.speaker'))
                            .fontSize(18)
                            .fontColor([HwColor.primary])
                        }
                        .width(38)
                        .height(38)
                        .borderRadius(12)
                        .backgroundColor(this.isDarkMode ? '#22354D' : '#E1EEFA')

                        Column({ space: 3 }) {
                          Text(item.title)
                            .fontFamily(this.appFontFamily(item.title))
                            .fontWeight(this.appFontWeight())
                            .fontSize(15)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(HwColor.textPrimary)
                          Text(item.hint)
                            .fontFamily(this.appFontFamily('语音'))
                            .fontWeight(this.appFontWeight())
                            .fontSize(12)
                            .fontColor(HwColor.textSecondary)
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                        }
                        .alignItems(HorizontalAlign.Start)
                        .layoutWeight(1)
                      }
                      .width('100%')
                      .padding({ left: 16, right: 16, top: 13, bottom: 13 })
                      .alignItems(VerticalAlign.Center)
                      if (index < this.examples.length - 1) {
                        Divider()
                          .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
                          .margin({ left: 66, right: 16 })
                      }
                    }
                  }, (item: VoiceExample, index: number) => `${item.title}_${index}`)
                }
                .width('100%')
                .borderRadius(20)
                .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)

                // 可被控制的设备
                Column({ space: 0 }) {
                  Row() {
                    Text('当前家庭可被语音控制的设备')
                      .fontFamily(this.appFontFamily('当前家庭可被语音控制的设备'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(HwColor.textPrimary)
                      .layoutWeight(1)
                    Text(this.loading ? '加载中…' : `${this.deviceNames.length} 台`)
                      .fontFamily(this.appFontFamily('设备'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(HwColor.textSecondary)
                  }
                  .width('100%')
                  .padding({ left: 16, right: 16, top: 14, bottom: 10 })

                  if (!this.loading && this.deviceNames.length === 0) {
                    Text('暂无可控设备，登录并加载设备后显示')
                      .fontFamily(this.appFontFamily('暂无可控设备'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(13)
                      .fontColor(HwColor.textSecondary)
                      .width('100%')
                      .padding({ left: 16, right: 16, top: 6, bottom: 16 })
                  } else {
                    ForEach(this.deviceNames.slice(0, 24), (name: string, index: number) => {
                      Column() {
                        Row({ space: 10 }) {
                          SymbolGlyph($r('sys.symbol.house'))
                            .fontSize(16)
                            .fontColor([HwColor.textSecondary])
                          Text(name)
                            .fontFamily(this.appFontFamily(name))
                            .fontWeight(this.appFontWeight())
                            .fontSize(14)
                            .fontColor(HwColor.textPrimary)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .layoutWeight(1)
                        }
                        .width('100%')
                        .padding({ left: 16, right: 16, top: 11, bottom: 11 })
                        .alignItems(VerticalAlign.Center)
                        if (index < Math.min(this.deviceNames.length, 24) - 1) {
                          Divider()
                            .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
                            .margin({ left: 42, right: 16 })
                        }
                      }
                    }, (name: string, index: number) => `${name}_${index}`)
                  }
                }
                .width('100%')
                .borderRadius(20)
                .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)

                // 入口按钮
                Row({ space: 10 }) {
                  SymbolGlyph($r('sys.symbol.mic'))
                    .fontSize(18)
                    .fontColor([HwColor.primary])
                  Text('打开卡片与小艺指令管理')
                    .fontFamily(this.appFontFamily('打开卡片与小艺指令管理'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(HwColor.textPrimary)
                    .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(16)
                    .fontColor([HwColor.textSecondary])
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 15, bottom: 15 })
                .alignItems(VerticalAlign.Center)
                .borderRadius(20)
                .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)
                .onClick(() => {
                  FeedbackLogService.recordOperation('UI', '进入卡片与小艺指令管理');
                  this.getUIContext().getRouter().pushUrl({ url: 'pages/WidgetManagePage' });
                })

                Text('提示：你也可以把设备添加到「桌面卡片与小艺指令」中，复制专属指令后绑定到小艺、NFC 标签或桌面快捷方式。')
                  .fontFamily(this.appFontFamily('提示'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor(HwColor.textSecondary)
                  .width('100%')
                  .padding({ left: 4, right: 4 })
              }
              .width('100%')
              .constraintSize({
                maxWidth: 1080
              })
              .padding({ left: HwSpace.lg, right: HwSpace.lg, top: HwSpace.lg, bottom: HwSpace.xl })
            }
            .width('100%')
          }
          .width('100%')
          .height('100%')
          .align(this.cardsFromTop ? Alignment.Top : Alignment.Center)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Transparent)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .keyboardShortcut(FunctionKey.ESC, [], () => {
        this.getUIContext().getRouter().back();
      })
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      style: gradientBlurStyle(this.isDarkMode),
      content: {
        title: { mainTitle: '语音控制' },
        menu: {
          value: [{
            content: {
              label: '刷新',
              icon: $r('sys.symbol.arrow_counterclockwise'),
              isEnabled: true,
              action: () => {
                this.loadDevices();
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
