/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { RouterStatus, routerSpeeds } from '../utils/RouterStatus';
import { HwColor } from '../utils/DesignTokens';
import {
  buildCardPointLightEffect,
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  deviceCardBackground
} from '../utils/SystemMaterial';

@Component
export struct HomeDeviceCard {
  @Prop appearance: string = 'classic';
  @Prop router: boolean = false;
  @Prop routerReading: RouterStatus | undefined = undefined;
  @Prop displayName: string = '';
  @Prop locationText: string = '未分配房间';
  @Prop statusText: string = '';
  @Prop readoutText: string = '';
  @Prop showStatus: boolean = false;
  @Prop @Watch('onIconUrlChange') iconUrl: string = '';
  @Prop fallbackIcon: Resource = $r('app.media.ic_dev_generic');
  @Prop online: boolean = false;
  @Prop isFavorite: boolean = false;
  @Prop hasQuickSwitch: boolean = false;
  @Prop isPowerKnown: boolean = false;
  @Prop isPowerOn: boolean = false;
  @Prop isPending: boolean = false;
  @Prop isWirelessSwitch: boolean = false;
  @Prop airerMotionKind: string = '';
  @Prop airerBusy: boolean = false;
  @Prop isDarkMode: boolean = false;
  @Prop glassCardEnabled: boolean = true;
  @Prop immersiveLightEnabled: boolean = true;
  @Prop leftHandMode: boolean = false;
  @Prop nameFontFamily: string = '';
  @Prop textPrimaryColor: ResourceColor = HwColor.textPrimary;
  @Prop textSecondaryColor: ResourceColor = HwColor.textSecondary;
  @State private iconLoadFailed: boolean = false;
  onOpen: () => void = () => {};
  onToggle: () => void = () => {};
  onAirerCommand: (kind: string) => void = (): void => {};

  onIconUrlChange(): void {
    this.iconLoadFailed = false;
  }

  @Builder
  deviceIconBlock() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.iconUrl.length > 0 && !this.iconLoadFailed) {
        Image(this.iconUrl)
          .width(50)
          .height(50)
          .objectFit(ImageFit.Contain)
          .opacity(this.online ? 1 : 0.45)
          .accessibilityLevel('no')
          .onError(() => {
            this.iconLoadFailed = true;
          })
      } else {
        Image(this.fallbackIcon)
          .width(46)
          .height(46)
          .objectFit(ImageFit.Contain)
          .opacity(this.online ? 1 : 0.48)
          .accessibilityLevel('no')
      }
    }
    .width(50)
    .height(50)
  }

  @Builder
  routerCount() {
    Text(this.routerReading?.count + ' 台在线')
      .fontSize(12)
      .fontColor(this.textSecondaryColor)
      .margin({ top: 5 })
  }

  build() {
    if (this.appearance === 'tank') {
      this.tankCard()
    } else if (this.appearance === 'airer') {
      this.airerCard()
    } else if (this.appearance === 'rooms' || this.appearance === 'scenes') {
      this.deviceRow()
    } else if (this.appearance === 'official') {
      this.officialCard()
    } else {
      this.classicCard()
    }
  }

  private airerStatusLabel(): string {
    if (!this.online) return '离线';
    if (this.airerMotionKind === 'up') return '上升中';
    if (this.airerMotionKind === 'down') return '下降中';
    if (this.airerMotionKind === 'pause') return '已停止';
    return '状态未知';
  }

  private airerStatusColor(): ResourceColor {
    if (!this.online) return '#D97706';
    if (this.airerMotionKind === 'up' || this.airerMotionKind === 'down') return HwColor.primary;
    return this.textSecondaryColor;
  }

  @Builder
  airerCommandButton(label: string, icon: Resource, kind: string) {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Row({ space: 6 }) {
        SymbolGlyph(icon)
          .fontSize(18)
          .fontColor([this.airerMotionKind === kind ? Color.White : HwColor.textSecondary])
        Text(label)
          .fontFamily(this.nameFontFamily)
          .fontWeight(FontWeight.Medium)
          .fontSize(14)
          .fontColor(this.airerMotionKind === kind ? Color.White : this.textPrimaryColor)
      }
      .justifyContent(FlexAlign.Center)
    }
    .layoutWeight(1)
    .height(44)
    .padding(0)
    .backgroundColor(this.airerMotionKind === kind ? HwColor.primary :
      (this.isDarkMode ? '#2C3A48' : '#EAF0F5'))
    .enabled(this.online && !this.airerBusy)
    .accessibilityText(label + this.displayName)
    .onClick(() => {
      this.onAirerCommand(kind);
    })
  }

  @Builder
  airerCard() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        this.deviceIconBlock()
        Column({ space: 4 }) {
          Text(this.displayName)
            .fontFamily(this.nameFontFamily)
            .fontWeight(FontWeight.Medium)
            .fontSize(15)
            .fontColor(this.online ? this.textPrimaryColor : this.textSecondaryColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Row({ space: 6 }) {
            Circle()
              .width(6)
              .height(6)
              .fill(this.airerStatusColor())
            Text(this.airerStatusLabel())
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.airerStatusColor())
            if (this.locationText.length > 0) {
              Circle().width(3).height(3).fill(this.textSecondaryColor).opacity(0.6)
              Text(this.locationText)
                .fontSize(12)
                .fontColor(this.textSecondaryColor)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        if (this.isFavorite) {
          SymbolGlyph($r('sys.symbol.star_fill'))
            .fontSize(14)
            .fontColor(['#F5A623'])
        }
      }
      .width('100%')
      .onClick(() => {
        this.onOpen();
      })

      Row({ space: 8 }) {
        this.airerCommandButton('上升', $r('sys.symbol.chevron_up'), 'up')
        this.airerCommandButton('停止', $r('sys.symbol.pause'), 'pause')
        this.airerCommandButton('下降', $r('sys.symbol.chevron_down'), 'down')
      }
      .width('100%')
    }
    .width('100%')
    .padding(18)
    .constraintSize({ minHeight: 150 })
    .borderRadius(24)
    .backgroundColor(deviceCardBackground(this.glassCardEnabled, this.isDarkMode, false))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .visualEffect(buildCardPointLightEffect(this.immersiveLightEnabled, this.isDarkMode))
    .attributeModifier(cardMaterialModifier(
      this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
  }

  @Builder
  rowPower() {
    Button({ type: ButtonType.Capsule }) {
      if (this.isPending && !this.isPowerKnown && !this.isWirelessSwitch) {
        LoadingProgress().width(21).height(21).color(HwColor.primary)
      } else if (this.appearance === 'rooms' && this.isPowerKnown && !this.isWirelessSwitch) {
        Row() {
          Row().width(22).height(22).borderRadius(11).backgroundColor(Color.White)
        }
        .width(48).height(28).padding(3).borderRadius(14)
        .justifyContent(this.isPowerOn ? FlexAlign.End : FlexAlign.Start)
        .backgroundColor(this.isPowerOn ? HwColor.primary : (this.isDarkMode ? '#526273' : '#CDD2D8'))
      } else {
        Stack() {
          SymbolGlyph(this.isWirelessSwitch ? $r('sys.symbol.hand_tap') :
            (this.isPowerKnown ? $r('sys.symbol.power') : $r('sys.symbol.arrow_counterclockwise')))
            .fontSize(21)
            .fontColor([this.isWirelessSwitch ? HwColor.primary :
              (this.isPowerOn && this.isPowerKnown || this.isDarkMode ? Color.White : HwColor.textPrimary)])
        }
        .width(this.appearance === 'tank' ? 42 : 38).aspectRatio(1).borderRadius(24)
        .backgroundColor(this.isWirelessSwitch ? HwColor.accentFill :
          (this.isPowerOn && this.isPowerKnown ? '#00BAFA' : (this.isDarkMode ? '#435367' : '#E3EBF3')))
      }
    }
    .width(48).height(48).padding(0).backgroundColor(Color.Transparent)
    .enabled(!this.isPending)
    .accessibilityText(this.displayName + '，' + this.statusText +
      (this.isWirelessSwitch ? '，发送单击' : (this.isPowerKnown ? '，切换电源' : '，刷新状态')))
    .onClick(() => this.onToggle())
  }

  @Builder
  tankCard() {
    Stack({ alignContent: Alignment.BottomStart }) {
      Image(this.isDarkMode ? $r('app.media.zhiju_tank') : $r('app.media.zhiju_tank_day'))
        .width('100%').height('100%').objectFit(ImageFit.Cover)
        .opacity(this.online ? 1 : 0.5).accessibilityLevel('no')
      Column({ space: 6 }) {
        Text(this.displayName)
          .fontFamily(this.nameFontFamily).fontColor(this.isDarkMode ? Color.White : '#103E49').fontWeight(FontWeight.Bold)
          .maxFontSize(19).minFontSize(14).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 5 }) {
          Row().width(6).height(6).borderRadius(3).backgroundColor(this.online ? '#51E8D4' : '#FBBF24')
          Text(this.showStatus ? this.statusText : '在线')
            .fontSize(13).fontColor(this.online ? (this.isDarkMode ? '#8BF8EA' : '#00665E') : (this.isDarkMode ? '#FBBF24' : '#884800'))
          if (this.isFavorite) {
            SymbolGlyph($r('sys.symbol.star_fill')).fontSize(12).fontColor(['#F5A623'])
          }
        }
      }
      .width('100%').height('100%').alignItems(HorizontalAlign.Start)
      .padding({ top: 21, left: 20, right: '50%' })
      .linearGradient({ angle: 90, colors: this.isDarkMode
        ? [['#A6001828', 0], ['#55001828', 0.42], ['#00001828', 0.64]]
        : [['#CCEDFFFF', 0], ['#88EDFFFF', 0.42], ['#00EDFFFF', 0.64]] })
      .onClick(() => this.onOpen())

      if (this.hasQuickSwitch) {
        Row() {
          this.rowPower()
        }.margin({ left: 17, bottom: 19 })
      }
    }
    .width('100%').aspectRatio(2.4).constraintSize({ minHeight: 152, maxHeight: 260 })
    .borderRadius(16).clip(true).backgroundColor(this.isDarkMode ? '#061B2A' : '#E2FAFA')
  }

  @Builder
  routerLink() {
    Row({ space: 2 }) {
      Text('局域网管理').fontSize(13).fontColor(this.isDarkMode ? '#42C9FB' : HwColor.accentText)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(12)
        .fontColor([this.isDarkMode ? '#42C9FB' : HwColor.accentText])
    }
  }

  @Builder
  deviceRow() {
    Row({ space: 10 }) {
      if (this.hasQuickSwitch && this.leftHandMode) {
        this.rowPower()
      }
      Row({ space: this.appearance === 'scenes' ? 24 : 18 }) {
        this.deviceIconBlock()
        Column({ space: 5 }) {
          Row({ space: 4 }) {
            Text(this.displayName + (this.router && !this.displayName.includes('路由') ? ' · 路由器' : ''))
              .fontFamily(this.nameFontFamily).fontWeight(FontWeight.Medium).fontSize(16)
              .fontColor(this.online ? this.textPrimaryColor : this.textSecondaryColor)
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
            if (this.isFavorite) {
              SymbolGlyph($r('sys.symbol.star_fill')).fontSize(12).fontColor(['#F5A623'])
            }
          }
          if (this.appearance === 'scenes' && this.router) {
            this.routerLink()
          } else if (this.appearance === 'scenes' && this.showStatus) {
            Row({ space: 6 }) {
              Row().width(6).height(6).borderRadius(3)
                .backgroundColor(!this.online ? '#FBBF24' : (this.isPowerOn ? '#21DABC' : '#92A1B2'))
              Text(this.statusText).fontSize(13).fontColor(this.textSecondaryColor)
            }
          } else {
            Text() {
              if (this.showStatus) {
                Span(this.statusText + ' · ')
                  .fontColor(this.online && this.isPowerOn ? HwColor.primary : this.textSecondaryColor)
              }
              Span((this.routerReading && routerSpeeds(this.routerReading)) || this.locationText)
            }.fontSize(13).fontColor(this.textSecondaryColor).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        if (this.router && this.appearance !== 'scenes') {
          this.routerLink()
        }
      }
      .layoutWeight(1).constraintSize({ minHeight: this.appearance === 'scenes' ? 79 : 74 })
      .padding({ top: 10, bottom: 10 })
      .onClick(() => this.onOpen())
      if (this.hasQuickSwitch && !this.leftHandMode) {
        this.rowPower()
      }
    }
    .padding({ left: this.appearance === 'scenes' ? 21 : 5, right: 10 }).width('100%')
  }

  @Builder
  classicCard() {
    Column() {
      Row({ space: 8 }) {
        Column({ space: 4 }) {
          Text(this.displayName)
            .fontFamily(this.nameFontFamily)
            .fontWeight(FontWeight.Medium)
            .fontSize(15)
            .fontColor(this.online ? this.textPrimaryColor : this.textSecondaryColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Row({ space: 5 }) {
            if (this.showStatus) {
              Circle()
                .width(6)
                .height(6)
                .fill(!this.online
                  ? '#F59E0B'
                  : (this.isPowerOn ? '#10B981' : (this.isDarkMode ? '#64748B' : '#94A3B8')))
              Text(this.statusText)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(!this.online
                  ? (this.isDarkMode ? '#FBBF24' : '#D97706')
                  : (this.isPowerOn ? (this.isDarkMode ? '#34D399' : '#059669') : this.textSecondaryColor))
              Circle().width(3).height(3).fill(this.textSecondaryColor).opacity(0.6)
            }
            Text((this.routerReading && routerSpeeds(this.routerReading)) || this.locationText || '未分配房间')
              .minFontSize(10)
              .maxFontSize(12)
              .fontSize(12)
              .fontColor(this.textSecondaryColor)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (this.routerReading?.count !== undefined) {
          this.routerCount()
        }
        if (this.isFavorite) {
          SymbolGlyph($r('sys.symbol.star_fill'))
            .fontSize(14)
            .fontColor(['#F5A623'])
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Blank().layoutWeight(1)

      Row() {
        if (this.leftHandMode) {
          if (this.hasQuickSwitch) {
            this.classicPowerButton()
          }
          Blank()
          this.deviceIconBlock()
        } else {
          this.deviceIconBlock()
          Blank()
          if (this.hasQuickSwitch) {
            this.classicPowerButton()
          }
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
    .constraintSize({ minHeight: 150 })
    .padding(18)
    .borderRadius(24)
    .backgroundColor(deviceCardBackground(
      this.glassCardEnabled,
      this.isDarkMode,
      this.online && this.hasQuickSwitch && this.isPowerOn
    ))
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
      this.online && this.hasQuickSwitch && this.isPowerOn,
      true
    ))
    .stateStyles({
      pressed: {
        .opacity(0.84)
      },
      normal: {
        .opacity(1)
      }
    })
    .onClick(() => {
      this.onOpen();
    })
  }

  @Builder
  classicPowerButton() {
    Button({ type: ButtonType.Circle }) {
      if (this.isPending && !this.isPowerKnown && !this.isWirelessSwitch) {
        LoadingProgress().width(22).height(22).color(HwColor.primary)
      } else {
        SymbolGlyph(this.isWirelessSwitch ? $r('sys.symbol.hand_tap') :
          (this.isPowerKnown ? $r('sys.symbol.power') : $r('sys.symbol.arrow_counterclockwise')))
          .fontSize(20)
          .fontColor([this.isWirelessSwitch ? HwColor.primary :
            (this.isPowerOn ? Color.White : (this.isDarkMode ? '#CBD9E4' : '#4A5568'))])
      }
    }
    .width(40)
    .height(40)
    .responseRegion({ x: -4, y: -4, width: 48, height: 48 })
    .backgroundColor(this.isWirelessSwitch ? HwColor.accentFill :
      (this.isPowerOn && this.isPowerKnown ? HwColor.primary : (this.isDarkMode ? '#2C3A48' : '#D9E5F0')))
    .animation({ duration: 240, curve: Curve.EaseInOut })
    .accessibilityText(this.displayName + '，' + this.statusText +
      (this.isWirelessSwitch ? '，发送单击' : (this.isPowerKnown ? '，切换电源' : '，刷新状态')))
    .onClick(() => {
      this.onToggle();
    })
  }

  /** 官方首页设备卡：在线可控设备为浅色卡（产品图左上、绿色电源钮右上、底部名称与状态）；只读/离线设备为深色卡 */
  private officialCardLight(): boolean {
    return this.hasQuickSwitch && this.online && this.isPowerKnown && this.isPowerOn;
  }

  private officialSubline(): string {
    const loc = (this.routerReading && routerSpeeds(this.routerReading)) || this.locationText || '未分配房间';
    if (this.readoutText.length > 0) {
      return loc + ' | ' + this.readoutText;
    }
    if (this.showStatus) {
      return loc + ' | ' + this.statusText;
    }
    return loc;
  }

  @Builder
  officialIconBlock() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.iconUrl.length > 0 && !this.iconLoadFailed) {
        Image(this.iconUrl)
          .width(32)
          .height(32)
          .objectFit(ImageFit.Contain)
          .opacity(this.online ? 1 : 0.45)
          .accessibilityLevel('no')
          .onError(() => {
            this.iconLoadFailed = true;
          })
      } else {
        Image(this.fallbackIcon)
          .width(28)
          .height(28)
          .objectFit(ImageFit.Contain)
          .opacity(this.online ? 1 : 0.48)
          .accessibilityLevel('no')
      }
    }
    .width(32)
    .height(32)
  }

  @Builder
  officialPowerButton() {
    Button({ type: ButtonType.Circle }) {
      if (this.isPending && !this.isPowerKnown && !this.isWirelessSwitch) {
        LoadingProgress()
          .width(16)
          .height(16)
          .color(this.isPowerKnown && this.isPowerOn ? Color.White : '#00B87F')
      } else {
        SymbolGlyph(this.isWirelessSwitch ? $r('sys.symbol.hand_tap') :
          (this.isPowerKnown ? $r('sys.symbol.power') : $r('sys.symbol.arrow_counterclockwise')))
          .fontSize(15)
          .fontColor([this.isWirelessSwitch ? '#00B87F' :
            (this.isPowerKnown && this.isPowerOn ? Color.White :
              (this.officialCardLight() ? '#7C8798' : '#D5DCE3'))])
      }
    }
    .width(30)
    .height(30)
    .responseRegion({ x: -8, y: -8, width: 46, height: 46 })
    .backgroundColor(this.isPowerKnown && this.isPowerOn ? '#00B87F' :
      (this.officialCardLight() ? '#E2E7ED' : '#4A545E'))
    .animation({ duration: 240, curve: Curve.EaseInOut })
    .accessibilityText(this.displayName + '，' + this.statusText +
      (this.isWirelessSwitch ? '，发送单击' : (this.isPowerKnown ? '，切换电源' : '，刷新状态')))
    .onClick(() => {
      this.onToggle();
    })
  }

  @Builder
  officialCard() {
    Column() {
      Row() {
        this.officialIconBlock()
        Blank()
        if (this.hasQuickSwitch) {
          this.officialPowerButton()
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Blank().layoutWeight(1)

      Row({ space: 4 }) {
        Text(this.displayName)
          .fontFamily(this.nameFontFamily)
          .fontWeight(FontWeight.Medium)
          .fontSize(15)
          .fontColor(this.officialCardLight() ? '#1B1F24' : (this.online ? '#FFFFFF' : '#8C98A4'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
        if (this.isFavorite) {
          SymbolGlyph($r('sys.symbol.star_fill'))
            .fontSize(12)
            .fontColor(['#F5A623'])
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.officialSubline())
        .fontSize(12)
        .fontColor(this.officialCardLight() ? '#8A8F99' : (this.online ? '#C3CBD5' : '#8C98A4'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 2 })
    }
    .width('100%')
    .aspectRatio(1.45)
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .borderRadius(20)
    .backgroundColor(this.officialCardLight() ? '#F1F3F5' : '#313C46')
    .stateStyles({
      pressed: {
        .opacity(0.84)
      },
      normal: {
        .opacity(1)
      }
    })
    .onClick(() => {
      this.onOpen();
    })
  }
}
