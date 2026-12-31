/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { formBindingData, FormExtensionAbility, formInfo } from '@kit.FormKit';
import { widgetParams } from '../utils/WidgetAction';
import { Want } from '@kit.AbilityKit';
import {
  FORM_DIMENSION_2X4,
  FORM_NAME_HOME,
  FORM_NAME_SCENE,
  WidgetSyncService
} from '../services/WidgetSyncService';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const params = want.parameters;
    let formId = '';
    let formName = FORM_NAME_HOME;
    let dimension = FORM_DIMENSION_2X4;
    if (params !== undefined) {
      const rawId = params[formInfo.FormParam.IDENTITY_KEY];
      if (typeof rawId === 'string') {
        formId = rawId;
      }
      const rawName = params[formInfo.FormParam.NAME_KEY];
      if (typeof rawName === 'string' && rawName.length > 0) {
        formName = rawName;
      }
      const rawDim = params[formInfo.FormParam.DIMENSION_KEY];
      if (typeof rawDim === 'number') {
        dimension = rawDim;
      }
    }
    WidgetSyncService.registerForm(this.context, formId, dimension, formName);
    if (formName === FORM_NAME_SCENE) {
      return formBindingData.createFormBindingData(WidgetSyncService.buildScenePayload(this.context, dimension));
    }
    const data = WidgetSyncService.buildPayload(this.context, dimension, formId);
    WidgetSyncService.refreshWidgetSensors(this.context, formId);
    return formBindingData.createFormBindingData(data);
  }

  onUpdateForm(formId: string): void {
    WidgetSyncService.updateSingleForm(this.context, formId);
    WidgetSyncService.refreshWidgetSensors(this.context, formId).catch((): void => {
    });
  }

  onFormEvent(formId: string, message: string): void {
    try {
      const parsed = widgetParams(JSON.parse(message) as Record<string, Object>);
      if (parsed['action'] === 'refresh') {
        WidgetSyncService.refreshFromWidget(this.context, formId);
        return;
      }
      if (parsed['action'] === 'toggle' && typeof parsed['deviceDid'] === 'string') {
        WidgetSyncService.toggleDeviceFromWidget(this.context, parsed['deviceDid'] as string, formId)
          .catch((): void => {
          });
        return;
      }
      if (parsed['action'] === 'run_scene' && typeof parsed['sceneId'] === 'string') {
        const sceneId = parsed['sceneId'] as string;
        const homeId = typeof parsed['homeId'] === 'string' ? (parsed['homeId'] as string) : '';
        const sceneName = typeof parsed['sceneName'] === 'string' ? (parsed['sceneName'] as string) : '';
        WidgetSyncService.runSceneFromWidget(this.context, sceneId, homeId, sceneName, formId)
          .catch((): void => {
          });
        return;
      }
    } catch (_err) {
    }
    this.onUpdateForm(formId);
  }

  onRemoveForm(formId: string): void {
    WidgetSyncService.unregisterForm(this.context, formId);
  }

  onAcquireFormState(_want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
