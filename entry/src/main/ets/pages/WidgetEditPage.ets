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
 * 在系统提供的半模态编辑容器内显示可选设备 / 场景，点选后立即保存并刷新预览。
 * - 设备卡片：单选，自动推荐 + 全部设备。
 * - 场景卡片：最多勾选 N 个场景（N 由卡片尺寸决定），卡片按所选顺序展示并可点击执行。
 * 页面背景保持透明，直接沿用系统容器底色，不再自带整块背景。
 */
@Entry(widgetEditStorage)
@Component
struct WidgetEditPage {
  @LocalStorageProp('formId') formId: string = '';
  @LocalStorageProp('previewFormId') previewFormId: string = '';
  @State devices: WidgetEditDeviceOption[] = [];
  @State selectedDid: string = '';
  @State selectedIds: string[] = [];
  @State maxSceneCount: number = 4;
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
    this.selectedIds = state.selectedIds;
    this.maxSceneCount = state.maxSceneCount > 0 ? state.maxSceneCount : 4;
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

  /** 当前行是否处于选中态：场景模式看多选集合，设备模式看单选 did。 */
  private isRowSelected(did: string): boolean {
    if (this.isSceneMode) {
      if (did.length === 0) {
        return this.selectedIds.length === 0;
      }
      return this.selectedIds.indexOf(did) >= 0;
    }
    return this.selectedDid === did;
  }

  private async selectDevice(did: string): Promise<void> {
    if (this.applying || did === this.selectedDid) {
      return;
    }
    this.applying = true;
    this.applyingDid = did;
    const ok: boolean = await WidgetSyncService.applyWidgetEditDevice(
      this.hostContext(), this.formId, this.previewFormId, did);
    this.applying = false;
    this.applyingDid = '';
    if (!ok) {
      this.getUIContext().getPromptAction().showToast({ message: '卡片更新失败，请重试' });
      return;
    }
    this.selectedDid = did;
    const name: string = this.selectedName(did);
    this.getUIContext().getPromptAction().showToast({
      message: did.length > 0 ? `已选择「${name}」` : '已恢复自动推荐'
    });
  }

  private async toggleScene(sceneId: string): Promise<void> {
    if (this.applying) {
      return;
    }
    if (sceneId.length === 0 && this.selectedIds.length === 0) {
      return;
    }
    const removing: boolean = sceneId.length > 0 && this.selectedIds.indexOf(sceneId) >= 0;
    const next: string[] = [];
    if (sceneId.length > 0) {
      if (removing) {
        for (let i = 0; i < this.selectedIds.length; i++) {
          if (this.selectedIds[i] !== sceneId) {
            next.push(this.selectedIds[i]);
          }
        }
      } else {
        if (this.selectedIds.length >= this.maxSceneCount) {
          this.getUIContext().getPromptAction().showToast({
            message: `这张卡片最多显示 ${this.maxSceneCount} 个场景，请先取消一个再添加`
          });
          return;
        }
        for (let i = 0; i < this.selectedIds.length; i++) {
          next.push(this.selectedIds[i]);
        }
        next.push(sceneId);
      }
    }
    this.applying = true;
    this.applyingDid = sceneId;
    const ok: boolean = await WidgetSyncService.applySceneSelection(
      this.hostContext(), this.formId, this.previewFormId, next);
    this.applying = false;
    this.applyingDid = '';
    if (!ok) {
      this.getUIContext().getPromptAction().showToast({ message: '卡片更新失败，请重试' });
      return;
    }
    this.selectedIds = next;
    this.selectedDid = next.length > 0 ? next[0] : '';
    const name: string = this.selectedName(sceneId);
    let message: string = '已恢复自动选择';
    if (sceneId.length > 0) {
      message = removing ? `已取消场景「${name}」` : `已添加场景「${name}」`;
    }
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  @Builder
  selectionRow(did: string, title: string, subtitle: string) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(22)
          .height(22)
          .fill(this.isRowSelected(did) ? $r('app.color.widget_selected') : Color.Transparent)
          .stroke(this.isRowSelected(did)
            ? $r('app.color.widget_selected') : $r('app.color.widget_stroke'))
          .strokeWidth(1.5)
        if (this.isRowSelected(did)) {
          Text('✓')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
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
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .borderRadius(16)
    .backgroundColor($r('app.color.widget_tile'))
    .border({
      width: this.isRowSelected(did) ? 1.5 : 1,
      color: this.isRowSelected(did)
        ? $r('app.color.widget_selected') : $r('app.color.widget_stroke')
    })
    .alignItems(VerticalAlign.Center)
    .opacity(this.applying ? 0.72 : 1)
    .accessibilityText(title + '，' + subtitle + (this.isRowSelected(did) ? '，已选' : ''))
    .onClick(() => {
      if (this.isSceneMode) {
        this.toggleScene(did);
      } else {
        this.selectDevice(did);
      }
    })
  }

  build() {
    Column() {
      Column({ space: 4 }) {
        Text(this.isSceneMode ? '选择卡片场景' : '选择卡片设备')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.widget_text_primary'))
          .width('100%')
        Text(this.isSceneMode
          ? `可勾选最多 ${this.maxSceneCount} 个场景，已选 ${this.selectedIds.length} 个 · 点选立即生效`
          : '请在长按应用图标后添加默认桌面卡片，再长按桌面卡片进入编辑模式')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.widget_text_secondary'))
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 2, right: 2, bottom: 12 })

      if (this.errorMessage.length > 0) {
        Text(this.errorMessage)
          .fontSize(14)
          .fontColor($r('app.color.widget_text_secondary'))
          .width('100%')
          .padding({ top: 18, bottom: 12 })
      } else {
        List({ space: 10 }) {
          ListItem() {
            this.selectionRow('', this.isSceneMode ? '自动选择' : '自动推荐',
              this.isSceneMode
                ? (this.selectedIds.length === 0 ? '未单独挑选，卡片自动显示前几个场景' : '清空已选场景，恢复自动显示')
                : '跟随卡片默认设备，不单独固定')
          }

          ForEach(this.devices, (device: WidgetEditDeviceOption) => {
            ListItem() {
              this.selectionRow(device.did, device.name, device.statusText)
            }
          }, (device: WidgetEditDeviceOption) => 'k_' + device.did)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 6 })
    // 系统半模态编辑容器的底色是随壁纸模糊变化的；扩展窗口默认黑底会露出成一大块黑框，
    // 这里用与宿主面板一致的纵向渐变铺满页面区域，让编辑区与面板自然衔接。
    .linearGradient({
      angle: 180,
      colors: [
        [$r('app.color.widget_edit_bg_start'), 0.0],
        [$r('app.color.widget_edit_bg_mid'), 0.48],
        [$r('app.color.widget_edit_bg_end'), 1.0]
      ]
    })
  }
}
