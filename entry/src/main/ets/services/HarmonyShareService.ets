/*
 * 米家（MiHome Harmony）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 VitoCoooper & upstream contributors
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { common } from '@kit.AbilityKit';
import { harmonyShare, systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { Logger } from '../utils/Logger';

export interface SmartSharePayload {
  title: string;
  description: string;
  content: string;
}

/**
 * 鸿蒙原生分享能力服务：
 * - 碰一碰分享（harmonyShare.on('knockShare')）
 * - 隔空传送（harmonyShare.on('gesturesShare')，HarmonyOS 6+ / 7 原生手势）
 * - 系统原生分享面板（systemShare.ShareController）
 */
export class HarmonyShareService {
  private static listening: boolean = false;
  private static currentPayload: SmartSharePayload | null = null;
  private static knockCallback: (target: harmonyShare.SharableTarget) => void =
    (target: harmonyShare.SharableTarget): void => {
      HarmonyShareService.handleTargetShare(target, 'knockShare');
    };
  private static gestureCallback: (target: harmonyShare.SharableTarget) => void =
    (target: harmonyShare.SharableTarget): void => {
      HarmonyShareService.handleTargetShare(target, 'gesturesShare');
    };

  static supportsHarmonyShare(): boolean {
    try {
      return canIUse('SystemCapability.Collaboration.HarmonyShare');
    } catch (_err) {
      return false;
    }
  }

  static isEnabled(): boolean {
    const enabled = AppStorage.get<boolean>('harmonyShareEnabled');
    return enabled !== false;
  }

  static setPayload(payload: SmartSharePayload | null): void {
    HarmonyShareService.currentPayload = payload;
    if (payload !== null && HarmonyShareService.isEnabled()) {
      HarmonyShareService.startListening();
    } else if (payload === null) {
      HarmonyShareService.stopListening();
    }
  }

  static startListening(): void {
    if (HarmonyShareService.listening || !HarmonyShareService.isEnabled() || !HarmonyShareService.supportsHarmonyShare()) {
      return;
    }
    try {
      harmonyShare.on('knockShare', HarmonyShareService.knockCallback);
      try {
        harmonyShare.on('gesturesShare', HarmonyShareService.gestureCallback);
      } catch (_gestureErr) {
        // Older OS versions without gesturesShare still keep knockShare active.
      }
      HarmonyShareService.listening = true;
      Logger.info('HarmonyShare listening started (knockShare + gesturesShare)');
    } catch (err) {
      Logger.warn('HarmonyShare startListening failed: %{public}s',
        err instanceof Error ? err.message : String(err));
    }
  }

  static stopListening(): void {
    if (!HarmonyShareService.listening) {
      return;
    }
    try {
      harmonyShare.off('knockShare', HarmonyShareService.knockCallback);
    } catch (_err) {
      // ignore
    }
    try {
      harmonyShare.off('gesturesShare', HarmonyShareService.gestureCallback);
    } catch (_err) {
      // ignore
    }
    HarmonyShareService.listening = false;
  }

  static buildSharedData(payload: SmartSharePayload): systemShare.SharedData {
    return new systemShare.SharedData({
      utd: utd.UniformDataType.PLAIN_TEXT,
      title: payload.title,
      description: payload.description,
      content: payload.content,
      label: '米居'
    });
  }

  private static handleTargetShare(target: harmonyShare.SharableTarget, source: string): void {
    const payload = HarmonyShareService.currentPayload;
    if (!HarmonyShareService.isEnabled() || payload === null) {
      try {
        target.reject(harmonyShare.SharableErrorCode.NO_CONTENT_ERROR).catch(() => {});
      } catch (_err) {
        // ignore
      }
      return;
    }
    try {
      const data = HarmonyShareService.buildSharedData(payload);
      target.share(data).then(() => {
        Logger.info('HarmonyShare %{public}s shared: %{public}s', source, payload.title);
      }).catch((err: Error) => {
        Logger.warn('HarmonyShare %{public}s failed: %{public}s', source, err.message);
      });
    } catch (err) {
      Logger.warn('HarmonyShare %{public}s exception: %{public}s', source,
        err instanceof Error ? err.message : String(err));
    }
  }

  static async openSystemShare(context: common.UIAbilityContext, payload: SmartSharePayload): Promise<boolean> {
    try {
      if (!canIUse('SystemCapability.Collaboration.SystemShare')) {
        return false;
      }
      const data = HarmonyShareService.buildSharedData(payload);
      const controller = new systemShare.ShareController(data);
      await controller.show(context, {
        previewMode: systemShare.SharePreviewMode.DETAIL,
        selectionMode: systemShare.SelectionMode.SINGLE
      });
      return true;
    } catch (err) {
      Logger.warn('openSystemShare failed: %{public}s', err instanceof Error ? err.message : String(err));
      return false;
    }
  }
}
