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

export enum BackgroundCapability {
  NOTIFICATION = 'notification',
  WORK_SCHEDULER = 'work_scheduler',
  CONTINUOUS_TASK = 'continuous_task',
  EVENT_RECEIVE = 'event_receive'
}

export class BackgroundCapabilityService {
  static getAllowedCapabilities(): BackgroundCapability[] {
    return [
      BackgroundCapability.NOTIFICATION
    ];
  }

  static isAllowed(capability: BackgroundCapability): boolean {
    return BackgroundCapabilityService.getAllowedCapabilities().indexOf(capability) >= 0;
  }
}
