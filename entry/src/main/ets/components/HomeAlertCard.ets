/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HwColor, HwSpace, MijiaOverviewCardPressed } from '../utils/DesignTokens';
import {
  buildCardPointLightEffect,
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

@Component
export struct HomeCloudMessageCard {
  @Prop title: string = '';
  @Prop desc: string = '';
  @Prop timeText: string = '';
  @Prop unread: boolean = false;
  @Prop isDarkMode: boolean = false;
  @Prop glassCardEnabled: boolean = true;
  @Prop immersiveLightEnabled: boolean = true;
  @Prop titleFontFamily: string = '';
  @Prop descFontFamily: string = '';
  @Prop timeFontFamily: string = '';
  @Prop baseFontWeight: number = 400;
  onTap: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.envelope')).fontSize(20).opacity(this.unread ? 1.0 : 0.6).fontColor([HwColor.primary])
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .backgroundColor(this.unread
        ? HwColor.accentFill
        : (this.isDarkMode ? '#252E38' : '#F2F4F7'))
      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Text(this.title)
            .fontFamily(this.titleFontFamily)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(HwColor.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Blank()
          if (this.unread) {
            Circle()
              .width(8)
              .height(8)
              .fill(HwColor.primary)
          }
          Text(this.timeText)
            .fontFamily(this.timeFontFamily)
            .fontWeight(this.baseFontWeight)
            .fontSize(12)
            .fontColor(HwColor.textSecondary)
            .maxLines(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        if (this.desc.length > 0) {
          Text(this.desc)
            .fontFamily(this.descFontFamily)
            .fontWeight(this.baseFontWeight)
            .fontSize(12)
            .fontColor(HwColor.textSecondary)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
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
    .alignItems(VerticalAlign.Top)
    .onClick(() => {
      this.onTap();
    })
  }
}

@Component
export struct HomeDeviceAlertCard {
  @Prop title: string = '';
  @Prop roomName: string = '';
  @Prop detail: string = '';
  @Prop isWarn: boolean = false;
  @Prop isDarkMode: boolean = false;
  @Prop glassCardEnabled: boolean = true;
  @Prop immersiveLightEnabled: boolean = true;
  @Prop titleFontFamily: string = '';
  @Prop roomFontFamily: string = '';
  @Prop detailFontFamily: string = '';
  @Prop baseFontWeight: number = 400;
  onTap: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(this.isWarn ? $r('sys.symbol.exclamationmark_triangle_fill') : $r('sys.symbol.info_circle')).fontSize(20).fontColor([HwColor.danger])
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .backgroundColor(this.isWarn
        ? (this.isDarkMode ? '#332914' : '#FEF3C7')
        : HwColor.accentFill)
      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Text(this.title)
            .fontFamily(this.titleFontFamily)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(HwColor.textPrimary)
          if (this.roomName.length > 0) {
            Text(this.roomName)
              .fontFamily(this.roomFontFamily)
              .fontWeight(this.baseFontWeight)
              .fontSize(12)
              .fontColor(HwColor.textSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        Text(this.detail)
          .fontFamily(this.detailFontFamily)
          .fontWeight(this.baseFontWeight)
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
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
    .stateStyles({
      pressed: {
        .backgroundColor(MijiaOverviewCardPressed)
      },
      normal: {
        .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
      }
    })
    .onClick(() => {
      this.onTap();
    })
  }
}
