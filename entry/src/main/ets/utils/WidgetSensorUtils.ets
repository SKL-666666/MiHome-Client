/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { MIoTSpecInstance } from '../models/MIotSpecModels';
import { XiaomiDevice, ALL_HOMES_ID } from '../models/XiaomiHomeModels';
import { InfoSpecProperty } from '../models/HomePageModels';
import { celsiusToFahrenheit, isCelsiusUnit } from './TemperatureDisplay';

export function widgetDevices(devices: XiaomiDevice[], homeId: string, hidden: string[]): XiaomiDevice[] {
  const removed = new Set<string>(hidden);
  return devices.filter((device: XiaomiDevice) =>
    !removed.has(device.did) && (homeId === ALL_HOMES_ID || device.homeId === homeId));
}

export function visiblePins(pins: string[], devices: XiaomiDevice[]): string[] {
  const available = new Set<string>(devices.map((device: XiaomiDevice) => device.did));
  return Array.from(new Set<string>(pins.filter((did: string) => available.has(did)))).slice(0, 2);
}

export function widgetDeviceOrder(pinned: string[], compactDid: string, isCompact: boolean): string[] {
  if (!isCompact || !compactDid) return pinned;
  return [compactDid, ...pinned.filter((did: string) => did !== compactDid)];
}

// M100 的 2.4 是实测水温，9.4 和 9.5 是提醒阈值。
export function widgetWaterTemperature(model: string): InfoSpecProperty | null {
  if (model !== 'hfjh.fishbowl.m100') return null;
  return { siid: 2, piid: 4, unit: 'celsius' };
}

export interface StoredSensorProp {
  tempSiid?: number;
  tempPiid?: number;
  tempUnit?: string;
  humSiid?: number;
  humPiid?: number;
  humUnit?: string;
}

export interface StoredSensorReading {
  tempValue?: number;
  tempUnit?: string;
  humValue?: number;
  humUnit?: string;
  tempUpdatedAt?: number;
  humUpdatedAt?: number;
}

const SENSOR_TTL_MS = 60 * 60 * 1000;

function fresh(at: number | undefined, now: number): boolean {
  return typeof at === 'number' && at <= now && now - at < SENSOR_TTL_MS;
}

export function mergeSensorReading(prev: StoredSensorReading | undefined, incoming: StoredSensorReading): StoredSensorReading {
  const temp = incoming.tempValue !== undefined && (incoming.tempUpdatedAt ?? 0) >= (prev?.tempUpdatedAt ?? 0);
  const hum = incoming.humValue !== undefined && (incoming.humUpdatedAt ?? 0) >= (prev?.humUpdatedAt ?? 0);
  return {
    tempValue: temp ? incoming.tempValue : prev?.tempValue,
    tempUnit: temp ? incoming.tempUnit : prev?.tempUnit,
    tempUpdatedAt: temp ? incoming.tempUpdatedAt : prev?.tempUpdatedAt,
    humValue: hum ? incoming.humValue : prev?.humValue,
    humUnit: hum ? incoming.humUnit : prev?.humUnit,
    humUpdatedAt: hum ? incoming.humUpdatedAt : prev?.humUpdatedAt
  };
}

/** 将 MIoT 返回的属性值安全解析为有限数字，避免 null / '' / boolean 被 Number() 转成 0 */
export function parseFiniteSensorNumber(raw: Object | undefined | null): number | undefined {
  if (raw === undefined || raw === null) {
    return undefined;
  }
  if (typeof raw === 'boolean') {
    return undefined;
  }
  if (typeof raw === 'number') {
    return Number.isFinite(raw) ? raw : undefined;
  }
  if (typeof raw === 'string') {
    const trimmed = raw.trim();
    if (trimmed.length === 0) {
      return undefined;
    }
    const parsed = Number(trimmed);
    return Number.isFinite(parsed) ? parsed : undefined;
  }
  return undefined;
}

function normalizeSensorUnit(unit: string, isTemperature: boolean): string {
  const key = unit.trim().toLowerCase();
  if (key.length === 0) {
    return isTemperature ? '°C' : '%';
  }
  if (isCelsiusUnit(key) || key === '摄氏度') {
    return '°C';
  }
  if (key === 'fahrenheit' || key === '°f' || key === 'f' ||
    key === 'degree fahrenheit' || key === 'degrees fahrenheit') {
    return '°F';
  }
  if (key === '百分比' || key === 'percentage' || key === 'percent' || key === '%') {
    return '%';
  }
  return unit.trim();
}

export function formatWidgetSensorValue(
  value: number,
  unit: string,
  useFahrenheit: boolean,
  isTemperature: boolean
): string {
  if (!Number.isFinite(value)) {
    return '';
  }
  let displayValue = value;
  let displayUnit = unit;
  if (isTemperature && useFahrenheit && normalizeSensorUnit(unit, true) === '°C') {
    displayValue = celsiusToFahrenheit(value);
    displayUnit = 'fahrenheit';
  }
  const rounded = Math.round(displayValue * 10) / 10;
  const numText = Number.isInteger(rounded) ? String(rounded) : rounded.toFixed(1);
  return `${numText}${normalizeSensorUnit(displayUnit, isTemperature)}`;
}

export interface WidgetReadout {
  temperature: string;
  humidity: string;
  updated: string;
}

function readingTime(timestamp: number): string {
  const date = new Date(timestamp);
  return String(date.getHours()).padStart(2, '0') + ':' + String(date.getMinutes()).padStart(2, '0');
}

export function widgetReadout(reading: StoredSensorReading | undefined, useFahrenheit: boolean,
  now: number = Date.now()): WidgetReadout {
  const temperature = reading && fresh(reading.tempUpdatedAt, now) && typeof reading.tempValue === 'number'
    ? formatWidgetSensorValue(reading.tempValue, reading.tempUnit ?? '', useFahrenheit, true) : '';
  const humidity = reading && fresh(reading.humUpdatedAt, now) && typeof reading.humValue === 'number'
    ? formatWidgetSensorValue(reading.humValue, reading.humUnit ?? '', useFahrenheit, false) : '';
  const tempTime = temperature ? readingTime(reading?.tempUpdatedAt ?? 0) : '';
  const humTime = humidity ? readingTime(reading?.humUpdatedAt ?? 0) : '';
  const updated = tempTime && humTime && tempTime !== humTime ? tempTime + ' / ' + humTime : tempTime || humTime;
  return { temperature, humidity, updated };
}

export function formatWidgetSensorSummary(
  reading: StoredSensorReading | undefined,
  useFahrenheit: boolean,
  now: number = Date.now()
): string {
  const value = widgetReadout(reading, useFahrenheit, now);
  return [value.temperature, value.humidity].filter((part: string) => part.length > 0).join(' · ');
}

export function resolveWidgetDeviceSub(
  online: boolean,
  roomName: string,
  powerOn: boolean | undefined,
  sensorSummary: string
): string {
  if (!online) {
    return roomName.length > 0 ? `离线 · ${roomName}` : '离线';
  }
  if (powerOn !== undefined) {
    const stateText = powerOn ? '已开启' : '已关闭';
    if (sensorSummary.length > 0) {
      return `${stateText} · ${sensorSummary}`;
    }
    return roomName.length > 0 ? `${stateText} · ${roomName}` : stateText;
  }
  if (sensorSummary.length > 0) {
    return sensorSummary;
  }
  return roomName.length > 0 ? roomName : '在线';
}

// 只匹配实测值，避免把目标温度、阈值、色温或电机温度当成室温。
export function findInfoProperty(spec: MIoTSpecInstance, names: string[], environmentOnly: boolean = false): InfoSpecProperty | null {
  let fallback: InfoSpecProperty | null = null;
  for (const service of spec.services) {
    const environment = service.name === 'environment';
    if (environmentOnly && !environment) continue;
    for (const prop of service.properties) {
      if (!prop.readable || prop.writable || prop.valueList.length || !['int', 'float'].includes(prop.format)) continue;
      const name = prop.name.toLowerCase().replace(/[_. -]/g, '');
      const label = prop.description.toLowerCase().replace(/[_. -]/g, '');
      if (!names.includes(name) && !names.includes(label)) continue;
      if (/target|threshold|limit|setting|offset|colour|color|目标|设定|阈值|色温/.test(name + label)) continue;
      if (names[0] === 'temperature' && !['°C', '°F'].includes(normalizeSensorUnit(prop.unit, true))) continue;
      if (names[0] === 'humidity' && normalizeSensorUnit(prop.unit, false) !== '%') continue;
      const target: InfoSpecProperty = { siid: service.iid, piid: prop.iid, unit: prop.unit };
      if (environment) return target;
      if (!fallback) fallback = target;
    }
  }
  return fallback;
}

export function isEnvironmentSensorDevice(device: XiaomiDevice): boolean {
  const text = `${device.model} ${device.name}`.toLowerCase();
  return text.includes('sensor') || text.includes('thermometer') || text.includes('hygro') ||
    text.includes('miaomiaoce') || text.includes('温湿度') || text.includes('温度计') ||
    text.includes('湿度计') || text.includes('airpurifier') || text.includes('air_purifier') ||
    text.includes('净化');
}

interface WidgetTargets {
  temperature: InfoSpecProperty | null;
  humidity: InfoSpecProperty | null;
}

export function widgetSensorTargets(model: string, spec: MIoTSpecInstance, probe: boolean): WidgetTargets {
  const water = widgetWaterTemperature(model);
  if (water) return { temperature: water, humidity: null };
  return {
    temperature: findInfoProperty(spec, ['temperature', 'currenttemperature', 'ambienttemperature', 'roomtemperature',
      'indoortemperature', 'environmenttemperature', 'airtemperature', '温度', '当前温度', '室温', '环境温度', '室内温度'], !probe),
    humidity: findInfoProperty(spec, ['humidity', 'relativehumidity', 'currenthumidity', 'ambienthumidity',
      'roomhumidity', 'indoorhumidity', 'environmenthumidity', 'airhumidity', '湿度', '相对湿度', '当前湿度', '环境湿度', '室内湿度'], !probe)
  };
}
