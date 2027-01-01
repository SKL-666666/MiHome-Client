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
 * 通知管理页：总开关 + 分类开关（在线/离线、设备事件、操作结果）+ 发送测试通知。
 * 分类开关与 DeviceNotificationService 共享同一组持久化 key。
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { notificationManager } from '@kit.NotificationKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HwColor, HwSpace } from '../utils/DesignTokens';
import { AppBackground } from '../components/AppBackground';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { AppSettingsStore } from '../storage/AppSettingsStore';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

@Entry
@Component
struct NotificationSettingsPage {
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

  @StorageLink('deviceNotifyEnabled') deviceNotifyEnabled: boolean = true;
  @StorageLink('notifyDeviceOnlineOffline') notifyDeviceOnlineOffline: boolean = true;
  @StorageLink('notifyDeviceEvents') notifyDeviceEvents: boolean = true;
  @StorageLink('notifyActionResult') notifyActionResult: boolean = true;
  @State sending: boolean = false;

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
    FeedbackLogService.setCurrentPage('通知管理');
  }

  private updateBoolean(key: string, on: boolean): void {
    AppStorage.setOrCreate(key, on);
    AppSettingsStore.setBoolean(key, on);
    FeedbackLogService.recordOperation('UI', `通知开关 ${key}=${on}`);
  }

  private async sendTest(): Promise<void> {
    if (this.sending) {
      return;
    }
    this.sending = true;
    try {
      await notificationManager.publish({
        id: 9999,
        content: {
          contentType: 0,
          normal: {
            title: '米居',
            text: '测试通知：设备提醒样式正常',
            additionalText: '米居 设备提醒'
          }
        }
      });
      this.getUIContext().getPromptAction().showToast({ message: '已发送测试通知，请下拉通知栏查看' });
      FeedbackLogService.recordOperation('UI', '发送测试通知成功');
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      this.getUIContext().getPromptAction().showToast({ message: '发送失败，请检查系统通知权限' });
      FeedbackLogService.recordOperation('UI', `发送测试通知失败：${message}`);
    }
    this.sending = false;
  }

  @Builder
  notifyRow(title: string, subtitle: string, key: string, value: boolean, enabled: boolean) {
    Row({ space: 12 }) {
      Column({ space: 4 }) {
        Text(title)
          .fontFamily(this.appFontFamily(title))
          .fontWeight(this.appFontWeight())
          .fontSize(16)
          .fontColor(enabled ? HwColor.textPrimary : HwColor.textSecondary)
        Text(subtitle)
          .fontFamily(this.appFontFamily(subtitle))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: value })
        .selectedColor(HwColor.primary)
        .enabled(enabled)
        .onChange((isOn: boolean) => {
          this.updateBoolean(key, isOn);
        })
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
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .clip(true)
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
                      SymbolGlyph($r('sys.symbol.bell'))
                        .fontSize(24)
                        .fontColor(['#FFFFFF'])
                    }
                    .width(44)
                    .height(44)
                    .borderRadius(22)
                    .backgroundColor(this.isDarkMode ? '#2F4A6A' : '#4A90D9')

                    Column({ space: 2 }) {
                      Text('通知管理')
                        .fontFamily(this.appFontFamily('通知管理'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(HwColor.textPrimary)
                      Text('按类别控制设备通知；点击通知可直达设备详情')
                        .fontFamily(this.appFontFamily('按类别控制设备通知'))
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
                .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)

                this.notifyRow('设备通知提醒', '总开关，关闭后全部设备通知静默', 'deviceNotifyEnabled',
                  this.deviceNotifyEnabled, true)
                this.notifyRow('设备在线 / 离线提醒', '设备上线或离线时通知', 'notifyDeviceOnlineOffline',
                  this.notifyDeviceOnlineOffline, this.deviceNotifyEnabled)
                this.notifyRow('设备事件提醒', '设备主动上报事件时通知', 'notifyDeviceEvents',
                  this.notifyDeviceEvents, this.deviceNotifyEnabled)
                this.notifyRow('操作结果提醒', '动作执行完成时通知', 'notifyActionResult',
                  this.notifyActionResult, this.deviceNotifyEnabled)

                // 测试通知
                Row({ space: 12 }) {
                  SymbolGlyph($r('sys.symbol.paperplane'))
                    .fontSize(20)
                    .fontColor([HwColor.primary])
                  Column({ space: 4 }) {
                    Text('发送测试通知')
                      .fontFamily(this.appFontFamily('发送测试通知'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(16)
                      .fontColor(HwColor.textPrimary)
                    Text('验证系统是否允许米居发送通知（不受总开关影响）')
                      .fontFamily(this.appFontFamily('发送测试通知说明'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(HwColor.textSecondary)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(16)
                    .fontColor([HwColor.textSecondary])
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
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)
                .onClick(() => {
                  this.sendTest();
                })

                Text('若收不到通知，请到系统设置 → 通知 → 米居 中允许通知，并确认勿扰模式未拦截。')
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
        title: { mainTitle: '通知管理' },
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
