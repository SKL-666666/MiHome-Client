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

import { asBoolean, asNumber, asString } from './XiaomiAuthInfo';

export interface MIoTSpecValueRange {
  min: number;
  max: number;
  step: number;
}

export interface MIoTSpecValueItem {
  name: string;
  value: Object;
  description: string;
}

export interface MIoTSpecProperty {
  iid: number;
  type: string;
  name: string;
  description: string;
  format: string;
  access: string[];
  readable: boolean;
  writable: boolean;
  notifiable: boolean;
  unit: string;
  valueRange: MIoTSpecValueRange | null;
  valueList: MIoTSpecValueItem[];
  precision: number;
  expr: string;
  proprietary: boolean;
  needFilter: boolean;
}

export interface MIoTSpecEvent {
  iid: number;
  type: string;
  name: string;
  description: string;
  argumentPiids: number[];
  proprietary: boolean;
  needFilter: boolean;
}

export interface MIoTSpecAction {
  iid: number;
  type: string;
  name: string;
  description: string;
  inPiids: number[];
  outPiids: number[];
  proprietary: boolean;
  needFilter: boolean;
}

export interface MIoTSpecService {
  iid: number;
  type: string;
  name: string;
  description: string;
  properties: MIoTSpecProperty[];
  events: MIoTSpecEvent[];
  actions: MIoTSpecAction[];
  proprietary: boolean;
  needFilter: boolean;
}

export interface MIoTSpecInstance {
  urn: string;
  name: string;
  description: string;
  services: MIoTSpecService[];
}

export function parseMIoTSpecInstance(raw: Record<string, Object>, labels?: Record<string, Object>): MIoTSpecInstance {
  const urn = asString(raw['type'] ?? raw['urn']);
  if (urn.length === 0) {
    throw new Error('missing miot instance type');
  }
  const instance: MIoTSpecInstance = {
    urn: urn,
    name: specTypeName(urn),
    description: asString(raw['description']),
    services: []
  };
  const services = raw['services'];
  if (!(services instanceof Array)) {
    return instance;
  }
  for (let i = 0; i < services.length; i++) {
    const service = parseMIoTSpecService(services[i] as Record<string, Object>);
    if (service.iid <= 0 || service.type.length === 0) {
      continue;
    }
    if (labels !== undefined) {
      localizeService(service, labels);
    }
    instance.services.push(service);
  }
  return instance;
}

function localeKey(kind: string, iid: number): string {
  return kind + ':' + String(iid).padStart(3, '0');
}

function localizeService(service: MIoTSpecService, labels: Record<string, Object>): void {
  const key = localeKey('service', service.iid);
  service.description = asString(labels[key]).trim() || service.description;
  for (const prop of service.properties) {
    const propKey = key + localeKey(':property', prop.iid);
    prop.description = asString(labels[propKey]).trim() || prop.description;
    // 词条按列表下标编号，设备实际取值可以从 1 开始或不连续。
    for (let i = 0; i < prop.valueList.length; i++) {
      const item = prop.valueList[i];
      item.description = asString(labels[propKey + localeKey(':valuelist', i)]).trim() || item.description;
    }
  }
  for (const action of service.actions) {
    action.description = asString(labels[key + localeKey(':action', action.iid)]).trim() || action.description;
  }
}

export function parseMijiaSpecPageJson(raw: Record<string, Object>): MIoTSpecInstance {
  const props = raw['props'] as Record<string, Object>;
  const product = props['product'] as Record<string, Object>;
  const spec = props['spec'] as Record<string, Object> | undefined;
  const tree = props['tree'] as Record<string, Object>;
  const locales = props['i18n'] as Record<string, Object> | undefined;
  const instance: Record<string, Object> = {};
  instance['type'] = asString(spec?.['urn']) || 'urn:miot-spec-v2:device:' + asString(product['model']);
  instance['description'] = asString(product['name']);
  instance['services'] = tree['services'];
  return parseMIoTSpecInstance(instance, locales?.['zh_cn'] as Record<string, Object> | undefined);
}

export function parseMIoTSpecService(raw: Record<string, Object>): MIoTSpecService {
  const serviceType = asString(raw['type']);
  const service: MIoTSpecService = {
    iid: asNumber(raw['iid']),
    type: serviceType,
    name: specTypeName(serviceType),
    description: asString(raw['description']),
    properties: [],
    events: [],
    actions: [],
    proprietary: asBoolean(raw['proprietary']),
    needFilter: asBoolean(raw['need_filter'] ?? raw['needFilter'])
  };
  const properties = raw['properties'];
  if (properties instanceof Array) {
    for (let i = 0; i < properties.length; i++) {
      const prop = parseMIoTSpecProperty(properties[i] as Record<string, Object>);
      if (prop.iid > 0) {
        service.properties.push(prop);
      }
    }
  }
  const events = raw['events'];
  if (events instanceof Array) {
    for (let i = 0; i < events.length; i++) {
      const event = parseMIoTSpecEvent(events[i] as Record<string, Object>);
      if (event.iid > 0) {
        service.events.push(event);
      }
    }
  }
  const actions = raw['actions'];
  if (actions instanceof Array) {
    for (let i = 0; i < actions.length; i++) {
      const action = parseMIoTSpecAction(actions[i] as Record<string, Object>);
      if (action.iid > 0) {
        service.actions.push(action);
      }
    }
  }
  return service;
}

export function parseMIoTSpecProperty(raw: Record<string, Object>): MIoTSpecProperty {
  const propertyType = asString(raw['type']);
  const access = parseStringList(raw['access']);
  const valueList = parseValueList(raw['value-list'] ?? raw['valueList'], !access.includes('write'));
  const valueRange = parseValueRange(raw['value-range'] ?? raw['valueRange']);
  const format = normalizeFormat(asString(raw['format']));
  return {
    iid: asNumber(raw['iid']),
    type: propertyType,
    name: specTypeName(propertyType),
    description: asString(raw['description']),
    format: format,
    access: access,
    readable: access.indexOf('read') >= 0,
    writable: access.indexOf('write') >= 0,
    notifiable: access.indexOf('notify') >= 0,
    unit: normalizeUnit(asString(raw['unit'])),
    valueRange: valueRange,
    valueList: valueList,
    precision: asNumber(raw['precision']),
    expr: asString(raw['expr']),
    proprietary: asBoolean(raw['proprietary']),
    needFilter: asBoolean(raw['need_filter'] ?? raw['needFilter'])
  };
}

export function parseMIoTSpecEvent(raw: Record<string, Object>): MIoTSpecEvent {
  const eventType = asString(raw['type']);
  return {
    iid: asNumber(raw['iid']),
    type: eventType,
    name: specTypeName(eventType),
    description: asString(raw['description']),
    argumentPiids: parseNumberList(raw['arguments'] ?? raw['argumentPiids']),
    proprietary: asBoolean(raw['proprietary']),
    needFilter: asBoolean(raw['need_filter'] ?? raw['needFilter'])
  };
}

export function parseMIoTSpecAction(raw: Record<string, Object>): MIoTSpecAction {
  const actionType = asString(raw['type']);
  return {
    iid: asNumber(raw['iid']),
    type: actionType,
    name: specTypeName(actionType),
    description: asString(raw['description']),
    inPiids: parseNumberList(raw['in'] ?? raw['inPiids']),
    outPiids: parseNumberList(raw['out'] ?? raw['outPiids']),
    proprietary: asBoolean(raw['proprietary']),
    needFilter: asBoolean(raw['need_filter'] ?? raw['needFilter'])
  };
}

export function normalizeFormat(format: string): string {
  const value = format.toLowerCase();
  if (value === 'str') {
    return 'string';
  }
  if (value === 'string' || value === 'bool' || value === 'float' || value === 'int') {
    return value;
  }
  return 'int';
}

export function normalizeUnit(unit: string): string {
  if (unit.length === 0 || unit === 'none') {
    return '';
  }
  return unit;
}

function parseStringList(value: Object | undefined): string[] {
  if (!(value instanceof Array)) {
    return [];
  }
  const result: string[] = [];
  for (let i = 0; i < value.length; i++) {
    result.push(String(value[i]));
  }
  return result;
}

function parseNumberList(value: Object | undefined): number[] {
  if (!(value instanceof Array)) {
    return [];
  }
  const result: number[] = [];
  for (let i = 0; i < value.length; i++) {
    const number = Number(value[i]);
    if (!Number.isNaN(number)) {
      result.push(number);
    }
  }
  return result;
}

function parseValueRange(value: Object | undefined): MIoTSpecValueRange | null {
  if (value === undefined || value === null) {
    return null;
  }
  const range = value as Record<string, Object>;
  const min = Number(value instanceof Array ? value[0] : range['min']);
  const max = Number(value instanceof Array ? value[1] : range['max']);
  const step = Number(value instanceof Array ? value[2] : range['step']);
  if (!Number.isFinite(min) || !Number.isFinite(max) || !Number.isFinite(step) || max <= min || step <= 0) {
    return null;
  }
  return { min: min, max: max, step: step };
}

function parseValueList(value: Object | undefined, readOnly: boolean): MIoTSpecValueItem[] {
  if (!(value instanceof Array)) {
    return [];
  }
  const result: MIoTSpecValueItem[] = [];
  for (let i = 0; i < value.length; i++) {
    const item = value[i] as Record<string, Object>;
    const itemValue = item['value'];
    if (itemValue === undefined) {
      continue;
    }
    // 部分只读状态共用英文描述，中文备注能区分休眠、待机等状态。
    const description = asString(item['description']);
    const comment = asString(item['comment']).trim();
    const useComment = readOnly && !/[\u4e00-\u9fff]/.test(description) &&
      /[\u4e00-\u9fff]/.test(comment) && comment.length <= 20 && !comment.includes('\n');
    result.push({
      name: asString(item['name']),
      value: itemValue,
      description: useComment ? comment : description
    });
  }
  return result;
}

function specTypeName(value: string): string {
  const parts = value.split(':');
  return parts[0] === 'urn' && parts.length >= 4 ? parts[3] : parts[parts.length - 1];
}
