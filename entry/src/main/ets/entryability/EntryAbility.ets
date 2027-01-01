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

import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { widgetParams, widgetTab } from '../utils/WidgetAction';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { uiAppearance, window } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { xiaomiOAuthSession } from '../services/XiaomiOAuthSession';
import { xiaoyiActionService, XiaoyiActionResult } from '../services/XiaoyiActionService';
import { DeviceNotificationService } from '../services/DeviceNotificationService';
import { xiaomiDataService } from '../services/XiaomiDataService';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { AppSettingsStore } from '../storage/AppSettingsStore';
import { WidgetSyncService } from '../services/WidgetSyncService';
import { holdingHandService } from '../services/HoldingHandService';
import { HarmonyShareService } from '../services/HarmonyShareService';
import { describeSystemMaterialStatus } from '../utils/SystemMaterial';
import { loadCustomFonts } from '../utils/CustomFonts';
import { applyAppTheme } from '../utils/DesignTokens';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppSettingsStore.init(this.context);
    FeedbackLogService.init(this.context);
    const hideOfflineDevices = AppSettingsStore.getBoolean('hideOfflineDevices', false);
    const selectedHomeId = AppSettingsStore.getString('selectedHomeId', '');
    const selectedHomeName = AppSettingsStore.getString('selectedHomeName', '');
    const backgroundImage = AppSettingsStore.getString('backgroundImage', '');
    const wallpaperPreset = AppSettingsStore.getString('wallpaperPreset', '');
    const wallpaperBlur = AppSettingsStore.getNumber('wallpaperBlur', 24);
    const wallpaperDim = AppSettingsStore.getNumber('wallpaperDim', 38);
    const defaultHomeTab = AppSettingsStore.getString('defaultHomeTab', 'home');
    const infoRefreshInterval = AppSettingsStore.getString('infoRefreshInterval', '30');
    let autoMultiColumn = AppSettingsStore.getBoolean('autoMultiColumn', false);
    const temperatureFahrenheit = AppSettingsStore.getBoolean('temperatureFahrenheit', false);
    const temperatureShowUnit = AppSettingsStore.getBoolean('temperatureShowUnit', false);
    const infoExcludedDevices = AppSettingsStore.getStringArray('infoExcludedDevices', []);
    const infoShowMoreContent = AppSettingsStore.getBoolean('infoShowMoreContent', true);
    const showOverviewCards = AppSettingsStore.getBoolean('showOverviewCards', true);
    const preferLanControl = AppSettingsStore.getBoolean('preferLanControl', false);
    const harmonyShareEnabled = AppSettingsStore.getBoolean('harmonyShareEnabled', true);
    const deviceNotifyEnabled = AppSettingsStore.getBoolean('deviceNotifyEnabled', true);
    const notifyDeviceOnlineOffline = AppSettingsStore.getBoolean('notifyDeviceOnlineOffline', true);
    const notifyDeviceEvents = AppSettingsStore.getBoolean('notifyDeviceEvents', true);
    const notifyActionResult = AppSettingsStore.getBoolean('notifyActionResult', true);
    const sortDevicesByRoom = AppSettingsStore.getBoolean('sortDevicesByRoom', false);
    const fontMode = AppSettingsStore.getString('fontMode', 'system');
    const fontFamilyEn = AppSettingsStore.getString('fontFamilyEn', 'system');
    const fontFamilyZh = AppSettingsStore.getString('fontFamilyZh', 'system');
    const fontSizeMode = AppSettingsStore.getString('fontSizeMode', 'system');
    const fontSizeValue = AppSettingsStore.getNumber('fontSizeValue', 16);
    const fontWeightMode = AppSettingsStore.getString('fontWeightMode', 'system');
    const fontWeightValue = AppSettingsStore.getNumber('fontWeightValue', 400);
    const immersiveLightEnabled = AppSettingsStore.getBoolean('immersiveLightEnabled', true);
    const glassCardEnabled = AppSettingsStore.getBoolean('glassCardEnabled', true);
    const smartHoldingEnabled = AppSettingsStore.getBoolean('smartHoldingEnabled', true);
    const cardsFromTop = AppSettingsStore.getBoolean('cardsFromTop', true);
    let homeSmoothSwitch = AppSettingsStore.getBoolean('homeSmoothSwitch', false);
    const customFonts = AppSettingsStore.getStringArray('customFonts', []);
    const is2in1 = deviceInfo.deviceType === '2in1';
    const isWearable = deviceInfo.deviceType === 'wearable';
    const isLargeScreen = deviceInfo.deviceType === 'tablet' || is2in1;
    let dualColumnMode = AppSettingsStore.getBoolean('dualColumnMode', isLargeScreen);
    if (!AppSettingsStore.has('dualColumnMode')) {
      AppSettingsStore.setBoolean('dualColumnMode', dualColumnMode);
    }
    if (!AppSettingsStore.has('autoMultiColumn')) {
      AppSettingsStore.setBoolean('autoMultiColumn', autoMultiColumn);
    }
    let pcLayoutEnabled = AppSettingsStore.getBoolean('pcLayoutEnabled', is2in1);
    if (!AppSettingsStore.has('pcLayoutEnabled')) {
      AppSettingsStore.setBoolean('pcLayoutEnabled', pcLayoutEnabled);
    }
    if (pcLayoutEnabled && autoMultiColumn) {
      autoMultiColumn = false;
      AppSettingsStore.setBoolean('autoMultiColumn', false);
    }
    if (pcLayoutEnabled && homeSmoothSwitch) {
      homeSmoothSwitch = false;
      AppSettingsStore.setBoolean('homeSmoothSwitch', false);
    }
    AppStorage.setOrCreate('hideOfflineDevices', hideOfflineDevices);
    AppStorage.setOrCreate('showOverviewCards', showOverviewCards);
    AppStorage.setOrCreate('preferLanControl', preferLanControl);
    AppStorage.setOrCreate('harmonyShareEnabled', harmonyShareEnabled);
    AppStorage.setOrCreate('deviceNotifyEnabled', deviceNotifyEnabled);
    AppStorage.setOrCreate('notifyDeviceOnlineOffline', notifyDeviceOnlineOffline);
    AppStorage.setOrCreate('notifyDeviceEvents', notifyDeviceEvents);
    AppStorage.setOrCreate('notifyActionResult', notifyActionResult);
    AppStorage.setOrCreate('selectedHomeId', selectedHomeId);
    AppStorage.setOrCreate('selectedHomeName', selectedHomeName);
    AppStorage.setOrCreate('backgroundImage', backgroundImage);
    AppStorage.setOrCreate('wallpaperPreset', wallpaperPreset);
    AppStorage.setOrCreate('wallpaperBlur', wallpaperBlur);
    AppStorage.setOrCreate('wallpaperDim', wallpaperDim);
    AppStorage.setOrCreate('defaultHomeTab', defaultHomeTab);
    AppStorage.setOrCreate('infoRefreshInterval', infoRefreshInterval);
    AppStorage.setOrCreate('dualColumnMode', dualColumnMode);
    AppStorage.setOrCreate('autoMultiColumn', autoMultiColumn);
    AppStorage.setOrCreate('pcLayoutEnabled', pcLayoutEnabled);
    AppStorage.setOrCreate('temperatureFahrenheit', temperatureFahrenheit);
    AppStorage.setOrCreate('temperatureShowUnit', temperatureShowUnit);
    AppStorage.setOrCreate('infoExcludedDevices', infoExcludedDevices);
    AppStorage.setOrCreate('infoDeviceOptions', []);
    AppStorage.setOrCreate('infoShowMoreContent', infoShowMoreContent);
    AppStorage.setOrCreate('sortDevicesByRoom', sortDevicesByRoom);
    AppStorage.setOrCreate('fontMode', fontMode);
    AppStorage.setOrCreate('fontFamilyEn', fontFamilyEn);
    AppStorage.setOrCreate('fontFamilyZh', fontFamilyZh);
    AppStorage.setOrCreate('fontSizeMode', fontSizeMode);
    AppStorage.setOrCreate('fontSizeValue', fontSizeValue);
    AppStorage.setOrCreate('fontWeightMode', fontWeightMode);
    AppStorage.setOrCreate('fontWeightValue', fontWeightValue);
    AppStorage.setOrCreate('immersiveLightEnabled', immersiveLightEnabled);
    AppStorage.setOrCreate('glassCardEnabled', glassCardEnabled);
    AppStorage.setOrCreate('smartHoldingEnabled', smartHoldingEnabled);
    AppStorage.setOrCreate('holdingHandSide', 'right');
    AppStorage.setOrCreate('holdingHandStatusText', smartHoldingEnabled ? '自动识别中' : '已关闭');
    AppStorage.setOrCreate('homeWallpapers', {});
    AppStorage.setOrCreate('homeLayout', 'classic');
    AppStorage.setOrCreate('tankLargeCard', AppSettingsStore.getBoolean('tankLargeCard', false));
    AppStorage.setOrCreate('cardsFromTop', cardsFromTop);
    AppStorage.setOrCreate('homeSmoothSwitch', homeSmoothSwitch);
    AppStorage.setOrCreate('customFonts', customFonts);
    try {
      this.context.getApplicationContext().setColorMode(
        AppSettingsStore.getNumber('themeMode', ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET));
    } catch (_err) {
    }
    this.syncSystemTheme();
    const fontSizeScaleMode = AppStorage.get<string>('fontSizeMode') as string;
    const fontSizeScaleValue = AppStorage.get<number>('fontSizeValue') as number;
    let fontSizeScale: number = 1;
    if (fontSizeScaleMode === 'custom') {
      fontSizeScale = fontSizeScaleValue / 16;
    } else {
      try {
        fontSizeScale = uiAppearance.getFontScale();
      } catch (err) {
        fontSizeScale = 1;
      }
    }
    try {
      this.context.getApplicationContext().setFontSizeScale(fontSizeScale);
    } catch (err) {
    }
    AppStorage.setOrCreate('dualColumnRestore', false);
    AppStorage.setOrCreate('isLargeScreen', isLargeScreen);
    AppStorage.setOrCreate('is2in1', is2in1);
    AppStorage.setOrCreate('isWearable', isWearable);
    AppStorage.setOrCreate('homeSelectionVersion', 0);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
    FeedbackLogService.recordOperation('SYSTEM', '应用启动 onCreate');
    const notificationService = new DeviceNotificationService(xiaomiDataService.getEventBus());
    notificationService.start();
    holdingHandService.setEnabled(smartHoldingEnabled);
    // 冷启动经通知点入或小艺/快捷方式唤起时，解析 want 动作
    this.handleNotificationWant(want);
    this.handleActionWant(want);
  }

  /** 解析 zhiju:// 与 mijia:// 指令链接（小艺快捷指令 / 桌面快捷方式） */
  private handleActionWant(want: Want): void {
    const uri = want.uri;
    if (typeof uri !== 'string') {
      return;
    }
    const lower = uri.toLowerCase();
    if (!lower.startsWith('zhiju://') && !lower.startsWith('mijia://')) {
      return;
    }
    xiaoyiActionService.executeUri(uri, this.context).then((res: XiaoyiActionResult): void => {
      if (res.openDid !== undefined && res.openDid.length > 0) {
        AppStorage.setOrCreate('pendingDeviceDetailDid', res.openDid);
      }
      if (res.openTab !== undefined && res.openTab >= 0) {
        AppStorage.setOrCreate('pendingHomeTab', res.openTab);
      }
      if (res.message.length > 0) {
        if (this.mainWindow !== null) {
          try {
            this.mainWindow.getUIContext().getPromptAction().showToast({ message: res.message });
          } catch (_err) {
            AppStorage.setOrCreate('pendingActionToast', res.message);
          }
        } else {
          AppStorage.setOrCreate('pendingActionToast', res.message);
        }
      }
    }).catch((err: Error): void => {
      hilog.error(DOMAIN, 'testTag', 'handleActionWant failed, %{public}s', err.message);
    });
  }

  /** 解析通知 / 桌面卡片携带的设备 did，写入 AppStorage 由首页消费 */
  private handleNotificationWant(want: Want): void {
    try {
      const params = want.parameters;
      if (params === undefined) {
        return;
      }
      const card = widgetParams(params);
      const did = card['deviceDid'];
      if (typeof did === 'string' && did.length) {
        AppStorage.setOrCreate('pendingDeviceDetailDid', did);
        return;
      }
      const tab = widgetTab(card);
      if (tab >= 0) AppStorage.setOrCreate('pendingHomeTab', tab);
    } catch (_err) {
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
    FeedbackLogService.recordOperation('SYSTEM', '应用退出 onDestroy');
    holdingHandService.stop();
    HarmonyShareService.stopListening();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');
    try {
      const customFonts = AppStorage.get<string[]>('customFonts') as string[];
      loadCustomFonts(this.context.filesDir, customFonts);
    } catch (err) {
      hilog.warn(DOMAIN, 'testTag', 'load custom fonts failed');
    }

    let mainWindow: window.Window;
    try {
      mainWindow = windowStage.getMainWindowSync();
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'getMainWindowSync failed, %{public}s', (err as Error).message);
      return;
    }
    this.mainWindow = mainWindow;
    mainWindow.setWindowLayoutFullScreen(true).catch((err: Error) => {
      hilog.error(DOMAIN, 'testTag', 'setWindowLayoutFullScreen failed, %{public}s', err.message);
    });
    this.updateSystemBars(AppStorage.get<boolean>('isDarkMode') === true);

    const loadPage = (page: string): void => {
      windowStage.loadContent(page, (err) => {
        if (err.code) {
          hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
          return;
        }
        hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
      hilog.info(DOMAIN, 'testTag', 'UIMaterial status: %{public}s', describeSystemMaterialStatus());
        // 窗口就绪后再设置背景色，避免窗口状态异常导致 JsError 崩溃
        try {
          mainWindow.setWindowBackgroundColor(AppStorage.get<boolean>('isDarkMode') === true ? '#11161C' : '#F1F3F5');
        } catch (err) {
          hilog.error(DOMAIN, 'testTag', 'setWindowBackgroundColor failed, %{public}s', (err as Error).message);
        }
        this.publishWindowInsets(mainWindow);
        this.registerWindowSizeListener(mainWindow);
        mainWindow.on('avoidAreaChange', (data: window.AvoidAreaOptions): void => {
          this.publishWindowInsets(mainWindow);
        });
      });
    };

    xiaomiDataService.isAuthenticated()
      .then((authenticated: boolean): void => {
        loadPage(authenticated ? 'pages/HomePage' : 'pages/LoginPage');
      })
      .catch((err: Error): void => {
        hilog.error(DOMAIN, 'testTag', 'check auth failed, %{public}s', err.message);
        loadPage('pages/LoginPage');
      });
  }

  private publishWindowInsets(win: window.Window): void {
    try {
      const uiContext = win.getUIContext();
      const systemArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const statusBarHeight = uiContext.px2vp(systemArea.topRect.height);
      const navigationBarHeight = Math.max(
        uiContext.px2vp(systemArea.bottomRect.height),
        uiContext.px2vp(navArea.bottomRect.height)
      );
      AppStorage.setOrCreate('statusBarHeight', statusBarHeight);
      AppStorage.setOrCreate('navigationBarHeight', navigationBarHeight);
    } catch (err) {
      const message = err instanceof Error ? err.message : 'unknown error';
      hilog.error(DOMAIN, 'testTag', 'publishWindowInsets failed, %{public}s', message);
    }
  }

  /**
   * 注册窗口尺寸与系统断点监听（PC/2in1 窗口拖拽、旋转、分屏时布局随动）。
   * 必须在 loadContent 回调内调用，此时窗口已完成布局。
   * - screenWidthVp / screenHeightVp：窗口物理像素转 vp
   * - currentWidthBreakpoint / currentHeightBreakpoint：系统断点枚举
   */
  private registerWindowSizeListener(win: window.Window): void {
    try {
      const uiContext = win.getUIContext();
      const initRect = win.getWindowProperties().windowRect;
      AppStorage.setOrCreate('screenWidthVp', uiContext.px2vp(initRect.width));
      AppStorage.setOrCreate('screenHeightVp', uiContext.px2vp(initRect.height));
      AppStorage.setOrCreate('currentWidthBreakpoint', uiContext.getWindowWidthBreakpoint());
      AppStorage.setOrCreate('currentHeightBreakpoint', uiContext.getWindowHeightBreakpoint());
      win.on('windowSizeChange', (size: window.Size): void => {
        AppStorage.setOrCreate('screenWidthVp', uiContext.px2vp(size.width));
        AppStorage.setOrCreate('screenHeightVp', uiContext.px2vp(size.height));
        AppStorage.setOrCreate('currentWidthBreakpoint', uiContext.getWindowWidthBreakpoint());
        AppStorage.setOrCreate('currentHeightBreakpoint', uiContext.getWindowHeightBreakpoint());
      });
    } catch (err) {
      const message = err instanceof Error ? err.message : 'unknown error';
      hilog.error(DOMAIN, 'testTag', 'registerWindowSizeListener failed, %{public}s', message);
    }
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    if (this.mainWindow) {
      this.mainWindow.off('windowSizeChange');
      this.mainWindow.off('avoidAreaChange');
      this.mainWindow = null;
    }
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onNewWant');
    // 热启动经通知点入或小艺/快捷方式唤起时同样解析
    this.handleNotificationWant(want);
    this.handleActionWant(want);
    xiaomiOAuthSession.handleCallback(want).catch((err: Error) => {
      hilog.error(DOMAIN, 'testTag', 'oauth callback error, %{public}s', err.message);
    });
  }

  private updateSystemBars(dark: boolean): void {
    this.mainWindow?.setWindowSystemBarProperties({
      statusBarColor: '#00000000',
      navigationBarColor: '#00000000',
      statusBarContentColor: dark ? '#FFFFFF' : '#181C24',
      navigationBarContentColor: dark ? '#FFFFFF' : '#181C24'
    }).catch((err: Error) => {
      hilog.error(DOMAIN, 'testTag', 'setWindowSystemBarProperties failed, %{public}s', err.message);
    });
  }

  private syncSystemTheme(colorMode?: ConfigurationConstant.ColorMode): void {
    const preference = AppSettingsStore.getNumber('themeMode', ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    let mode = preference === ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET ? colorMode : preference;
    if (mode === undefined || mode === ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
      mode = this.context.config.colorMode;
      if (deviceInfo.sdkApiVersion >= 20 && canIUse('SystemCapability.ArkUI.UiAppearance')) {
        try {
          mode = uiAppearance.getDarkMode() === uiAppearance.DarkMode.ALWAYS_DARK
            ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK : ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
        } catch (_err) {
          // 旧系统沿用 Ability 的外观配置。
        }
      }
    }
    const previous = AppStorage.get<boolean>('isDarkMode');
    if (mode !== ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT &&
      mode !== ConfigurationConstant.ColorMode.COLOR_MODE_DARK && previous !== undefined) return;
    const dark = mode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    if (previous === dark) return;
    applyAppTheme(dark);
    AppStorage.setOrCreate('isDarkMode', dark);
    this.updateSystemBars(dark);
    try {
      this.mainWindow?.setWindowBackgroundColor(dark ? '#11161C' : '#F1F3F5');
    } catch (err) {
      hilog.warn(DOMAIN, 'testTag', 'Window background update failed');
    }
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    this.syncSystemTheme(newConfig.colorMode);
  }

  onForeground(): void {
    this.syncSystemTheme();
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
    FeedbackLogService.recordOperation('SYSTEM', '应用回到前台 onForeground');
    if (AppStorage.get<boolean>('smartHoldingEnabled') === true) {
      holdingHandService.start();
    }
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
    FeedbackLogService.recordOperation('SYSTEM', '应用退到后台 onBackground');
    holdingHandService.stop();
    WidgetSyncService.refreshAllWidgets(this.context);
  }
}
