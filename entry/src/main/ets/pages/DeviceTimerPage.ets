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
 * 设备定时页：为单个设备创建「定时开/关」任务（保存为本地智能，由首页定时器触发），
 * 并可查看、删除该设备的全部定时。
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HwColor, HwSpace } from '../utils/DesignTokens';
import { AppBackground } from '../components/AppBackground';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { LocalSceneStore } from '../storage/LocalSceneStore';
import { LocalScene, LocalSceneAction } from '../models/XiaomiHomeModels';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

const TIMER_SCENE_PREFIX: string = 'local_timer_';
const DAY_LABELS: string[] = ['一', '二', '三', '四', '五', '六', '日'];

@Entry
@Component
struct DeviceTimerPage {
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

  @State did: string = '';
  @State deviceName: string = '';
  @State powerSiid: number = -1;
  @State powerPiid: number = -1;
  @State powerLabel: string = '电源';
  @State timerOn: boolean = true;
  @State hour: number = 8;
  @State minute: number = 0;
  @State days: boolean[] = [true, true, true, true, true, true, true];
  @State existingTimers: LocalScene[] = [];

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
    FeedbackLogService.setCurrentPage('设备定时');
    const params = this.getUIContext().getRouter().getParams() as Record<string, Object> | undefined;
    if (params !== undefined) {
      this.did = String(params['did'] ?? '');
      this.deviceName = String(params['name'] ?? '设备');
      this.powerSiid = params['siid'] === undefined ? -1 : Number(params['siid']);
      this.powerPiid = params['piid'] === undefined ? -1 : Number(params['piid']);
      this.powerLabel = String(params['label'] ?? '电源');
    }
    this.loadTimers();
  }

  private loadTimers(): void {
    const all = LocalSceneStore.load();
    const mine: LocalScene[] = [];
    for (let i = 0; i < all.length; i++) {
      const scene = all[i];
      if (!scene.sceneId.startsWith(TIMER_SCENE_PREFIX)) {
        continue;
      }
      for (let j = 0; j < scene.actions.length; j++) {
        if (scene.actions[j].did === this.did) {
          mine.push(scene);
          break;
        }
      }
    }
    this.existingTimers = mine;
  }

  private pad2(n: number): string {
    return n < 10 ? `0${n}` : `${n}`;
  }

  private daysToMask(): string {
    let mask = '';
    for (let i = 0; i < this.days.length; i++) {
      mask += this.days[i] ? '1' : '0';
    }
    return mask;
  }

  private daysText(mask: string): string {
    if (mask === '1111111') {
      return '每天';
    }
    if (mask === '1111100') {
      return '工作日';
    }
    if (mask === '0000011') {
      return '周末';
    }
    let out = '';
    for (let i = 0; i < mask.length && i < 7; i++) {
      if (mask.charAt(i) === '1') {
        out += `周${DAY_LABELS[i]} `;
      }
    }
    return out.trim();
  }

  private timerSummary(scene: LocalScene): string {
    return `${this.daysText(scene.timerDays)} ${this.pad2(scene.timerHour)}:${this.pad2(scene.timerMinute)} · ${scene.name}`;
  }

  private toggleDay(index: number): void {
    const next: boolean[] = [];
    for (let i = 0; i < this.days.length; i++) {
      next.push(i === index ? !this.days[i] : this.days[i]);
    }
    this.days = next;
  }

  private adjustHour(delta: number): void {
    this.hour = (this.hour + delta + 24) % 24;
  }

  private adjustMinute(delta: number): void {
    this.minute = (this.minute + delta + 60) % 60;
  }

  private saveTimer(): void {
    if (this.did.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '缺少设备信息，无法创建定时' });
      return;
    }
    if (this.powerSiid < 0 || this.powerPiid < 0) {
      this.getUIContext().getPromptAction().showToast({ message: '该设备没有可用的电源开关控制，暂不支持定时开关' });
      return;
    }
    const mask = this.daysToMask();
    if (mask.indexOf('1') < 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请至少选择一天重复' });
      return;
    }
    const actionText = this.timerOn ? '开启' : '关闭';
    const action: LocalSceneAction = {
      did: this.did,
      deviceName: this.deviceName,
      siid: this.powerSiid,
      piid: this.powerPiid,
      label: this.powerLabel,
      value: this.timerOn,
      valueText: actionText
    };
    const scene: LocalScene = {
      sceneId: `${TIMER_SCENE_PREFIX}${Date.now()}`,
      name: `${this.deviceName} · ${actionText}`,
      actions: [action],
      timerEnabled: true,
      timerHour: this.hour,
      timerMinute: this.minute,
      timerDays: mask,
      lastFireDay: '',
      triggerMode: 'timer'
    };
    const all = LocalSceneStore.load();
    all.push(scene);
    LocalSceneStore.save(all);
    FeedbackLogService.recordOperation('UI', `设备定时：${this.deviceName} ${this.daysText(mask)} ${this.pad2(this.hour)}:${this.pad2(this.minute)} ${actionText}`);
    this.getUIContext().getPromptAction().showToast({
      message: `定时已保存：${this.daysText(mask)} ${this.pad2(this.hour)}:${this.pad2(this.minute)} ${actionText}`
    });
    this.loadTimers();
  }

  private deleteTimer(scene: LocalScene): void {
    LocalSceneStore.delete(scene.sceneId);
    this.loadTimers();
    this.getUIContext().getPromptAction().showToast({ message: '定时已删除' });
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontFamily(this.appFontFamily(title))
      .fontWeight(this.appFontWeight())
      .fontSize(13)
      .fontColor(HwColor.textSecondary)
      .width('100%')
      .padding({ left: 4, top: 8, bottom: 2 })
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
                      SymbolGlyph($r('sys.symbol.clock'))
                        .fontSize(24)
                        .fontColor(['#FFFFFF'])
                    }
                    .width(44)
                    .height(44)
                    .borderRadius(22)
                    .backgroundColor(this.isDarkMode ? '#2F4A6A' : '#4A90D9')

                    Column({ space: 2 }) {
                      Text(this.deviceName.length > 0 ? this.deviceName : '设备定时')
                        .fontFamily(this.appFontFamily(this.deviceName))
                        .fontWeight(this.appFontWeight())
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(HwColor.textPrimary)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text('定时开关设备电源 · 由米居本地定时器执行')
                        .fontFamily(this.appFontFamily('定时开关设备电源'))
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

                // 动作选择卡
                Column({ space: 12 }) {
                  Text('执行动作')
                    .fontFamily(this.appFontFamily('执行动作'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                    .width('100%')
                  Row({ space: 12 }) {
                    Text('开启')
                      .fontFamily(this.appFontFamily('开启'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(15)
                      .fontColor(this.timerOn ? '#FFFFFF' : HwColor.textPrimary)
                      .textAlign(TextAlign.Center)
                      .layoutWeight(1)
                      .padding({ top: 12, bottom: 12 })
                      .borderRadius(14)
                      .backgroundColor(this.timerOn ? '#2E8B57' : (this.isDarkMode ? '#1E2A38' : '#E9EEF5'))
                      .onClick(() => {
                        this.timerOn = true;
                      })
                    Text('关闭')
                      .fontFamily(this.appFontFamily('关闭'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(15)
                      .fontColor(!this.timerOn ? '#FFFFFF' : HwColor.textPrimary)
                      .textAlign(TextAlign.Center)
                      .layoutWeight(1)
                      .padding({ top: 12, bottom: 12 })
                      .borderRadius(14)
                      .backgroundColor(!this.timerOn ? '#D9534F' : (this.isDarkMode ? '#1E2A38' : '#E9EEF5'))
                      .onClick(() => {
                        this.timerOn = false;
                      })
                  }
                  .width('100%')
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

                // 时间选择卡
                Column({ space: 10 }) {
                  Text('执行时间')
                    .fontFamily(this.appFontFamily('执行时间'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                    .width('100%')
                  Row({ space: 12 }) {
                    Text('小时')
                      .fontFamily(this.appFontFamily('小时'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(15)
                      .fontColor(HwColor.textSecondary)
                      .layoutWeight(1)
                    Text('-')
                      .fontSize(20)
                      .fontColor(HwColor.textPrimary)
                      .textAlign(TextAlign.Center)
                      .width(40)
                      .height(40)
                      .borderRadius(20)
                      .backgroundColor(this.isDarkMode ? '#1E2A38' : '#E9EEF5')
                      .onClick(() => {
                        this.adjustHour(-1);
                      })
                    Text(this.pad2(this.hour))
                      .fontFamily(this.appFontFamily('08'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(20)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(HwColor.textPrimary)
                      .width(52)
                      .textAlign(TextAlign.Center)
                    Text('+')
                      .fontSize(20)
                      .fontColor(HwColor.textPrimary)
                      .textAlign(TextAlign.Center)
                      .width(40)
                      .height(40)
                      .borderRadius(20)
                      .backgroundColor(this.isDarkMode ? '#1E2A38' : '#E9EEF5')
                      .onClick(() => {
                        this.adjustHour(1);
                      })
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                  Row({ space: 12 }) {
                    Text('分钟')
                      .fontFamily(this.appFontFamily('分钟'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(15)
                      .fontColor(HwColor.textSecondary)
                      .layoutWeight(1)
                    Text('-')
                      .fontSize(20)
                      .fontColor(HwColor.textPrimary)
                      .textAlign(TextAlign.Center)
                      .width(40)
                      .height(40)
                      .borderRadius(20)
                      .backgroundColor(this.isDarkMode ? '#1E2A38' : '#E9EEF5')
                      .onClick(() => {
                        this.adjustMinute(-5);
                      })
                    Text(this.pad2(this.minute))
                      .fontFamily(this.appFontFamily('00'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(20)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(HwColor.textPrimary)
                      .width(52)
                      .textAlign(TextAlign.Center)
                    Text('+')
                      .fontSize(20)
                      .fontColor(HwColor.textPrimary)
                      .textAlign(TextAlign.Center)
                      .width(40)
                      .height(40)
                      .borderRadius(20)
                      .backgroundColor(this.isDarkMode ? '#1E2A38' : '#E9EEF5')
                      .onClick(() => {
                        this.adjustMinute(5);
                      })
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

                // 重复日卡
                Column({ space: 10 }) {
                  Text('重复')
                    .fontFamily(this.appFontFamily('重复'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                    .width('100%')
                  Row({ space: 6 }) {
                    ForEach(DAY_LABELS, (label: string, index: number) => {
                      Text(label)
                        .fontFamily(this.appFontFamily(label))
                        .fontWeight(this.appFontWeight())
                        .fontSize(14)
                        .fontColor(this.days[index] ? '#FFFFFF' : HwColor.textPrimary)
                        .textAlign(TextAlign.Center)
                        .layoutWeight(1)
                        .height(38)
                        .borderRadius(19)
                        .backgroundColor(this.days[index] ? '#4A90D9' : (this.isDarkMode ? '#1E2A38' : '#E9EEF5'))
                        .onClick(() => {
                          this.toggleDay(index);
                        })
                    }, (label: string) => label)
                  }
                  .width('100%')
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

                // 保存按钮
                Text('保存定时')
                  .fontFamily(this.appFontFamily('保存定时'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .padding(HwSpace.lg)
                  .borderRadius(20)
                  .backgroundColor(this.powerSiid >= 0 ? '#4A90D9' : '#9AA7B5')
                  .onClick(() => {
                    this.saveTimer();
                  })

                // 已有定时
                if (this.existingTimers.length > 0) {
                  this.sectionTitle('该设备的定时')
                  Column({ space: 0 }) {
                    ForEach(this.existingTimers, (scene: LocalScene, index: number) => {
                      Row({ space: 12 }) {
                        Column({ space: 2 }) {
                          Text(this.timerSummary(scene))
                            .fontFamily(this.appFontFamily(scene.name))
                            .fontWeight(this.appFontWeight())
                            .fontSize(15)
                            .fontColor(HwColor.textPrimary)
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .layoutWeight(1)
                          Text(scene.timerEnabled ? '已启用' : '已停用')
                            .fontFamily(this.appFontFamily('已启用'))
                            .fontWeight(this.appFontWeight())
                            .fontSize(12)
                            .fontColor(HwColor.textSecondary)
                        }
                        .alignItems(HorizontalAlign.Start)
                        .layoutWeight(1)
                        Text('删除')
                          .fontFamily(this.appFontFamily('删除'))
                          .fontWeight(this.appFontWeight())
                          .fontSize(14)
                          .fontColor(HwColor.danger)
                          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                          .onClick(() => {
                            this.deleteTimer(scene);
                          })
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)
                      .padding(HwSpace.lg)
                      if (index < this.existingTimers.length - 1) {
                        Divider().color('#14000000').margin({ left: HwSpace.lg, right: HwSpace.lg })
                      }
                    }, (scene: LocalScene) => scene.sceneId)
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

                // 说明卡
                Column({ space: 6 }) {
                  Text('说明')
                    .fontFamily(this.appFontFamily('说明'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('· 定时由米居在应用运行时本地执行（首页每 30 秒检查一次），不会同步到米家云端')
                    .fontFamily(this.appFontFamily('定时说明1'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(13)
                    .fontColor(HwColor.textSecondary)
                  Text('· 设备需在线，且米居需保持运行；云端场景请在米家官方 App 中创建')
                    .fontFamily(this.appFontFamily('定时说明2'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(13)
                    .fontColor(HwColor.textSecondary)
                }
                .alignItems(HorizontalAlign.Start)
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
        title: { mainTitle: '设备定时' },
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
