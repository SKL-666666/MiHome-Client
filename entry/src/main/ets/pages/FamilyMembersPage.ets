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
 * 家庭成员页：展示当前家庭的成员列表（官方 /v2/homeroom/member_list）。
 * 邀请、移除成员或权限管理请在米家官方 App 操作。
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HwColor, HwSpace } from '../utils/DesignTokens';
import { AppBackground } from '../components/AppBackground';
import { xiaomiDataService } from '../services/XiaomiDataService';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { AppSettingsStore } from '../storage/AppSettingsStore';
import { XiaomiHome, XiaomiHomeMember } from '../models/XiaomiHomeModels';
import { Logger } from '../utils/Logger';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

@Entry
@Component
struct FamilyMembersPage {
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

  @State familyName: string = '';
  @State homeOwnerUid: string = '';
  @State members: XiaomiHomeMember[] = [];
  @State loading: boolean = true;
  @State refreshing: boolean = false;
  @State errorMessage: string = '';
  private loadSeq: number = 0;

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
    FeedbackLogService.setCurrentPage('家庭成员');
    this.loadMembers();
  }

  private handleRefresh(): void {
    this.refreshing = true;
    this.loadMembers();
  }

  private async loadMembers(): Promise<void> {
    const seq = ++this.loadSeq;
    if (this.members.length === 0) {
      this.loading = true;
    }
    this.errorMessage = '';
    try {
      const homes: XiaomiHome[] = await xiaomiDataService.getHomes();
      let home: XiaomiHome | undefined = undefined;
      const selectedHomeId = AppSettingsStore.getString('selectedHomeId', '');
      for (let i = 0; i < homes.length; i++) {
        if (homes[i].homeId === selectedHomeId) {
          home = homes[i];
          break;
        }
      }
      if (home === undefined && homes.length > 0) {
        home = homes[0];
      }
      if (home === undefined) {
        if (seq === this.loadSeq) {
          this.errorMessage = '未获取到家庭信息，请先登录后重试';
          this.members = [];
        }
        return;
      }
      const currentHome: XiaomiHome = home;
      this.familyName = currentHome.name;
      this.homeOwnerUid = currentHome.uid;
      const list: XiaomiHomeMember[] = await xiaomiDataService.getHomeMembers(currentHome.homeId, currentHome.uid);
      if (seq !== this.loadSeq) {
        return;
      }
      this.members = list;
      FeedbackLogService.recordOperation('PAGE', `家庭成员: ${currentHome.name} 共 ${list.length} 人`);
    } catch (err) {
      if (seq !== this.loadSeq) {
        return;
      }
      Logger.error('load family members failed, %{public}s',
        err instanceof Error ? err.message : String(err));
      this.errorMessage = '成员列表加载失败，下拉刷新或点击右上角重试';
    } finally {
      if (seq === this.loadSeq) {
        this.loading = false;
        this.refreshing = false;
      }
    }
  }

  private displayName(member: XiaomiHomeMember): string {
    if (member.note.length > 0) {
      return member.note;
    }
    if (member.inviteNick.length > 0) {
      return member.inviteNick;
    }
    if (member.uid.length > 4) {
      return `成员 ${member.uid.substring(member.uid.length - 4)}`;
    }
    return '家庭成员';
  }

  private roleLabel(member: XiaomiHomeMember): string {
    if (this.homeOwnerUid.length > 0 && member.uid === this.homeOwnerUid) {
      return '创建者';
    }
    if (member.permitLevel === 1) {
      return '管理员';
    }
    return '成员';
  }

  private maskedUid(member: XiaomiHomeMember): string {
    const uid = member.uid;
    if (uid.length > 6) {
      return `ID ${uid.substring(0, 2)}****${uid.substring(uid.length - 2)}`;
    }
    return uid.length > 0 ? `ID ${uid}` : '';
  }

  private avatarColor(index: number): string {
    const palette: string[] = ['#4A90D9', '#3FB68B', '#E8A33D', '#8E7CC3', '#D97A7A', '#5AA9C9'];
    return palette[index % palette.length];
  }

  @Builder
  memberRow(member: XiaomiHomeMember, index: number) {
    Row({ space: 14 }) {
      Stack() {
        if (this.displayName(member).length > 0) {
          Text(this.displayName(member).charAt(0))
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
        } else {
          SymbolGlyph($r('sys.symbol.person_fill'))
            .fontSize(22)
            .fontColor(['#FFFFFF'])
        }
      }
      .width(46)
      .height(46)
      .borderRadius(23)
      .backgroundColor(this.avatarColor(index))

      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Text(this.displayName(member))
            .fontFamily(this.appFontFamily(this.displayName(member)))
            .fontWeight(this.appFontWeight())
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(HwColor.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.roleLabel(member) === '创建者') {
            Text('创建者')
              .fontFamily(this.appFontFamily('创建者'))
              .fontWeight(this.appFontWeight())
              .fontSize(11)
              .fontColor(HwColor.primary)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor(this.isDarkMode ? '#22354D' : '#E1EEFA')
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(this.maskedUid(member).length > 0
          ? `${this.roleLabel(member)} · ${this.maskedUid(member)}`
          : this.roleLabel(member))
          .fontFamily(this.appFontFamily('成员'))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 13, bottom: 13 })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    HdsNavigation() {
      Stack({ alignContent: Alignment.TopStart }) {
        AppBackground()
        Column() {
          Refresh({ refreshing: $$this.refreshing }) {
            Scroll(this.scroller) {
              Column({ space: 0 }) {
                Blank().height(this.topOffset())
                Column({ space: 12 }) {
                  if (this.errorMessage.length > 0) {
                    Text(this.errorMessage)
                      .fontFamily(this.appFontFamily(this.errorMessage))
                      .fontWeight(this.appFontWeight())
                      .fontSize(14)
                      .fontColor(HwColor.danger)
                      .width('100%')
                      .textAlign(TextAlign.Center)
                      .padding({ top: 12 })
                  }

                  Column({ space: 6 }) {
                    Row({ space: 8 }) {
                      SymbolGlyph($r('sys.symbol.house'))
                        .fontSize(22)
                        .fontColor([HwColor.primary])
                      Text(this.familyName.length > 0 ? `${this.familyName} · 家庭成员` : '家庭成员')
                        .fontFamily(this.appFontFamily('家庭成员'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(HwColor.textPrimary)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)

                    Text(this.loading && this.members.length === 0
                      ? '正在获取成员…'
                      : `共 ${this.members.length} 位成员`)
                      .fontFamily(this.appFontFamily('成员'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(13)
                      .fontColor(HwColor.textSecondary)
                  }
                  .width('100%')
                  .padding({ left: 18, right: 18, top: 16, bottom: 16 })
                  .alignItems(HorizontalAlign.Start)
                  .borderRadius(20)
                  .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                  .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                  .border({
                    width: cardGlassBorderWidth(this.glassCardEnabled),
                    color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                  })
                  .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                  .clip(true)

                  if (this.members.length > 0) {
                    Column() {
                      ForEach(this.members, (member: XiaomiHomeMember, index: number) => {
                        Column() {
                          this.memberRow(member, index)
                          if (index < this.members.length - 1) {
                            Divider()
                              .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')
                              .margin({ left: 76, right: 16 })
                          }
                        }
                      }, (member: XiaomiHomeMember, index: number) => `${member.uid}_${index}`)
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

                  if (!this.loading && this.errorMessage.length === 0 && this.members.length === 0) {
                    Column({ space: 8 }) {
                      SymbolGlyph($r('sys.symbol.person_2'))
                        .fontSize(34)
                        .opacity(0.85)
                        .fontColor([HwColor.primary])
                      Text('暂无成员信息')
                        .fontFamily(this.appFontFamily('暂无成员信息'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(16)
                        .fontColor(HwColor.textPrimary)
                      Text('仅家庭创建者可查看成员列表，或稍后重试')
                        .fontFamily(this.appFontFamily('仅家庭创建者可查看成员列表，或稍后重试'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(12)
                        .fontColor(HwColor.textSecondary)
                        .textAlign(TextAlign.Center)
                    }
                    .width('100%')
                    .padding({ top: 40, bottom: 24 })
                  }

                  Column({ space: 6 }) {
                    Row({ space: 6 }) {
                      SymbolGlyph($r('sys.symbol.info_circle'))
                        .fontSize(16)
                        .fontColor([HwColor.textSecondary])
                      Text('关于成员管理')
                        .fontFamily(this.appFontFamily('关于成员管理'))
                        .fontWeight(this.appFontWeight())
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(HwColor.textSecondary)
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)
                    Text('米居当前支持查看家庭成员列表；邀请成员、移除成员、修改成员权限或共享设备请在米家官方 App 中操作。')
                      .fontFamily(this.appFontFamily('成员'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(13)
                      .lineHeight(20)
                      .fontColor(HwColor.textSecondary)
                      .width('100%')
                  }
                  .width('100%')
                  .padding({ left: 16, right: 16, top: 14, bottom: 14 })
                  .borderRadius(16)
                  .backgroundColor(this.isDarkMode ? '#1F2023' : '#EEF4FB')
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
          .onRefreshing(() => {
            this.handleRefresh();
          })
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
        title: { mainTitle: '家庭成员' },
        menu: {
          value: [{
            content: {
              label: '刷新',
              icon: $r('sys.symbol.arrow_counterclockwise'),
              isEnabled: true,
              action: () => {
                this.handleRefresh();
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
