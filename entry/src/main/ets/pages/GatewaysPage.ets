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
 * 中枢与网关页：展示当前账号下可作为智能家居中枢/网关的设备（网关、中枢、小爱音箱等），
 * 说明米居中网关设备可查看状态，配网、子设备管理与固件升级需在米家官方 App 操作。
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

interface HubDevice {
  did: string;
  name: string;
  model: string;
  roomName: string;
  homeName: string;
  online: boolean;
  fwVersion: string;
  kind: string;
}

@Entry
@Component
struct GatewaysPage {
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

  @State hubs: HubDevice[] = [];
  @State loading: boolean = true;
  @State errorMessage: string = '';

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
    FeedbackLogService.setCurrentPage('中枢与网关');
    this.loadHubs();
  }

  private hubKind(device: XiaomiDevice): string {
    const m: string = device.model.toLowerCase();
    if (m.indexOf('central') >= 0 || m.indexOf('中枢') >= 0) {
      return '中枢网关';
    }
    if (m.indexOf('gateway') >= 0 || m.indexOf('zhwg') >= 0 || m.indexOf('mesh') >= 0 || m.indexOf('hub') >= 0) {
      return '网关';
    }
    if (m.indexOf('wifispeaker') >= 0 || m.indexOf('xiaomimax') >= 0) {
      return '小爱音箱（内置蓝牙网关）';
    }
    return '网关';
  }

  private isHubLike(device: XiaomiDevice): boolean {
    const m: string = device.model.toLowerCase();
    const n: string = device.name;
    if (m.indexOf('gateway') >= 0 || m.indexOf('zhwg') >= 0 || m.indexOf('mesh') >= 0 ||
      m.indexOf('central') >= 0 || m.indexOf('.hub') >= 0 || m.indexOf('wifispeaker') >= 0) {
      return true;
    }
    if (n.indexOf('网关') >= 0 || n.indexOf('中枢') >= 0) {
      return true;
    }
    return false;
  }

  private async loadHubs(): Promise<void> {
    this.loading = true;
    this.errorMessage = '';
    const list: HubDevice[] = [];
    try {
      const map: Record<string, XiaomiDevice> = await xiaomiDataService.getDevices();
      const keys: string[] = Object.keys(map);
      for (let i = 0; i < keys.length; i++) {
        const d: XiaomiDevice = map[keys[i]];
        if (!this.isHubLike(d)) {
          continue;
        }
        const item: HubDevice = {
          did: d.did,
          name: d.name,
          model: d.model,
          roomName: d.roomName,
          homeName: d.homeName,
          online: d.online,
          fwVersion: d.fwVersion,
          kind: this.hubKind(d)
        };
        list.push(item);
      }
      list.sort((a: HubDevice, b: HubDevice) => a.name.localeCompare(b.name));
    } catch (err) {
      Logger.error('load gateways failed, %{public}s',
        err instanceof Error ? err.message : String(err));
      this.errorMessage = '网关列表加载失败，请稍后重试';
    }
    this.hubs = list;
    this.loading = false;
    FeedbackLogService.recordOperation('PAGE', `中枢与网关: ${list.length} 台`);
  }

  @Builder
  hubRow(item: HubDevice, index: number) {
    Row({ space: 12 }) {
      Stack() {
        SymbolGlyph($r('sys.symbol.wifi_router'))
          .fontSize(22)
          .fontColor([item.online ? HwColor.primary : HwColor.textSecondary])
      }
      .width(44)
      .height(44)
      .borderRadius(14)
      .backgroundColor(this.isDarkMode ? '#22354D' : '#E1EEFA')

      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Text(item.name.length > 0 ? item.name : '未命名设备')
            .fontFamily(this.appFontFamily(item.name))
            .fontWeight(this.appFontWeight())
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(HwColor.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '62%' })
          Text(item.online ? '在线' : '离线')
            .fontFamily(this.appFontFamily('在线'))
            .fontWeight(this.appFontWeight())
            .fontSize(11)
            .fontColor(item.online ? '#2BB673' : HwColor.textSecondary)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor(item.online
              ? (this.isDarkMode ? '#173B2E' : '#E2F5EC')
              : (this.isDarkMode ? '#2A2D33' : '#ECEFF3'))
        }
        .alignItems(VerticalAlign.Center)

        Text(`${item.kind}${item.roomName.length > 0 ? ' · ' + item.roomName : ''}${item.homeName.length > 0 ? ' · ' + item.homeName : ''}`)
          .fontFamily(this.appFontFamily('网关'))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`型号 ${item.model}${item.fwVersion.length > 0 ? ' · 固件 ' + item.fwVersion : ''}`)
          .fontFamily(this.appFontFamily('型号'))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 13, bottom: 13 })
    .alignItems(VerticalAlign.Center)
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
                if (this.errorMessage.length > 0) {
                  Text(this.errorMessage)
                    .fontFamily(this.appFontFamily(this.errorMessage))
                    .fontWeight(this.appFontWeight())
                    .fontSize(14)
                    .fontColor(HwColor.danger)
                    .width('100%')
                    .textAlign(TextAlign.Center)
                    .padding({ top: 12 })
                }

                Column({ space: 6 }) {
                  Row({ space: 8 }) {
                    SymbolGlyph($r('sys.symbol.wifi_router'))
                      .fontSize(22)
                      .fontColor([HwColor.primary])
                    Text('中枢与网关')
                      .fontFamily(this.appFontFamily('中枢与网关'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(18)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(HwColor.textPrimary)
                      .layoutWeight(1)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                  Text(this.loading ? '正在获取网关…' : `共 ${this.hubs.length} 台可作为中枢/网关的设备`)
                    .fontFamily(this.appFontFamily('网关'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(13)
                    .fontColor(HwColor.textSecondary)
                }
                .width('100%')
                .padding({ left: 18, right: 18, top: 16, bottom: 16 })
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

                if (this.hubs.length > 0) {
                  Column() {
                    ForEach(this.hubs, (item: HubDevice, index: number) => {
                      Column() {
                        this.hubRow(item, index)
                        if (index < this.hubs.length - 1) {
                          Divider()
                            .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
                            .margin({ left: 72, right: 16 })
                        }
                      }
                    }, (item: HubDevice, index: number) => `${item.did}_${index}`)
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
                }

                if (!this.loading && this.hubs.length === 0) {
                  Column({ space: 8 }) {
                    SymbolGlyph($r('sys.symbol.wifi_router'))
                      .fontSize(34)
                      .opacity(0.85)
                      .fontColor([HwColor.primary])
                    Text('未发现网关或中枢设备')
                      .fontFamily(this.appFontFamily('未发现网关或中枢设备'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(16)
                      .fontColor(HwColor.textPrimary)
                    Text('米家中枢网关、多模网关、Zigbee/蓝牙 Mesh 网关与小爱音箱会显示在这里')
                      .fontFamily(this.appFontFamily('网关'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(HwColor.textSecondary)
                      .textAlign(TextAlign.Center)
                  }
                  .width('100%')
                  .padding({ top: 40, bottom: 24 })
                }

                Column({ space: 6 }) {
                  Row({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.info_circle'))
                      .fontSize(16)
                      .fontColor([HwColor.textSecondary])
                    Text('关于中枢与网关')
                      .fontFamily(this.appFontFamily('关于中枢与网关'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(HwColor.textSecondary)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                  Text('米居会按设备型号与名称识别网关类设备，并显示其在线状态、固件版本与所属房间。添加子设备、配网、重启网关、修改信道与固件升级等管理能力未开放给第三方接口，请在米家官方 App 中操作。')
                    .fontFamily(this.appFontFamily('网关'))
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
        title: { mainTitle: '中枢与网关' },
        menu: {
          value: [{
            content: {
              label: '刷新',
              icon: $r('sys.symbol.arrow_counterclockwise'),
              isEnabled: true,
              action: () => {
                this.loadHubs();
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
