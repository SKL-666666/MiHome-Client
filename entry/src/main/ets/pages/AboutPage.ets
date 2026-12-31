/*
 * 米家（MiHome Harmony）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 VitoCoooper & upstream contributors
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

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { bundleManager, common, Want } from '@kit.AbilityKit';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HwColor, HwRadius, HwSpace, MijiaOverviewCardText } from '../utils/DesignTokens';
import { IconCircleButton } from '../components/IconCircleButton';
import { AppBackground } from '../components/AppBackground';
import { FeedbackLogService } from '../services/FeedbackLogService';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

@Entry
@Component
struct AboutPage {
  private scroller: Scroller = new Scroller();
  @StorageLink('fontMode') fontMode: string = 'system';
  @StorageLink('fontFamilyEn') fontFamilyEn: string = 'system';
  @StorageLink('fontFamilyZh') fontFamilyZh: string = 'system';
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;

  private appFontFamily(content: string): string {
    return resolveAppFontFamily(content, this.fontMode, this.fontFamilyZh, this.fontFamilyEn);
  }
  @StorageLink('fontWeightMode') fontWeightMode: string = 'system';
  @StorageLink('fontWeightValue') fontWeightValue: number = 400;

  private appFontWeight(): number {
    return this.fontWeightMode === 'custom' ? this.fontWeightValue : 400;
  }
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('navigationBarHeight') navigationBarHeight: number = 0;
  @State versionName: string = '1.5.0';
  @State versionCode: number = 1001401;

  aboutToAppear(): void {
    FeedbackLogService.setCurrentPage('关于页');
    this.versionName = this.readVersionName();
    this.versionCode = this.readVersionCode();
  }

  readVersionName(): string {
    try {
      const bundleInfo = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION
      );
      return bundleInfo.versionName;
    } catch (_err) {
      return this.versionName;
    }
  }

  readVersionCode(): number {
    try {
      const bundleInfo = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION
      );
      return bundleInfo.versionCode;
    } catch (_err) {
      return this.versionCode;
    }
  }

  openUrl(url: string): void {
    if (url.length === 0) {
      return;
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: url
    };
    context.startAbility(want).catch((_err: Error) => {
      // Keep the page stable when no browser is available.
    });
  }

  @Builder
  linkRow(label: string, subtitle: string, url: string) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(label)
          .fontFamily(this.appFontFamily(label))
          .fontWeight(FontWeight.Medium)
          .fontSize(16)
          .fontColor(HwColor.textPrimary)
        if (subtitle.length > 0) {
          Text(subtitle)
            .fontFamily(this.appFontFamily(subtitle))
            .fontWeight(this.appFontWeight())
            .fontSize(12)
            .fontColor(MijiaOverviewCardText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (url.length > 0) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([MijiaOverviewCardText])
      }
    }
    .width('100%')
    .padding(HwSpace.lg)
    .onClick(() => {
      this.openUrl(url);
    })
  }

  @Builder
  sectionCard(title: string, content: string) {
    Column({ space: 10 }) {
      Text(title)
        .fontFamily(this.appFontFamily(title))
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(HwColor.textPrimary)
        .width('100%')
      Text(content)
        .fontFamily(this.appFontFamily(content))
        .fontWeight(this.appFontWeight())
        .fontSize(14)
        .fontColor(MijiaOverviewCardText)
        .lineHeight(20)
        .width('100%')
    }
    .width('100%')
    .padding(HwSpace.lg)
    .borderRadius(HwRadius.card)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
  }

  build() {
    HdsNavigation() {
    Stack({ alignContent: Alignment.TopStart }) {
      AppBackground()
      Column() {
        Scroll(this.scroller) {
          Column({ space: 14 }) {
            Blank().height(56 + this.statusBarHeight)
            Column({ space: 8 }) {
              Image($r('app.media.ico'))
                .width(88)
                .height(88)
                .borderRadius(22)
                .objectFit(ImageFit.Cover)
                .shadow({ radius: 18, color: '#260A59F7', offsetX: 0, offsetY: 6 })
              Text('米居')
                .fontFamily(this.appFontFamily('米居'))
                .fontSize(24)
                .fontWeight(FontWeight.Bold)
                .fontColor(HwColor.textPrimary)
              Text('米居 · 鸿蒙原生智能家居控制')
                .fontFamily(this.appFontFamily('米居 · 鸿蒙原生智能家居控制'))
                .fontWeight(this.appFontWeight())
                .fontSize(14)
                .fontColor(HwColor.textSecondary)
              Row({ space: 6 }) {
                Text(`v${this.versionName}`)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(HwColor.primary)
                Text(`(${this.versionCode})`)
                  .fontSize(12)
                  .fontColor(HwColor.textSecondary)
              }
              .padding({ left: 12, right: 12, top: 4, bottom: 4 })
              .borderRadius(12)
              .backgroundColor(HwColor.accentFill)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Center)
            .margin({ top: 18, bottom: 6 })

            Column({ space: 0 }) {
              this.linkRow('米居 MiJu', 'SKL-666666/MiHome-Client',
                'https://github.com/SKL-666666/MiHome-Client')
              Divider()
                .color(this.isDarkMode ? '#26272A' : '#EFF2F6')
                .margin({ left: HwSpace.lg, right: HwSpace.lg })
              this.linkRow('反馈与建议', 'GitHub Issues',
                'https://github.com/SKL-666666/MiHome-Client/issues')
              Divider()
                .color(this.isDarkMode ? '#26272A' : '#EFF2F6')
                .margin({ left: HwSpace.lg, right: HwSpace.lg })
              this.linkRow('应用版本', `v${this.versionName} (${this.versionCode})`, '')
            }
            .width('100%')
            .borderRadius(HwRadius.card)
            .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
            .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
            .border({
              width: cardGlassBorderWidth(this.glassCardEnabled),
              color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
            })
            .clip(true)

            this.sectionCard('应用说明',
              '「米居 MiJu」是面向 HarmonyOS 7 / NEXT 的第三方开源米家设备控制客户端，由米居项目独立维护，坚持 spec 驱动的设备控制与简洁统一的原生体验：\n' +
              '• 扫码登录米家账号，家庭 / 房间 / 设备管理、实时状态与局域网优先控制\n' +
              '• miot-spec 驱动渲染：开关、模式、档位、温控、动作与厂商私有功能自动生成控制卡片\n' +
              '• 快捷开关、场景与定时自动化、设备提醒、耗材看板、温湿度历史曲线与用量统计\n' +
              '• 深色模式、自定义字体与沉浸光感材质，持续跟进 HarmonyOS 7 (API 26) 新特性')

            this.sectionCard('已知限制',
              '• 摄像头类设备暂不支持实时视频画面（受限于米家私有视频流协议），仅支持基础开关与参数控制。\n' +
              '• 无蓝牙网关的纯蓝牙直连（BLE）设备暂不支持直接连接控制。\n' +
              '• 首次登录仅支持米家 App 扫码授权，新增设备请先在官方米家 App 中完成配网。')

            this.sectionCard('开源许可与免责声明',
              '本项目以 GNU GPL v3 协议开源发布，详见仓库 LICENSE 文件。本软件为独立开源客户端，与小米官方无任何隶属关系，米家及相关标识版权归其各自所有者所有。')

            this.sectionCard('致谢',
              '本次更新参考了上游项目鸿米家（miha_hm）和下游项目 HomoHome，特此感谢。')
          }
          .width('100%')
          .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 24 })
        }
        .layoutWeight(1)

        Text(`v${this.versionName} · 反馈问题请导出日志提交至 GitHub Issues`)
          .fontFamily(this.appFontFamily(`v${this.versionName} · 反馈问题请导出日志提交至 GitHub Issues`))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
          .textAlign(TextAlign.Center)
          .lineHeight(18)
          .width('100%')
          .padding({ left: HwSpace.xl, right: HwSpace.xl, bottom: this.navigationBarHeight + 12 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)

    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.isDarkMode ? HwColor.backgroundDark : HwColor.background)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .keyboardShortcut(FunctionKey.ESC, [], () => {
      this.getUIContext().getRouter().back();
    })
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      style: gradientBlurStyle(this.isDarkMode),
      content: {
        title: { mainTitle: '关于' },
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
