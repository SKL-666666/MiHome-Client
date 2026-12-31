/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

export interface RoomCandidate {
  key: string;
  name: string;
  roomId: string;
  dids: string[];
}

export interface RoomChip {
  key: string;
  name: string;
  roomId: string;
  dids: string[];
  cardKeys: string[];
  count: number;
}

export interface InfoSpecProperty {
  siid: number;
  piid: number;
  unit: string;
}

export interface InfoPropertyTarget {
  did: string;
  name: string;
  roomName: string;
  siid: number;
  piid: number;
  unit: string;
}

export interface InfoMetricRange {
  min: number;
  max: number;
  count: number;
  average: number;
}

export interface InfoDeviceEntry {
  did: string;
  name: string;
  roomName: string;
  valueText: string;
}

export interface InfoMetricResult {
  range: InfoMetricRange;
  entries: InfoDeviceEntry[];
}

export interface InfoMetricCardConfig {
  title: string;
  rangeText: string;
  moreText: string;
}

export interface OverviewCardConfig {
  title: string;
  rangeText: string;
  moreText: string;
  sheetIndex: number;
  icon: Resource;
}

export interface AlertItem {
  did: string;
  deviceName: string;
  roomName: string;
  type: string;
  title: string;
  detail: string;
  level: string;
}

export interface AlertPropertyInfo {
  siid: number;
  piid: number;
  used: boolean;
}
