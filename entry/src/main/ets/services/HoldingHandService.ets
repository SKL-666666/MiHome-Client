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
  /** 握姿切换去抖：同一侧持续稳定超过该时长才翻转布局，避免传感器瞬时抖动造成卡片按钮/贴图左右闪烁 */
  private readonly sideSwitchDelayMs: number = 400;
  private pendingSide: HoldingHandSide | null = null;
  private pendingSideText: string = '';
  private pendingSideTimer: number = -1;

  private readonly onHoldingChanged = (status: motion.HoldingHandStatus): void => {
    const raw = status as number;
    // 仅「明确左手握持 / 明确右手握持」参与布局翻转；双手、平放、未识别一律保持当前侧
    if (raw === 1) {
      this.requestSide('left', '左手握持');
    } else if (raw === 2) {
      this.requestSide('right', '右手握持');
    } else if (raw === 3) {
      this.updateStatusText('双手握持');
    } else if (raw === 0) {
      this.updateStatusText('平放 / 未握持');
    } else {
      this.updateStatusText('自动识别中');
    }
  };

  private readonly onOperatingChanged = (status: motion.OperatingHandStatus): void => {
    // 已启用 API 20+ 握姿事件时不再用操作手事件覆盖，避免两路事件互相冲突导致左右来回跳
    if (this.holdingSubscribed) {
      return;
    }
    const raw = status as number;
    if (raw === 1) {
      this.requestSide('left', '左手操作');
    } else if (raw === 2) {
      this.requestSide('right', '右手操作');
    } else {
      this.updateStatusText('自动识别中');
    }
  };

  private requestSide(side: HoldingHandSide, text: string): void {
    const currentSide = AppStorage.get<string>('holdingHandSide') ?? 'right';
    if (side === currentSide) {
      this.cancelPendingSide();
      this.updateStatusText(text);
      return;
    }
    if (this.pendingSide === side) {
      // 同一侧重复到达：继续等待定时器，不要重置计时
      return;
    }
    this.cancelPendingSide();
    this.pendingSide = side;
    this.pendingSideText = text;
    this.pendingSideTimer = setTimeout(() => {
      const targetSide = this.pendingSide;
      const targetText = this.pendingSideText;
      this.pendingSide = null;
      this.pendingSideTimer = -1;
      if (targetSide !== null) {
        this.publishState({ side: targetSide, statusText: targetText });
      }
    }, this.sideSwitchDelayMs);
  }

  private cancelPendingSide(): void {
    if (this.pendingSideTimer !== -1) {
      clearTimeout(this.pendingSideTimer);
      this.pendingSideTimer = -1;
    }
    this.pendingSide = null;
  }

  private updateStatusText(text: string): void {
    if ((AppStorage.get<string>('holdingHandStatusText') ?? '') !== text) {
      AppStorage.setOrCreate('holdingHandStatusText', text);
    }
  }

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
      const recentState = resolveOperatingHandState(recent as number);
      if (recentState.side !== (AppStorage.get<string>('holdingHandSide') ?? 'right')) {
        this.requestSide(recentState.side, recentState.statusText);
      }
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
    this.cancelPendingSide();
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
