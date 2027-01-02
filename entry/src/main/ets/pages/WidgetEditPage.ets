/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { common } from '@kit.AbilityKit';
import {
  WidgetEditDeviceOption,
  WidgetEditState,
  WidgetSyncService
} from '../services/WidgetSyncService';
import { widgetEditStorage } from '../utils/WidgetEditStorage';

/**
 * 系统桌面卡片编辑一级页面。
 * 在系统提供的半模态编辑容器内显示设备列表，点选后立即保存并刷新预览。
 */
@Entry(widgetEditStorage)
@Component
struct WidgetEditPage {
  @LocalStorageProp('formId') formId: string = '';
  @LocalStorageProp('previewFormId') previewFormId: string = '';
  @State devices: WidgetEditDeviceOption[] = [];
  @State selectedDid: string = '';
  @State applying: boolean = false;
  @State applyingDid: string = '';
  @State errorMessage: string = '';
  @State isSceneMode: boolean = false;

  aboutToAppear(): void {
    this.reloadState();
  }

  private hostContext(): common.Context {
    return this.getUIContext().getHostContext() as common.Context;
  }

  private reloadState(): void {
    const sceneMode: boolean = this.formId.length > 0 &&
      WidgetSyncService.isSceneForm(this.hostContext(), this.formId);
    this.isSceneMode = sceneMode;
    const state: WidgetEditState = sceneMode
      ? WidgetSyncService.loadSceneEditState(this.hostContext(), this.formId)
      : WidgetSyncService.loadWidgetEditState(this.hostContext(), this.formId);
    this.devices = state.devices;
    this.selectedDid = state.selectedDid;
    if (this.formId.length === 0) {
      this.errorMessage = '未获取到卡片信息，请关闭后重试';
    } else if (this.devices.length === 0) {
      this.errorMessage = sceneMode
        ? '暂无可选场景，请先打开 米居 进入智能页刷新场景'
        : '暂无可选设备，请先打开 米居 刷新设备';
    } else {
      this.errorMessage = '';
    }
  }

  private selectedName(did: string): string {
    if (did.length === 0) {
      return this.isSceneMode ? '自动选择' : '自动推荐';
    }
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].did === did) {
        return this.devices[i].name;
      }
    }
    return '';
  }

  private async selectDevice(did: string): Promise<void> {
    if (this.applying || did === this.selectedDid) {
      return;
    }
    this.applying = true;
    this.applyingDid = did;
    const ok: boolean = this.isSceneMode
      ? await WidgetSyncService.applySceneEdit(this.hostContext(), this.formId, this.previewFormId, did)
      : await WidgetSyncService.applyWidgetEditDevice(this.hostContext(), this.formId, this.previewFormId, did);
    this.applying = false;
    this.applyingDid = '';
    if (!ok) {
      this.getUIContext().getPromptAction().showToast({ message: '卡片更新失败，请重试' });
      return;
    }
    this.selectedDid = did;
    const name = this.selectedName(did);
    this.getUIContext().getPromptAction().showToast({
      message: did.length > 0
        ? (this.isSceneMode ? `已选择场景「${name}」` : `已选择「${name}」`)
        : (this.isSceneMode ? '已恢复自动选择' : '已恢复自动推荐')
    });
  }

  @Builder
  selectionRow(did: string, title: string, subtitle: string) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(22)
          .height(22)
          .fill(Color.Transparent)
          .stroke(this.selectedDid === did
            ? $r('app.color.widget_selected') : $r('app.color.widget_stroke'))
          .strokeWidth(2)
        if (this.selectedDid === did) {
          Circle()
            .width(10)
            .height(10)
            .fill($r('app.color.widget_selected'))
        }
      }
      .width(24)
      .height(24)

      Column({ space: 2 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.widget_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(subtitle)
          .fontSize(12)
          .fontColor($r('app.color.widget_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.applying && this.applyingDid === did) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color($r('app.color.widget_selected'))
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .borderRadius(14)
    .backgroundColor($r('app.color.widget_tile'))
    .border({
      width: 1,
      color: this.selectedDid === did
        ? $r('app.color.widget_selected') : $r('app.color.widget_stroke')
    })
    .alignItems(VerticalAlign.Center)
    .opacity(this.applying ? 0.72 : 1)
    .accessibilityText(title + '，' + subtitle + (this.selectedDid === did ? '，已选' : ''))
    .onClick(() => {
      this.selectDevice(did);
    })
  }

  build() {
    Column() {
      Column({ space: 3 }) {
        Text(this.isSceneMode ? '选择卡片场景' : '选择卡片设备')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.widget_text_primary'))
          .width('100%')
        Text(this.isSceneMode
          ? '点选后立即生效，场景卡片会优先显示该场景并可点击执行'
          : '点选后立即生效，桌面卡片预览会同步更新')
          .fontSize(12)
          .fontColor($r('app.color.widget_text_secondary'))
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ bottom: 10 })

      if (this.errorMessage.length > 0) {
        Text(this.errorMessage)
          .fontSize(14)
          .fontColor($r('app.color.widget_text_secondary'))
          .width('100%')
          .padding({ top: 18, bottom: 12 })
      } else {
        List({ space: 8 }) {
          ListItem() {
            this.selectionRow('', this.isSceneMode ? '自动选择' : '自动推荐',
              this.isSceneMode ? '按场景列表默认顺序展示，不单独固定' : '跟随卡片默认设备，不单独固定')
          }

          ForEach(this.devices, (device: WidgetEditDeviceOption) => {
            ListItem() {
              this.selectionRow(device.did, device.name, device.statusText)
            }
          }, (device: WidgetEditDeviceOption) => device.did)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.widget_surface'))
  }
}
