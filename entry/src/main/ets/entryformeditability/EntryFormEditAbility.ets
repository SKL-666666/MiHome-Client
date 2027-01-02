/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { FormEditExtensionAbility, formInfo } from '@kit.FormKit';
import { UIExtensionContentSession, Want } from '@kit.AbilityKit';
import { widgetEditStorage } from '../utils/WidgetEditStorage';

/**
 * 系统桌面卡片长按「编辑」入口。
 * 桌面通过 form_config.json 的 formConfigAbility 拉起本扩展，
 * 再将卡片 ID 与预览卡片 ID 交给一级编辑页。
 */
export default class EntryFormEditAbility extends FormEditExtensionAbility {
  onSessionCreate(want: Want, session: UIExtensionContentSession): void {
    let formId = '';
    let previewFormId = '';
    const params = want.parameters;
    if (params !== undefined) {
      const rawFormId = params['cardId'];
      if (typeof rawFormId === 'string' && rawFormId.length > 0) {
        formId = rawFormId;
      } else {
        const identity = params[formInfo.FormParam.IDENTITY_KEY];
        if (typeof identity === 'string') {
          formId = identity;
        }
      }
      const rawPreviewId = params['previewCardId'];
      if (typeof rawPreviewId === 'string') {
        previewFormId = rawPreviewId;
      }
    }
    widgetEditStorage.setOrCreate('formId', formId);
    widgetEditStorage.setOrCreate('previewFormId', previewFormId);
    try {
      session.loadContent('pages/WidgetEditPage', widgetEditStorage);
    } catch (_err) {
    }
  }
}
