/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HwColor, HwSpace, MijiaOverviewCardPressed, MijiaOverviewCardText, MijiaOverviewCardValue } from '../utils/DesignTokens';
import { IconCircleButton } from './IconCircleButton';
import {
  buildCardPointLightEffect,
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

@Component
export struct HomeLocalSceneCard {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop titleFontFamily: string = '';
  @Prop subtitleFontFamily: string = '';
  @Prop actionFontFamily: string = '';
  @Prop baseFontWeight: number = 400;
  @Prop isDarkMode: boolean = false;
  @Prop glassCardEnabled: boolean = true;
  @Prop immersiveLightEnabled: boolean = true;
  @Prop leftHandMode: boolean = false;
  onDelete: () => void = () => {};
  onRun: () => void = () => {};

  @Builder
  runPill() {
    Row({ space: 4 }) {
      Text('执行')
        .fontFamily(this.actionFontFamily)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(HwColor.accentText)
    }
    .height(44)
    .padding({ left: 16, right: 16 })
    .borderRadius(22)
    .backgroundColor(HwColor.accentFill)
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.onRun();
    })
  }

  build() {
    Row({ space: 12 }) {
      if (this.leftHandMode) {
        this.runPill()
      } else {
        SymbolGlyph($r('sys.symbol.house_fill')).fontSize(22).fontColor([HwColor.primary])
      }
      Column({ space: 4 }) {
        Text(this.title)
          .fontFamily(this.titleFontFamily)
          .fontWeight(this.baseFontWeight)
          .fontSize(16)
          .fontColor(HwColor.textPrimary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.subtitle)
          .fontFamily(this.subtitleFontFamily)
          .fontWeight(this.baseFontWeight)
          .fontSize(12)
          .fontColor(MijiaOverviewCardText)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      IconCircleButton({
        symbol: $r('sys.symbol.trash'),
        buttonSize: 32,
        iconSize: 16,
        tint: MijiaOverviewCardText,
        onAction: () => {
          this.onDelete();
        }
      })
      if (!this.leftHandMode) {
        this.runPill()
      }
    }
    .width('100%')
    .padding(HwSpace.lg)
    .borderRadius(20)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .visualEffect(buildCardPointLightEffect(this.immersiveLightEnabled, this.isDarkMode))
    .attributeModifier(cardMaterialModifier(
      this.glassCardEnabled,
      this.immersiveLightEnabled,
      this.isDarkMode,
      false,
      true
    ))
    .animation({ duration: 240, curve: Curve.EaseInOut })
    .stateStyles({
      pressed: {
        .backgroundColor(MijiaOverviewCardPressed)
      },
      normal: {
        .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
      }
    })
  }
}

@Component
export struct HomeCloudSceneCard {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop titleFontFamily: string = '';
  @Prop subtitleFontFamily: string = '';
  @Prop actionFontFamily: string = '';
  @Prop baseFontWeight: number = 400;
  @Prop isDarkMode: boolean = false;
  @Prop glassCardEnabled: boolean = true;
  @Prop immersiveLightEnabled: boolean = true;
  @Prop leftHandMode: boolean = false;
  /** 云端自动化：卡片内启用 / 停用开关（官方智能页自动化卡片同款） */
  @Prop sceneEnabled: boolean = true;
  @Prop showEnabledToggle: boolean = false;
  @Prop toggleBusy: boolean = false;
  onRun: () => void = () => {};
  onToggleEnabled: (on: boolean) => void = () => {};

  @Builder
  runPill() {
    Row({ space: 4 }) {
      Text('执行')
        .fontFamily(this.actionFontFamily)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(HwColor.accentText)
    }
    .height(44)
    .padding({ left: 16, right: 16 })
    .borderRadius(22)
    .backgroundColor(HwColor.accentFill)
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.onRun();
    })
  }

  /** 官方米家智能页「自动化」卡片：首行标题，次行绿色闹钟 + 执行 + 右侧开关；暗色 #232323 大字卡 */
  @Builder
  officialAutoCard() {
    Column() {
      Text(this.title)
        .fontFamily(this.titleFontFamily)
        .fontWeight(FontWeight.Medium)
        .fontSize(17)
        .fontColor(this.isDarkMode ? '#FFFFFF' : '#1B1F24')
        .lineHeight(24)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Row() {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.alarm_fill'))
            .fontSize(22)
            .fontColor([this.isDarkMode ? '#4CD69A' : '#2BB673'])
          Row({ space: 2 }) {
            SymbolGlyph($r('sys.symbol.play_fill'))
              .fontSize(9)
              .fontColor([this.isDarkMode ? '#8E8E93' : '#98A2AE'])
            Text('执行')
              .fontFamily(this.actionFontFamily)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.isDarkMode ? '#C7C7CC' : '#5A6470')
          }
          .height(28)
          .padding({ left: 6, right: 8 })
          .borderRadius(14)
          .backgroundColor(this.isDarkMode ? '#1FFFFFFF' : '#F0F4F9')
          .alignItems(VerticalAlign.Center)
          .accessibilityText('执行')
          .onClick(() => {
            this.onRun();
          })
        }
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.sceneEnabled })
          .selectedColor('#33C481')
          .enabled(!this.toggleBusy)
          .onChange((isOn: boolean) => {
            if (isOn !== this.sceneEnabled) {
              this.onToggleEnabled(isOn);
            }
          })
      }
      .width('100%')
      .margin({ top: 12 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 15, bottom: 13 })
    .borderRadius(20)
    .backgroundColor(this.isDarkMode ? '#1C1C1E' : '#FFFFFF')
    .animation({ duration: 240, curve: Curve.EaseInOut })
  }

  @Builder
  manualCard() {
    Row({ space: 14 }) {
      if (this.leftHandMode) {
        this.runPill()
      } else {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.bolt_fill')).fontSize(20).fontColor([HwColor.primary])
        }
        .width(38)
        .height(38)
        .borderRadius(12)
        .backgroundColor(HwColor.accentFill)
      }

      Column({ space: 3 }) {
        Text(this.title)
          .fontFamily(this.titleFontFamily)
          .fontWeight(FontWeight.Medium)
          .fontSize(16)
          .fontColor(HwColor.textPrimary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.subtitle)
          .fontFamily(this.subtitleFontFamily)
          .fontWeight(this.baseFontWeight)
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.leftHandMode) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.bolt_fill')).fontSize(20).fontColor([HwColor.primary])
        }
        .width(38)
        .height(38)
        .borderRadius(12)
        .backgroundColor(HwColor.accentFill)
      } else {
        this.runPill()
      }
    }
    .width('100%')
    .padding(HwSpace.lg)
    .borderRadius(20)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .visualEffect(buildCardPointLightEffect(this.immersiveLightEnabled, this.isDarkMode))
    .attributeModifier(cardMaterialModifier(
      this.glassCardEnabled,
      this.immersiveLightEnabled,
      this.isDarkMode,
      false,
      true
    ))
    .animation({ duration: 240, curve: Curve.EaseInOut })
    .stateStyles({
      pressed: {
        .backgroundColor(MijiaOverviewCardPressed)
      },
      normal: {
        .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
      }
    })
  }

  build() {
    if (this.showEnabledToggle) {
      this.officialAutoCard()
    } else {
      this.manualCard()
    }
  }
}
