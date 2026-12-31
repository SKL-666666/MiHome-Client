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

export interface DeviceTransport {
  getProperty(did: string, siid: number, piid: number): Promise<Object | undefined>;
  getProperties(did: string, params: DevicePropertyParam[]): Promise<DevicePropertyResult[]>;
  setProperty(did: string, siid: number, piid: number, value: Object): Promise<Object | undefined>;
  callAction(did: string, siid: number, aiid: number, inList: Object[]): Promise<Record<string, Object> | undefined>;
}

export interface SelectableDeviceTransport extends DeviceTransport {
  readonly kind: string;
  isAvailable(): Promise<boolean>;
}

export interface DevicePropertyParam {
  did: string;
  siid: number;
  piid: number;
}

export interface DevicePropertyResult extends DevicePropertyParam {
  value: Object | undefined;
}
