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
 * 隐私与权限说明页：列出应用实际申请的权限与用途，并说明数据存储与隐私边界。
 * 米居为第三方客户端，与小米官方无关；登录凭证仅保存在本机应用私有存储。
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

interface PermissionItem {
  title: string;
  permission: string;
  purpose: string;
}

interface PrivacyPoint {
  title: string;
  detail: string;
}

@Entry
@Component
struct PrivacyPermissionsPage {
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

  private permissions: PermissionItem[] = [
    {
      title: '网络访问',
      permission: 'ohos.permission.INTERNET',
      purpose: '登录小米账号、读取家庭与设备、下发设备控制指令；同 Wi-Fi 下直连局域网设备也依赖网络能力。'
    },
    {
      title: '应用持久化数据',
      permission: 'ohos.permission.STORE_PERSISTENT_DATA',
      purpose: '在应用私有目录保存登录凭证（加密）、设备缓存、spec 规格与偏好设置。'
    },
    {
      title: '振动',
      permission: 'ohos.permission.VIBRATE',
      purpose: '快捷开关、滑块与长按拖动时的触感反馈；可在系统设置中关闭。'
    },
    {
      title: '姿态感知',
      permission: 'ohos.permission.DETECT_GESTURE',
      purpose: '仅用于「智感握姿」单手适配（检测握持姿态并移动底部按钮位置）；可在「设置 → 智感握姿单手适配」中关闭。'
    }
  ];

  private points: PrivacyPoint[] = [
    {
      title: '米居是第三方客户端',
      detail: '米居与小米官方无关。登录通过小米网页扫码完成，米居不会接触、保存或上传你的账号密码。'
    },
    {
      title: '凭证只保存在本机',
      detail: '登录得到的 ssecurity / serviceToken 等凭证经加密后保存在应用私有存储（SecureMijiaAuthStorage），不会发送到除小米云（api.mijia.tech 等官方域名）之外的任何服务器。'
    },
    {
      title: '不收集、不共享',
      detail: '米居不采集通讯录、短信、相册、位置、麦克风、相机等数据，不接入第三方统计、广告或推送 SDK，也不会向第三方出售或共享任何信息。'
    },
    {
      title: '诊断日志仅存本机',
      detail: '操作日志默认只保存在本机应用目录；导出前会自动脱敏（账号 ID、token、设备 ID 等打码），且仅在你自己点击导出或复制时才会生成文件或写入剪贴板。'
    },
    {
      title: '你可以随时撤回',
      detail: '可在系统设置中关闭本应用权限，在应用内退出登录（清除本机凭证）或「设置 → 清理缓存」清理临时文件；卸载应用会一并删除全部本地数据。'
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
    FeedbackLogService.setCurrentPage('隐私与权限说明');
  }

  private cardBackground(): ResourceColor {
    return surfaceCardBackground(this.glassCardEnabled, this.isDarkMode);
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
                      SymbolGlyph($r('sys.symbol.lock'))
                        .fontSize(24)
                        .fontColor(['#FFFFFF'])
                    }
                    .width(44)
                    .height(44)
                    .borderRadius(22)
                    .backgroundColor(this.isDarkMode ? '#2F4A6A' : '#4A90D9')

                    Column({ space: 2 }) {
                      Text('隐私与权限说明')
                        .fontFamily(this.appFontFamily('隐私与权限说明'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(HwColor.textPrimary)
                      Text('本页说明米居会用到哪些系统权限，以及你的数据存在哪里')
                        .fontFamily(this.appFontFamily('本页说明米居会用到哪些系统权限，以及你的数据存在哪里'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(12)
                        .fontColor(HwColor.textSecondary)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                }
                .width('100%')
                .padding(16)
                .borderRadius(20)
                .backgroundColor(this.cardBackground())
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)

                // 权限清单
                Column({ space: 0 }) {
                  Text('应用申请的权限')
                    .fontFamily(this.appFontFamily('应用申请的权限'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(14)
                    .fontColor(HwColor.textSecondary)
                    .width('100%')
                    .padding({ left: 16, right: 16, top: 14, bottom: 6 })
                    .textAlign(TextAlign.Start)
                  ForEach(this.permissions, (item: PermissionItem, index: number) => {
                    Column({ space: 4 }) {
                      Row({ space: 8 }) {
                        Text(item.title)
                          .fontFamily(this.appFontFamily(item.title))
                          .fontWeight(this.appFontWeight())
                          .fontSize(15)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(HwColor.textPrimary)
                        Text(item.permission)
                          .fontFamily(this.appFontFamily(item.permission))
                          .fontWeight(this.appFontWeight())
                          .fontSize(10)
                          .fontColor(HwColor.textSecondary)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .layoutWeight(1)
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)
                      Text(item.purpose)
                        .fontFamily(this.appFontFamily(item.purpose))
                        .fontWeight(this.appFontWeight())
                        .fontSize(12)
                        .lineHeight(18)
                        .fontColor(HwColor.textSecondary)
                        .width('100%')
                    }
                    .width('100%')
                    .alignItems(HorizontalAlign.Start)
                    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
                    if (index < this.permissions.length - 1) {
                      Divider()
                        .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
                        .margin({ left: 16, right: 16 })
                    }
                  }, (item: PermissionItem, index: number) => `${item.permission}_${index}`)
                }
                .width('100%')
                .borderRadius(20)
                .backgroundColor(this.cardBackground())
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)

                // 隐私承诺
                Column({ space: 0 }) {
                  Text('数据与隐私')
                    .fontFamily(this.appFontFamily('数据与隐私'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(14)
                    .fontColor(HwColor.textSecondary)
                    .width('100%')
                    .padding({ left: 16, right: 16, top: 14, bottom: 6 })
                    .textAlign(TextAlign.Start)
                  ForEach(this.points, (point: PrivacyPoint, index: number) => {
                    Column({ space: 4 }) {
                      Text(point.title)
                        .fontFamily(this.appFontFamily(point.title))
                        .fontWeight(this.appFontWeight())
                        .fontSize(15)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(HwColor.textPrimary)
                        .width('100%')
                      Text(point.detail)
                        .fontFamily(this.appFontFamily(point.detail))
                        .fontWeight(this.appFontWeight())
                        .fontSize(12)
                        .lineHeight(18)
                        .fontColor(HwColor.textSecondary)
                        .width('100%')
                    }
                    .width('100%')
                    .alignItems(HorizontalAlign.Start)
                    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
                    if (index < this.points.length - 1) {
                      Divider()
                        .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
                        .margin({ left: 16, right: 16 })
                    }
                  }, (point: PrivacyPoint, index: number) => `${point.title}_${index}`)
                }
                .width('100%')
                .borderRadius(20)
                .backgroundColor(this.cardBackground())
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)

                Text('提示：如需调整权限，请前往 系统设置 → 应用和元服务 → 米居 → 权限。米居仅申请以上 4 项权限，不申请相机、麦克风、通讯录、位置、相册等权限。')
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
        title: { mainTitle: '隐私与权限' },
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
