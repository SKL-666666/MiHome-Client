/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { insightIntent, InsightIntentExecutor } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { xiaoyiActionService } from '../services/XiaoyiActionService';

export default class MijiaIntentExecutor extends InsightIntentExecutor {
  async onExecuteInUIAbilityForegroundMode(
    name: string,
    param: Record<string, Object>,
    pageLoader: window.WindowStage
  ): Promise<insightIntent.ExecuteResult> {
    try {
      await pageLoader.loadContent('pages/HomePage');
    } catch (_err) {
    }
    const res = await xiaoyiActionService.executeIntent(name, param, this.context as never);
    if (res.openDid !== undefined && res.openDid.length > 0) {
      AppStorage.setOrCreate('pendingDeviceDetailDid', res.openDid);
    }
    if (res.openTab !== undefined && res.openTab >= 0) {
      AppStorage.setOrCreate('pendingHomeTab', res.openTab);
    }
    return {
      code: res.ok ? 0 : 1,
      result: {
        message: res.message
      }
    };
  }

  async onExecuteInUIAbilityBackgroundMode(
    name: string,
    param: Record<string, Object>
  ): Promise<insightIntent.ExecuteResult> {
    const res = await xiaoyiActionService.executeIntent(name, param, this.context as never);
    return {
      code: res.ok ? 0 : 1,
      result: {
        message: res.message
      }
    };
  }
}
