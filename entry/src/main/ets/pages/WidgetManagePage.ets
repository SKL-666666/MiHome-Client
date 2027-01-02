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
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { HwColor, HwSpace } from '../utils/DesignTokens';
import { AppBackground } from '../components/AppBackground';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

interface CardSizeInfo {
  size: string;
  title: string;
  desc: string;
}

interface HowToStep {
  title: string;
  desc: string;
}

@Entry
@Component
struct WidgetManagePage {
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

  private readonly sizes: CardSizeInfo[] = [
    { size: '1×2', title: '横条卡片', desc: '一行显示一台设备（图标、名称、开关）或一个场景，适合放最常用的设备或自动化任务。' },
    { size: '2×2', title: '方形卡片', desc: '温湿度传感器直接显示温度与湿度；设备显示图标、名称、状态与开关；场景卡最多显示 2 个场景。' },
    { size: '2×4', title: '宽幅卡片', desc: '一台设备的大卡片（图标、名称、状态与开关），或场景卡最多显示 4 个场景。' }
  ];

  private readonly steps: HowToStep[] = [
    { title: '添加卡片', desc: '长按 米居 应用图标，选择「服务卡片」→「米居 家庭概览」或「米居 快捷场景」→ 选 1×2 / 2×2 / 2×4 规格添加到桌面；也可在桌面空白处长按或双指捏合进入编辑后添加。' },
    { title: '选择内容', desc: '长按已添加的卡片选择「编辑」，在页面里点选要显示的设备，或勾选要显示的场景，选完立即生效，返回桌面即可看到变化。' },
    { title: '卡片操作', desc: '设备卡片可直接开关设备或查看温湿度读数；场景卡片每行都有「执行」按钮，点一下即可运行场景，卡片内的「＋ 添加场景」也能进入编辑页。' }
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
    FeedbackLogService.setCurrentPage('桌面卡片');
  }

  @Builder
  noticeCard() {
    Row({ space: 12 }) {
      Stack() {
        SymbolGlyph($r('sys.symbol.square_grid_2x2'))
          .fontSize(20)
          .fontColor([HwColor.primary])
      }
      .width(40)
      .height(40)
      .borderRadius(12)
      .backgroundColor(this.isDarkMode ? '#22354D' : '#E1EEFA')

      Column({ space: 3 }) {
        Text('桌面卡片')
          .fontFamily(this.appFontFamily('桌面卡片'))
          .fontWeight(this.appFontWeight())
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
        Text('如需添加桌面卡片，请长按应用图标后添加默认桌面卡片，再长按桌面卡片进入编辑模式')
          .fontFamily(this.appFontFamily('如需添加桌面卡片'))
          .fontWeight(this.appFontWeight())
          .fontSize(13)
          .lineHeight(20)
          .fontColor(HwColor.textSecondary)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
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
  }

  @Builder
  sectionTitle(main: string, sub: string) {
    Row() {
      Column({ space: 2 }) {
        Text(main)
          .fontFamily(this.appFontFamily(main))
          .fontWeight(this.appFontWeight())
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
        Text(sub)
          .fontFamily(this.appFontFamily(sub))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 8 })
  }

  @Builder
  sizeRow(item: CardSizeInfo, index: number) {
    Column() {
      Row({ space: 12 }) {
        Text(item.size)
          .fontFamily(this.appFontFamily(item.size))
          .fontWeight(FontWeight.Medium)
          .fontSize(14)
          .fontColor(HwColor.primary)
          .textAlign(TextAlign.Center)
          .width(56)
          .height(40)
          .borderRadius(12)
          .backgroundColor(this.isDarkMode ? '#22354D' : '#E1EEFA')
        Column({ space: 3 }) {
          Text(item.title)
            .fontFamily(this.appFontFamily(item.title))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .fontColor(HwColor.textPrimary)
          Text(item.desc)
            .fontFamily(this.appFontFamily(item.desc))
            .fontWeight(this.appFontWeight())
            .fontSize(12)
            .lineHeight(18)
            .fontColor(HwColor.textSecondary)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Center)
      if (index < this.sizes.length - 1) {
        Divider()
          .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
          .margin({ left: 84, right: 16 })
      }
    }
    .width('100%')
  }

  @Builder
  colorRow() {
    Row({ space: 12 }) {
      Row() {
        Column()
          .width(18)
          .height(18)
          .borderRadius(6)
          .backgroundColor('#FFFFFF')
          .border({ width: 1, color: '#DDE5EF' })
        Text('浅色模式')
          .fontFamily(this.appFontFamily('浅色模式'))
          .fontWeight(this.appFontWeight())
          .fontSize(13)
          .fontColor(HwColor.textPrimary)
          .margin({ left: 8 })
      }
      .layoutWeight(1)

      Row() {
        Column()
          .width(18)
          .height(18)
          .borderRadius(6)
          .backgroundColor('#1C1C1E')
          .border({ width: 1, color: '#33FFFFFF' })
        Text('深色模式')
          .fontFamily(this.appFontFamily('深色模式'))
          .fontWeight(this.appFontWeight())
          .fontSize(13)
          .fontColor(HwColor.textPrimary)
          .margin({ left: 8 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)

    Text('卡片配色跟随系统浅色 / 深色模式自动切换：浅色为白底深色文字，深色为深色底浅色文字；设备图标、状态文字与开关按钮在两种模式下均已适配。')
      .fontFamily(this.appFontFamily('卡片配色'))
      .fontWeight(this.appFontWeight())
      .fontSize(12)
      .lineHeight(18)
      .fontColor(HwColor.textSecondary)
      .width('100%')
      .padding({ left: 16, right: 16, top: 2, bottom: 14 })
  }

  @Builder
  stepRow(item: HowToStep, index: number) {
    Column() {
      Row({ space: 10 }) {
        Text(`${index + 1}`)
          .fontWeight(FontWeight.Medium)
          .fontSize(14)
          .fontColor(HwColor.primary)
          .textAlign(TextAlign.Center)
          .width(28)
          .height(28)
          .borderRadius(14)
          .backgroundColor(this.isDarkMode ? '#22354D' : '#E1EEFA')
        Column({ space: 2 }) {
          Text(item.title)
            .fontFamily(this.appFontFamily(item.title))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .fontColor(HwColor.textPrimary)
          Text(item.desc)
            .fontFamily(this.appFontFamily(item.desc))
            .fontWeight(this.appFontWeight())
            .fontSize(12)
            .lineHeight(18)
            .fontColor(HwColor.textSecondary)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Top)
      if (index < this.steps.length - 1) {
        Divider()
          .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
          .margin({ left: 54, right: 16 })
      }
    }
    .width('100%')
  }

  build() {
    HdsNavigation() {
      Stack({ alignContent: Alignment.TopStart }) {
        AppBackground()
        Column() {
          Scroll(this.scroller) {
            Column({ space: 12 }) {
              Blank().height(this.topOffset())

              this.noticeCard()

              Column() {
                this.sectionTitle('三种规格', '按桌面空间选择 1×2、2×2 或 2×4')
                ForEach(this.sizes, (item: CardSizeInfo, index: number) => {
                  this.sizeRow(item, index)
                }, (item: CardSizeInfo) => item.size)
              }
              .width('100%')
              .padding({ bottom: 6 })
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
                this.sectionTitle('颜色适配', '浅色 / 深色模式自动切换')
                this.colorRow()
              }
              .width('100%')
              .padding({ bottom: 6 })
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
                this.sectionTitle('如何添加', '长按应用图标添加卡片，长按卡片选「编辑」更换内容')
                ForEach(this.steps, (item: HowToStep, index: number) => {
                  this.stepRow(item, index)
                }, (item: HowToStep) => item.title)
              }
              .width('100%')
              .padding({ bottom: 6 })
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
            .width('100%')
            .constraintSize({ maxWidth: 1080 })
            .padding({ left: HwSpace.lg, right: HwSpace.lg, top: HwSpace.lg, bottom: HwSpace.xl })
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
        title: { mainTitle: '桌面卡片' },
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
