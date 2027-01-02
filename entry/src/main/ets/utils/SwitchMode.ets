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

import {
  buildServiceControls,
  CapabilityControlType,
  PropertyControlDescriptor,
  resolveServiceDisplayNames
} from '../components/CapabilityRenderer';
import { MIoTSpecAction, MIoTSpecInstance, MIoTSpecService } from '../models/MIotSpecModels';
import { DeviceController } from '../controllers/DeviceController';

/**
 * 某些开关的每个按键服务自带 mode 属性：转为无线开关后继电器不再参与控制，
 * 此时应按该服务的单击/切换动作下发，而不是继续写 on 属性。
 */
export interface WirelessSwitchPlan {
  powerSiid: number;
  powerPiid: number;
  modeSiid: number;
  modePiid: number;
  wirelessValues: Object[];
  actionSiid: number;
  actionAiid: number;
}

export function isWirelessOnlyModeLabel(text: string): boolean {
  const normalized = text.toLowerCase().replace(/\s+/g, '');
  const wireless = normalized.includes('无线') || normalized.includes('wireless');
  const wired = normalized.includes('有线') || normalized.includes('wired');
  return wireless && !wired;
}

function findModeControl(controls: PropertyControlDescriptor[]): PropertyControlDescriptor | null {
  for (let i = 0; i < controls.length; i++) {
    const control = controls[i];
    if (!control.label.includes('模式') && !control.label.toLowerCase().includes('mode')) continue;
    for (let j = 0; j < control.options.length; j++) {
      if (isWirelessOnlyModeLabel(control.options[j])) {
        return control;
      }
    }
  }
  return null;
}

function wirelessActionScore(action: MIoTSpecAction): number {
  if (action.inPiids.length > 0) return 0;
  const text = `${action.name} ${action.type}`.toLowerCase();
  if (text.includes('double') || text.includes('long-press') || text.includes('long_press')) return 0;
  if (text.includes('single-click') || text.includes('single_click') || text.includes('singleclick')) return 100;
  if (text.includes('click') || text.includes('press') || text.includes('tap')) return 80;
  if (text.includes('toggle')) return 90;
  return 0;
}

function findWirelessClickAction(service: MIoTSpecService): MIoTSpecAction | null {
  let best: MIoTSpecAction | null = null;
  let bestScore = 0;
  for (let i = 0; i < service.actions.length; i++) {
    const action = service.actions[i];
    const score = wirelessActionScore(action);
    if (score > bestScore) {
      best = action;
      bestScore = score;
    }
  }
  return best;
}

/** 从 MIoT 规格中为所有带“有线/无线”模式属性的开关按键建立通用计划。 */
export function switchModePlans(spec: MIoTSpecInstance): WirelessSwitchPlan[] {
  const plans: WirelessSwitchPlan[] = [];
  const names = resolveServiceDisplayNames(spec.services);
  for (let i = 0; i < spec.services.length; i++) {
    const service = spec.services[i];
    const controls = buildServiceControls(service, names);
    const mode = findModeControl(controls);
    if (mode === null) continue;
    const wirelessValues: Object[] = [];
    for (let j = 0; j < mode.options.length; j++) {
      if (isWirelessOnlyModeLabel(mode.options[j])) {
        wirelessValues.push(mode.optionValues[j]);
      }
    }
    if (wirelessValues.length === 0) continue;
    const action = findWirelessClickAction(service);
    for (let k = 0; k < controls.length; k++) {
      const power = controls[k];
      if (power.type !== CapabilityControlType.TOGGLE || !power.isPower) continue;
      plans.push({
        powerSiid: power.siid,
        powerPiid: power.piid,
        modeSiid: mode.siid,
        modePiid: mode.piid,
        wirelessValues: wirelessValues,
        actionSiid: action === null ? -1 : service.iid,
        actionAiid: action === null ? -1 : action.iid
      });
    }
  }
  return plans;
}

export function wirelessPlanForPower(plans: WirelessSwitchPlan[], siid: number, piid: number): WirelessSwitchPlan | null {
  for (let i = 0; i < plans.length; i++) {
    if (plans[i].powerSiid === siid && plans[i].powerPiid === piid) {
      return plans[i];
    }
  }
  return null;
}

export function isWirelessModeValue(plan: WirelessSwitchPlan, value: Object | undefined): boolean {
  if (value === undefined || value === null) return false;
  for (let i = 0; i < plan.wirelessValues.length; i++) {
    if (String(plan.wirelessValues[i]) === String(value)) return true;
  }
  return false;
}

export function switchModeCacheKey(did: string, siid: number, piid: number): string {
  return `${did}#${siid}.${piid}`;
}

export async function triggerWirelessClick(controller: DeviceController, did: string,
  plan: WirelessSwitchPlan): Promise<void> {
  if (plan.actionSiid < 0 || plan.actionAiid < 0) {
    throw new Error('该无线开关规格未提供可用的单击动作');
  }
      await controller.callAction(did, plan.actionSiid, plan.actionAiid, [], true);
}

/** 在读取规格之前，按设备 URN 品类或常见型号名称识别开关类设备。 */
export function isSwitchCategoryDevice(urn: string, model: string, name: string): boolean {
  const parts = urn.split(':');
  if (parts.length > 3 && parts[2] === 'device') {
    const category = parts[3];
    if (category === 'switch' || category === 'wall-switch' || category === 'switch-panel' ||
      category === 'control-panel' || category === 'smart-panel' || category === 'panel') {
      return true;
    }
  }
  const text = `${model} ${name}`.toLowerCase();
  return text.includes('switch') || text.includes('开关') || text.includes('墙壁开关');
}
