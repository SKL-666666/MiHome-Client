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

import { common } from '@kit.AbilityKit';
import { MIoTSpecInstance } from '../models/MIotSpecModels';
import { Logger } from '../utils/Logger';
import { XiaomiAuthError, XiaomiErrorCode } from '../models/XiaomiErrors';
import { ALL_HOMES_ID, XiaomiDevice, XiaomiHome, XiaomiHomeMember, XiaomiScene, XiaomiUser } from '../models/XiaomiHomeModels';
import { MIoTSpecParser } from '../miot/MIoTSpecParser';
import { SecureAuthStorage } from '../storage/SecureAuthStorage';
import { DeviceController } from '../controllers/DeviceController';
import { DeviceEventBus } from '../events/DeviceEventBus';
import { CloudDeviceTransport } from '../controllers/CloudDeviceTransport';
import { XiaomiHomeSnapshot } from '../models/CacheState';
import { JsonCache } from '../storage/JsonCache';
import { XiaomiHomeRepository } from '../repositories/XiaomiHomeRepository';
import { XiaomiSpecRepository } from '../repositories/XiaomiSpecRepository';
import { MijiaApiClient, MijiaAuthData, MijiaConsumableItem, MijiaMessageItem, normalizeMijiaAuth } from '../cloud/MijiaApiClient';
import { TankTimerKind, TankPlanList, TankPlan, listTankPlans, changeTankPlan } from '../cloud/TankTimer';
import { SecureMijiaAuthStorage } from '../storage/SecureMijiaAuthStorage';
import { MijiaDeviceTransport } from '../controllers/MijiaDeviceTransport';
import { MijiaSpecClient } from '../miot/MijiaSpecClient';
import { LanDeviceTransport } from '../lan/LanDeviceTransport';
import { LanDeviceSession } from '../models/LanDeviceSession';
import { WidgetSyncService } from './WidgetSyncService';
import { MiAccountProfileService } from '../cloud/MiAccountProfileService';
import { AppSettingsStore } from '../storage/AppSettingsStore';

const ACCOUNT_PROFILE_CACHE_KEY: string = 'mijia_account_profile_v1';

export async function verifySessionExpired(client: MijiaApiClient): Promise<boolean> {
  try {
    await client.getHomes();
    return false;
  } catch (err) {
    return err instanceof XiaomiAuthError && err.code === XiaomiErrorCode.AUTH_TOKEN_EXPIRED;
  }
}

export class XiaomiDataService {
  private mijiaAuth: MijiaAuthData | null = null;
  private mijiaClient: MijiaApiClient | null = null;
  private profileCache: XiaomiUser | null = null;
  private readonly specParser: MIoTSpecParser = new MIoTSpecParser();
  private readonly mijiaSpecClient: MijiaSpecClient = new MijiaSpecClient();
  private readonly eventBus: DeviceEventBus = new DeviceEventBus();
  private readonly lanTransports: Map<string, LanDeviceTransport> = new Map();
  private readonly lanSessionSignatures: Map<string, string> = new Map();
  private readonly homeMembersCache: Map<string, XiaomiHomeMember[]> = new Map();

  /** 供 P2P 视频引擎复用同一套米家云端签名请求。 */
  getMijiaClient(): MijiaApiClient {
    if (this.mijiaClient === null) {
      throw new Error('米家账号尚未登录');
    }
    return this.mijiaClient;
  }

  async ensureReady(): Promise<void> {
    if (this.mijiaClient !== null && this.mijiaAuth !== null) {
      return;
    }
    const stored = await SecureMijiaAuthStorage.load();
    if (stored === null) {
      throw new XiaomiAuthError(XiaomiErrorCode.AUTH_TOKEN_EXPIRED, 'not authenticated');
    }
    const normalized = normalizeMijiaAuth(stored);
    this.mijiaAuth = normalized;
    this.mijiaClient = new MijiaApiClient(normalized);
  }

  // 单个接口拒绝访问时，用家庭列表核对当前会话，不因断网或共享权限变化清除登录。
  async sessionExpired(): Promise<boolean> {
    const client = this.mijiaClient;
    if (!client) return this.mijiaAuth === null;
    const expired = await verifySessionExpired(client);
    return expired && this.mijiaClient === client;
  }

  async setMijiaAuth(auth: MijiaAuthData): Promise<void> {
    const normalized = normalizeMijiaAuth(auth);
    await SecureMijiaAuthStorage.save(normalized);
    this.mijiaAuth = normalized;
    this.mijiaClient = new MijiaApiClient(normalized);
    this.profileCache = null;
    this.homeMembersCache.clear();
  }

  async getMijiaAuth(): Promise<MijiaAuthData | null> {
    if (this.mijiaAuth !== null) {
      return this.mijiaAuth;
    }
    const stored = await SecureMijiaAuthStorage.load();
    return stored === null ? null : normalizeMijiaAuth(stored);
  }

  async getUserProfile(): Promise<XiaomiUser | null> {
    if (this.profileCache !== null) {
      return this.profileCache;
    }
    await this.ensureReady();
    const auth = this.mijiaAuth;
    if (auth === null) return null;
    const profile = await MiAccountProfileService.fetch(auth);
    if (profile === null) return this.loadCachedProfile(auth.userId);
    if ((profile.passToken.length > 0 && profile.passToken !== auth.passToken) ||
      (profile.cUserId.length > 0 && profile.cUserId !== auth.cUserId)) {
      if (profile.passToken.length > 0) auth.passToken = profile.passToken;
      if (profile.cUserId.length > 0) auth.cUserId = profile.cUserId;
      try {
        await SecureMijiaAuthStorage.save(auth);
      } catch (err) {
        Logger.warn('save rotated mijia auth failed, %{public}s', String(err));
      }
      this.mijiaClient?.updateAuth(auth);
    }
    if (!profile.profileReady) {
      return this.loadCachedProfile(auth.userId);
    }
    const user: XiaomiUser = {
      uid: auth.userId,
      nickname: profile.nickname,
      avatarUrl: profile.avatarUrl
    };
    if (user.nickname.length === 0 && user.avatarUrl.length === 0) {
      return this.loadCachedProfile(auth.userId);
    }
    this.profileCache = user;
    this.saveCachedProfile(user);
    return user;
  }

  private loadCachedProfile(expectedUid: string): XiaomiUser | null {
    if (expectedUid.length === 0) return null;
    try {
      const raw = AppSettingsStore.getString(ACCOUNT_PROFILE_CACHE_KEY, '');
      if (raw.length === 0) return null;
      const data = JSON.parse(raw) as Record<string, Object>;
      const uid = data['uid'] === undefined ? '' : String(data['uid']);
      if (uid !== expectedUid) return null;
      return {
        uid: uid,
        nickname: data['nickname'] === undefined ? '' : String(data['nickname']),
        avatarUrl: data['avatarUrl'] === undefined ? '' : String(data['avatarUrl'])
      };
    } catch (_err) {
      return null;
    }
  }

  private saveCachedProfile(user: XiaomiUser): void {
    try {
      AppSettingsStore.setString(ACCOUNT_PROFILE_CACHE_KEY, JSON.stringify(user));
    } catch (_err) {
    }
  }

  async isAuthenticated(): Promise<boolean> {
    if (this.mijiaAuth !== null) return true;
    // 解锁后首次读取凭据可能暂时失败，只重试本地读取。
    try {
      await this.ensureReady();
    } catch (err) {
      if (err instanceof XiaomiAuthError) return false;
      await new Promise<void>(resolve => { setTimeout(resolve, 350); });
      await this.ensureReady();
    }
    return true;
  }

  async getHomes(): Promise<XiaomiHome[]> {
    await this.ensureReady();
    return this.mijiaClient!.getHomes();
  }

  async getHomeMembers(homeId: string, homeOwner: string): Promise<XiaomiHomeMember[]> {
    await this.ensureReady();
    const cacheKey = `${homeId}:${homeOwner}`;
    const cached = this.homeMembersCache.get(cacheKey);
    if (cached !== undefined) {
      return cached;
    }
    const members = await this.mijiaClient!.getHomeMembers(homeId, homeOwner);
    this.homeMembersCache.set(cacheKey, members);
    return members;
  }

  async getDevices(homeIds?: string[]): Promise<Record<string, XiaomiDevice>> {
    await this.ensureReady();
    return this.mijiaClient!.getDevices(homeIds);
  }

  async getTankPlans(did: string, kind: TankTimerKind): Promise<TankPlanList> {
    await this.ensureReady();
    return listTankPlans(this.mijiaClient!, did, kind);
  }

  async updateTankPlan(did: string, previous: TankPlan | null, next: TankPlan | null, acknowledged: string): Promise<TankPlanList> {
    await this.ensureReady();
    return changeTankPlan(this.mijiaClient!, did, previous, next, acknowledged);
  }

  async getScenes(homeId: string): Promise<XiaomiScene[]> {
    await this.ensureReady();
    return this.mijiaClient!.getScenes(homeId);
  }

  async runScene(sceneId: string, homeId: string): Promise<Record<string, Object>> {
    await this.ensureReady();
    return this.mijiaClient!.runScene(sceneId, homeId);
  }

  async setSceneEnabled(sceneId: string, homeId: string, enable: boolean): Promise<void> {
    await this.ensureReady();
    await this.mijiaClient!.setSceneEnabled(sceneId, homeId, enable);
  }

  async getDeviceSpec(urn: string): Promise<MIoTSpecInstance> {
    await this.ensureReady();
    return this.specParser.parse(urn);
  }

  async getDeviceSpecForDevice(device: XiaomiDevice): Promise<MIoTSpecInstance> {
    await this.ensureReady();
    const urn = device.urn.trim();
    if (urn.length > 0) {
      try {
        return await this.specParser.parse(urn);
      } catch (err) {
        if (!device.model) {
          throw err instanceof Error ? err : new Error('获取设备规格失败');
        }
      }
    }
    if (!device.model) {
      throw new Error('缺少设备型号，无法获取控制功能');
    }
    const spec = await this.mijiaSpecClient.getByModel(device.model);
    // 仅接受相同版本，避免把其他固件的属性编号用于当前设备。
    if (!spec.services.length || (urn && spec.urn !== urn)) {
      throw new Error('未找到匹配的设备规格');
    }
    return spec;
  }

  async getDeviceSpecForDeviceCached(device: XiaomiDevice, context: common.Context): Promise<MIoTSpecInstance> {
    await this.ensureReady();
    const repository = new XiaomiSpecRepository(this.specParser, new JsonCache(context));
    const key = device.urn.trim() || 'model:' + device.model;
    const cached = repository.readCache(key);
    if (cached !== null) {
      return cached;
    }
    try {
      const spec = await this.getDeviceSpecForDevice(device);
      repository.save(key, spec);
      return spec;
    } catch (err) {
      // 旧的型号页缓存没有动作参数，不能用于下发指令。
      const legacy = device.urn ? repository.readCache(key, true) : null;
      if (legacy !== null) {
        return legacy;
      }
      throw err instanceof Error ? err : new Error('获取设备规格失败');
    }
  }

  async getDeviceSpecCached(
    urn: string,
    context: common.UIAbilityContext,
    forceRefresh: boolean = false
  ): Promise<MIoTSpecInstance> {
    await this.ensureReady();
    const repository = new XiaomiSpecRepository(this.specParser, new JsonCache(context));
    return repository.get(urn, forceRefresh);
  }

  async getHomeSnapshot(
    context: common.Context,
    forceRefresh: boolean = false
  ): Promise<XiaomiHomeSnapshot> {
    await this.ensureReady();
    const repository = new XiaomiHomeRepository(this.mijiaClient!, new JsonCache(context));
    const snapshot = await repository.loadSnapshot(forceRefresh);
    WidgetSyncService.refreshAllWidgets(context);
    return snapshot;
  }

  async getDeviceController(device?: XiaomiDevice): Promise<DeviceController> {
    await this.ensureReady();
    const cloudTransport = new MijiaDeviceTransport(this.mijiaClient!);
    if (device !== undefined && device.token.length >= 32 && device.localIp.length > 0) {
      const session: LanDeviceSession = {
        did: device.did,
        address: device.localIp,
        port: 54321,
        tokenHex: device.token,
        keyHex: '',
        ivHex: ''
      };
      const signature = `${device.localIp}:${device.token}`;
      let lanTransport = this.lanTransports.get(device.did);
      if (lanTransport !== undefined && this.lanSessionSignatures.get(device.did) !== signature) {
        await lanTransport.close();
        lanTransport = undefined;
      }
      if (lanTransport === undefined) {
        lanTransport = new LanDeviceTransport();
        lanTransport.connect(session);
        this.lanTransports.set(device.did, lanTransport);
      } else {
        lanTransport.connect(session);
      }
      this.lanSessionSignatures.set(device.did, signature);
      const preferLan = AppStorage.get<boolean>('preferLanControl') === true;
      return new DeviceController(cloudTransport, this.eventBus, lanTransport, undefined, preferLan);
    }
    return new DeviceController(cloudTransport, this.eventBus);
  }

  async getDeviceStatistics(
    did: string,
    key: string,
    dataType: string,
    limit: number,
    timeStart: number,
    timeEnd: number
  ): Promise<Object[]> {
    await this.ensureReady();
    return this.mijiaClient!.getStatistics(did, key, dataType, limit, timeStart, timeEnd);
  }

  /** 环境设备历史曲线：按 did 找到所属家庭与家庭 owner_uid 后调用官方批量接口 */
  async getEnvDeviceHistory(
    did: string,
    key: string,
    dataType: string,
    limit: number,
    timeStart: number,
    timeEnd: number
  ): Promise<Object[]> {
    await this.ensureReady();
    const homes = await this.mijiaClient!.getHomes();
    let homeId = '';
    let ownerUid = 0;
    for (let i = 0; i < homes.length; i++) {
      const home = homes[i];
      let found = home.dids.indexOf(did) >= 0;
      if (!found) {
        for (let r = 0; r < home.roomList.length; r++) {
          if (home.roomList[r].dids.indexOf(did) >= 0) {
            found = true;
            break;
          }
        }
      }
      if (found) {
        homeId = home.homeId;
        ownerUid = Number(home.uid);
        break;
      }
    }
    if (homeId.length === 0 || Number.isNaN(ownerUid)) {
      return [];
    }
    return this.mijiaClient!.getEnvHistory(did, key, dataType, limit, timeStart, timeEnd, homeId, ownerUid);
  }

  async checkCloudMessages(beginAt?: number): Promise<Record<string, Object>> {
    await this.ensureReady();
    return this.mijiaClient!.checkNewMsg(beginAt);
  }

  async getCloudMessageList(homeId: string): Promise<MijiaMessageItem[]> {
    await this.ensureReady();
    const client = this.mijiaClient!;
    if (homeId !== ALL_HOMES_ID) {
      return client.getMessageList(homeId);
    }
    const homes = await client.getHomes();
    const groups = await Promise.all(homes.map((home: XiaomiHome) => client.getMessageList(home.homeId)));
    const messages = new Map<string, MijiaMessageItem>();
    for (const group of groups) {
      for (const item of group) {
        messages.set(item.messageId, item);
      }
    }
    return Array.from(messages.values()).sort((a: MijiaMessageItem, b: MijiaMessageItem) => b.time - a.time);
  }

  async getConsumableItems(homeId: string): Promise<MijiaConsumableItem[]> {
    await this.ensureReady();
    const client = this.mijiaClient!;
    if (homeId !== ALL_HOMES_ID) {
      return client.getConsumableItems(homeId, await client.getHomeOwner(homeId));
    }
    const homes = await client.getHomes();
    const groups = await Promise.all(homes.map((home: XiaomiHome) => client.getConsumableItems(home.homeId, home.uid)));
    const devices = new Map<string, MijiaConsumableItem>();
    for (const group of groups) {
      for (const item of group) {
        devices.set(item.did, item);
      }
    }
    return Array.from(devices.values());
  }

  getEventBus(): DeviceEventBus {
    return this.eventBus;
  }

  async clearSession(): Promise<void> {
    this.mijiaAuth = null;
    this.mijiaClient = null;
    this.profileCache = null;
    const transports = Array.from(this.lanTransports.values());
    this.lanTransports.clear();
    this.lanSessionSignatures.clear();
    for (let i = 0; i < transports.length; i++) {
      try {
        await transports[i].close();
      } catch (err) {
      }
    }
    await SecureMijiaAuthStorage.clear();
  }
}

export const xiaomiDataService = new XiaomiDataService();
