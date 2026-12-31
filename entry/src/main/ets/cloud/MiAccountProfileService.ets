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
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { util } from '@kit.ArkTS';
import { MijiaAuthData } from './MijiaApiClient';
import { XiaomiHttpClient, XiaomiHttpResponse } from '../network/XiaomiHttpClient';
import { aesCbcDecrypt, aesCbcEncrypt } from '../lan/LanCrypto';
import { bytesToString, sha1Raw, stringToBytes } from '../utils/CryptoUtils';

export interface MiAccountProfile {
  avatarUrl: string;
  nickname: string;
  userId: string;
  profileReady: boolean;
  passToken: string;
  cUserId: string;
}

interface PassportLoginResponse {
  code?: number | string;
  ssecurity?: string;
  location?: string;
  passToken?: string;
  cUserId?: string;
}

const PASSPORT_SID: string = 'passportapi';
const PASSPORT_LOGIN_URL: string =
  'https://account.xiaomi.com/pass/serviceLogin?sid=passportapi&_json=true&_locale=en_US';
const CORE_INFO_PATH: string = '/pass/v2/safe/user/coreInfo';
const CORE_INFO_URL: string = 'https://api.account.xiaomi.com' + CORE_INFO_PATH;
const CORE_INFO_IV: string = '0102030405060708';

function responseHeader(response: XiaomiHttpResponse, name: string): string {
  const keys = Object.keys(response.headers);
  for (let i = 0; i < keys.length; i++) {
    if (keys[i].toLowerCase() === name.toLowerCase()) {
      return response.headers[keys[i]];
    }
  }
  return '';
}

function cookieValue(setCookie: string, name: string): string {
  const pattern = new RegExp('(?:^|[,;]\\s*)' + name + '=([^;]*)');
  const match = pattern.exec(setCookie);
  return match !== null && match.length > 1 ? match[1] : '';
}

function responseCookies(response: XiaomiHttpResponse): string {
  const header = responseHeader(response, 'set-cookie');
  if (header.length === 0) return response.cookies;
  if (response.cookies.length === 0) return header;
  return header + ';' + response.cookies;
}

function parsePassportLogin(body: string): PassportLoginResponse | null {
  try {
    const clean = body.replace('&&&START&&&', '').trim();
    return JSON.parse(clean) as PassportLoginResponse;
  } catch (_err) {
    return null;
  }
}

function randomTransId(): string {
  const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  let out = '';
  for (let i = 0; i < 15; i++) {
    out += chars.charAt(Math.floor(Math.random() * chars.length));
  }
  return out;
}

function readFirstText(data: Record<string, Object>, keys: string[]): string {
  for (let i = 0; i < keys.length; i++) {
    const value = data[keys[i]];
    if (value === undefined || value === null) continue;
    const text = String(value).trim();
    if (text.length > 0) return text;
  }
  return '';
}

function normalizeAvatarUrl(icon: string): string {
  const trimmed = icon.trim();
  let normalized = trimmed;
  if (normalized.startsWith('//')) {
    normalized = 'https:' + normalized;
  } else if (normalized.startsWith('http://')) {
    normalized = 'https://' + normalized.substring('http://'.length);
  }
  return appendAvatarSize(normalized);
}

export function parseMiAccountCoreInfo(json: string): MiAccountProfile | null {
  try {
    const root = JSON.parse(json) as Record<string, Object>;
    const code = root['code'];
    if (code !== undefined && code !== null && Number(code) !== 0) return null;
    const rawData = root['data'];
    if (rawData === undefined || rawData === null) return null;
    const data = rawData as Record<string, Object>;
    const icon = readFirstText(data, ['icon', 'avatar', 'miliaoIcon', 'headIcon', 'headUrl']);
    const nickname = readFirstText(data, ['userName', 'nickName', 'nickname', 'miliaoNick', 'name']);
    const userId = readFirstText(data, ['miId', 'userId', 'uid']);
    if (icon.length === 0 && nickname.length === 0 && userId.length === 0) return null;
    return {
      avatarUrl: normalizeAvatarUrl(icon),
      nickname: nickname,
      userId: userId,
      profileReady: true,
      passToken: '',
      cUserId: ''
    };
  } catch (_err) {
    return null;
  }
}

/** 兼容 account.xiaomi.com/pass/userInfoJsonP 的 JSONP 用户信息响应。 */
export function parseMiAccountUserInfo(body: string): MiAccountProfile | null {
  try {
    const clean = body.replace('&&&START&&&', '').trim();
    const start = clean.indexOf('{');
    const end = clean.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    const root = JSON.parse(clean.substring(start, end + 1)) as Record<string, Object>;
    let data: Record<string, Object> = root;
    const nested = root['data'];
    if (nested !== undefined && nested !== null) {
      data = nested as Record<string, Object>;
    }
    const icon = readFirstText(data, ['icon', 'avatar', 'miliaoIcon', 'headIcon', 'headUrl']);
    const nickname = readFirstText(data, ['userName', 'nickName', 'nickname', 'miliaoNick', 'uniqName', 'name']);
    const userId = readFirstText(data, ['userId', 'miId', 'uid']);
    if (icon.length === 0 && nickname.length === 0) return null;
    return {
      avatarUrl: normalizeAvatarUrl(icon),
      nickname: nickname,
      userId: userId,
      profileReady: true,
      passToken: '',
      cUserId: ''
    };
  } catch (_err) {
    return null;
  }
}

export function appendAvatarSize(icon: string): string {
  if (icon.length === 0 || icon.indexOf('_320.') >= 0) return icon;
  const queryIndex = icon.indexOf('?');
  const base = queryIndex >= 0 ? icon.substring(0, queryIndex) : icon;
  const query = queryIndex >= 0 ? icon.substring(queryIndex) : '';
  const dot = base.lastIndexOf('.');
  const slash = base.lastIndexOf('/');
  if (dot <= slash) return icon;
  return base.substring(0, dot) + '_320' + base.substring(dot) + query;
}

export class MiAccountProfileService {
  static async fetch(auth: MijiaAuthData): Promise<MiAccountProfile | null> {
    try {
      const login = await XiaomiHttpClient.get(PASSPORT_LOGIN_URL, {
        headers: {
          'Cookie': `userId=${auth.userId}; passToken=${auth.passToken}; deviceId=${auth.deviceId}`,
          'User-Agent': auth.userAgent
        }
      });
      const loginData = parsePassportLogin(login.body);
      if (loginData === null || Number(loginData.code ?? -1) !== 0) return null;
      const loginCookies = responseCookies(login);
      const rotatedPassToken = (loginData.passToken ?? '') || cookieValue(loginCookies, 'passToken');
      const cUserId = (loginData.cUserId ?? '') || cookieValue(loginCookies, 'cUserId') || auth.cUserId;
      const emptyProfile = (): MiAccountProfile => {
        return {
          avatarUrl: '',
          nickname: '',
          userId: '',
          profileReady: false,
          passToken: rotatedPassToken,
          cUserId: cUserId
        };
      };
      const ssecurity = loginData.ssecurity ?? '';
      const location = loginData.location ?? '';
      if (ssecurity.length === 0 || location.length === 0) return emptyProfile();

      const serviceToken = await MiAccountProfileService.fetchServiceToken(auth, location);
      if (serviceToken.length === 0) return emptyProfile();
      const coreInfo = await MiAccountProfileService.fetchCoreInfo(auth, ssecurity, serviceToken, cUserId);
      let userInfo: MiAccountProfile | null = null;
      if (coreInfo === null || coreInfo.nickname.length === 0 || coreInfo.avatarUrl.length === 0) {
        userInfo = await MiAccountProfileService.fetchLegacyUserInfo(auth, serviceToken, cUserId);
      }
      if (coreInfo === null && userInfo === null) return emptyProfile();
      const profile = coreInfo !== null ? coreInfo : emptyProfile();
      if (userInfo !== null) {
        if (profile.nickname.length === 0) profile.nickname = userInfo.nickname;
        if (profile.avatarUrl.length === 0) profile.avatarUrl = userInfo.avatarUrl;
        if (profile.userId.length === 0) profile.userId = userInfo.userId;
        profile.profileReady = true;
      }
      profile.passToken = rotatedPassToken;
      profile.cUserId = cUserId;
      return profile;
    } catch (_err) {
      return null;
    }
  }

  private static async fetchLegacyUserInfo(auth: MijiaAuthData, serviceToken: string,
    cUserId: string): Promise<MiAccountProfile | null> {
    try {
      const legacyUrl = 'https://account.xiaomi.com/pass/userInfoJsonP?userId=' +
        encodeURIComponent(auth.userId) + '&callback=loginInfo.getAccountInfo';
      const response = await XiaomiHttpClient.get(legacyUrl, {
        headers: {
          'Cookie': `serviceToken=${serviceToken}; cUserId=${cUserId}; userId=${auth.userId}; ` +
            `uLocale=zh_CN; deviceId=${auth.deviceId}`,
          'User-Agent': auth.userAgent
        }
      });
      if (response.status !== 200 || response.body.length === 0) return null;
      return parseMiAccountUserInfo(response.body);
    } catch (_err) {
      return null;
    }
  }

  private static async fetchServiceToken(auth: MijiaAuthData, location: string): Promise<string> {
    let next = location;
    for (let hop = 0; hop < 5 && next.length > 0; hop++) {
      const headers: Record<string, string> = {
        'Cookie': `userId=${auth.userId}; deviceId=${auth.deviceId}`,
        'User-Agent': auth.userAgent
      };
      let response: XiaomiHttpResponse;
      try {
        response = await XiaomiHttpClient.get(next, { headers: headers, maxRedirects: 0 });
      } catch (_err) {
        // 个别系统版本在禁用重定向时直接抛错，退回默认请求并继续读取 Cookie。
        response = await XiaomiHttpClient.get(next, { headers: headers });
      }
      const token = cookieValue(responseCookies(response), 'serviceToken');
      if (token.length > 0) return token;
      next = responseHeader(response, 'location');
    }
    return '';
  }

  private static async fetchCoreInfo(auth: MijiaAuthData, ssecurity: string, serviceToken: string,
    cUserId: string): Promise<MiAccountProfile | null> {
    const helper = new util.Base64Helper();
    const key = helper.decodeSync(ssecurity);
    const iv = stringToBytes(CORE_INFO_IV);
    const flags = '9';
    const transId = randomTransId();
    const plain: Record<string, string> = {
      'flags': flags,
      'sid': PASSPORT_SID,
      'transId': transId,
      'userId': auth.userId
    };
    const encrypted: Record<string, string> = {};
    const sortedKeys = ['flags', 'sid', 'transId', 'userId'];
    for (let i = 0; i < sortedKeys.length; i++) {
      const k = sortedKeys[i];
      const cipher = await aesCbcEncrypt(key, iv, stringToBytes(plain[k]));
      encrypted[k] = helper.encodeToStringSync(cipher);
    }
    const signaturePlain = `GET&${CORE_INFO_PATH}&flags=${encrypted['flags']}` +
      `&sid=${encrypted['sid']}&transId=${encrypted['transId']}` +
      `&userId=${encrypted['userId']}&${ssecurity}`;
    const signature = helper.encodeToStringSync(sha1Raw(signaturePlain));
    const query = `flags=${encodeURIComponent(encrypted['flags'])}` +
      `&sid=${encodeURIComponent(encrypted['sid'])}` +
      `&transId=${encodeURIComponent(encrypted['transId'])}` +
      `&userId=${encodeURIComponent(encrypted['userId'])}` +
      `&signature=${encodeURIComponent(signature)}`;
    const response = await XiaomiHttpClient.get(`${CORE_INFO_URL}?${query}`, {
      headers: {
        'Cookie': `serviceToken=${serviceToken}; cUserId=${cUserId}; userId=${auth.userId}; ` +
          `uLocale=en_US; deviceId=${auth.deviceId}`,
        'User-Agent': auth.userAgent
      }
    });
    const body = response.body.trim().replace('&&&START&&&', '');
    if (body.length === 0) return null;
    const plainBytes = await aesCbcDecrypt(key, iv, helper.decodeSync(body));
    return parseMiAccountCoreInfo(bytesToString(plainBytes));
  }
}
