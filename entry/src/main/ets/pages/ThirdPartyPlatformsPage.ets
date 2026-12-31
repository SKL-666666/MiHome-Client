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
 * 连接三方平台页：对应米家「我的 → 连接三方平台」入口，展示当前支持/规划中的第三方生态与说明。
 * 账号授权与绑定由米家官方云服务控制，米居暂不提供直接绑定；此页用于告知能力边界与引导。
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HwColor, HwSpace } from '../utils/DesignTokens';
import { AppBackground } from '../components/AppBackground';
import { FeedbackLogService } from '../services/FeedbackLogService';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

interface PlatformInfo {
  key: string;
  name: string;
  tag: string;
  desc: string;
  available: boolean;
}

@Entry
@Component
struct ThirdPartyPlatformsPage {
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

  private platforms: PlatformInfo[] = [
    {
      key: 'matter',
      name: 'Matter 生态',
      tag: '标准协议',
      desc: '米家正逐步接入 Matter 标准。通过米家认证的 Matter 设备在绑定后会同步到米居设备列表；Matter 设备的配网、桥接与多管理员管理需在米家官方 App 或系统 Matter 平台完成。',
      available: true
    },
    {
      key: 'apple',
      name: 'Apple 家庭',
      tag: '需官方 App 配置',
      desc: '部分米家网关支持把子设备桥接到 Apple 家庭。桥接开关、二维码配对与固件要求需在米家官方 App 中设置；完成桥接后米居仍可正常控制同一批设备。',
      available: false
    },
    {
      key: 'google',
      name: 'Google Home',
      tag: '未接入',
      desc: '面向海外用户，米家账号与 Google Home 的绑定、授权及设备同步由官方服务端完成，第三方客户端无法代为授权。',
      available: false
    },
    {
      key: 'alexa',
      name: 'Amazon Alexa',
      tag: '未接入',
      desc: '面向海外用户，需在米家官方 App 内绑定 Alexa 账号并授权技能，米居暂不提供该流程。',
      available: false
    },
    {
      key: 'voice',
      name: '天猫精灵 / 小度等语音平台',
      tag: '需官方 App 配置',
      desc: '第三方语音平台通常通过米家账号授权来发现设备。请在对应语音 App 中搜索米家技能并完成账号绑定；绑定后设备控制走云端，米居内无需额外设置。',
      available: false
    },
    {
      key: 'homeassistant',
      name: 'Home Assistant',
      tag: '未接入',
      desc: '米家未开放官方 Home Assistant 集成接口；社区方案依赖非公开协议，存在稳定性与账号安全风险，米居不内置此类接入。',
      available: false
    }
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
    FeedbackLogService.setCurrentPage('连接三方平台');
    FeedbackLogService.recordOperation('PAGE', '查看连接三方平台');
  }

  private platformIcon(key: string): Resource {
    if (key === 'matter') {
      return $r('sys.symbol.square_on_square_fill');
    }
    if (key === 'apple') {
      return $r('sys.symbol.house');
    }
    if (key === 'google') {
      return $r('sys.symbol.display');
    }
    if (key === 'alexa') {
      return $r('sys.symbol.speaker');
    }
    if (key === 'voice') {
      return $r('sys.symbol.mic');
    }
    return $r('sys.symbol.robot');
  }

  @Builder
  platformRow(item: PlatformInfo, index: number) {
    Column({ space: 8 }) {
      Row({ space: 12 }) {
        Stack() {
          SymbolGlyph(this.platformIcon(item.key))
            .fontSize(20)
            .fontColor([item.available ? HwColor.primary : HwColor.textSecondary])
        }
        .width(40)
        .height(40)
        .borderRadius(13)
        .backgroundColor(this.isDarkMode ? '#22354D' : '#E1EEFA')

        Row({ space: 8 }) {
          Text(item.name)
            .fontFamily(this.appFontFamily(item.name))
            .fontWeight(this.appFontWeight())
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(HwColor.textPrimary)
            .layoutWeight(1)
          Text(item.tag)
            .fontFamily(this.appFontFamily(item.tag))
            .fontWeight(this.appFontWeight())
            .fontSize(11)
            .fontColor(item.available ? '#2BB673' : HwColor.textSecondary)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor(item.available
              ? (this.isDarkMode ? '#173B2E' : '#E2F5EC')
              : (this.isDarkMode ? '#2A2D33' : '#ECEFF3'))
        }
        .alignItems(VerticalAlign.Center)
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(item.desc)
        .fontFamily(this.appFontFamily('三方平台'))
        .fontWeight(this.appFontWeight())
        .fontSize(13)
        .lineHeight(20)
        .fontColor(HwColor.textSecondary)
        .width('100%')
        .padding({ left: 2 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .alignItems(HorizontalAlign.Start)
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
                Column({ space: 8 }) {
                  Row({ space: 10 }) {
                    Stack() {
                      SymbolGlyph($r('sys.symbol.square_on_square_fill'))
                        .fontSize(22)
                        .fontColor(['#FFFFFF'])
                    }
                    .width(44)
                    .height(44)
                    .borderRadius(22)
                    .backgroundColor(this.isDarkMode ? '#2F4A6A' : '#4A90D9')

                    Column({ space: 2 }) {
                      Text('连接三方平台')
                        .fontFamily(this.appFontFamily('连接三方平台'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(HwColor.textPrimary)
                      Text('把米家设备接入其他智能家居生态')
                        .fontFamily(this.appFontFamily('把米家设备接入其他智能家居生态'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(12)
                        .fontColor(HwColor.textSecondary)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)

                  Text('米家对第三方平台的开放以官方授权为准。米居作为一个第三方米家客户端，能读取并控制你账号下已经绑定的米家设备，但不具备代替米家官方完成平台授权、账号绑定或创建桥接的能力。')
                    .fontFamily(this.appFontFamily('三方平台说明'))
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

                Column() {
                  ForEach(this.platforms, (item: PlatformInfo, index: number) => {
                    Column() {
                      this.platformRow(item, index)
                      if (index < this.platforms.length - 1) {
                        Divider()
                          .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
                          .margin({ left: 68, right: 16 })
                      }
                    }
                  }, (item: PlatformInfo, index: number) => `${item.key}_${index}`)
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

                Column({ space: 6 }) {
                  Row({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.info_circle'))
                      .fontSize(16)
                      .fontColor([HwColor.textSecondary])
                    Text('想要接入其他平台？')
                      .fontFamily(this.appFontFamily('想要接入其他平台？'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(HwColor.textSecondary)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                  Text('请前往米家官方 App →「我的」→「连接三方平台」查看并开启对应平台。完成授权后，相关设备仍会出现在米居的设备列表中，可继续用米居控制与查看状态。')
                    .fontFamily(this.appFontFamily('三方平台'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(13)
                    .lineHeight(20)
                    .fontColor(HwColor.textSecondary)
                    .width('100%')
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 14, bottom: 14 })
                .borderRadius(16)
                .backgroundColor(this.isDarkMode ? '#1F2023' : '#EEF4FB')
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
        title: { mainTitle: '连接三方平台' },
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
