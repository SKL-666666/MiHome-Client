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

import { hilog } from '@kit.PerformanceAnalysisKit';
import { FeedbackLogService } from '../services/FeedbackLogService';

export enum LogLevel {
  DEBUG = 3,
  INFO = 4,
  WARN = 5,
  ERROR = 6
}

const DOMAIN: number = 0x4D47;
const TAG: string = 'XiaomiHomeHarmony';

export class Logger {
  static debug(message: string, ...args: Object[]): void {
    Logger.write(LogLevel.DEBUG, message, args);
  }

  static info(message: string, ...args: Object[]): void {
    Logger.write(LogLevel.INFO, message, args);
  }

  static warn(message: string, ...args: Object[]): void {
    Logger.write(LogLevel.WARN, message, args);
  }

  static error(message: string, ...args: Object[]): void {
    Logger.write(LogLevel.ERROR, message, args);
  }

  private static write(level: LogLevel, message: string, args: Object[]): void {
    let index = 0;
    const rendered = message.replace(/%\{public\}[sdif]/g, (placeholder: string): string => {
      if (index >= args.length) return placeholder;
      const value = args[index++];
      return value instanceof Uint8Array ? '<Uint8Array>' : String(value);
    });
    const safe = FeedbackLogService.redactText(rendered);
    hilog.info(DOMAIN, TAG, '%{public}s', safe);
    FeedbackLogService.record(Logger.levelName(level), safe);
  }

  private static levelName(level: LogLevel): string {
    if (level === LogLevel.DEBUG) {
      return 'DEBUG';
    }
    if (level === LogLevel.WARN) {
      return 'WARN';
    }
    if (level === LogLevel.ERROR) {
      return 'ERROR';
    }
    return 'INFO';
  }
}
