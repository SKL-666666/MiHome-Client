// SPDX-License-Identifier: GPL-3.0-or-later
import { describe, expect, it } from '@ohos/hypium';
import {
  parseMiAccountCoreInfo,
  parseMiAccountUserInfo,
  appendAvatarSize
} from '../main/ets/cloud/MiAccountProfileService';

export default function accountProfileTest() {
  describe('accountProfile', () => {
    it('parses nickname, account id and avatar from coreInfo', 0, () => {
      const profile = parseMiAccountCoreInfo(
        '{"code":0,"data":{"userId":"1234567890","userName":"测试用户","icon":"https://cdn.example.com/avatar/user.jpg"}}');
      expect(profile !== null).assertTrue();
      expect(profile?.nickname).assertEqual('测试用户');
      expect(profile?.userId).assertEqual('1234567890');
      expect(profile?.avatarUrl).assertEqual('https://cdn.example.com/avatar/user_320.jpg');
      expect(profile?.profileReady).assertTrue();
    });

    it('keeps nickname when the account has no avatar', 0, () => {
      const profile = parseMiAccountCoreInfo('{"code":0,"data":{"userName":"A User","icon":""}}');
      expect(profile !== null).assertTrue();
      expect(profile?.nickname).assertEqual('A User');
      expect(profile?.avatarUrl).assertEqual('');
    });

    it('accepts camel-case aliases and rejects error responses', 0, () => {
      const profile = parseMiAccountCoreInfo('{"code":0,"data":{"nickName":"Nick","avatar":"//a.example.com/p.png"}}');
      expect(profile?.nickname).assertEqual('Nick');
      expect(profile?.avatarUrl).assertEqual('https://a.example.com/p_320.png');
      expect(parseMiAccountCoreInfo('{"code":1,"data":{"userName":"X"}}') === null).assertTrue();
    });

    it('parses legacy JSONP user info and avoids duplicating avatar size', 0, () => {
      const profile = parseMiAccountUserInfo(
        '&&&START&&&loginInfo.getAccountInfo({"userId":"42","uniqName":"mi_user","icon":"https://cdn.example.com/a_320.jpg"})');
      expect(profile?.nickname).assertEqual('mi_user');
      expect(profile?.userId).assertEqual('42');
      expect(profile?.avatarUrl).assertEqual('https://cdn.example.com/a_320.jpg');
      expect(appendAvatarSize('https://cdn.example.com/a.jpg')).assertEqual(
        'https://cdn.example.com/a_320.jpg');
    });
  });
}
