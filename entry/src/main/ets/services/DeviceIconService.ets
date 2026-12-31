/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { common } from '@kit.AbilityKit';
import { XiaomiHttpClient } from '../network/XiaomiHttpClient';
import { JsonCache } from '../storage/JsonCache';
import { Logger } from '../utils/Logger';

const MIJIA_SPEC_BASE_URL = 'https://home.miot-spec.com/spec/';
const ICON_CACHE_PREFIX = 'device_icon_url_v1_';
const ICON_MISS_SENTINEL = '__none__';
const MISS_CACHE_PREFIX = '__none__:';
/** 明确无图标（200 无图 / 404）的磁盘缓存 TTL：24 小时后允许重查 */
const MISS_TTL_MS = 24 * 60 * 60 * 1000;
/** 临时网络失败的内存退避时长：5 分钟，不落盘，避免永久拉黑 */
const TRANSIENT_RETRY_COOLDOWN_MS = 5 * 60 * 1000;

export class DeviceIconService {
  private readonly memoryCache: Map<string, string> = new Map();
  private readonly transientFailAt: Map<string, number> = new Map();
  private readonly inFlight: Map<string, Promise<string>> = new Map();

  getCachedIconUrl(model: string, context: common.UIAbilityContext): string {
    const key = model.trim();
    if (key.length === 0) {
      return '';
    }
    const mem = this.memoryCache.get(key);
    if (mem !== undefined) {
      return this.isMissValue(mem) ? '' : mem;
    }
    const cache = new JsonCache(context);
    const stored = cache.get(`${ICON_CACHE_PREFIX}${key}`);
    if (stored.length > 0 && !this.isExpiredMiss(stored)) {
      this.memoryCache.set(key, stored);
      return this.isMissValue(stored) ? '' : stored;
    }
    return '';
  }

  hasCacheEntry(model: string, context: common.UIAbilityContext): boolean {
    const key = model.trim();
    if (key.length === 0) {
      return true;
    }
    const failTs = this.transientFailAt.get(key);
    if (failTs !== undefined && Date.now() - failTs < TRANSIENT_RETRY_COOLDOWN_MS) {
      return true;
    }
    const mem = this.memoryCache.get(key);
    if (mem !== undefined) {
      if (!this.isExpiredMiss(mem)) {
        return true;
      }
      this.memoryCache.delete(key);
    }
    const cache = new JsonCache(context);
    const stored = cache.get(`${ICON_CACHE_PREFIX}${key}`);
    if (stored.length > 0) {
      if (this.isExpiredMiss(stored)) {
        cache.delete(`${ICON_CACHE_PREFIX}${key}`);
        return false;
      }
      this.memoryCache.set(key, stored);
      return true;
    }
    return false;
  }

  async resolveIconUrl(model: string, context: common.UIAbilityContext): Promise<string> {
    const key = model.trim();
    if (key.length === 0) {
      return '';
    }
    if (this.hasCacheEntry(key, context)) {
      return this.getCachedIconUrl(key, context);
    }
    const pending = this.inFlight.get(key);
    if (pending !== undefined) {
      return pending;
    }
    const task = this.fetchAndCache(key, context);
    this.inFlight.set(key, task);
    try {
      return await task;
    } finally {
      this.inFlight.delete(key);
    }
  }

  private async fetchAndCache(model: string, context: common.UIAbilityContext): Promise<string> {
    try {
      const encoded = encodeURIComponent(model);
      const response = await XiaomiHttpClient.get(`${MIJIA_SPEC_BASE_URL}${encoded}`);
      if (response.status === 200) {
        const iconUrl = extractProductIconUrl(response.body);
        if (iconUrl.length > 0) {
          this.transientFailAt.delete(model);
          this.memoryCache.set(model, iconUrl);
          new JsonCache(context).set(`${ICON_CACHE_PREFIX}${model}`, iconUrl);
          return iconUrl;
        }
        // 页面存在但无图标：写入带时间戳的负缓存（24h 后可重试）
        const missEntry = `${MISS_CACHE_PREFIX}${Date.now()}`;
        this.memoryCache.set(model, missEntry);
        new JsonCache(context).set(`${ICON_CACHE_PREFIX}${model}`, missEntry);
        return '';
      }
      if (response.status === 404) {
        const missEntry = `${MISS_CACHE_PREFIX}${Date.now()}`;
        this.memoryCache.set(model, missEntry);
        new JsonCache(context).set(`${ICON_CACHE_PREFIX}${model}`, missEntry);
        return '';
      }
      // 非 200/404（如 429/502/超时）：仅做短时内存退避，不写磁盘永久拉黑
      this.transientFailAt.set(model, Date.now());
      return '';
    } catch (_err) {
      this.transientFailAt.set(model, Date.now());
      Logger.warn('resolve device icon failed model=%{public}s', model);
      return '';
    }
  }

  private isMissValue(value: string): boolean {
    return value === ICON_MISS_SENTINEL || value.startsWith(MISS_CACHE_PREFIX);
  }

  private isExpiredMiss(value: string): boolean {
    return isIconMissExpired(value, Date.now());
  }
}

export function isIconMissExpired(value: string, nowMs: number = Date.now()): boolean {
  if (value === ICON_MISS_SENTINEL) {
    // 兼容旧版永久 __none__ 标记：视为过期，给一次重新拉取机会
    return true;
  }
  if (!value.startsWith(MISS_CACHE_PREFIX)) {
    return false;
  }
  const ts = Number(value.slice(MISS_CACHE_PREFIX.length));
  if (!Number.isFinite(ts) || ts <= 0) {
    return true;
  }
  return nowMs - ts >= MISS_TTL_MS;
}

export function extractProductIconUrl(html: string): string {
  const pattern = /<script data-page="app" type="application\/json">([\s\S]*?)<\/script>/;
  const match = pattern.exec(html);
  if (match === null) {
    return '';
  }
  try {
    const parsed = JSON.parse(match[1].trim()) as Record<string, Object>;
    const props = parsed['props'] as Record<string, Object> | undefined;
    if (props === undefined || props === null) {
      return '';
    }
    const product = props['product'] as Record<string, Object> | undefined;
    if (product === undefined || product === null) {
      return '';
    }
    const icon = product['icon'];
    if (typeof icon === 'string' && (icon.startsWith('https://') || icon.startsWith('http://'))) {
      return icon;
    }
    return '';
  } catch (_err) {
    return '';
  }
}

export const deviceIconService = new DeviceIconService();
