/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { FormEditExtensionAbility, formInfo } from '@kit.FormKit';
import { UIExtensionContentSession, Want } from '@kit.AbilityKit';
import { widgetEditStorage } from '../utils/WidgetEditStorage';

/**
 * API 26.1.0 起 FormEditExtensionContext 提供 setWindowBackgroundColor。
 * 这里按可选能力声明，低版本 SDK/系统没有该方法时自动跳过，保持默认窗口背景。
 */
interface FormEditContextWithWindowBg {
  setWindowBackgroundColor?: (color: string) => Promise<void>;
}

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
      const editContext: FormEditContextWithWindowBg =
        this.context as Object as FormEditContextWithWindowBg;
      if (editContext.setWindowBackgroundColor !== undefined) {
        // 窗口背景设为全透明：编辑页只保留内容层，透出系统半模态面板的材质，不再出现与宿主不一致的整块底色
        editContext.setWindowBackgroundColor('#00000000').catch((): void => {
        });
      }
    } catch (_err) {
    }
    try {
      session.loadContent('pages/WidgetEditPage', widgetEditStorage);
    } catch (_err) {
    }
  }
}
