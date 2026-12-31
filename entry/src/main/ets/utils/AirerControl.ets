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

import { PropertyControlDescriptor } from '../components/CapabilityRenderer';

export function airerTextHasWord(text: string, word: string): boolean {
  const lower = text.toLowerCase();
  if (/^[a-z]+$/.test(word)) {
    return new RegExp('(^|[^a-z])' + word + '([^a-z]|$)').test(lower);
  }
  return lower.includes(word.toLowerCase());
}

/** 将状态/电机选项文案归类为上升、下降或停止，不依赖具体品牌与语言。 */
export function airerMotionKindFromLabel(text: string): string {
  const lower = text.toLowerCase();
  if (lower.includes('上升') || lower.includes('升高') || lower.includes('升起') || lower.includes('rising') ||
    airerTextHasWord(lower, 'up')) return 'up';
  if (lower.includes('下降') || lower.includes('降低') || lower.includes('descending') ||
    airerTextHasWord(lower, 'down')) return 'down';
  if (lower.includes('暂停') || lower.includes('停止') || lower.includes('stop') ||
    lower.includes('pause') || lower.includes('上限') || lower.includes('下限') || lower.includes('limit')) return 'pause';
  return '';
}

export function airerMotorMatchScore(option: string, keyword: string): number {
  const lower = option.toLowerCase().trim();
  const key = keyword.toLowerCase();
  let score = 0;
  if (lower === key) {
    score = 100;
  } else if (airerTextHasWord(lower, key)) {
    score = 50;
  } else {
    return 0;
  }
  // “Up While Set Limit / Down While Set Limit”是带限位的变体，不能当成普通升降指令。
  if (lower.includes('limit') || lower.includes('while') || lower.includes('上限') ||
    lower.includes('下限') || lower.includes('限位') || lower.includes('设限')) {
    score -= 70;
  }
  return score;
}

export function airerMotorValue(control: PropertyControlDescriptor, kind: string): Object | undefined {
  const keywords: string[] = kind === 'up' ? ['上升', '升高', 'up'] :
    (kind === 'pause' ? ['暂停', '停止', 'pause', 'stop'] : ['下降', '降低', 'down']);
  let bestIndex = -1;
  let bestScore = -9999;
  for (let i = 0; i < control.options.length; i++) {
    let score = -9999;
    for (let j = 0; j < keywords.length; j++) {
      const candidate = airerMotorMatchScore(control.options[i], keywords[j]);
      if (candidate > score) score = candidate;
    }
    if (score > bestScore) {
      bestScore = score;
      bestIndex = i;
    }
  }
  if (bestIndex < 0 || bestScore <= -9999) return undefined;
  return control.optionValues[bestIndex];
}
