/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { gradientBlurStyle } from '../utils/NavTitleBar';
import { HdsNavDestination, IconStyleMode } from '@kit.UIDesignKit';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { pasteboard } from '@kit.BasicServicesKit';
import { HwColor, HwRadius, HwSpace, MijiaOverviewCard, MijiaOverviewCardText } from '../utils/DesignTokens';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';
import { AppBackground } from '../components/AppBackground';
import { IconCircleButton } from '../components/IconCircleButton';
import { AboutDeviceRouteParam } from '../models/NavRouteParams';
import { FeedbackLogService } from '../services/FeedbackLogService';

@Builder
export function AboutDeviceBuilder(name: string, param: Object) {
  AboutDevicePage({
    deviceName: (param as AboutDeviceRouteParam).name,
    manufacturer: (param as AboutDeviceRouteParam).manufacturer,
    model: (param as AboutDeviceRouteParam).model,
    serial: (param as AboutDeviceRouteParam).serial,
    firmware: (param as AboutDeviceRouteParam).firmware
  })
}

@Component
export struct AboutDevicePage {
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
  @StorageLink('cardsFromTop') cardsFromTop: boolean = true;
  @StorageLink('fontMode') fontMode: string = 'system';
  @StorageLink('fontFamilyEn') fontFamilyEn: string = 'system';
  @StorageLink('fontFamilyZh') fontFamilyZh: string = 'system';

  private appFontFamily(content: string): string {
    return resolveAppFontFamily(content, this.fontMode, this.fontFamilyZh, this.fontFamilyEn);
  }
  @StorageLink('fontWeightMode') fontWeightMode: string = 'system';
  @StorageLink('fontWeightValue') fontWeightValue: number = 400;

  private appFontWeight(): number {
    return this.fontWeightMode === 'custom' ? this.fontWeightValue : 400;
  }
  @Consume('pageInfos') pageInfos: NavPathStack;
  @Prop deviceName: string = '';
  @Prop manufacturer: string = '';
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @Prop model: string = '';
  @Prop serial: string = '';
  @Prop firmware: string = '';
  @State showUpgradeGuide: boolean = false;
  private scroller: Scroller = new Scroller();
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;

  aboutToAppear(): void {
    FeedbackLogService.setCurrentPage('关于设备页');
    FeedbackLogService.recordOperation('PAGE',
      `设备信息: ${this.deviceName} 厂商=${this.manufacturer} 型号=${this.model} 序列号=${this.serial} 固件=${this.firmware}`);
  }

  @Builder
  infoRow(label: string, value: string) {
    Row({ space: 12 }) {
      Text(label)
        .fontFamily(this.appFontFamily(label))
        .fontWeight(this.appFontWeight())
        .fontSize(16)
        .fontColor(HwColor.textPrimary)
        .layoutWeight(1)
      Text(value.length > 0 ? value : '--')
        .fontFamily(this.appFontFamily(value.length > 0 ? value : '--'))
        .fontWeight(this.appFontWeight())
        .fontSize(16)
        .fontColor(MijiaOverviewCardText)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      SymbolGlyph($r('sys.symbol.square_on_square_fill'))
        .fontSize(16)
        .fontColor([MijiaOverviewCardText])
    }
    .width('100%')
    .padding(HwSpace.lg)
    .borderRadius(HwRadius.control)
    .onClick(() => {
      this.copyInfoRow(label, value);
    })
  }

  private async copyInfoRow(label: string, value: string): Promise<void> {
    const copyContent = value.length > 0 ? value : '--';
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, copyContent);
      const systemPasteboard = pasteboard.getSystemPasteboard();
      await systemPasteboard.setData(data);
      this.getUIContext().getPromptAction().showToast({ message: `已复制${label}` });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: '复制失败，请重试' });
    }
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.TopStart }) {
        AppBackground()

        Scroll(this.scroller) {
          Column({ space: 0 }) {
            Blank().height(56 + this.statusBarHeight)

            Column({ space: 0 }) {
              this.infoRow('设备名称', this.deviceName)
              Divider()
                .color('#14000000')
                .margin({ left: HwSpace.lg, right: HwSpace.lg })
              this.infoRow('设备制造商', this.manufacturer)
              Divider()
                .color('#14000000')
                .margin({ left: HwSpace.lg, right: HwSpace.lg })
              this.infoRow('设备型号', this.model)
              Divider()
                .color('#14000000')
                .margin({ left: HwSpace.lg, right: HwSpace.lg })
              this.infoRow('设备序列号', this.serial)
              Divider()
                .color('#14000000')
                .margin({ left: HwSpace.lg, right: HwSpace.lg })
              this.infoRow('固件版本', this.firmware)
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

            // 固件升级说明 + 帮助与反馈
            Column({ space: 0 }) {
              Row({ space: 12 }) {
                SymbolGlyph($r('sys.symbol.arrow_down_circle'))
                  .fontSize(20)
                  .fontColor([HwColor.primary])
                Column({ space: 4 }) {
                  Text('固件升级')
                    .fontFamily(this.appFontFamily('固件升级'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text(`当前版本：${this.firmware.length > 0 ? this.firmware : '--'} · 点击查看升级说明`)
                    .fontFamily(this.appFontFamily('固件升级说明'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph(this.showUpgradeGuide ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
                  .fontSize(16)
                  .fontColor([MijiaOverviewCardText])
              }
              .width('100%')
              .padding(HwSpace.lg)
              .onClick(() => {
                this.showUpgradeGuide = !this.showUpgradeGuide;
              })

              if (this.showUpgradeGuide) {
                Divider()
                  .color('#14000000')
                  .margin({ left: HwSpace.lg, right: HwSpace.lg })
                Column({ space: 6 }) {
                  Text('米居暂不提供固件 OTA：小米设备的固件升级协议未公开，无法在第三方客户端内安全完成升级。')
                    .fontFamily(this.appFontFamily('固件升级提示'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(13)
                    .fontColor(MijiaOverviewCardText)
                  Text('升级步骤：')
                    .fontFamily(this.appFontFamily('升级步骤'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(13)
                    .fontColor(HwColor.textPrimary)
                  Text('1. 打开官方米家 App，登录同一小米账号')
                    .fontFamily(this.appFontFamily('升级步骤1'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(13)
                    .fontColor(MijiaOverviewCardText)
                  Text('2. 进入该设备详情页，点击右上角「⋯」')
                    .fontFamily(this.appFontFamily('升级步骤2'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(13)
                    .fontColor(MijiaOverviewCardText)
                  Text('3. 选择「固件升级」并按提示完成升级')
                    .fontFamily(this.appFontFamily('升级步骤3'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(13)
                    .fontColor(MijiaOverviewCardText)
                  Text('4. 升级完成后回到米居下拉刷新，设备信息页会显示新版本号')
                    .fontFamily(this.appFontFamily('升级步骤4'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(13)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .width('100%')
                .padding(HwSpace.lg)
              }

              Divider()
                .color('#14000000')
                .margin({ left: HwSpace.lg, right: HwSpace.lg })

              Row({ space: 12 }) {
                SymbolGlyph($r('sys.symbol.questionmark_circle'))
                  .fontSize(20)
                  .fontColor([HwColor.primary])
                Text('帮助与反馈')
                  .fontFamily(this.appFontFamily('帮助与反馈'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(16)
                  .fontColor(HwColor.textPrimary)
                  .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(16)
                  .fontColor([MijiaOverviewCardText])
              }
              .width('100%')
              .padding(HwSpace.lg)
              .onClick(() => {
                this.getUIContext().getRouter().pushUrl({ url: 'pages/FeedbackPage' }).catch((): void => {
                });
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
            .margin({ top: HwSpace.md })

            Blank().height(40)
          }
          .width('100%')
          .padding({ left: HwSpace.lg, right: HwSpace.lg })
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
    .backgroundColor(this.isDarkMode ? HwColor.backgroundDark : HwColor.background)
    .hideTitleBar(false)
    .hideBackButton(false)
    .hideToolBar(true, true)
    .titleBar({
      avoidLayoutSafeArea: true,
      style: gradientBlurStyle(this.isDarkMode),
      content: {
        title: { mainTitle: '关于本设备' },
        backIcon: {
          label: '返回',
          icon: $r('sys.symbol.chevron_backward'),
          type: IconStyleMode.NORMAL,
          isEnabled: true,
          action: () => {
            this.pageInfos.pop();
          }
        }
      }
    })
    .bindToScrollable([this.scroller])
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .keyboardShortcut(FunctionKey.ESC, [], () => {
      this.pageInfos.pop();
    })
  }
}
