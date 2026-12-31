/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { motion } from '@kit.MultimodalAwarenessKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { Logger } from '../utils/Logger';
import { FeedbackLogService } from './FeedbackLogService';

export type HoldingHandSide = 'left' | 'right';

export interface HoldingHandState {
  side: HoldingHandSide;
  statusText: string;
}

/** 将鸿蒙智感握姿枚举映射为单手布局方向与可读文案（纯函数，便于单测） */
export function resolveHoldingHandState(status: number): HoldingHandState {
  // HoldingHandStatus: 0=NOT_HELD, 1=LEFT_HAND_HELD, 2=RIGHT_HAND_HELD, 3=BOTH_HANDS_HELD, 16=UNKNOWN
  if (status === 1) {
    return { side: 'left', statusText: '左手握持' };
  }
  if (status === 2) {
    return { side: 'right', statusText: '右手握持' };
  }
  if (status === 3) {
    return { side: 'right', statusText: '双手握持' };
  }
  if (status === 0) {
    return { side: 'right', statusText: '平放 / 未握持' };
  }
  return { side: 'right', statusText: '自动识别中' };
}

/** 将操作手枚举映射为单手布局方向（API 15+ 兜底） */
export function resolveOperatingHandState(status: number): HoldingHandState {
  // OperatingHandStatus: 0=UNKNOWN, 1=LEFT_HAND_OPERATED, 2=RIGHT_HAND_OPERATED
  if (status === 1) {
    return { side: 'left', statusText: '左手操作' };
  }
  if (status === 2) {
    return { side: 'right', statusText: '右手操作' };
  }
  return { side: 'right', statusText: '自动识别中' };
}

class HoldingHandServiceImpl {
  private holdingSubscribed: boolean = false;
  private operatingSubscribed: boolean = false;
  private enabled: boolean = true;

  private readonly onHoldingChanged = (status: motion.HoldingHandStatus): void => {
    const resolved = resolveHoldingHandState(status as number);
    this.publishState(resolved);
  };

  private readonly onOperatingChanged = (status: motion.OperatingHandStatus): void => {
    // 若已启用 API 20+ 握姿事件，仅在握姿未知时使用操作手补充
    const currentText = AppStorage.get<string>('holdingHandStatusText') ?? '';
    if (this.holdingSubscribed && (currentText === '左手握持' || currentText === '右手握持' || currentText === '双手握持')) {
      return;
    }
    const resolved = resolveOperatingHandState(status as number);
    this.publishState(resolved);
  };

  isSupported(): boolean {
    try {
      return canIUse('SystemCapability.MultimodalAwareness.Motion') && deviceInfo.sdkApiVersion >= 15;
    } catch (_err) {
      return false;
    }
  }

  setEnabled(enabled: boolean): void {
    this.enabled = enabled;
    AppStorage.setOrCreate('smartHoldingEnabled', enabled);
    if (enabled) {
      this.start();
    } else {
      this.stop();
      AppStorage.setOrCreate('holdingHandSide', 'right');
      AppStorage.setOrCreate('holdingHandStatusText', '已关闭');
    }
  }

  start(): void {
    if (!this.enabled) {
      return;
    }
    if (!this.isSupported()) {
      AppStorage.setOrCreate('holdingHandSide', 'right');
      AppStorage.setOrCreate('holdingHandStatusText', '当前设备不支持');
      return;
    }

    // 1) 先读取最近一次操作手状态作为初始值（API 15+）
    try {
      const recent = motion.getRecentOperatingHandStatus();
      this.publishState(resolveOperatingHandState(recent as number));
    } catch (_err) {
    }

    // 2) 订阅实时智感握姿变化（API 20+，HarmonyOS 6 原生能力）
    if (!this.holdingSubscribed && deviceInfo.sdkApiVersion >= 20) {
      try {
        motion.on('holdingHandChanged', this.onHoldingChanged);
        this.holdingSubscribed = true;
        FeedbackLogService.recordOperation('MOTION', '已启用智感握姿监听 holdingHandChanged');
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        Logger.warn('subscribe holdingHandChanged failed: %{public}s', msg);
      }
    }

    // 3) 订阅操作手变化作为兼容兜底（API 15+）
    if (!this.operatingSubscribed) {
      try {
        motion.on('operatingHandChanged', this.onOperatingChanged);
        this.operatingSubscribed = true;
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        Logger.warn('subscribe operatingHandChanged failed: %{public}s', msg);
      }
    }
  }

  stop(): void {
    if (this.holdingSubscribed) {
      try {
        motion.off('holdingHandChanged', this.onHoldingChanged);
      } catch (_err) {
      }
      this.holdingSubscribed = false;
    }
    if (this.operatingSubscribed) {
      try {
        motion.off('operatingHandChanged', this.onOperatingChanged);
      } catch (_err) {
      }
      this.operatingSubscribed = false;
    }
  }

  private publishState(state: HoldingHandState): void {
    const prevSide = AppStorage.get<string>('holdingHandSide');
    AppStorage.setOrCreate('holdingHandSide', state.side);
    AppStorage.setOrCreate('holdingHandStatusText', state.statusText);
    if (prevSide !== state.side) {
      FeedbackLogService.recordOperation('MOTION', `智感握姿切换: ${state.statusText} (${state.side})`);
    }
  }
}

export const holdingHandService = new HoldingHandServiceImpl();
