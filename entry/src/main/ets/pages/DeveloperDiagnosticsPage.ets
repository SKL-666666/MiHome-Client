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
 * 开发者诊断页：展示应用与设备基础信息、诊断日志状态与条数，
 * 可开启/关闭完整日志模式、导出或复制脱敏后的诊断日志。
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HwColor, HwSpace } from '../utils/DesignTokens';
import { AppBackground } from '../components/AppBackground';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { bundleManager } from '@kit.AbilityKit';
import { deviceInfo, pasteboard } from '@kit.BasicServicesKit';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

interface InfoRow {
  label: string;
  value: string;
}

@Entry
@Component
struct DeveloperDiagnosticsPage {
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

  @State versionName: string = '1.5.0';
  @State versionCode: number = 1001500;
  @State productModel: string = '';
  @State osVersion: string = '';
  @State logEnabled: boolean = false;
  @State recordCount: number = 0;
  @State startTimeText: string = '';
  @State exporting: boolean = false;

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
    FeedbackLogService.setCurrentPage('开发者诊断');
    this.readBaseInfo();
    this.refreshState();
  }

  onPageShow(): void {
    this.refreshState();
  }

  private readBaseInfo(): void {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      this.versionName = info.versionName;
      this.versionCode = info.versionCode;
    } catch (_err) {
    }
    try {
      this.productModel = deviceInfo.productModel;
      this.osVersion = deviceInfo.osFullName;
    } catch (_err) {
    }
  }

  private refreshState(): void {
    this.logEnabled = FeedbackLogService.isEnabled();
    this.recordCount = FeedbackLogService.getRecordCount();
    const start = FeedbackLogService.getStartTime();
    this.startTimeText = start > 0 ? new Date(start).toLocaleString() : '—';
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_err) {
    }
  }

  private setLogEnabled(on: boolean): void {
    if (on) {
      FeedbackLogService.enable();
      this.showToast('完整日志模式已开启');
    } else {
      FeedbackLogService.disable();
      this.showToast('完整日志模式已关闭');
    }
    this.refreshState();
  }

  private async exportLog(): Promise<void> {
    if (this.exporting) {
      return;
    }
    this.exporting = true;
    try {
      const uri = await FeedbackLogService.saveLogFileWithPicker();
      this.showToast(uri.length > 0 ? '日志文件已导出' : '未导出日志文件');
    } finally {
      this.exporting = false;
      this.refreshState();
    }
  }

  private async copyLog(): Promise<void> {
    const content = FeedbackLogService.buildLogContent();
    if (content.length === 0) {
      this.showToast('暂无诊断日志');
      return;
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, content);
      await pasteboard.getSystemPasteboard().setData(data);
      this.showToast('诊断日志已复制到剪贴板');
    } catch (_err) {
      this.showToast('复制失败');
    }
  }

  private infoRows(): InfoRow[] {
    const rows: InfoRow[] = [];
    rows.push({ label: '应用版本', value: `v${this.versionName} (${this.versionCode})` });
    rows.push({ label: '设备型号', value: this.productModel.length > 0 ? this.productModel : '未知' });
    rows.push({ label: '系统版本', value: this.osVersion.length > 0 ? this.osVersion : '未知' });
    rows.push({ label: '完整日志模式', value: this.logEnabled ? '已开启' : '未开启' });
    rows.push({ label: '已记录日志条数', value: `${this.recordCount}` });
    rows.push({ label: '会话开始时间', value: this.startTimeText });
    return rows;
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
                      SymbolGlyph($r('sys.symbol.wrench_and_screwdriver'))
                        .fontSize(24)
                        .fontColor(['#FFFFFF'])
                    }
                    .width(44)
                    .height(44)
                    .borderRadius(22)
                    .backgroundColor(this.isDarkMode ? '#2F4A6A' : '#4A90D9')

                    Column({ space: 2 }) {
                      Text('开发者诊断')
                        .fontFamily(this.appFontFamily('开发者诊断'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(HwColor.textPrimary)
                      Text('应用与设备信息、诊断日志状态与导出')
                        .fontFamily(this.appFontFamily('应用与设备信息、诊断日志状态与导出'))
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

                // 基础信息
                Column({ space: 0 }) {
                  ForEach(this.infoRows(), (row: InfoRow, index: number) => {
                    Row() {
                      Text(row.label)
                        .fontFamily(this.appFontFamily(row.label))
                        .fontWeight(this.appFontWeight())
                        .fontSize(14)
                        .fontColor(HwColor.textSecondary)
                      Text(row.value)
                        .fontFamily(this.appFontFamily(row.value))
                        .fontWeight(this.appFontWeight())
                        .fontSize(14)
                        .fontColor(HwColor.textPrimary)
                        .textAlign(TextAlign.End)
                        .maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)
                        .margin({ left: 12 })
                    }
                    .width('100%')
                    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
                    .alignItems(VerticalAlign.Center)
                    if (index < this.infoRows().length - 1) {
                      Divider()
                        .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
                        .margin({ left: 16, right: 16 })
                    }
                  }, (row: InfoRow, index: number) => `${row.label}_${index}`)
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

                // 日志模式开关
                Row({ space: 12 }) {
                  Column({ space: 4 }) {
                    Text('完整日志模式')
                      .fontFamily(this.appFontFamily('完整日志模式'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(16)
                      .fontColor(HwColor.textPrimary)
                    Text('记录设备读写、网络请求与页面操作，便于排查问题；日志已脱敏且仅保存在本机')
                      .fontFamily(this.appFontFamily('记录设备读写、网络请求与页面操作，便于排查问题；日志已脱敏且仅保存在本机'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(HwColor.textSecondary)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.logEnabled })
                    .selectedColor(HwColor.primary)
                    .onChange((isOn: boolean) => {
                      if (isOn !== this.logEnabled) {
                        this.setLogEnabled(isOn);
                      }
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

                // 操作按钮
                Row({ space: 10 }) {
                  SymbolGlyph($r('sys.symbol.arrow_down_to_line'))
                    .fontSize(18)
                    .fontColor([HwColor.primary])
                  Text(this.exporting ? '正在导出…' : '导出诊断日志文件')
                    .fontFamily(this.appFontFamily('导出诊断日志文件'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(HwColor.textPrimary)
                    .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(16)
                    .fontColor([HwColor.textSecondary])
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 15, bottom: 15 })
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
                .onClick(() => {
                  this.exportLog();
                })

                Row({ space: 10 }) {
                  SymbolGlyph($r('sys.symbol.square_on_square_fill'))
                    .fontSize(18)
                    .fontColor([HwColor.primary])
                  Text('复制诊断日志到剪贴板')
                    .fontFamily(this.appFontFamily('复制诊断日志到剪贴板'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(HwColor.textPrimary)
                    .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(16)
                    .fontColor([HwColor.textSecondary])
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 15, bottom: 15 })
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
                .onClick(() => {
                  this.copyLog();
                })

                Text('提示：诊断日志用于排查设备控制与网络问题；导出前会自动对账号 ID、token、设备 ID 等敏感信息脱敏。')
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
        title: { mainTitle: '开发者诊断' },
        menu: {
          value: [{
            content: {
              label: '刷新',
              icon: $r('sys.symbol.arrow_counterclockwise'),
              isEnabled: true,
              action: () => {
                this.refreshState();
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
