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

import { userMessage } from '../models/XiaomiErrors';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import {
  MijiaQrLoginService,
  MijiaQrLoginTicket
} from '../oauth/MijiaQrLoginService';
import { xiaomiDataService } from '../services/XiaomiDataService';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { Logger } from '../utils/Logger';
import { AppSettingsStore } from '../storage/AppSettingsStore';

@Entry
@Component
struct LoginPage {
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

  aboutToAppear(): void {
    FeedbackLogService.setCurrentPage('登录页');
  }

  aboutToDisappear(): void {
    this.loginCancelled = true;
  }

  @State qrUrl: string = '';
  @State loading: boolean = false;
  @State statusMessage: string = '';
  @State errorMessage: string = '';
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navigationBarHeight') navigationBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('isWearable') isWearable: boolean = false;

  private loginService: MijiaQrLoginService | null = null;
  private ticket: MijiaQrLoginTicket | null = null;
  private loginCancelled: boolean = false;

  async startMijiaLogin(): Promise<void> {
    if (this.loading) {
      return;
    }
    this.loading = true;
    this.qrUrl = '';
    this.errorMessage = '';
    this.statusMessage = '';
    this.loginCancelled = false;
    const maxAttempts = 6;
    try {
      for (let attempt = 1; attempt <= maxAttempts; attempt++) {
        if (this.loginCancelled) {
          return;
        }
        try {
          this.loginService = new MijiaQrLoginService();
          this.ticket = await this.loginService.buildLoginTicket();
          this.qrUrl = this.ticket.qr;
          this.statusMessage = attempt === 1 ? '请使用小米/米家 App 扫码登录' : '二维码已自动刷新，请重新扫码';
          const auth = await this.loginService.pollTicket(this.ticket);
          await xiaomiDataService.setMijiaAuth(auth);
          AppStorage.setOrCreate('selectedHomeId', '');
          AppStorage.setOrCreate('selectedHomeName', '');
          AppStorage.setOrCreate('homeSelectionVersion', 0);
          AppSettingsStore.setString('selectedHomeId', '');
          AppSettingsStore.setString('selectedHomeName', '');
          this.getUIContext().getRouter().replaceUrl({ url: 'pages/HomePage' });
          return;
        } catch (err) {
          if (this.loginCancelled) {
            return;
          }
          const message = err instanceof Error ? err.message : '登录失败';
          Logger.error('mijia qr login attempt failed, %{public}s', message);
          if (attempt >= maxAttempts) {
            throw err instanceof Error ? err : new Error(message);
          }
          this.qrUrl = '';
          this.statusMessage = '正在重新生成二维码…';
        }
      }
    } catch (err) {
      this.qrUrl = '';
      this.errorMessage = userMessage(err as Error, '登录失败');
      Logger.error('mijia qr login failed, %{public}s', this.errorMessage);
    } finally {
      this.loading = false;
    }
  }

  @Builder
  LoginAction() {
    if (this.loading) {
      Column({ space: 18 }) {
        Stack({ alignContent: Alignment.Center }) {
          if (this.qrUrl.length > 0) {
            Image(this.qrUrl)
              .width(this.isWearable ? 136 : 216)
              .height(this.isWearable ? 136 : 216)
              .objectFit(ImageFit.Contain)
              .accessibilityText('小米账号登录二维码')
          } else {
            Column({ space: 12 }) {
              LoadingProgress()
                .width(34)
                .height(34)
                .color(this.isDarkMode ? '#4C8DFF' : '#0A59F7')
                .accessibilityLevel('no')
              Text('正在获取二维码…')
                .fontSize(14)
                .fontColor(this.isDarkMode ? '#8E9BAD' : '#7A8494')
            }
            .alignItems(HorizontalAlign.Center)
          }
        }
        .width(this.isWearable ? 152 : 240)
        .height(this.isWearable ? 152 : 240)
        .borderRadius(20)
        .backgroundColor(Color.White)
        .border({ width: 1, color: this.isDarkMode ? '#1FFFFFFF' : '#EBF0F5' })

        Text(this.statusMessage || '请使用小米／米家 App 扫码登录')
          .fontFamily(this.appFontFamily(this.statusMessage || '请使用小米／米家 App 扫码登录'))
          .fontWeight(FontWeight.Medium)
          .fontSize(14)
          .fontColor(this.isDarkMode ? '#E4ECF5' : '#181C24')
          .textAlign(TextAlign.Center)
          .accessibilityGroup(true)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
    } else {
      Column({ space: 18 }) {
        Column({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.ic_login_qr'))
              .width(38)
              .height(38)
              .objectFit(ImageFit.Contain)
          }
          .width(72)
          .height(72)
          .borderRadius(20)
          .backgroundColor(this.isDarkMode ? '#1A3447' : '#E8F6FD')

          Text(this.errorMessage.length > 0 ? '登录未完成' : '扫码登录小米账号')
            .fontFamily(this.appFontFamily(this.errorMessage.length > 0 ? '登录未完成' : '扫码登录小米账号'))
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isDarkMode ? '#EEF3F8' : '#181C24')
            .textAlign(TextAlign.Center)

          Text(this.errorMessage.length > 0 ? this.errorMessage : '使用另一台设备上的米家 App 扫描二维码即可同步家庭设备')
            .fontFamily(this.appFontFamily(this.errorMessage.length > 0 ? this.errorMessage : '使用另一台设备上的米家 App 扫描二维码即可同步家庭设备'))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .lineHeight(20)
            .fontColor(this.errorMessage.length > 0 ? '#E5484D' : (this.isDarkMode ? '#8E9BAD' : '#7A8494'))
            .textAlign(TextAlign.Center)
            .constraintSize({ maxWidth: 248 })
        }
        .width('100%')
        .padding({ top: 12, bottom: 8 })
        .alignItems(HorizontalAlign.Center)

        Button(this.errorMessage.length > 0 ? '重新生成二维码' : '生成登录二维码', { type: ButtonType.Capsule })
          .width('100%')
          .height(50)
          .backgroundColor(this.isDarkMode ? '#4C8DFF' : '#0A59F7')
          .fontColor(Color.White)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .onClick(() => {
            this.startMijiaLogin();
          })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
    }
  }

  build() {
    Scroll() {
      Column({ space: this.isWearable ? 18 : 28 }) {
        Column({ space: this.isWearable ? 8 : 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.ico'))
              .width(this.isWearable ? 48 : 68)
              .height(this.isWearable ? 48 : 68)
              .borderRadius(16)
              .accessibilityLevel('no')
          }
          .padding(6)
          .borderRadius(22)
          .backgroundColor(this.isDarkMode ? '#24FFFFFF' : '#40FFFFFF')

          Text('米居')
            .fontFamily(this.appFontFamily('米居'))
            .fontSize(this.isWearable ? 24 : 32)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
          Text('米居 · 鸿蒙原生智能家居控制')
            .fontFamily(this.appFontFamily('米居 · 鸿蒙原生智能家居控制'))
            .fontWeight(this.appFontWeight())
            .fontSize(this.isWearable ? 12 : 15)
            .fontColor(this.isDarkMode ? '#B8CEE3' : '#EBF5FC')
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)

        Column() {
          this.LoginAction()
        }
        .width('100%')
        .padding(this.isWearable ? 16 : 24)
        .borderRadius(24)
        .backgroundColor(this.isDarkMode ? '#E61C232B' : '#F5FFFFFF')
        .shadow({
          radius: 28,
          color: this.isDarkMode ? '#40000000' : '#1F2C5C8A',
          offsetY: 12
        })
      }
      .width('100%')
      .constraintSize({ maxWidth: 420 })
      .padding({
        left: this.isWearable ? 14 : 24,
        right: this.isWearable ? 14 : 24,
        top: (this.isWearable ? 18 : 72) + this.statusBarHeight,
        bottom: 32 + this.navigationBarHeight
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .linearGradient({
      angle: 180,
      colors: this.isDarkMode
        ? [['#0E1E30', 0.0], ['#14283F', 0.55], ['#11161C', 1.0]]
        : [['#4585C2', 0.0], ['#76B1DC', 0.52], ['#C2DEF2', 1.0]]
    })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
