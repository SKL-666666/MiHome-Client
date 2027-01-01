/*
 * 鸿米家（miha）— 本地智能创建页。
 *
 * 用户可自建「智能」：设置名称，选择设备并调整动作（如打开灯、调亮度），
 * 保存后在本应用内一键执行（通过 miot spec 属性写入），不同步米家云端。
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { common } from '@kit.AbilityKit';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HwColor, HwRadius, HwSpace, MijiaOverviewCard, MijiaOverviewCardText, MijiaOverviewCardValue, MijiaSheetBackground } from '../utils/DesignTokens';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  immersiveSheetOptions,
  sheetSurfaceGradient,
  surfaceCardBackground
} from '../utils/SystemMaterial';
import { IconCircleButton } from '../components/IconCircleButton';
import { SheetTitleBar } from '../components/SheetTitleBar';
import { AppBackground } from '../components/AppBackground';
import { xiaomiDataService } from '../services/XiaomiDataService';
import { XiaomiDevice, XiaomiHome, LocalScene, LocalSceneAction, ALL_HOMES_ID } from '../models/XiaomiHomeModels';
import { LocalSceneStore } from '../storage/LocalSceneStore';
import { DeviceController } from '../controllers/DeviceController';
import { DevicePropertyParam, DevicePropertyResult } from '../controllers/DeviceTransport';
import { DeviceRemovalStore } from '../storage/DeviceRemovalStore';
import { MIoTSpecInstance } from '../models/MIotSpecModels';
import { PropertyControlDescriptor, buildServiceControls, CapabilityControlType, resolveServiceDisplayNames, translateMiotText } from '../components/CapabilityRenderer';
import { PropertyControl } from '../components/PropertyControl';

interface PickerValueState {
  key: string;
  value: Object | undefined;
}

@Entry
@Component
struct SceneCreatePage {
  private scroller: Scroller = new Scroller();
  @StorageLink('fontMode') fontMode: string = 'system';
  @StorageLink('fontFamilyEn') fontFamilyEn: string = 'system';
  @StorageLink('fontFamilyZh') fontFamilyZh: string = 'system';
  @StorageLink('fontWeightMode') fontWeightMode: string = 'system';
  @StorageLink('fontWeightValue') fontWeightValue: number = 400;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;
  @StorageProp('navigationBarHeight') navigationBarHeight: number = 0;
  @StorageLink('selectedHomeId') selectedHomeId: string = '';
  /** 从设备详情「创建智能」进入时预选的设备 did */
  private presetDid: string = '';

  @State sceneName: string = '';
  @State actions: LocalSceneAction[] = [];
  @State message: string = '';
  @State timerEnabled: boolean = false;
  /** 触发方式：timer=定时触发，device=设备状态触发，manual=仅手动执行 */
  @State triggerMode: string = 'timer';
  @State conditionDid: string = '';
  @State conditionDeviceName: string = '';
  @State conditionSiid: number = -1;
  @State conditionPiid: number = -1;
  @State conditionLabel: string = '';
  @State conditionOp: string = 'gt';
  @State conditionValueText: string = '';
  /** 设备选择弹层用途：action=添加设备动作，condition=选择状态触发监测属性 */
  @State pickerPurpose: string = 'action';
  @State timerSelected: Date = new Date();
  @State timerDays: boolean[] = [true, true, true, true, true, true, true];
  private timerDayLabels: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  @State devices: XiaomiDevice[] = [];
  @State devicesLoading: boolean = false;
  private roomNames: Map<string, string> = new Map();
  private roomNamesByDid: Map<string, string> = new Map();
  @State showDeviceSheet: boolean = false;
  @State sheetScrollBodyHeight: number = 200;

  @State pickerDevice: XiaomiDevice | undefined = undefined;
  @State pickerControls: PropertyControlDescriptor[] = [];
  @State pickerValues: PickerValueState[] = [];
  @State pickerLoading: boolean = false;
  @State pickerError: string = '';
  @State selectedKeys: string[] = [];
  private pickerRequest: number = 0;

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as Record<string, Object> | undefined;
    const preset = params !== undefined ? String(params['presetDid'] ?? '') : '';
    this.presetDid = preset;
    this.loadDevices();
  }

  private appFontFamily(content: string): string {
    return resolveAppFontFamily(content, this.fontMode, this.fontFamilyZh, this.fontFamilyEn);
  }

  private appFontWeight(): number {
    return this.fontWeightMode === 'custom' ? this.fontWeightValue : 400;
  }

  async loadDevices(): Promise<void> {
    if (this.devicesLoading) {
      return;
    }
    this.devicesLoading = true;
    try {
      let map: Record<string, XiaomiDevice>;
      // 云端房间表：roomId → 房间名 + did → 房间名（设备列表接口不带可靠房间信息）
      try {
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
        const snapshot = await xiaomiDataService.getHomeSnapshot(context, false);
        map = JSON.parse(snapshot.devicesJson) as Record<string, XiaomiDevice>;
        const homes = JSON.parse(snapshot.homesJson) as XiaomiHome[];
        for (let h = 0; h < homes.length; h++) {
          const rooms = homes[h].roomList;
          for (let r = 0; r < rooms.length; r++) {
            this.roomNames.set(rooms[r].roomId, rooms[r].name);
            const dids = rooms[r].dids;
            for (let d = 0; d < dids.length; d++) {
              this.roomNamesByDid.set(dids[d], rooms[r].name);
            }
          }
        }
      } catch (err) {
        map = await xiaomiDataService.getDevices();
      }
      const keys = Object.keys(map);
      const list: XiaomiDevice[] = [];
      for (let i = 0; i < keys.length; i++) {
        const device = map[keys[i]];
        if (device === undefined || !device.online) {
          continue;
        }
        // 仅显示当前家庭的在线设备；未选择或选择「全部家庭」时显示全部
        if (this.selectedHomeId.length > 0 && this.selectedHomeId !== ALL_HOMES_ID &&
          device.homeId !== this.selectedHomeId) {
          continue;
        }
        list.push(device);
      }
      list.sort((a: XiaomiDevice, b: XiaomiDevice) => {
        if (a.roomName === b.roomName) {
          return a.name.localeCompare(b.name);
        }
        return a.roomName.localeCompare(b.roomName);
      });
      this.devices = DeviceRemovalStore.filter(list);
      if (this.presetDid.length > 0) {
        const wantDid = this.presetDid;
        this.presetDid = '';
        const target = map[wantDid];
        const inList = this.devices.some((item: XiaomiDevice) => item.did === wantDid);
        if (target !== undefined && target.online && inList) {
          await this.pickDevice(target);
          this.showDeviceSheet = true;
        } else {
          this.message = '该设备当前不可用（离线或不在当前家庭），请手动选择设备';
        }
      }
    } catch (err) {
      this.message = '加载设备失败，请检查网络后重试';
    } finally {
      this.devicesLoading = false;
    }
  }

  buildControls(spec: MIoTSpecInstance, model: string): PropertyControlDescriptor[] {
    const result: PropertyControlDescriptor[] = [];
    const displayNames = resolveServiceDisplayNames(spec.services);
    for (let i = 0; i < spec.services.length; i++) {
      const controls = buildServiceControls(spec.services[i], displayNames, model);
      for (let j = 0; j < controls.length; j++) {
        if (controls[j].writable && controls[j].type !== CapabilityControlType.READOUT) {
          result.push(controls[j]);
        }
      }
    }
    return result;
  }

  async pickDevice(device: XiaomiDevice): Promise<void> {
    const request = ++this.pickerRequest;
    this.selectedKeys = [];
    this.pickerDevice = device;
    this.pickerLoading = true;
    this.pickerError = '';
    this.pickerControls = [];
    this.pickerValues = [];
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const spec = await xiaomiDataService.getDeviceSpecForDeviceCached(device, context);
      const controls = this.buildControls(spec, device.model);
      const controller = await xiaomiDataService.getDeviceController(device);
      const values = await this.prefillPickerValues(controller, device.did, controls);
      if (request === this.pickerRequest && this.pickerDevice?.did === device.did) {
        this.pickerControls = controls;
        this.pickerValues = values;
      }
    } catch (err) {
      if (request === this.pickerRequest) {
        this.pickerError = '未能加载设备功能，请返回重试';
      }
    } finally {
      if (request === this.pickerRequest) {
        this.pickerLoading = false;
      }
    }
  }

  /** 可作为状态触发条件的属性：可读且当前值为数值 */
  conditionCandidates(): PropertyControlDescriptor[] {
    const result: PropertyControlDescriptor[] = [];
    for (let i = 0; i < this.pickerControls.length; i++) {
      const control = this.pickerControls[i];
      if (!control.readable) {
        continue;
      }
      const value = this.pickerValueOf(control);
      if (typeof value === 'number') {
        result.push(control);
      }
    }
    return result;
  }

  selectConditionControl(control: PropertyControlDescriptor): void {
    const device = this.pickerDevice;
    if (device === undefined) {
      return;
    }
    this.conditionDid = device.did;
    this.conditionDeviceName = device.name;
    this.conditionSiid = control.siid;
    this.conditionPiid = control.piid;
    this.conditionLabel = control.label;
    const current = this.pickerValueOf(control);
    this.conditionValueText = typeof current === 'number' ? String(current) : '';
    this.resetPickerSelection();
  }

  private resetPickerSelection(): void {
    this.showDeviceSheet = false;
    this.pickerPurpose = 'action';
    this.pickerDevice = undefined;
    this.pickerControls = [];
    this.pickerValues = [];
    this.selectedKeys = [];
  }

  async prefillPickerValues(controller: DeviceController, did: string,
    controls: PropertyControlDescriptor[]): Promise<PickerValueState[]> {
    const params: DevicePropertyParam[] = [];
    for (let i = 0; i < controls.length; i++) {
      if (controls[i].readable) {
        params.push({ did: did, siid: controls[i].siid, piid: controls[i].piid });
      }
    }
    let results: DevicePropertyResult[] = [];
    if (params.length > 0) {
      try {
        results = await controller.getProperties(did, params);
      } catch (err) {
        results = [];
      }
    }
    const valueMap = new Map<string, Object | undefined>();
    for (let i = 0; i < results.length; i++) {
      valueMap.set(`${results[i].siid}.${results[i].piid}`, results[i].value);
    }
    const states: PickerValueState[] = [];
    for (let i = 0; i < controls.length; i++) {
      states.push({
        key: `${controls[i].siid}.${controls[i].piid}`,
        value: valueMap.get(`${controls[i].siid}.${controls[i].piid}`)
      });
    }
    return states;
  }

  pickerValueOf(control: PropertyControlDescriptor): Object | undefined {
    const key = `${control.siid}.${control.piid}`;
    for (let i = 0; i < this.pickerValues.length; i++) {
      if (this.pickerValues[i].key === key) {
        return this.pickerValues[i].value;
      }
    }
    return undefined;
  }

  updatePickerValue(control: PropertyControlDescriptor, value: Object): void {
    const key = `${control.siid}.${control.piid}`;
    if (!this.selectedKeys.includes(key)) {
      this.selectedKeys = this.selectedKeys.concat([key]);
    }
    const next: PickerValueState[] = [];
    let found = false;
    for (let i = 0; i < this.pickerValues.length; i++) {
      if (this.pickerValues[i].key === key) {
        next.push({ key: key, value: value });
        found = true;
      } else {
        next.push(this.pickerValues[i]);
      }
    }
    if (!found) {
      next.push({ key: key, value: value });
    }
    this.pickerValues = next;
  }

  /** 枚举反查中文选项文本；布尔转开关；非数值兜底走全局词典 */
  private actionValueText(control: PropertyControlDescriptor, value: Object): string {
    for (let i = 0; i < control.optionValues.length; i++) {
      if (String(control.optionValues[i]) === String(value)) {
        return control.options[i];
      }
    }
    const raw = String(value);
    if (raw === 'true') {
      return '开启';
    }
    if (raw === 'false') {
      return '关闭';
    }
    if (Number.isNaN(Number(raw))) {
      return translateMiotText(raw);
    }
    return raw;
  }

  confirmAddActions(): void {
    if (this.pickerDevice === undefined || !this.selectedKeys.length) {
      return;
    }
    const device = this.pickerDevice;
    const next: LocalSceneAction[] = this.actions.slice();
    let added = 0;
    for (let i = 0; i < this.pickerControls.length; i++) {
      const control = this.pickerControls[i];
      const value = this.pickerValueOf(control);
      if (value === undefined || value === null || !this.selectedKeys.includes(`${control.siid}.${control.piid}`)) {
        continue;
      }
      next.push({
        did: device.did,
        deviceName: device.name,
        siid: control.siid,
        piid: control.piid,
        label: control.label,
        value: value,
        valueText: this.actionValueText(control, value)
      });
      added++;
    }
    if (added === 0) {
      return;
    }
    this.actions = next;
    this.message = '';
    this.pickerDevice = undefined;
    this.pickerControls = [];
    this.pickerValues = [];
    this.showDeviceSheet = false;
  }

  removeAction(index: number): void {
    const next: LocalSceneAction[] = this.actions.slice();
    next.splice(index, 1);
    this.actions = next;
  }

  private timerDaysMask(): string {
    let mask = '';
    for (let i = 0; i < this.timerDays.length; i++) {
      mask += this.timerDays[i] ? '1' : '0';
    }
    return mask;
  }

  toggleTimerDay(index: number): void {
    const next: boolean[] = this.timerDays.slice();
    next[index] = !next[index];
    this.timerDays = next;
  }

  saveScene(): void {
    const name = this.sceneName.trim();
    if (name.length === 0) {
      this.message = '请输入智能名称';
      return;
    }
    if (this.actions.length === 0) {
      this.message = '请至少添加一个设备动作';
      return;
    }
    const mask = this.timerDaysMask();
    if (this.triggerMode === 'timer' && !mask.includes('1')) {
      this.message = '定时执行需选择至少一个重复日';
      return;
    }
    let conditionValue = 0;
    if (this.triggerMode === 'device') {
      if (this.conditionDid.length === 0 || this.conditionSiid < 0 || this.conditionPiid < 0) {
        this.message = '请选择监测设备与属性';
        return;
      }
      conditionValue = Number.parseFloat(this.conditionValueText);
      if (Number.isNaN(conditionValue)) {
        this.message = '请输入有效的条件阈值';
        return;
      }
    }
    const scene: LocalScene = {
      sceneId: `${Date.now()}`,
      name: name,
      actions: this.actions.slice(),
      timerEnabled: this.triggerMode === 'timer',
      timerHour: this.timerSelected.getHours(),
      timerMinute: this.timerSelected.getMinutes(),
      timerDays: mask,
      lastFireDay: '',
      triggerMode: this.triggerMode,
      conditionDid: this.triggerMode === 'device' ? this.conditionDid : undefined,
      conditionDeviceName: this.triggerMode === 'device' ? this.conditionDeviceName : undefined,
      conditionSiid: this.triggerMode === 'device' ? this.conditionSiid : undefined,
      conditionPiid: this.triggerMode === 'device' ? this.conditionPiid : undefined,
      conditionLabel: this.triggerMode === 'device' ? this.conditionLabel : undefined,
      conditionOp: this.triggerMode === 'device' ? this.conditionOp : undefined,
      conditionValue: this.triggerMode === 'device' ? conditionValue : undefined,
      conditionLastMet: false
    };
    const list = LocalSceneStore.load();
    list.push(scene);
    LocalSceneStore.save(list);
    try {
      this.getUIContext().getPromptAction().showToast({ message: `已创建「${name}」` });
    } catch (_err) {
    }
    this.getUIContext().getRouter().back();
  }

  sheetScrollHeight(maxHeight: number): number {
    return Math.min(Math.max(this.sheetScrollBodyHeight, 80), maxHeight);
  }

  trackSheetBodyHeight(area: Area): void {
    const height = area.height;
    if (typeof height === 'number' && height > 0 &&
      Math.abs(height - this.sheetScrollBodyHeight) >= 0.5) {
      this.sheetScrollBodyHeight = height;
    }
  }

  @Builder
  devicePickerSheet() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: this.pickerDevice === undefined
          ? (this.pickerPurpose === 'condition' ? '选择监测设备' : '选择设备')
          : this.pickerDevice.name,
        onClose: () => {
          this.showDeviceSheet = false;
          this.pickerDevice = undefined;
          this.pickerControls = [];
          this.pickerValues = [];
        }
      })

      if (this.pickerDevice === undefined) {
        this.deviceListContent()
      } else {
        this.pickerControlsContent()
      }
    }
    .width('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  /** 设备位置：家庭 · 房间（房间名优先按 did 从云端房间归属反查） */
  private deviceLocationText(device: XiaomiDevice): string {
    const home = device.homeName.trim();
    const byDid = this.roomNamesByDid.get(device.did);
    const byRoomId = this.roomNames.get(device.roomId);
    let room = device.roomName.trim();
    if (byDid !== undefined && byDid.trim().length > 0) {
      room = byDid.trim();
    } else if (byRoomId !== undefined && byRoomId.trim().length > 0) {
      room = byRoomId.trim();
    }
    if (home.length > 0 && room.length > 0) {
      return `${home} · ${room}`;
    }
    if (home.length > 0) {
      return home;
    }
    if (room.length > 0) {
      return room;
    }
    return '未分配房间';
  }

  @Builder
  deviceListContent() {
    Column({ space: 0 }) {
      if (this.devicesLoading) {
        Text('加载中…')
          .fontFamily(this.appFontFamily('加载中…'))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(HwColor.textSecondary)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 24, bottom: 24 })
      } else if (this.devices.length === 0) {
        Column({ space: 8 }) {
          Text('暂无在线设备')
            .fontFamily(this.appFontFamily('暂无在线设备'))
            .fontWeight(this.appFontWeight())
            .fontSize(16)
            .fontColor(HwColor.textPrimary)
          Text('请先返回首页确认设备已加载')
            .fontFamily(this.appFontFamily('请先返回首页确认设备已加载'))
            .fontWeight(this.appFontWeight())
            .fontSize(12)
            .fontColor(HwColor.textSecondary)
        }
        .width('100%')
        .padding({ top: 40, bottom: 40 })
      } else {
        Scroll() {
          Column({ space: 8 }) {
            ForEach(this.devices, (device: XiaomiDevice) => {
              Row({ space: 12 }) {
                Column({ space: 2 }) {
                  Text(device.name)
                    .fontFamily(this.appFontFamily(device.name))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.deviceLocationText(device))
                    .fontFamily(this.appFontFamily(this.deviceLocationText(device)))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(16)
                  .fontColor([MijiaOverviewCardText])
              }
              .width('100%')
              .padding(HwSpace.md)
              .borderRadius(HwRadius.control)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
              .clip(true)
              .onClick(() => {
                this.pickDevice(device);
              })
            }, (device: XiaomiDevice) => device.did)
          }
          .width('100%')
          .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 24 })
          .margin({ top: 12 })
          .onAreaChange((_oldArea: Area, newArea: Area) => {
            this.trackSheetBodyHeight(newArea);
          })
        }
        .width('100%')
        .height(this.sheetScrollHeight(500))
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .constraintSize({ maxHeight: 560 })
  }

  @Builder
  pickerControlsContent() {
    Column({ space: 0 }) {
      if (this.pickerLoading) {
        Text('加载中…')
          .fontFamily(this.appFontFamily('加载中…'))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(HwColor.textSecondary)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 24, bottom: 24 })
      } else if (this.pickerError.length > 0) {
        Column({ space: 8 }) {
          Text(this.pickerError)
            .fontFamily(this.appFontFamily(this.pickerError))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .fontColor(HwColor.danger)
          Button('返回设备列表')
            .buttonStyle(ButtonStyleMode.NORMAL)
            .onClick(() => {
              this.pickerDevice = undefined;
              this.pickerControls = [];
              this.pickerValues = [];
            })
        }
        .width('100%')
        .padding({ top: 24, bottom: 24 })
      } else if (this.pickerControls.length === 0) {
        Column({ space: 8 }) {
          Text('该设备没有可控制的属性')
            .fontFamily(this.appFontFamily('该设备没有可控制的属性'))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .fontColor(HwColor.textSecondary)
          Button('返回设备列表')
            .buttonStyle(ButtonStyleMode.NORMAL)
            .onClick(() => {
              this.pickerDevice = undefined;
              this.pickerControls = [];
              this.pickerValues = [];
            })
        }
        .width('100%')
        .padding({ top: 24, bottom: 24 })
      } else if (this.pickerPurpose === 'condition') {
        Scroll() {
          Column({ space: 10 }) {
            Text('选择要监测的属性（需设备上报数值，例如温度的当前值）')
              .fontFamily(this.appFontFamily('选择要监测的属性'))
              .fontWeight(this.appFontWeight())
              .fontSize(12)
              .fontColor(HwColor.textSecondary)
              .width('100%')
            if (this.conditionCandidates().length === 0) {
              Text('该设备暂无可用的数值属性')
                .fontFamily(this.appFontFamily('该设备暂无可用的数值属性'))
                .fontWeight(this.appFontWeight())
                .fontSize(14)
                .fontColor(HwColor.textSecondary)
                .width('100%')
                .padding({ top: 12, bottom: 12 })
            } else {
              ForEach(this.conditionCandidates(), (control: PropertyControlDescriptor) => {
                Row({ space: 10 }) {
                  Column({ space: 2 }) {
                    Text(control.label)
                      .fontFamily(this.appFontFamily(control.label))
                      .fontWeight(this.appFontWeight())
                      .fontSize(15)
                      .fontColor(HwColor.textPrimary)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(`当前值：${String(this.pickerValueOf(control))}${control.unit !== undefined ? control.unit : ''}`)
                      .fontFamily(this.appFontFamily('当前值'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(HwColor.textSecondary)
                      .maxLines(1)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(16)
                    .fontColor([HwColor.textSecondary])
                }
                .width('100%')
                .padding(HwSpace.md)
                .borderRadius(HwRadius.control)
                .backgroundColor(this.isDarkMode ? '#1FFFFFFF' : '#F2F5FA')
                .onClick(() => {
                  this.selectConditionControl(control);
                })
              }, (control: PropertyControlDescriptor) => `${control.siid}.${control.piid}`)
            }
            Blank().height(8)
          }
          .width('100%')
          .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 12 })
          .margin({ top: 12 })
        }
        .width('100%')
        .height(this.sheetScrollHeight(440))
        .align(Alignment.Top)
        .scrollBar(BarState.Off)

        Row({ space: 12 }) {
          Button('返回设备列表')
            .buttonStyle(ButtonStyleMode.NORMAL)
            .height(44)
            .fontSize(16)
            .fontColor(HwColor.primary)
            .layoutWeight(1)
            .onClick(() => {
              this.pickerDevice = undefined;
              this.pickerControls = [];
              this.pickerValues = [];
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({
          left: HwSpace.lg,
          right: HwSpace.lg,
          top: 8,
          bottom: this.navigationBarHeight + 20
        })
        .backgroundColor(MijiaSheetBackground)
      } else {
        Scroll() {
          Column({ space: 10 }) {
            Text('只添加勾选的动作。调整数值会自动勾选。')
              .fontFamily(this.appFontFamily('只添加勾选的动作。调整数值会自动勾选。'))
              .fontWeight(this.appFontWeight())
              .fontSize(12)
              .fontColor(HwColor.textSecondary)
              .width('100%')

            ForEach(this.pickerControls, (control: PropertyControlDescriptor) => {
              PropertyControl({
                control: control,
                value: this.pickerValueOf(control),
                sceneSelected: this.selectedKeys.includes(`${control.siid}.${control.piid}`),
                onSelectionChanged: (selected: boolean) => {
                  const key = `${control.siid}.${control.piid}`;
                  const value = this.pickerValueOf(control);
                  if (selected && value !== undefined && value !== null) {
                    this.updatePickerValue(control, value);
                  } else {
                    this.selectedKeys = this.selectedKeys.filter((item: string): boolean => item !== key);
                  }
                },
                onChanged: (value: Object) => {
                  this.updatePickerValue(control, value);
                }
              })
            }, (control: PropertyControlDescriptor) => `${control.siid}.${control.piid}`)

            Blank().height(8)
          }
          .width('100%')
          .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 12 })
          .margin({ top: 12 })
          .onAreaChange((_oldArea: Area, newArea: Area) => {
            this.trackSheetBodyHeight(newArea);
          })
        }
        .width('100%')
        .height(this.sheetScrollHeight(440))
        .align(Alignment.Top)
        .scrollBar(BarState.Off)

        // 确认按钮固定在底部，避免控件过多时被滚动内容挤出屏幕
        Row({ space: 12 }) {
          Button('返回设备列表')
            .buttonStyle(ButtonStyleMode.NORMAL)
            .height(44)
            .fontSize(16)
            .fontColor(HwColor.primary)
            .layoutWeight(1)
            .onClick(() => {
              this.pickerDevice = undefined;
              this.pickerControls = [];
              this.pickerValues = [];
            })
          Button(this.selectedKeys.length ? `添加 ${this.selectedKeys.length} 个动作` : '请选择动作')
            .enabled(this.selectedKeys.length > 0)
            .width('55%')
            .height(44)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .backgroundColor(HwColor.primary)
            .fontColor(Color.White)
            .stateEffect(true)
            .onClick(() => {
              this.confirmAddActions();
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({
          left: HwSpace.lg,
          right: HwSpace.lg,
          top: 8,
          bottom: this.navigationBarHeight + 20
        })
        .backgroundColor(MijiaSheetBackground)
      }
    }
    .width('100%')
    .constraintSize({ maxHeight: 560 })
  }

  @Builder
  triggerChip(key: string, label: string) {
    Text(label)
      .fontFamily(this.appFontFamily(label))
      .fontWeight(this.triggerMode === key ? FontWeight.Medium : FontWeight.Normal)
      .fontSize(14)
      .fontColor(this.triggerMode === key ? HwColor.accentText : HwColor.textPrimary)
      .textAlign(TextAlign.Center)
      .height(38)
      .layoutWeight(1)
      .borderRadius(19)
      .backgroundColor(this.triggerMode === key
        ? HwColor.accentFill
        : (this.isDarkMode ? '#1FFFFFFF' : '#F2F5FA'))
      .onClick(() => {
        this.triggerMode = key;
        this.timerEnabled = key === 'timer';
      })
  }

  @Builder
  opChip(key: string, label: string) {
    Text(label)
      .fontFamily(this.appFontFamily(label))
      .fontWeight(this.conditionOp === key ? FontWeight.Medium : FontWeight.Normal)
      .fontSize(14)
      .fontColor(this.conditionOp === key ? HwColor.accentText : HwColor.textPrimary)
      .textAlign(TextAlign.Center)
      .height(36)
      .layoutWeight(1)
      .borderRadius(18)
      .backgroundColor(this.conditionOp === key
        ? HwColor.accentFill
        : (this.isDarkMode ? '#1FFFFFFF' : '#F2F5FA'))
      .onClick(() => {
        this.conditionOp = key;
      })
  }

  @Builder
  triggerModeCard() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        SymbolGlyph($r('sys.symbol.clock')).fontSize(20).fontColor([HwColor.primary])
        Column({ space: 2 }) {
          Text('触发方式')
            .fontFamily(this.appFontFamily('触发方式'))
            .fontWeight(this.appFontWeight())
            .fontSize(16)
            .fontColor(HwColor.textPrimary)
          Text('按定时、设备状态或仅手动执行本智能')
            .fontFamily(this.appFontFamily('按定时、设备状态或仅手动执行本智能'))
            .fontWeight(this.appFontWeight())
            .fontSize(12)
            .fontColor(MijiaOverviewCardText)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        this.triggerChip('timer', '定时触发')
        this.triggerChip('device', '设备状态')
        this.triggerChip('manual', '手动执行')
      }
      .width('100%')
    }
    .width('100%')
    .padding(HwSpace.lg)
    .borderRadius(HwRadius.card)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .clip(true)
  }

  @Builder
  conditionCard() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        SymbolGlyph($r('sys.symbol.thermometer')).fontSize(20).fontColor([HwColor.primary])
        Column({ space: 2 }) {
          Text('当设备状态满足条件时')
            .fontFamily(this.appFontFamily('当设备状态满足条件时'))
            .fontWeight(this.appFontWeight())
            .fontSize(16)
            .fontColor(HwColor.textPrimary)
          Text('每 30 秒检查一次，条件由不满足变为满足时执行一次')
            .fontFamily(this.appFontFamily('每 30 秒检查一次'))
            .fontWeight(this.appFontWeight())
            .fontSize(12)
            .fontColor(MijiaOverviewCardText)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        Text(this.conditionDid.length > 0
          ? `${this.conditionDeviceName} · ${this.conditionLabel}`
          : '选择监测设备与属性')
          .fontFamily(this.appFontFamily('选择监测设备与属性'))
          .fontWeight(this.appFontWeight())
          .fontSize(15)
          .fontColor(this.conditionDid.length > 0 ? HwColor.textPrimary : HwColor.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([HwColor.textSecondary])
      }
      .width('100%')
      .height(48)
      .padding({ left: HwSpace.md, right: HwSpace.md })
      .borderRadius(HwRadius.control)
      .backgroundColor(this.isDarkMode ? '#1FFFFFFF' : '#F2F5FA')
      .onClick(() => {
        this.pickerPurpose = 'condition';
        this.showDeviceSheet = true;
      })

      Row({ space: 8 }) {
        this.opChip('gt', '高于')
        this.opChip('lt', '低于')
        this.opChip('eq', '等于')
      }
      .width('100%')

      Row({ space: 12 }) {
        Text('阈值')
          .fontFamily(this.appFontFamily('阈值'))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(HwColor.textSecondary)
        TextInput({ text: this.conditionValueText, placeholder: '例如 28' })
          .type(InputType.Number)
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .backgroundColor(Color.Transparent)
          .fontColor(HwColor.textPrimary)
          .placeholderColor(MijiaOverviewCardText)
          .onChange((value: string) => {
            this.conditionValueText = value;
          })
      }
      .width('100%')
      .padding({ left: HwSpace.md, right: HwSpace.md })
      .borderRadius(HwRadius.control)
      .backgroundColor(this.isDarkMode ? '#1FFFFFFF' : '#F2F5FA')
    }
    .width('100%')
    .padding(HwSpace.lg)
    .borderRadius(HwRadius.card)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .clip(true)
  }

  @Builder
  actionRow(action: LocalSceneAction, index: number) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(action.deviceName)
          .fontFamily(this.appFontFamily(action.deviceName))
          .fontWeight(this.appFontWeight())
          .fontSize(16)
          .fontColor(HwColor.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${action.label} = ${action.valueText !== undefined ? action.valueText : String(action.value)}`)
          .fontFamily(this.appFontFamily(`${action.label} = ${action.valueText !== undefined ? action.valueText : String(action.value)}`))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(MijiaOverviewCardText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      IconCircleButton({
        symbol: $r('sys.symbol.trash'),
        buttonSize: 32,
        iconSize: 16,
        tint: MijiaOverviewCardText,
        onAction: () => {
          this.removeAction(index);
        }
      })
    }
    .width('100%')
    .padding(HwSpace.md)
    .borderRadius(HwRadius.control)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .clip(true)
  }

  build() {
    HdsNavigation() {
    Stack({ alignContent: Alignment.TopStart }) {
      AppBackground()
      Column() {
        Scroll(this.scroller) {
          Column({ space: 12 }) {
            Blank().height(56 + this.statusBarHeight)

            if (this.message.length > 0) {
              Text(this.message)
                .fontFamily(this.appFontFamily(this.message))
                .fontWeight(this.appFontWeight())
                .fontSize(14)
                .fontColor(HwColor.danger)
                .width('100%')
                .padding({ left: 4, right: 4 })
            }

            Column({ space: 4 }) {
              Text('智能名称')
                .fontFamily(this.appFontFamily('智能名称'))
                .fontWeight(this.appFontWeight())
                .fontSize(12)
                .fontColor(MijiaOverviewCardText)
                .width('100%')
              TextInput({ text: this.sceneName, placeholder: '例如：回家模式' })
                .fontFamily(this.appFontFamily('例如：回家模式'))
                .fontWeight(this.appFontWeight())
                .fontColor(HwColor.textPrimary)
                .placeholderColor(MijiaOverviewCardText)
                .backgroundColor(Color.Transparent)
                .caretColor(MijiaOverviewCardValue)
                .fontSize(16)
                .height(44)
                .width('100%')
                .onChange((value: string) => {
                  this.sceneName = value;
                })
            }
            .width('100%')
            .padding(HwSpace.lg)
            .borderRadius(HwRadius.card)
            .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
            .clip(true)

            Row({ space: 12 }) {
              SymbolGlyph($r('sys.symbol.plus_circle_fill')).fontSize(20).fontColor([HwColor.primary])
              Text('添加设备动作')
                .fontFamily(this.appFontFamily('添加设备动作'))
                .fontWeight(this.appFontWeight())
                .fontSize(16)
                .fontColor(HwColor.textPrimary)
                .layoutWeight(1)
            }
            .width('100%')
            .padding(HwSpace.lg)
            .borderRadius(HwRadius.card)
            .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
            .clip(true)
            .onClick(() => {
              this.pickerPurpose = 'action';
              this.showDeviceSheet = true;
            })
            .bindSheet($$this.showDeviceSheet, this.devicePickerSheet(),
              immersiveSheetOptions(SheetSize.FIT_CONTENT))

            this.triggerModeCard()

            if (this.triggerMode === 'timer') {
            Column({ space: 12 }) {
              Row({ space: 12 }) {
                SymbolGlyph($r('sys.symbol.clock')).fontSize(20).fontColor([HwColor.primary])
                Column({ space: 2 }) {
                  Text('定时执行')
                    .fontFamily(this.appFontFamily('定时执行'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text('到达设定时刻后自动执行本智能')
                    .fontFamily(this.appFontFamily('到达设定时刻后自动执行本智能'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              if (true) {
                Text('触发时刻')
                  .fontFamily(this.appFontFamily('触发时刻'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(12)
                  .fontColor(MijiaOverviewCardText)
                  .width('100%')
                TimePicker({ selected: this.timerSelected })
                  .useMilitaryTime(true)
                  .disappearTextStyle({ color: HwColor.textSecondary, font: { size: 13 } })
                  .textStyle({ color: HwColor.textSecondary, font: { size: 15 } })
                  .selectedTextStyle({ color: HwColor.textPrimary, font: { size: 19, weight: FontWeight.Medium } })
                  .height(120)
                  .width('100%')
                  .onChange((value: TimePickerResult) => {
                    const next = new Date();
                    next.setHours(value.hour, value.minute, 0, 0);
                    this.timerSelected = next;
                  })
                Text('重复日')
                  .fontFamily(this.appFontFamily('重复日'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(12)
                  .fontColor(MijiaOverviewCardText)
                  .width('100%')
                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(this.timerDayLabels, (label: string, index: number) => {
                    Text(label)
                      .fontFamily(this.appFontFamily(label))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(this.timerDays[index] ? Color.White : MijiaOverviewCardText)
                      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                      .borderRadius(14)
                      .backgroundColor(this.timerDays[index] ? HwColor.primary : '#24FFFFFF')
                      .margin({ right: 8, bottom: 8 })
                      .onClick(() => {
                        this.toggleTimerDay(index);
                      })
                  }, (label: string) => label)
                }
                .width('100%')
              }
            }
            .width('100%')
            .padding(HwSpace.lg)
            .borderRadius(HwRadius.card)
            .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
            .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
            .clip(true)
            }

            if (this.triggerMode === 'device') {
              this.conditionCard()
            }

            if (this.actions.length > 0) {
              Text(`动作（${this.actions.length}）`)
                .fontFamily(this.appFontFamily(`动作（${this.actions.length}）`))
                .fontWeight(this.appFontWeight())
                .fontSize(14)
                .fontColor(MijiaOverviewCardText)
                .width('100%')
                .padding({ left: 4, right: 4 })

              ForEach(this.actions, (action: LocalSceneAction, index: number) => {
                this.actionRow(action, index)
              }, (action: LocalSceneAction, index: number) => `${action.did}_${action.siid}_${action.piid}_${index}`)
            }

            Blank().height(HwSpace.xl)

            Button('保存智能')
              .width('100%')
              .height(46)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .backgroundColor(HwColor.primary)
              .fontColor(Color.White)
              .stateEffect(true)
              .onClick(() => {
                this.saveScene();
              })

            Blank().height(HwSpace.xl)
          }
          .width('100%')
          .constraintSize({ maxWidth: 1080 })
          .padding({ left: HwSpace.lg, right: HwSpace.lg, top: HwSpace.lg, bottom: HwSpace.xl })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)

    }
    .width('100%')
    .height('100%')
    .backgroundColor(HwColor.background)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      style: gradientBlurStyle(this.isDarkMode),
      content: {
        title: { mainTitle: '创建智能' },
        backIcon: {
          label: '返回',
          icon: $r('sys.symbol.chevron_backward'),
          type: IconStyleMode.NORMAL,
          isEnabled: true,
          action: () => {
            this.getUIContext().getRouter().back();
          }
        }
      }
    })
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(false)
    .bindToScrollable([this.scroller])
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
  }
}
