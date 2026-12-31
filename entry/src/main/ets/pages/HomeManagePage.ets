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
 * 家庭管理页：列出账号下全部家庭，可切换当前家庭 / 全部设备聚合视图，
 * 并进入房间管理、家庭成员页面。创建/删除家庭等请在米家官方 App 操作。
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
import { AppSettingsStore } from '../storage/AppSettingsStore';
import { ALL_HOMES_ID, ALL_HOMES_NAME, XiaomiHome } from '../models/XiaomiHomeModels';
import { Logger } from '../utils/Logger';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

@Entry
@Component
struct HomeManagePage {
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

  @State homes: XiaomiHome[] = [];
  @State selectedHomeId: string = '';
  @State loading: boolean = true;
  @State refreshing: boolean = false;
  @State errorMessage: string = '';
  private loadSeq: number = 0;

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
    FeedbackLogService.setCurrentPage('家庭管理');
    this.loadHomes();
  }

  private handleRefresh(): void {
    this.refreshing = true;
    this.loadHomes();
  }

  private async loadHomes(): Promise<void> {
    const seq = ++this.loadSeq;
    if (this.homes.length === 0) {
      this.loading = true;
    }
    this.errorMessage = '';
    try {
      const list: XiaomiHome[] = await xiaomiDataService.getHomes();
      if (seq !== this.loadSeq) {
        return;
      }
      this.homes = list;
      const fromStore = AppSettingsStore.getString('selectedHomeId', '');
      const fromStorage = AppStorage.get<string>('selectedHomeId');
      this.selectedHomeId = fromStorage !== undefined && fromStorage.length > 0 ? fromStorage : fromStore;
      FeedbackLogService.recordOperation('PAGE', `家庭管理: 共 ${list.length} 个家庭`);
    } catch (err) {
      if (seq !== this.loadSeq) {
        return;
      }
      Logger.error('load homes failed, %{public}s',
        err instanceof Error ? err.message : String(err));
      this.errorMessage = '家庭列表加载失败，下拉刷新或点击右上角重试';
    } finally {
      if (seq === this.loadSeq) {
        this.loading = false;
        this.refreshing = false;
      }
    }
  }

  private applySelection(homeId: string, homeName: string): void {
    this.selectedHomeId = homeId;
    AppSettingsStore.setString('selectedHomeId', homeId);
    AppSettingsStore.setString('selectedHomeName', homeName);
    AppStorage.setOrCreate('selectedHomeId', homeId);
    AppStorage.setOrCreate('selectedHomeName', homeName);
    try {
      this.getUIContext().getPromptAction().showToast({ message: `已切换到「${homeName}」` });
    } catch (_err) {
    }
  }

  private homeSubtitle(home: XiaomiHome): string {
    let text = `${home.roomList.length} 个房间 · ${home.dids.length} 台设备`;
    if (home.address.length > 0) {
      text += ` · ${home.address}`;
    }
    return text;
  }

  private deviceTotal(): number {
    let total = 0;
    for (let i = 0; i < this.homes.length; i++) {
      total += this.homes[i].dids.length;
    }
    return total;
  }

  @Builder
  homeRow(home: XiaomiHome) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.house_fill'))
          .fontSize(20)
          .fontColor([this.selectedHomeId === home.homeId ? Color.White : HwColor.primary])
      }
      .width(40)
      .height(40)
      .borderRadius(14)
      .backgroundColor(this.selectedHomeId === home.homeId
        ? HwColor.primary
        : (this.isDarkMode ? '#263244' : '#E3EFFB'))

      Column({ space: 3 }) {
        Row({ space: 8 }) {
          Text(home.name)
            .fontFamily(this.appFontFamily(home.name))
            .fontWeight(FontWeight.Medium)
            .fontSize(16)
            .fontColor(HwColor.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.selectedHomeId === home.homeId) {
            Text('当前')
              .fontFamily(this.appFontFamily('当前'))
              .fontWeight(this.appFontWeight())
              .fontSize(11)
              .fontColor(HwColor.primary)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor(this.isDarkMode ? '#22354D' : '#E1EEFA')
          }
        }
        .alignItems(VerticalAlign.Center)
        Text(this.homeSubtitle(home))
          .fontFamily(this.appFontFamily('家庭'))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.selectedHomeId === home.homeId) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(18)
          .fontColor([HwColor.primary])
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 13, bottom: 13 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.applySelection(home.homeId, home.name);
    })
  }

  @Builder
  homeRowAll() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.house'))
          .fontSize(20)
          .fontColor([this.selectedHomeId === ALL_HOMES_ID ? Color.White : HwColor.primary])
      }
      .width(40)
      .height(40)
      .borderRadius(14)
      .backgroundColor(this.selectedHomeId === ALL_HOMES_ID
        ? HwColor.primary
        : (this.isDarkMode ? '#263244' : '#E3EFFB'))

      Column({ space: 3 }) {
        Text(ALL_HOMES_NAME)
          .fontFamily(this.appFontFamily(ALL_HOMES_NAME))
          .fontWeight(FontWeight.Medium)
          .fontSize(16)
          .fontColor(HwColor.textPrimary)
        Text(`跨家庭聚合 · ${this.homes.length} 个家庭 ${this.deviceTotal()} 台设备`)
          .fontFamily(this.appFontFamily('家庭'))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.selectedHomeId === ALL_HOMES_ID) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(18)
          .fontColor([HwColor.primary])
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 13, bottom: 13 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.applySelection(ALL_HOMES_ID, ALL_HOMES_NAME);
    })
  }

  @Builder
  entryRow(icon: Resource, title: string, onTap: () => void) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(icon)
          .fontSize(18)
          .fontColor([HwColor.primary])
      }
      .width(34)
      .height(34)
      .borderRadius(12)
      .backgroundColor(this.isDarkMode ? '#263244' : '#E3EFFB')

      Text(title)
        .fontFamily(this.appFontFamily(title))
        .fontWeight(this.appFontWeight())
        .fontSize(15)
        .fontColor(HwColor.textPrimary)
        .layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([HwColor.textSecondary])
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 13, bottom: 13 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      onTap();
    })
  }

  build() {
    HdsNavigation() {
      Stack({ alignContent: Alignment.TopStart }) {
        AppBackground()
        Column() {
          Refresh({ refreshing: $$this.refreshing }) {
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
                      SymbolGlyph($r('sys.symbol.house'))
                        .fontSize(22)
                        .fontColor([HwColor.primary])
                      Text('我的家庭')
                        .fontFamily(this.appFontFamily('我的家庭'))
                        .fontWeight(FontWeight.Bold)
                        .fontSize(18)
                        .fontColor(HwColor.textPrimary)
                        .layoutWeight(1)
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)
                    Text(this.loading && this.homes.length === 0
                      ? '正在获取家庭…'
                      : `共 ${this.homes.length} 个家庭 · ${this.deviceTotal()} 台设备 · 点击切换当前家庭`)
                      .fontFamily(this.appFontFamily('家庭'))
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

                  if (this.homes.length > 0) {
                    Column() {
                      ForEach(this.homes, (home: XiaomiHome) => {
                        Column() {
                          this.homeRow(home)
                          Divider()
                            .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
                            .margin({ left: 68, right: 16 })
                        }
                      }, (home: XiaomiHome) => home.homeId)
                      Column() {
                        this.homeRowAll()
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
                  }

                  Column() {
                    this.entryRow($r('sys.symbol.square_grid_2x2'), '房间管理', () => {
                      this.getUIContext().getRouter().pushUrl({ url: 'pages/RoomsPage' });
                    })
                    Divider()
                      .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
                      .margin({ left: 62, right: 16 })
                    this.entryRow($r('sys.symbol.person_2'), '家庭成员', () => {
                      this.getUIContext().getRouter().pushUrl({ url: 'pages/FamilyMembersPage' });
                    })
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
                      Text('关于家庭管理')
                        .fontFamily(this.appFontFamily('关于家庭管理'))
                        .fontWeight(FontWeight.Medium)
                        .fontSize(14)
                        .fontColor(HwColor.textSecondary)
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)
                    Text('米居当前支持查看家庭列表、切换当前家庭与跨家庭聚合视图；创建或删除家庭、设置家庭位置、邀请成员请在米家官方 App 中操作。')
                      .fontFamily(this.appFontFamily('家庭'))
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
                .constraintSize({ maxWidth: 1080 })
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
          .onRefreshing(() => {
            this.handleRefresh();
          })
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
        title: { mainTitle: '家庭管理' },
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
