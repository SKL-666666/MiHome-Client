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

import { gradientBlurStyle } from '../utils/NavTitleBar';
import { channelKey, splitSetting, switchChannels, SwitchChannel } from '../utils/HomeSwitch';
import { userMessage } from '../models/XiaomiErrors';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { HdsNavDestination, IconStyleMode } from '@kit.UIDesignKit';
import {
  ComponentContent,
  SymbolGlyphModifier
} from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import {
  TankMode, tankModes,
  actionInput,
  switchState,
  ActionControlDescriptor,
  ActionArgumentDescriptor,
  buildServiceActions,
  buildServiceControls,
  CapabilityControlType,
  dedupeControlLabels,
  markPrimaryPower,
  PropertyControlDescriptor,
  resolveServiceDisplayNames,
  translateMiotText
} from '../components/CapabilityRenderer';
import { celsiusToFahrenheit, isCelsiusUnit } from '../utils/TemperatureDisplay';
import { TankPlan, TankTimerKind, pumpWarnings } from '../cloud/TankTimer';
import { TankPlans } from '../components/TankPlans';
import { PropertyControl } from '../components/PropertyControl';
import { SheetTitleBar } from '../components/SheetTitleBar';
import { DeviceController } from '../controllers/DeviceController';
import { DevicePropertyParam, DevicePropertyResult } from '../controllers/DeviceTransport';
import { DeviceEvent } from '../events/DeviceEventBus';
import { MIoTSpecInstance } from '../models/MIotSpecModels';
import { isRouterDevice, routerAddress, XiaomiDevice, XiaomiHome } from '../models/XiaomiHomeModels';
import { deviceSymbol } from '../utils/DeviceSymbol';
import { deviceIconService } from '../services/DeviceIconService';
import { RouterPanel } from '../components/RouterPanel';
import { RouterMetric, RouterStatus, routerMetrics, routerStatus } from '../utils/RouterStatus';
import { WidgetSyncService } from '../services/WidgetSyncService';
import { parseFiniteSensorNumber, StoredSensorReading, widgetWaterTemperature } from '../utils/WidgetSensorUtils';
import { xiaomiDataService } from '../services/XiaomiDataService';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { Logger } from '../utils/Logger';
import { HwColor, HwRadius, HwSpace, HwSurfaceDark, HwSurfaceLight, MijiaOverviewCard, MijiaOverviewCardPressed, MijiaOverviewCardText, MijiaOverviewCardValue, MijiaSheetBackground } from '../utils/DesignTokens';
import { AppBackground } from '../components/AppBackground';
import { IconCircleButton } from '../components/IconCircleButton';
import { AboutDeviceRouteParam, DeviceDetailRouteParam, VideoPlayerRouteParam } from '../models/NavRouteParams';
import { RoomStore, UserRoom } from '../storage/RoomStore';
import { AppSettingsStore } from '../storage/AppSettingsStore';
import { tankDays, tankRangeValid, tankColorChannel, tankFilterText, tankLabels, tankMask, tankReading, tankSectionNames, tankTempSaveOrder, tankWarningBits,
  tankWarnings, validTankPeriod } from '../utils/TankDisplay';
import { DeviceOverrideStore } from '../storage/DeviceOverrideStore';
import { HarmonyShareService, SmartSharePayload } from '../services/HarmonyShareService';
import { Haptic } from '../utils/Haptic';
import {
  airerMotorMatchScore,
  airerMotorValue,
  airerMotionKindFromLabel,
  airerTextHasWord
} from '../utils/AirerControl';
import {
  isWirelessModeValue,
  switchModePlans,
  triggerWirelessClick,
  wirelessPlanForPower,
  WirelessSwitchPlan
} from '../utils/SwitchMode';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  immersiveSheetOptions,
  sheetSurfaceGradient,
  surfaceCardBackground
} from '../utils/SystemMaterial';

interface PropertyValueState {
  key: string;
  value: Object | undefined;
}

interface RecentWriteState {
  value: Object;
  at: number;
}

interface PendingWriteState {
  control: PropertyControlDescriptor;
  key: string;
  target: Object;
  previous: Object | undefined;
  attempts: number;
  generation: number;
  lastActual: Object | undefined;
  sendError: string;
  timer: number;
}

interface DeviceControlSection {
  id: number;
  title: string;
  controls: PropertyControlDescriptor[];
}

interface ActionArgumentValueState {
  key: string;
  value: Object | undefined;
}

/** 属性卡片布局项：single 为 1×1，group 为 1×2（合并同服务只读读数） */
interface ControlLayoutItem {
  key: string;
  kind: 'single' | 'group';
  controls: PropertyControlDescriptor[];
}

interface TrendPoint {
  label: string;
  value: number;
  ts: number;
}

interface TrendCandidate {
  key: string;
  label: string;
}

interface PurifierModeItem {
  key: string;
  label: string;
  iconKind: string;
  value: Object;
  selected: boolean;
}

/** 管理弹窗中的本地房间选项 */
interface ManageRoomOption {
  id: string;
  title: string;
}

@Builder
export function DeviceDetailBuilder(name: string, param: Object) {
  DeviceDetailPage({ did: (param as DeviceDetailRouteParam).did })
}

@Component
export struct DeviceDetailPage {
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
  @StorageLink('backgroundImage') wallpaperImage: string = '';
  @StorageLink('wallpaperPreset') wallpaperPreset: string = '';
  @StorageLink('cardsFromTop') cardsFromTop: boolean = true;
  @StorageLink('fontMode') fontMode: string = 'system';
  @StorageLink('fontFamilyEn') fontFamilyEn: string = 'system';
  @StorageLink('fontFamilyZh') fontFamilyZh: string = 'system';

  private appFontFamily(content: string): string {
    return resolveAppFontFamily(content, this.fontMode, this.fontFamilyZh, this.fontFamilyEn);
  }
  @StorageLink('fontWeightMode') fontWeightMode: string = 'system';
  @StorageLink('fontWeightValue') fontWeightValue: number = 400;

  private appFontWeight(): number {
    return this.fontWeightMode === 'custom' ? this.fontWeightValue : 400;
  }
  @Consume('pageInfos') pageInfos: NavPathStack;
  @Prop did: string = '';
  private scroller: Scroller = new Scroller();
  @State deviceName: string = '';
  @State sensorPageMode: boolean = false;
  @State purifierPageMode: boolean = false;
  @State deviceIconUrl: string = '';
  @State deviceIconLoadFailed: boolean = false;
  @StorageProp('temperatureFahrenheit') temperatureFahrenheit: boolean = false;
  @State controls: PropertyControlDescriptor[] = [];
  @State extendedControls: PropertyControlDescriptor[] = [];
  @State homeChannels: SwitchChannel[] = [];
  @State visibleKeys: string[] = [];
  @StorageLink('homeSwitchVersion') homeSwitchVersion: number = 0;
  @State showExtended: boolean = false;
  @State showCardEditor: boolean = false;
  @State sheetScrollBodyHeight: number = 200;
  @State selectedCardKeys: string[] = [];
  // 明面分区：电源（整排）/ 模式类选择（整排）/ 小控件（1×1）/ 只读读数（合并大卡）
  @State powerControlList: PropertyControlDescriptor[] = [];
  @State selectControlList: PropertyControlDescriptor[] = [];
  @State smallControlList: PropertyControlDescriptor[] = [];
  @State readoutControlList: PropertyControlDescriptor[] = [];
  @State actions: ActionControlDescriptor[] = [];
  @State values: PropertyValueState[] = [];
  @State deviceControlSections: DeviceControlSection[] = [];
  @State extendedDeviceSections: DeviceControlSection[] = [];
  @State detailKind: string = '';
  @State pumpPlans: TankPlan[] = [];
  @State feedPlans: TankPlan[] = [];
  @State tankDrafts: PropertyValueState[] = [];
  @State tankPrevious: PropertyValueState[] = [];
  @State previewRgb: number | undefined = undefined;
  @State showTankDiagnostics: boolean = false;
  @State lightModes: TankMode[] = [];
  private propertyWriteVersion: number = 0;
  private propertyWriteVersions: Map<string, number> = new Map();
  private recentWrites: Map<string, RecentWriteState> = new Map();
  private postWriteRefreshTimers: number[] = [];
  private pendingWrites: Map<string, PendingWriteState> = new Map();
  private wirelessPlans: WirelessSwitchPlan[] = [];
  private airerFastPollTimer: number = -1;
  private airerFastPollInFlight: boolean = false;
  private airerFastPolling: boolean = false;
  private airerPollStartedAt: number = 0;
  private airerObservedMoving: boolean = false;
  private airerSmoothTimer: number = -1;
  private airerSmoothTarget: number | undefined = undefined;
  private airerLastPolledPosition: number | undefined = undefined;
  private airerStablePositionPolls: number = 0;
  private deviceSpec: MIoTSpecInstance | null = null;
  private pendingSilentRefresh: boolean = false;
  private isPageAlive: boolean = false;
  private powerCandidates: PropertyCandidate[] = [];
  private unsubscribeProperty?: () => void;
  @State writingProperties: string[] = [];
  @State airerMotionKind: string = '';
  @State airerDisplayPosition: number | undefined = undefined;
  @State loading: boolean = true;
  @State lastReply: string = '';
  private unsubscribeReply?: () => void;
  @State refreshing: boolean = false;
  @State refreshInFlight: boolean = false;
  @State offline: boolean = false;
  @State errorMessage: string = '';
  @State actionLoadingKey: string = '';
  @State actionArgumentValues: ActionArgumentValueState[] = [];
  @State todayEnergy: string = '';
  @State monthEnergy: string = '';
  @State currentPower: string = '';
  @State showPowerInfo: boolean = false;
  @State trendPoints: TrendPoint[] = [];
  @State trendTitle: string = '';
  @State trendGranularity: string = 'day';
  @State trendPointsHumidity: TrendPoint[] = [];
  @State trendLoading: boolean = false;
  private officialChartW: number = 0;
  private officialTempCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private officialHumCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  @State showManageSheet: boolean = false;
  @State showMoreSheet: boolean = false;
  @State manageName: string = '';
  @State manageKeys: Record<string, string> = {};
  @State manageChannelRooms: Record<string, string> = {};
  @State manageCloudRoomNames: string[] = [];
  @State names: Record<string, string> = {};
  @StorageProp('deviceNameVersion') @Watch('refreshNames') deviceNameVersion: number = 0;
  @State manageRoomId: string = '';
  @State manageRooms: ManageRoomOption[] = [];
  @State manageCurrentRoom: string = '';
  @State manageFavorite: boolean = false;
  private trendDevice: XiaomiDevice | null = null;
  private trendSpec: MIoTSpecInstance | null = null;
  @StorageProp('navigationBarHeight') navigationBarHeight: number = 0;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageProp('isWearable') isWearable: boolean = false;

  @State routerDevice: XiaomiDevice | null = null;
  @State routerReading: RouterStatus = {};
  @State routerRefresh: number = 0;
  private metrics: RouterMetric[] = [];
  private device: XiaomiDevice | null = null;
  private controller: DeviceController | null = null;

  private topOffset(): number {
    return (this.isWearable ? 52 : 56) + this.statusBarHeight;
  }

  private isCameraDevice(): boolean {
    if (this.device === null) {
      return false;
    }
    const text = `${this.device.model} ${this.device.urn} ${this.device.name}`.toLowerCase();
    return text.includes('camera') || text.includes('.ipc.') || text.includes('cctv') ||
      text.includes('摄像头') || text.includes('摄像机') || text.includes('猫眼') ||
      text.includes('门铃') || text.includes('监控');
  }

  @Builder
  cameraNoticeBanner() {
    Row({ space: 12 }) {
      Image($r('app.media.ic_dev_camera'))
        .width(32)
        .height(32)
        .objectFit(ImageFit.Contain)

      Column({ space: 2 }) {
        Text('观看实时画面')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
        Text('通过米家云端配对 + CS2 中继 P2P 拉取直播流，点击进入。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(HwColor.textSecondary)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_forward'))
        .fontSize(16)
        .fontColor([HwColor.textSecondary])
    }
    .width('100%')
    .padding(14)
    .borderRadius(HwRadius.large)
    .backgroundColor(this.isDarkMode ? HwSurfaceDark : HwSurfaceLight)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      if (this.device !== null) {
        this.pageInfos.pushPathByName('videoPlayer', new VideoPlayerRouteParam(this.device.did));
      }
    })
  }

  private detailPadding(): number {
    return this.isWearable ? 12 : HwSpace.lg;
  }

  private async loadDeviceIcon(device: XiaomiDevice): Promise<void> {
    this.deviceIconLoadFailed = false;
    this.deviceIconUrl = '';
    if (device.icon.length > 0) {
      this.deviceIconUrl = device.icon;
      return;
    }
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const cached = deviceIconService.getCachedIconUrl(device.model, context);
      if (cached.length > 0) {
        this.deviceIconUrl = cached;
        return;
      }
      const url = await deviceIconService.resolveIconUrl(device.model, context);
      if (this.isPageAlive && this.device?.did === device.did && url.length > 0) {
        this.deviceIconUrl = url;
      }
    } catch (_err) {
    }
  }

  @Builder
  deviceImage(size: number) {
    if (this.deviceIconUrl.length > 0 && !this.deviceIconLoadFailed) {
      Image(this.deviceIconUrl)
        .width(size)
        .height(size)
        .objectFit(ImageFit.Contain)
        .onError(() => {
          this.deviceIconLoadFailed = true;
        })
    } else {
      Image(deviceSymbol(this.device?.model ?? '', this.deviceName))
        .width(size)
        .height(size)
        .objectFit(ImageFit.Contain)
    }
  }

  aboutToAppear(): void {
    this.isPageAlive = true;
    FeedbackLogService.setCurrentPage('设备详情页');
    const bus = xiaomiDataService.getEventBus();
    this.lastReply = bus.lastReply(this.did);
    this.unsubscribeReply = bus.subscribe('command_reply', (event: DeviceEvent) => {
      if (event.did === this.did) this.lastReply = bus.lastReply(this.did);
    });
    this.unsubscribeProperty = xiaomiDataService.getEventBus().subscribe('property_changed', (event: DeviceEvent) => {
      if (!this.isPageAlive || event.did !== this.did) {
        return;
      }
      const prop = event.payload as DevicePropertyResult;
      const key = `${prop.siid}.${prop.piid}`;
      if (this.writingProperties.includes(key) || this.pendingWrites.has(key)) {
        return;
      }
      if (this.controls.concat(this.extendedControls).some((c: PropertyControlDescriptor) =>
        `${c.siid}.${c.piid}` === key)) {
        this.updateValueState(key, prop.value);
        this.syncDeviceHarmonyShare();
      }
    });
    this.loadDevice();
  }

  aboutToDisappear(): void {
    this.isPageAlive = false;
    this.clearPostWriteRefreshTimer();
    this.clearPendingWrites();
    this.stopAirerFastPolling();
    this.stopAirerSmooth();
    this.unsubscribeReply?.();
    this.unsubscribeProperty?.();
    this.unsubscribeProperty = undefined;
    HarmonyShareService.setPayload(null);
  }

  private clearPostWriteRefreshTimer(): void {
    for (let i = 0; i < this.postWriteRefreshTimers.length; i++) {
      clearTimeout(this.postWriteRefreshTimers[i]);
    }
    this.postWriteRefreshTimers = [];
  }

  private schedulePostWriteRefresh(followUpDelayMs: number = 700, immediate: boolean = true): void {
    this.clearPostWriteRefreshTimer();
    if (!this.isPageAlive || this.offline || this.controller === null) {
      return;
    }
    if (immediate) {
      this.refreshValues(true);
    }
    const first = Math.max(250, Math.min(followUpDelayMs, 500));
    const second = Math.max(900, followUpDelayMs + 300);
    const delays: number[] = [first, second, 2150];
    for (let i = 0; i < delays.length; i++) {
      const timer = setTimeout(() => {
        if (!this.isPageAlive || this.offline || this.controller === null) {
          return;
        }
        this.refreshValues(true);
      }, delays[i]);
      this.postWriteRefreshTimers.push(timer);
    }
  }

  private buildDeviceSharePayload(): SmartSharePayload {
    const name = this.deviceName.length > 0 ? this.deviceName : (this.device?.name ?? '智能设备');
    let status = this.offline ? '当前离线' : '在线';
    if (!this.offline) {
      if (this.detailKind === 'tank') {
        const temp = this.tankTempValueText();
        const powerText = this.powerControlList.length > 0 && this.powerState(this.powerControlList[0]) === true
          ? '已开启' : '待机';
        status = temp.length > 0 ? `当前水温 ${temp}${this.temperatureFahrenheit ? '°F' : '°C'} · ${powerText}` : powerText;
      } else if (this.detailKind === 'light') {
        status = this.isMainPowerOn() ? `已开启 · ${this.lightHeroSubtitle()}` : '已关闭';
      } else if (this.powerControlList.length > 0) {
        status = this.powerState(this.powerControlList[0]) === true ? '已开启' : '已关闭';
      }
    }
    const deepLink = this.did.length > 0 ? `zhiju://device?did=${this.did}` : 'zhiju://home';
    return {
      title: `米居 · ${name}`,
      description: status,
      content: `【米居】${name}\n状态：${status}\n直达指令：${deepLink}`
    };
  }

  private syncDeviceHarmonyShare(): void {
    if (this.did.length > 0) {
      HarmonyShareService.setPayload(this.buildDeviceSharePayload());
    }
  }

  private shareCurrentDevice(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    HarmonyShareService.openSystemShare(ctx, this.buildDeviceSharePayload()).then((ok: boolean) => {
      if (!ok) {
        this.getUIContext().getPromptAction().showToast({ message: '当前设备暂不支持系统分享' });
      }
    });
  }

  async loadDevice(): Promise<void> {
    this.loading = true;
    this.controller = null;
    this.errorMessage = '';
    this.offline = false;
    try {
      if (this.did.length === 0) {
        throw new Error('缺少设备编号，请返回设备列表重试');
      }
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const cached = !this.routerDevice ? WidgetSyncService.loadCachedDevices(context)[this.did] : undefined;
      const device = cached && isRouterDevice(cached) ? cached : (await xiaomiDataService.getDevices())[this.did];
      if (device === undefined) {
        throw new Error('未找到设备，请刷新设备列表');
      }
      this.device = device;
      this.sensorPageMode = this.officialSensorPage();
      if (device.model === 'hfjh.fishbowl.m100') {
        const previousDays = AppSettingsStore.getNumber('tankDays.' + this.did, -1);
        if (previousDays === tankMask(previousDays, 127)) this.tankPrevious = [{ key: '8.3', value: previousDays }];
      }
      this.refreshNames();
      this.sensorPageMode = this.officialSensorPage();
      this.purifierPageMode = this.officialPurifierPage();
      if (isRouterDevice(device)) {
        this.routerDevice = device;
        if (device.did.startsWith('miwifi.')) return;
      }
      this.offline = !device.online;
      this.loadDeviceIcon(device);
      FeedbackLogService.recordOperation('PAGE',
        `设备详情: did=${device.did} model=${device.model} 在线=${device.online ? '是' : '否'}`);
      // 离线时同样加载缓存规格与控制项，仅跳过实时读数与控制器；界面置灰不可操作
      const spec = await xiaomiDataService.getDeviceSpecForDeviceCached(device, context);
      if (this.routerDevice) this.metrics = routerMetrics(spec, this.did);
      this.homeChannels = switchChannels(spec);
      this.wirelessPlans = switchModePlans(spec);
      const selected = AppSettingsStore.getStringArray(splitSetting(device.did), []);
      this.visibleKeys = this.homeChannels.map(channel => channel.id).filter(id => selected.includes(id));
      this.logSpecSummary(device, spec);
      this.splitControls(this.buildControls(spec));
      this.detailKind = spec.urn.includes(':device:fish-tank:') || device.urn.includes(':device:fish-tank:') ||
        device.model.includes('.fishbowl.') ? 'tank' :
        (spec.urn.includes(':device:light:') || device.model.includes('.light.') ? 'light' : '');
      if (this.homeChannels.length) this.detailKind = 'panel';
      if (spec.name === 'fan' || spec.name === 'air-purifier') this.detailKind = spec.name;
      this.pruneControlsForKind(spec);
      this.deviceSpec = spec;
      this.loadCardSelection();
      this.rebuildCardSections();
      this.extendedDeviceSections = this.buildDeviceSections(spec, this.extendedControls);
      this.actions = this.buildActions(spec);
      this.buildValueStates(this.controls.concat(this.extendedControls));
      this.buildActionArgumentStates(this.actions);
      if (device.online) {
        this.controller = await xiaomiDataService.getDeviceController(this.routerDevice ? undefined : device);
        await this.refreshValues();
        if (!this.routerDevice) this.recordDeviceValues();
        this.loading = false;
        if (this.routerDevice) return;
        await this.loadPowerInfo(device, spec);
        // 趋势图仅温湿度计加载，其余设备不再请求统计
        if (this.isTempHumiditySensor(device)) {
          this.trendGranularity = 'hour';
          await this.loadTrendInfo(device, spec);
        }
      }
    } catch (err) {
      this.errorMessage = userMessage(err as Error, '无法加载设备功能，请检查网络后重试');
      Logger.error('load device detail failed, %{public}s', String(err));
    } finally {
      this.loading = false;
      this.refreshing = false;
      this.syncDeviceHarmonyShare();
    }
  }

  private recordDeviceValues(): void {
    const parts: string[] = [];
    for (let i = 0; i < this.values.length; i++) {
      const state = this.values[i];
      const valueText = state.value === undefined ? 'undefined' : JSON.stringify(state.value);
      parts.push(`${state.key}=${valueText}`);
    }
    FeedbackLogService.recordOperation('PAGE', `设备详情页属性: ${parts.join(' | ')}`);
  }

  /** 诊断日志：输出 spec 服务/属性清单（键/读写），用于精准修正标签与常用分级 */
  private logSpecSummary(device: XiaomiDevice, spec: MIoTSpecInstance): void {
    const parts: string[] = [];
    for (let i = 0; i < spec.services.length; i++) {
      const service = spec.services[i];
      const segments = service.type.split(':');
      const serviceKey = segments.length >= 4 ? segments[3] : service.type;
      const props: string[] = [];
      for (let j = 0; j < service.properties.length; j++) {
        const prop = service.properties[j];
        const propSegments = prop.type.split(':');
        const propKey = propSegments.length >= 4 ? propSegments[3] : prop.type;
        const access = `${prop.readable ? 'r' : ''}${prop.writable ? 'w' : ''}`;
        props.push(`${prop.iid}:${propKey}(${access})`);
      }
      parts.push(`s${service.iid}:${serviceKey}{${props.join(',')}}`);
    }
    Logger.info('spec summary did=%{public}s model=%{public}s urn=%{public}s :: %{public}s',
      device.did, device.model, device.urn, parts.join(' | '));
  }

  buildControls(spec: MIoTSpecInstance): PropertyControlDescriptor[] {
    const result: PropertyControlDescriptor[] = [];
    // 多实例服务（排插多路、多键墙开）先编号（开关1/开关2…）再参与去重；
    // 去重键为 siid.piid + 类型 + 格式：同一属性重复声明只保留第一个，
    // 不同属性即使标签相同（如多路开关都叫"开关"）也不会被误隐藏。
    const displayNames = resolveServiceDisplayNames(spec.services);
    const seen = new Set<string>();
    for (let i = 0; i < spec.services.length; i++) {
      const controls = buildServiceControls(spec.services[i], displayNames, this.device?.model);
      for (let j = 0; j < controls.length; j++) {
        if (this.routerDevice) {
          const prop = spec.services[i].properties.find(p => p.iid === controls[j].piid);
          if (this.metrics.some(m => m.siid === controls[j].siid && m.piid === controls[j].piid) ||
            (prop && /password|passwd|token|secret/.test(prop.name))) continue;
        }
        const signature = `${controls[j].siid}.${controls[j].piid}|${controls[j].type}|${controls[j].format}`;
        if (seen.has(signature)) {
          continue;
        }
        seen.add(signature);
        result.push(controls[j]);
      }
    }
    markPrimaryPower(result);
    if (this.device?.model === 'hfjh.fishbowl.m100') {
      for (const control of result) {
        const key = control.siid + '.' + control.piid;
        control.label = tankLabels[key] ?? control.label;
        control.isCommon = [2, 10, 11, 15].includes(control.siid);
        if (key === '6.2') control.unit = '份';
        if (key === '4.6') control.unit = '%';
      }
    } else {
      dedupeControlLabels(result);
    }
    // 多键面板没有总开关，独立按键名不参与控件自动编号。
    for (const channel of this.homeChannels) {
      const control = result.find(item => item.siid === channel.siid && item.piid === channel.piid);
      if (control) {
        control.isPower = false;
        control.isCommon = true;
        control.label = this.keyName(channel);
      }
    }
    return result;
  }

  /**
   * 按 isCommon 把属性拆成明面常用区与「更多功能」折叠区。
   * 兜底保护：常用区没有任何可写控制而设备本身有可写属性时，不折叠、全部平铺，
   * 避免未知品类设备详情页空白。
   */
  private splitControls(all: PropertyControlDescriptor[]): void {
    const common: PropertyControlDescriptor[] = [];
    const extended: PropertyControlDescriptor[] = [];
    let commonWritable = 0;
    let anyWritable = 0;
    for (let i = 0; i < all.length; i++) {
      const control = all[i];
      if (control.writable) {
        anyWritable++;
      }
      if (control.isCommon) {
        common.push(control);
        if (control.writable) {
          commonWritable++;
        }
      } else {
        extended.push(control);
      }
    }
    let layout = common;
    if (common.length === 0 || (commonWritable === 0 && anyWritable > 0)) {
      // 兜底保护：常用区没有可写控制时全部平铺，避免未知品类设备详情页空白
      layout = all;
      extended.length = 0;
    }
    this.controls = layout;
    this.extendedControls = extended;
    this.showExtended = false;
    // 除智能插座/排插外，消歧产生的「开关·N」重复开关收纳进折叠区
    if (!this.isPlugDevice() && !this.homeChannels.length) {
      for (let i = layout.length - 1; i >= 0; i--) {
        if (/·\d+$/.test(layout[i].label)) {
          extended.push(layout[i]);
          layout.splice(i, 1);
        }
      }
    }
    this.partitionLayoutControls(layout);
  }

  /** 插座/排插判断：多路插孔的编号开关（开关1/开关2…）保留在明面 */
  private isPlugDevice(): boolean {
    if (this.device === null) {
      return false;
    }
    const text = `${this.device.model} ${this.device.name}`.toLowerCase();
    return text.includes('plug') || text.includes('socket') || text.includes('outlet') ||
      text.includes('插座') || text.includes('排插') || text.includes('插线板');
  }

  /** 明面分区：电源整排卡、模式类选择整排卡、其余 1×1 小卡、只读读数合并大卡 */
  private partitionLayoutControls(controls: PropertyControlDescriptor[]): void {
    this.powerControlList = [];
    this.selectControlList = [];
    this.smallControlList = [];
    this.readoutControlList = [];
    for (let i = 0; i < controls.length; i++) {
      const control = controls[i];
      if (control.isPower && control.type === CapabilityControlType.TOGGLE) {
        this.powerControlList.push(control);
      } else if (control.type === CapabilityControlType.SELECT) {
        this.selectControlList.push(control);
      } else if (control.type === CapabilityControlType.READOUT && !control.writable) {
        this.readoutControlList.push(control);
      } else {
        this.smallControlList.push(control);
      }
    }
  }

  buildActions(spec: MIoTSpecInstance): ActionControlDescriptor[] {
    const result: ActionControlDescriptor[] = [];
    const displayNames = resolveServiceDisplayNames(spec.services);
    for (let i = 0; i < spec.services.length; i++) {
      const actions = buildServiceActions(spec.services[i], displayNames);
      for (let j = 0; j < actions.length; j++) {
        result.push(actions[j]);
      }
    }
    return result;
  }

  buildValueStates(controls: PropertyControlDescriptor[]): void {
    const states: PropertyValueState[] = [];
    for (let i = 0; i < controls.length; i++) {
      states.push({
        key: `${controls[i].siid}.${controls[i].piid}`,
        value: undefined
      });
    }
    this.values = states;
  }

  buildActionArgumentStates(actions: ActionControlDescriptor[]): void {
    const states: ActionArgumentValueState[] = [];
    for (let i = 0; i < actions.length; i++) {
      const args = actions[i].arguments;
      for (let j = 0; j < args.length; j++) {
        const arg = args[j];
        let defaultValue: Object | undefined = undefined;
        if (arg.format === 'bool') {
          defaultValue = false;
        }
        states.push({
          key: `${actions[i].siid}.${actions[i].aiid}.${arg.piid}`,
          value: defaultValue
        });
      }
    }
    this.actionArgumentValues = states;
  }

  private refreshDevice(): void {
    if (this.routerDevice) {
      this.routerRefresh++;
      if (this.loading || this.did.startsWith('miwifi.')) {
        this.refreshing = false;
        return;
      }
    }
    if (this.offline || this.controller === null) {
      if (!this.loading) {
        this.loadDevice();
      }
      return;
    }
    this.refreshValues();
  }

  async refreshValues(silent: boolean = false): Promise<void> {
    if (this.refreshInFlight) {
      if (silent) {
        this.pendingSilentRefresh = true;
      }
      return;
    }
    this.refreshInFlight = true;
    if (!silent) {
      this.errorMessage = '';
      this.refreshing = true;
    }
    try {
      if (this.controller === null || this.offline) {
        return;
      }
      const params: DevicePropertyParam[] = this.metrics.slice();
      // 折叠区属性同样参与取值，展开「更多功能」时读数立即可见
      const allControls = this.controls.concat(this.extendedControls);
      for (let i = 0; i < allControls.length; i++) {
        if (!allControls[i].readable) {
          continue;
        }
        params.push({
          did: this.did,
          siid: allControls[i].siid,
          piid: allControls[i].piid
        });
      }
      if (params.length === 0) {
        return;
      }
      const readVersion = this.propertyWriteVersion;
      const results: DevicePropertyResult[] = await this.controller.getProperties(this.did, params);
      if (!this.isPageAlive) {
        return;
      }
      if (this.routerDevice) this.routerReading = routerStatus(this.metrics, results);
      const valueMap = new Map<string, Object | undefined>();
      for (let i = 0; i < results.length; i++) {
        valueMap.set(`${results[i].siid}.${results[i].piid}`, results[i].value);
      }
      const newValues: PropertyValueState[] = [];
      const now = Date.now();
      for (let i = 0; i < allControls.length; i++) {
        const control = allControls[i];
        const key = `${control.siid}.${control.piid}`;
        const serverValue = valueMap.get(key);
        const recent = this.recentWrites.get(key);
        let guardRecent = false;
        if (recent !== undefined) {
          if (serverValue === recent.value || now - recent.at > 2000) {
            this.recentWrites.delete(key);
          } else {
            guardRecent = true;
          }
        }
        const keepCurrent = this.writingProperties.includes(key) || this.pendingWrites.has(key) ||
          (this.propertyWriteVersions.get(key) ?? 0) > readVersion ||
          guardRecent;
        newValues.push({ key: key, value: keepCurrent || !control.readable
          ? this.getValue(control) : serverValue });
      }
      this.values = newValues;
      if (this.isAirerDevice()) {
        this.onAirerValuesRefreshed();
      }
      if (this.device?.model === 'hfjh.fishbowl.m100') {
        const water = widgetWaterTemperature(this.device.model);
        if (water) {
          const temperature = parseFiniteSensorNumber(valueMap.get(water.siid + '.' + water.piid));
          if (temperature !== undefined) {
            const readings: Record<string, StoredSensorReading> = {};
            readings[this.did] = { tempValue: temperature, tempUnit: water.unit, tempUpdatedAt: now };
            WidgetSyncService.saveSensorSnapshot(this.getUIContext().getHostContext() as common.UIAbilityContext, {}, readings);
          }
        }
        const mode = allControls.find((c: PropertyControlDescriptor) => c.siid === 15 && c.piid === 2);
        if (mode && (valueMap.get('4.1') || !this.lightModes.length)) {
          this.lightModes = tankModes(valueMap.get('4.1'), mode.optionValues);
        }
      }
      if (!silent && !this.routerDevice && !newValues.some((item: PropertyValueState): boolean => item.value !== undefined && item.value !== null)) {
        this.errorMessage = '暂未读到设备状态，下拉可重试';
      }
      this.syncDeviceHarmonyShare();
      if (this.powerCandidates.length > 0 && this.showPowerInfo) {
        this.refreshCurrentPower();
      }
    } catch (err) {
      if (this.routerDevice) this.routerReading = {};
      if (!silent) {
        this.errorMessage = userMessage(err as Error, '刷新失败，下拉可重试');
      }
      Logger.error('refresh values failed, %{public}s', String(err));
    } finally {
      this.refreshInFlight = false;
      if (!silent) {
        this.refreshing = false;
      }
      if (this.pendingSilentRefresh && this.isPageAlive && !this.offline && this.controller !== null) {
        this.pendingSilentRefresh = false;
        this.refreshValues(true);
      }
    }
  }

  getValue(control: PropertyControlDescriptor): Object | undefined {
    return this.valueByKey(control.siid + '.' + control.piid);
  }

  private valueByKey(key: string): Object | undefined {
    for (let i = 0; i < this.values.length; i++) {
      if (this.values[i].key === key) {
        return this.values[i].value;
      }
    }
    return undefined;
  }

  async setValue(control: PropertyControlDescriptor, value: Object): Promise<boolean> {
    if (this.controller === null || this.offline) {
      this.errorMessage = '设备离线，请检查电源和网络后下拉刷新';
      return false;
    }
    const key = `${control.siid}.${control.piid}`;
    if (!control.writable || this.writingProperties.includes(key)) {
      return false;
    }
    this.errorMessage = '';
    if (this.device?.model === 'hfjh.fishbowl.m100' && key === '7.2' && !validTankPeriod(String(value))) {
      this.getUIContext().getPromptAction().showToast({ message: '请按 22:00:00-07:00:00 格式填写时段' });
      return false;
    }
    const previous: Object | undefined = this.getValue(control);
    const staged = this.tankDrafts.some((item: PropertyValueState) => item.key === key);
    if (!staged && control.readable) {
      const plan = control.type === CapabilityControlType.TOGGLE ?
        wirelessPlanForPower(this.wirelessPlans, control.siid, control.piid) : null;
      if (plan !== null && plan.actionAiid >= 0 &&
        isWirelessModeValue(plan, this.valueByKey(`${plan.modeSiid}.${plan.modePiid}`))) {
        return this.sendWirelessSwitchClick(control, plan);
      }
      return this.setOptimisticReadableValue(control, value, previous);
    }
    this.writingProperties = this.writingProperties.concat([key]);
    if (!staged) this.updateValueState(key, value);
    let writeSucceeded = false;
    try {
      if (staged) {
        const current = await this.controller.getProperty(this.did, control.siid, control.piid);
        if (current === undefined || current === null) {
          this.getUIContext().getPromptAction().showToast({ message: '暂时无法核对当前设置，未保存' });
          return false;
        }
        if (current !== previous) {
          this.updateValueState(key, current);
          this.cancelTankDraft(key);
          this.getUIContext().getPromptAction().showToast({ message: '设备设置已变化，已刷新，请重新选择' });
          return false;
        }
      }
      await this.controller.setProperty(this.did, control.siid, control.piid, value);
      writeSucceeded = true;
      this.recentWrites.set(key, { value: value, at: Date.now() });
      if (staged) {
        this.updateValueState(key, value);
        this.cancelTankDraft(key);
        const history = this.tankPrevious.filter((item: PropertyValueState) => item.key !== key);
        history.push({ key: key, value: previous });
        this.tankPrevious = history;
        if (key === '8.3' && typeof previous === 'number') {
          try {
            AppSettingsStore.setNumber('tankDays.' + this.did, previous);
          } catch {
            this.getUIContext().getPromptAction().showToast({ message: '已保存，离开页面后无法恢复上次日期' });
          }
        }
      }
      if (!control.readable) {
        this.updateValueState(key, undefined);
        this.getUIContext().getPromptAction().showToast({ message: control.label + '指令已发送' });
      }
    } catch (err) {
      this.updateValueState(key, previous);
      this.errorMessage = userMessage(err as Error, '设置失败，请刷新后重试');
      Logger.error('set property failed, %{public}s', String(err));
      this.getUIContext().getPromptAction().showToast({ message: this.errorMessage });
    } finally {
      this.propertyWriteVersion++;
      this.propertyWriteVersions.set(key, this.propertyWriteVersion);
      this.writingProperties = this.writingProperties.filter((property: string): boolean => property !== key);
      if (writeSucceeded) {
        this.syncDeviceHarmonyShare();
        this.schedulePostWriteRefresh(control.type === CapabilityControlType.SELECT ? 700 : 0, true);
      }
    }
    return writeSucceeded;
  }

  /** 乐观写入：UI 已先行变更，异步回读确认；不在写入异常时立刻判失败。 */
  private async setOptimisticReadableValue(control: PropertyControlDescriptor, value: Object,
    previous: Object | undefined): Promise<boolean> {
    if (this.controller === null) return false;
    const key = `${control.siid}.${control.piid}`;
    let pending = this.pendingWrites.get(key);
    if (pending === undefined) {
      pending = {
        control: control,
        key: key,
        target: value,
        previous: previous,
        attempts: 0,
        generation: 1,
        lastActual: undefined,
        sendError: '',
        timer: -1
      };
      this.pendingWrites.set(key, pending);
    } else {
      if (pending.timer >= 0) {
        clearTimeout(pending.timer);
        pending.timer = -1;
      }
      pending.control = control;
      pending.target = value;
      pending.attempts = 0;
      pending.generation++;
      pending.lastActual = undefined;
      pending.sendError = '';
    }
    this.updateValueState(key, value);
    this.writingProperties = this.writingProperties.concat([key]);
    let sent = false;
    try {
      await this.controller.setProperty(this.did, control.siid, control.piid, value);
      sent = true;
    } catch (err) {
      pending.sendError = userMessage(err as Error, '发送失败');
      Logger.warn('optimistic write failed, waiting for state confirmation: %{public}s', String(err));
    } finally {
      this.propertyWriteVersion++;
      this.propertyWriteVersions.set(key, this.propertyWriteVersion);
      this.writingProperties = this.writingProperties.filter((property: string): boolean => property !== key);
    }
    if (!this.isPageAlive) return false;
    this.syncDeviceHarmonyShare();
    this.schedulePendingWriteCheck(key);
    return sent;
  }

  private schedulePendingWriteCheck(key: string): void {
    const pending = this.pendingWrites.get(key);
    if (pending === undefined) return;
    if (pending.timer >= 0) {
      clearTimeout(pending.timer);
    }
    pending.timer = setTimeout(() => {
      pending.timer = -1;
      this.verifyPendingWrite(key);
    }, 500);
  }

  private pendingValueMatches(control: PropertyControlDescriptor, target: Object,
    actual: Object | undefined): boolean {
    if (actual === undefined || actual === null) return false;
    if (control.type === CapabilityControlType.TOGGLE || control.format === 'bool') {
      return switchState(actual) === switchState(target);
    }
    if (typeof target === 'number' || typeof actual === 'number') {
      const wanted = Number(target);
      const got = Number(actual);
      if (Number.isFinite(wanted) && Number.isFinite(got)) {
        const tolerance = Math.max(0.01, Math.abs(control.step) * 0.5);
        return Math.abs(wanted - got) <= tolerance;
      }
    }
    return String(target) === String(actual);
  }

  private async verifyPendingWrite(key: string): Promise<void> {
    const pending = this.pendingWrites.get(key);
    if (pending === undefined) return;
    const generation = pending.generation;
    pending.attempts++;
    let actual: Object | undefined = undefined;
    if (this.isPageAlive && !this.offline && this.controller !== null) {
      try {
        actual = await this.controller.getProperty(this.did, pending.control.siid, pending.control.piid);
      } catch (err) {
        Logger.warn('pending write verify read failed: %{public}s', String(err));
      }
    }
    if (!this.isPageAlive || this.pendingWrites.get(key) !== pending || pending.generation !== generation) return;
    if (actual !== undefined) {
      pending.lastActual = actual;
    }
    if (this.pendingValueMatches(pending.control, pending.target, actual)) {
      this.confirmPendingWrite(key, pending, actual as Object);
      return;
    }
    if (pending.attempts >= 5) {
      this.failPendingWrite(key, pending);
      return;
    }
    pending.timer = setTimeout(() => {
      pending.timer = -1;
      this.verifyPendingWrite(key);
    }, 500);
  }

  private confirmPendingWrite(key: string, pending: PendingWriteState, actual: Object): void {
    if (pending.timer >= 0) clearTimeout(pending.timer);
    if (this.pendingWrites.get(key) === pending) {
      this.pendingWrites.delete(key);
    }
    this.writingProperties = this.writingProperties.filter((property: string): boolean => property !== key);
    this.recentWrites.delete(key);
    this.updateValueState(key, actual);
    this.syncDeviceHarmonyShare();
    this.refreshValues(true);
  }

  private failPendingWrite(key: string, pending: PendingWriteState): void {
    if (pending.timer >= 0) clearTimeout(pending.timer);
    if (this.pendingWrites.get(key) === pending) {
      this.pendingWrites.delete(key);
    }
    this.writingProperties = this.writingProperties.filter((property: string): boolean => property !== key);
    this.recentWrites.delete(key);
    const rollback = pending.lastActual !== undefined ? pending.lastActual : pending.previous;
    this.updateValueState(key, rollback);
    const detail = pending.sendError.length > 0 ? `：${pending.sendError}` : '，已恢复原状态';
    const message = `${pending.control.label}控制失败${detail}`;
    this.errorMessage = message;
    Logger.warn('pending write failed after retries: %{public}s', message);
    this.getUIContext().getPromptAction().showToast({ message: message });
    this.refreshValues(true);
  }

  private clearPendingWrites(): void {
    this.pendingWrites.forEach((pending: PendingWriteState): void => {
      if (pending.timer >= 0) clearTimeout(pending.timer);
    });
    this.pendingWrites.clear();
  }

  private async sendWirelessSwitchClick(control: PropertyControlDescriptor, plan: WirelessSwitchPlan): Promise<boolean> {
    if (this.controller === null || this.offline) {
      this.errorMessage = '设备离线，请检查电源和网络后下拉刷新';
      return false;
    }
    const key = `${control.siid}.${control.piid}`;
    if (this.writingProperties.includes(key)) return false;
    this.errorMessage = '';
    this.writingProperties = this.writingProperties.concat([key]);
    try {
      await triggerWirelessClick(this.controller, this.did, plan);
      this.getUIContext().getPromptAction().showToast({ message: `${control.label}已发送单击操作` });
      this.schedulePostWriteRefresh(700, true);
      return true;
    } catch (err) {
      this.errorMessage = userMessage(err as Error, '无线开关单击发送失败');
      Logger.error('wireless switch click failed: %{public}s', String(err));
      this.getUIContext().getPromptAction().showToast({ message: this.errorMessage });
      return false;
    } finally {
      this.writingProperties = this.writingProperties.filter((property: string): boolean => property !== key);
    }
  }

  async callAction(action: ActionControlDescriptor): Promise<void> {
    if (this.controller === null || this.offline) {
      this.errorMessage = '设备离线，请检查电源和网络后下拉刷新';
      return;
    }
    if (this.actionLoadingKey) {
      return;
    }
    if (action.arguments.length !== action.argumentPiids.length) {
      this.getUIContext().getPromptAction().showToast({ message: '该动作缺少参数定义，无法发送' });
      return;
    }
    const inList: Object[] = [];
    for (const arg of action.arguments) {
      const value = actionInput(arg, this.getActionArgumentValue(action, arg.piid));
      if (value === undefined) {
        this.getUIContext().getPromptAction().showToast({ message: '请检查「' + arg.label + '」' });
        return;
      }
      inList.push(value);
    }
    this.errorMessage = '';
    this.actionLoadingKey = `${action.siid}.${action.aiid}`;
    try {
      await this.controller.callAction(this.did, action.siid, action.aiid, inList);
      this.getUIContext().getPromptAction().showToast({ message: '「' + action.label + '」指令已发送' });
      this.schedulePostWriteRefresh(700, true);
    } catch (err) {
      this.errorMessage = userMessage(err as Error, '指令未确认，请先核对设备状态，避免重复执行');
      Logger.error('call action failed, %{public}s', String(err));
      this.getUIContext().getPromptAction().showToast({ message: this.errorMessage });
    } finally {
      this.actionLoadingKey = '';
    }
  }

  async loadPowerInfo(device: XiaomiDevice, spec: MIoTSpecInstance): Promise<void> {
    // 燃气热水器以燃气加热，不展示用电信息（电量统计/当前功率对用户无意义）。
    if (this.isGasWaterHeater(device, spec)) {
      this.showPowerInfo = false;
      return;
    }
    const energyCandidates = this.findPropertiesByKeywords(
      spec,
      ['power-consumption', 'electric-energy', 'kwh', 'kilowatt-hour'],
      true
    );
    const powerCandidates = this.findPowerCandidates(spec);
    this.powerCandidates = powerCandidates;
    if (energyCandidates.length === 0 && powerCandidates.length === 0) {
      this.showPowerInfo = false;
      return;
    }
    this.showPowerInfo = false;

    if (energyCandidates.length > 0) {
      const now = Math.floor(Date.now() / 1000);
      const dayStart = now - 24 * 3600;
      const monthStart = now - 30 * 24 * 3600;
      let dayStats: Object[] = [];
      let monthStats: Object[] = [];
      for (let i = 0; i < energyCandidates.length; i++) {
        const keys = this.statisticsKeys(energyCandidates[i].key);
        dayStats = await this.tryStatistics(
          device.did,
          keys,
          ['stat_day_v3', 'stat_day'],
          1,
          dayStart,
          now
        );
        monthStats = await this.tryStatistics(
          device.did,
          keys,
          ['stat_month_v3', 'stat_month'],
          30,
          monthStart,
          now
        );
        if (dayStats.length > 0 || monthStats.length > 0) {
          break;
        }
      }
      this.todayEnergy = this.formatStat(dayStats);
      this.monthEnergy = this.formatStat(monthStats);
    } else {
      this.todayEnergy = '--';
      this.monthEnergy = '--';
    }

    if (powerCandidates.length > 0 && this.controller !== null) {
      let powerValue: Object | undefined;
      for (let i = 0; i < powerCandidates.length; i++) {
        try {
          powerValue = await this.controller.getProperty(
            device.did,
            powerCandidates[i].siid,
            powerCandidates[i].piid
          );
        } catch (err) {
          powerValue = undefined;
        }
        const numeric = Number(powerValue);
        if (powerValue !== undefined && powerValue !== null && !Number.isNaN(numeric)) {
          break;
        }
      }
      this.currentPower = powerValue === undefined || powerValue === null
        ? '--'
        : `${String(powerValue)} W`;
    } else {
      this.currentPower = '--';
    }
    this.showPowerInfo = this.todayEnergy !== '--' || this.monthEnergy !== '--' || this.currentPower !== '--';
  }

  private async refreshCurrentPower(): Promise<void> {
    if (this.powerCandidates.length === 0 || this.controller === null || !this.isPageAlive || this.offline) {
      return;
    }
    let powerValue: Object | undefined;
    for (let i = 0; i < this.powerCandidates.length; i++) {
      try {
        powerValue = await this.controller.getProperty(
          this.did,
          this.powerCandidates[i].siid,
          this.powerCandidates[i].piid
        );
      } catch (_err) {
        powerValue = undefined;
      }
      const numeric = Number(powerValue);
      if (powerValue !== undefined && powerValue !== null && !Number.isNaN(numeric)) {
        break;
      }
    }
    if (!this.isPageAlive) {
      return;
    }
    if (powerValue !== undefined && powerValue !== null) {
      this.currentPower = `${String(powerValue)} W`;
    }
  }

  private async loadTrendInfo(device: XiaomiDevice, spec: MIoTSpecInstance): Promise<void> {
    this.trendDevice = device;
    this.trendSpec = spec;
    this.trendPoints = [];
    this.trendPointsHumidity = [];
    this.trendTitle = '';
    this.trendLoading = true;
    try {
      const candidates = this.findTrendCandidates(spec);
      Logger.info('trend candidates did=%{public}s model=%{public}s count=%{public}d keys=%{public}s',
        device.did, device.model, candidates.length,
        candidates.map((c) => c.key).join(','));
      if (candidates.length === 0) {
        return;
      }
      const now = Math.floor(Date.now() / 1000);
      // 官方环境历史接口只接受 stat_hour_v3；「查看更多」用 7 天时间窗 + 100 条上限拉更多小时点
      const extended = this.trendGranularity !== 'hour';
      const limit = extended ? 100 : 24;
      const start = now - (extended ? 7 * 24 * 3600 : 24 * 3600);
      for (let i = 0; i < candidates.length; i++) {
        const envKey = candidates[i].label === '湿度' ? 'hum' : 'temp';
        let items: Object[] = [];
        try {
          items = await xiaomiDataService.getEnvDeviceHistory(
            device.did,
            envKey,
            'stat_hour_v3',
            limit,
            start,
            now
          );
        } catch (err) {
          Logger.info('env history failed key=%{public}s err=%{public}s', envKey, String(err));
        }
        Logger.info('trend fetch did=%{public}s key=%{public}s type=%{public}s items=%{public}d',
          device.did, candidates[i].key, this.trendGranularity, items.length);
        const points = this.parseTrendPoints(items, this.trendGranularity);
        if (points.length < 2) {
          continue;
        }
        if (candidates[i].label === '湿度') {
          this.trendPointsHumidity = points;
        } else if (candidates[i].label === '温度') {
          this.trendTitle = '温度';
          this.trendPoints = points;
        } else if (this.trendPoints.length < 2) {
          this.trendTitle = candidates[i].label;
          this.trendPoints = points;
        }
      }
    } finally {
      this.trendLoading = false;
      this.scheduleOfficialChartDraw();
    }
  }

  private trendWindowLabel(): string {
    if (this.trendGranularity === 'hour') {
      return '近24小时';
    }
    if (this.trendGranularity === 'month') {
      return '近6个月';
    }
    return '近7天';
  }

  async switchTrendGranularity(mode: string): Promise<void> {
    if (this.trendGranularity === mode) {
      return;
    }
    this.trendGranularity = mode;
    const device = this.trendDevice;
    const spec = this.trendSpec;
    if (device === null || spec === null) {
      return;
    }
    await this.loadTrendInfo(device, spec);
  }

  /**
   * 温湿度计官方皮肤已停用：统一使用标准详情页（HdsNavigation 标题栏 / 浅蓝底白卡 / 趋势图），
   * 历史曲线通过标准页的 trendChart 呈现，避免个别品类与其它页面观感割裂。
   */
  private officialSensorPage(): boolean {
    return false;
  }

  /** 空气净化器官方皮肤已停用：统一使用标准 spec 驱动详情页。 */
  private officialPurifierPage(): boolean {
    return false;
  }

  private officialPurifierControl(keys: string[]): PropertyControlDescriptor | null {
    const all: PropertyControlDescriptor[] = this.controls.concat(this.extendedControls);
    for (let k = 0; k < keys.length; k++) {
      const key = keys[k].toLowerCase();
      for (let i = 0; i < all.length; i++) {
        if (all[i].label.toLowerCase().includes(key)) {
          return all[i];
        }
      }
    }
    return null;
  }

  private officialPurifierPower(): PropertyControlDescriptor | null {
    const all: PropertyControlDescriptor[] = this.controls.concat(this.extendedControls);
    for (let i = 0; i < all.length; i++) {
      if (all[i].isPower) {
        return all[i];
      }
    }
    for (let i = 0; i < all.length; i++) {
      if (all[i].type === CapabilityControlType.TOGGLE && all[i].label.includes('开关')) {
        return all[i];
      }
    }
    return null;
  }

  private officialPurifierPowerOn(): boolean {
    const control = this.officialPurifierPower();
    if (control === null) {
      return false;
    }
    return switchState(this.getValue(control)) === true;
  }

  private officialPurifierMode(): PropertyControlDescriptor | null {
    return this.officialPurifierControl(['模式']);
  }

  private officialPurifierModes(): PurifierModeItem[] {
    const result: PurifierModeItem[] = [];
    const control = this.officialPurifierMode();
    if (control === null) {
      return result;
    }
    const current = this.getValue(control);
    const count = Math.min(control.options.length, control.optionValues.length);
    for (let i = 0; i < count && i < 4; i++) {
      const raw = control.options[i];
      const lower = raw.toLowerCase();
      const label = lower.includes('auto') || raw.includes('自动') ? '自动' :
        (raw.includes('睡眠') || lower.includes('sleep') || raw.includes('静音')) ? '睡眠' :
          (raw.includes('最爱') || raw.includes('收藏') || lower.includes('favorite')) ? '最爱' :
            (raw.includes('手动') || lower.includes('manual')) ? '手动' : raw;
      const iconKind = label === '自动' ? 'auto' : (label === '睡眠' ? 'moon' : (label === '最爱' ? 'star' : 'text'));
      result.push({
        key: `pmode_${i}`,
        label: label,
        iconKind: iconKind,
        value: control.optionValues[i],
        selected: current !== undefined && current !== null && String(control.optionValues[i]) === String(current)
      });
    }
    return result;
  }

  private officialPurifierPm25(): PropertyControlDescriptor | null {
    const all: PropertyControlDescriptor[] = this.controls.concat(this.extendedControls);
    for (let i = 0; i < all.length; i++) {
      const up = all[i].label.toUpperCase();
      if (up.includes('PM2.5') || up.includes('PM 2.5') || up.includes('PM25') || all[i].label.includes('颗粒物')) {
        return all[i];
      }
    }
    return null;
  }

  private officialPurifierPm25Number(): number {
    const control = this.officialPurifierPm25();
    if (control === null) {
      return NaN;
    }
    const value = this.getValue(control);
    if (value === undefined || value === null) {
      return NaN;
    }
    return Number(value);
  }

  private officialPurifierPm25Pad(): string {
    const n = this.officialPurifierPm25Number();
    if (!Number.isFinite(n)) {
      return '--';
    }
    const s = String(Math.round(n));
    return s.length >= 3 ? s : ('000' + s).slice(-3);
  }

  private officialPurifierPm25Big(): string {
    const n = this.officialPurifierPm25Number();
    if (!Number.isFinite(n)) {
      return '--';
    }
    return String(Math.round(n));
  }

  private officialPurifierFilter(): PropertyControlDescriptor | null {
    return this.officialPurifierControl(['滤芯', '过滤', 'filter', 'hepa']);
  }

  private officialPurifierCardBg(): string {
    return this.isDarkMode ? '#FF242426' : '#FFFFFFFF';
  }

  private officialPurifierRingColor(): string {
    const n = this.officialPurifierPm25Number();
    if (!Number.isFinite(n)) {
      return '#FF3A4A5C';
    }
    if (n <= 35) {
      return '#FF33C481';
    }
    if (n <= 75) {
      return '#FFF5A623';
    }
    return '#FFF5533D';
  }

  private officialSensorControl(keyword: string): PropertyControlDescriptor | null {
    const all: PropertyControlDescriptor[] = this.controls.concat(this.extendedControls);
    for (let i = 0; i < all.length; i++) {
      const c = all[i];
      const v = this.getValue(c);
      if (c.label === keyword && v !== undefined && v !== null) {
        return c;
      }
    }
    for (let i = 0; i < all.length; i++) {
      const c = all[i];
      const v = this.getValue(c);
      if (c.label.includes(keyword) && v !== undefined && v !== null) {
        return c;
      }
    }
    return null;
  }

  private officialValueText(keyword: string, integer: boolean): string {
    const control = this.officialSensorControl(keyword);
    if (control === null) {
      return '--';
    }
    const value = this.getValue(control);
    if (value === undefined || value === null) {
      return '--';
    }
    let n = Number(value);
    if (!Number.isFinite(n)) {
      return String(value);
    }
    if (keyword === '温度' && this.temperatureFahrenheit && isCelsiusUnit(control.unit)) {
      n = celsiusToFahrenheit(n);
    }
    if (integer) {
      return String(Math.round(n));
    }
    const rounded = Math.round(n * 10) / 10;
    return Number.isInteger(rounded) ? String(rounded) : rounded.toFixed(1);
  }

  private officialBatteryText(): string {
    let control = this.officialSensorControl('电量');
    if (control === null) {
      control = this.officialSensorControl('电池');
    }
    return control === null ? '' : `电量 ${this.groupValueText(control)}`;
  }

  private scheduleOfficialChartDraw(): void {
    setTimeout(() => {
      this.drawOfficialCharts();
    }, 120);
  }

  private drawOfficialCharts(): void {
    if (!this.officialSensorPage() || this.officialChartW <= 0) {
      return;
    }
    this.drawOfficialChart(this.officialTempCtx, this.trendPoints, '℃', false, this.officialChartW, 190);
    this.drawOfficialChart(this.officialHumCtx, this.trendPointsHumidity, '%', true, this.officialChartW, 190);
  }

  private officialAxisText(value: number, integer: boolean, unit: string): string {
    if (integer) {
      return `${Math.round(value)}${unit}`;
    }
    const rounded = Math.round(value * 10) / 10;
    return `${Number.isInteger(rounded) ? String(rounded) : rounded.toFixed(1)}${unit}`;
  }

  private drawOfficialChart(ctx: CanvasRenderingContext2D, points: TrendPoint[], unit: string,
    integer: boolean, w: number, h: number): void {
    ctx.clearRect(0, 0, w, h);
    if (points.length < 2 || w <= 0) {
      return;
    }
    let minV = points[0].value;
    let maxV = points[0].value;
    for (let i = 1; i < points.length; i++) {
      if (points[i].value < minV) {
        minV = points[i].value;
      }
      if (points[i].value > maxV) {
        maxV = points[i].value;
      }
    }
    if (integer) {
      minV = Math.floor(minV);
      maxV = Math.ceil(maxV);
    }
    let span = maxV - minV;
    if (span <= 0) {
      span = 1;
    }
    const lo = minV - span * 0.18;
    const hi = maxV + span * 0.18;
    const padL = 4;
    const padR = 46;
    const padT = 18;
    const padB = 24;
    const cw = w - padL - padR;
    const ch = h - padT - padB;
    if (cw <= 10 || ch <= 10) {
      return;
    }
    ctx.lineWidth = 1;
    ctx.setLineDash([4, 4]);
    ctx.strokeStyle = '#4DFFFFFF';
    ctx.fillStyle = '#B3FFFFFF';
    ctx.font = '11px sans-serif';
    ctx.textAlign = 'left';
    for (let g = 0; g <= 4; g++) {
      const gy = padT + ch * g / 4;
      ctx.beginPath();
      ctx.moveTo(padL, gy);
      ctx.lineTo(padL + cw, gy);
      ctx.stroke();
      const gv = hi - (hi - lo) * g / 4;
      ctx.fillText(this.officialAxisText(gv, integer, unit), padL + cw + 8, gy + 4);
    }
    ctx.setLineDash([]);
    ctx.textAlign = 'center';
    const labelIdx: number[] = [0, Math.floor((points.length - 1) * 0.25), Math.floor((points.length - 1) * 0.5),
      Math.floor((points.length - 1) * 0.75), points.length - 1];
    for (let k = 0; k < labelIdx.length; k++) {
      const idx = labelIdx[k];
      const rawLabel = points[idx].label;
      const t = rawLabel.includes('时') ? rawLabel.replace('时', ':00') : rawLabel;
      const tx = Math.max(padL + 18, Math.min(padL + cw - 18, padL + cw * idx / (points.length - 1)));
      ctx.fillText(t, tx, h - 5);
    }
    const xOf = (i: number): number => padL + cw * i / (points.length - 1);
    const yOf = (v: number): number => padT + ch * (1 - (v - lo) / (hi - lo));
    const grad = ctx.createLinearGradient(0, padT, 0, padT + ch);
    grad.addColorStop(0, 'rgba(51,161,255,0.30)');
    grad.addColorStop(1, 'rgba(51,161,255,0)');
    ctx.beginPath();
    ctx.moveTo(xOf(0), padT + ch);
    for (let i = 0; i < points.length; i++) {
      ctx.lineTo(xOf(i), yOf(points[i].value));
    }
    ctx.lineTo(xOf(points.length - 1), padT + ch);
    ctx.closePath();
    ctx.fillStyle = grad;
    ctx.fill();
    ctx.strokeStyle = '#FF33A1FF';
    ctx.lineWidth = 2.4;
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.moveTo(xOf(0), yOf(points[0].value));
    for (let i = 1; i < points.length; i++) {
      ctx.lineTo(xOf(i), yOf(points[i].value));
    }
    ctx.stroke();
    let maxI = 0;
    let minI = 0;
    for (let i = 1; i < points.length; i++) {
      if (points[i].value > points[maxI].value) {
        maxI = i;
      }
      if (points[i].value < points[minI].value) {
        minI = i;
      }
    }
    const maxBelow = yOf(points[maxI].value) - 44 < 2;
    this.drawOfficialCallout(ctx, xOf(maxI), yOf(points[maxI].value),
      this.officialAxisText(points[maxI].value, integer, ''), w, maxBelow);
    if (minI !== maxI) {
      this.drawOfficialCallout(ctx, xOf(minI), yOf(points[minI].value),
        this.officialAxisText(points[minI].value, integer, ''), w, true);
    }
    ctx.textAlign = 'left';
    ctx.textBaseline = 'alphabetic';
  }

  private drawOfficialCallout(ctx: CanvasRenderingContext2D, px: number, py: number, text: string,
    w: number, below: boolean): void {
    ctx.font = '12px sans-serif';
    const textW = ctx.measureText(text).width;
    const pw = textW + 20;
    const ph = 24;
    let cx = px;
    if (cx - pw / 2 < 4) {
      cx = pw / 2 + 4;
    }
    if (cx + pw / 2 > w - 4) {
      cx = w - pw / 2 - 4;
    }
    const top = below ? py + 12 : py - 12 - ph;
    ctx.strokeStyle = '#FF33A1FF';
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(cx, below ? top : top + ph);
    ctx.lineTo(px, py);
    ctx.stroke();
    ctx.fillStyle = '#FFFFFFFF';
    ctx.beginPath();
    ctx.arc(px, py, 4, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = '#FF33A1FF';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(px, py, 5.5, 0, Math.PI * 2);
    ctx.stroke();
    ctx.fillStyle = '#FF33A1FF';
    this.officialPillPath(ctx, cx - pw / 2, top, pw, ph, 9);
    ctx.fill();
    ctx.fillStyle = '#FFFFFFFF';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(text, cx, top + ph / 2);
  }

  private officialPillPath(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number): void {
    const rr = Math.min(r, h / 2, w / 2);
    ctx.beginPath();
    ctx.moveTo(x + rr, y);
    ctx.lineTo(x + w - rr, y);
    ctx.arc(x + w - rr, y + rr, rr, -Math.PI / 2, 0);
    ctx.lineTo(x + w, y + h - rr);
    ctx.arc(x + w - rr, y + h - rr, rr, 0, Math.PI / 2);
    ctx.lineTo(x + rr, y + h);
    ctx.arc(x + rr, y + h - rr, rr, Math.PI / 2, Math.PI);
    ctx.lineTo(x, y + rr);
    ctx.arc(x + rr, y + rr, rr, Math.PI, Math.PI * 1.5);
    ctx.closePath();
  }

  private findTrendCandidates(spec: MIoTSpecInstance): TrendCandidate[] {
    const result: TrendCandidate[] = [];
    for (let i = 0; i < spec.services.length; i++) {
      const service = spec.services[i];
      for (let j = 0; j < service.properties.length; j++) {
        const prop = service.properties[j];
        const format = prop.format.toLowerCase();
        if (format === 'bool' || format === 'string') {
          continue;
        }
        const text = `${prop.name} ${prop.description} ${prop.type} ${prop.unit}`.toLowerCase();
        const isTemp = text.includes('temperature');
        const isHumid = text.includes('humidity');
        const isAir = text.includes('pm2.5') || text.includes('aqi') || text.includes('co2');
        if (isTemp || isHumid || isAir) {
          let label = prop.name;
          if (isTemp) {
            label = '温度';
          } else if (isHumid) {
            label = '湿度';
          } else if (text.includes('co2')) {
            label = 'CO₂';
          } else {
            label = 'PM2.5';
          }
          result.push({ key: `${service.iid}.${prop.iid}`, label: label });
        }
      }
    }
    return result;
  }

  private parseTrendPoints(items: Object[], granularity: string): TrendPoint[] {
    const points: TrendPoint[] = [];
    for (let i = 0; i < items.length; i++) {
      const raw = (items[i] as Record<string, Object>)['value'];
      const text = String(raw ?? '');
      const match = /-?\d+(\.\d+)?/.exec(text);
      if (match === null) {
        continue;
      }
      const value = Number(match[0]);
      if (Number.isNaN(value)) {
        continue;
      }
      const ts = Number((items[i] as Record<string, Object>)['time']);
      let label = '';
      if (!Number.isNaN(ts) && ts > 0) {
        const date = new Date(ts * 1000);
        if (granularity === 'hour' || granularity === 'day') {
          label = `${date.getHours()}时`;
        } else if (granularity === 'month') {
          label = `${date.getMonth() + 1}月`;
        } else {
          label = `${date.getMonth() + 1}/${date.getDate()}`;
        }
      } else {
        label = `${i + 1}`;
      }
      points.push({ label: label, value: value, ts: Number.isNaN(ts) || ts <= 0 ? i : ts });
    }
    points.sort((a: TrendPoint, b: TrendPoint) => a.ts - b.ts);
    const limit = granularity === 'hour' ? 24 : (granularity === 'month' ? 6 : 100);
    if (points.length > limit) {
      return points.slice(points.length - limit);
    }
    return points;
  }

  private isGasWaterHeater(device: XiaomiDevice, spec: MIoTSpecInstance): boolean {
    const parts: string[] = [device.model, device.name, device.manufacturer];
    for (let i = 0; i < spec.services.length; i++) {
      parts.push(spec.services[i].name);
      parts.push(spec.services[i].description);
      parts.push(spec.services[i].type);
      for (let j = 0; j < spec.services[i].properties.length; j++) {
        parts.push(spec.services[i].properties[j].name);
        parts.push(spec.services[i].properties[j].description);
      }
    }
    const text = parts.join(' ').toLowerCase();
    const isWaterHeater = text.includes('waterheater') ||
      text.includes('water-heater') ||
      text.includes('water heater') ||
      text.includes('热水器');
    const isGas = text.includes('gas') || text.includes('燃气');
    return isWaterHeater && isGas;
  }

  async tryStatistics(
    did: string,
    keys: string[],
    dataTypes: string[],
    limit: number,
    timeStart: number,
    timeEnd: number
  ): Promise<Object[]> {
    for (let keyIndex = 0; keyIndex < keys.length; keyIndex++) {
      for (let i = 0; i < dataTypes.length; i++) {
        try {
          const items = await xiaomiDataService.getDeviceStatistics(
            did,
            keys[keyIndex],
            dataTypes[i],
            limit,
            timeStart,
            timeEnd
          );
          if (items.length > 0) {
            return items;
          }
        } catch (err) {
          Logger.info('statistics failed key=%{public}s type=%{public}s err=%{public}s',
            keys[keyIndex], dataTypes[i], String(err));
        }
      }
    }
    return [] as Object[];
  }

  private statisticsKeys(key: string): string[] {
    // UNVERIFIED: most MIoT statistics use `siid.piid`; some public specs
    // document `prop.siid.piid` for statistics generated from an event. Try
    // both without inventing additional variants.
    return [key, `prop.${key}`];
  }

  findPropertiesByKeywords(
    spec: MIoTSpecInstance,
    keywords: string[],
    numericOnly: boolean
  ): PropertyCandidate[] {
    const result: PropertyCandidate[] = [];
    for (let i = 0; i < spec.services.length; i++) {
      const service = spec.services[i];
      for (let j = 0; j < service.properties.length; j++) {
        const prop = service.properties[j];
        const format = prop.format.toLowerCase();
        if (!prop.readable || numericOnly && (format === 'bool' || format === 'string')) {
          continue;
        }
        const text = `${prop.name} ${prop.description} ${prop.type} ${prop.format} ${prop.unit}`.toLowerCase();
        for (let k = 0; k < keywords.length; k++) {
          if (text.includes(keywords[k])) {
            result.push(new PropertyCandidate(
              service.iid,
              prop.iid,
              `${service.iid}.${prop.iid}`
            ));
            break;
          }
        }
      }
    }
    return result;
  }

  private findPowerCandidates(spec: MIoTSpecInstance): PropertyCandidate[] {
    const result: PropertyCandidate[] = [];
    for (let i = 0; i < spec.services.length; i++) {
      const service = spec.services[i];
      for (let j = 0; j < service.properties.length; j++) {
        const prop = service.properties[j];
        const format = prop.format.toLowerCase();
        if (format === 'bool' || format === 'string') {
          continue;
        }
        const text = `${prop.name} ${prop.description} ${prop.type} ${prop.unit}`.toLowerCase();
        const isEnergy = text.includes('consumption') || text.includes('energy') ||
          text.includes('kwh') || text.includes('charge') || text.includes('accumulate');
        const isPower = prop.readable && (prop.unit === 'watt' || prop.unit === 'W' ||
          (!prop.unit && (prop.name === 'electric-power' || prop.name === 'power')));
        if (isPower && !isEnergy) {
          result.push(new PropertyCandidate(
            service.iid,
            prop.iid,
            `${service.iid}.${prop.iid}`
          ));
        }
      }
    }
    return result;
  }

  formatStat(items: Object[]): string {
    if (items.length === 0) {
      return '--';
    }
    // 对近一个月等多日数据求和，得到该时段累计用量
    let sum = 0;
    for (let i = 0; i < items.length; i++) {
      const raw = (items[i] as Record<string, Object>)['value'];
      const text = String(raw ?? '');
      const match = /-?\d+(\.\d+)?/.exec(text);
      if (match !== null) {
        sum += Number(match[0]);
      }
    }
    return Number.isInteger(sum) ? `${sum}` : sum.toFixed(1);
  }

  updateValueState(key: string, value: Object | undefined): void {
    const next = this.values.filter((property: PropertyValueState): boolean => property.key !== key);
    next.push({ key: key, value: value });
    this.values = next;
  }

  getActionArgumentValue(action: ActionControlDescriptor, piid: number): Object | undefined {
    const key = `${action.siid}.${action.aiid}.${piid}`;
    for (let i = 0; i < this.actionArgumentValues.length; i++) {
      if (this.actionArgumentValues[i].key === key) {
        return this.actionArgumentValues[i].value;
      }
    }
    return undefined;
  }

  updateActionArgumentValue(action: ActionControlDescriptor, piid: number, value: Object): void {
    const key = `${action.siid}.${action.aiid}.${piid}`;
    const next: ActionArgumentValueState[] = [];
    for (let i = 0; i < this.actionArgumentValues.length; i++) {
      next.push(this.actionArgumentValues[i].key === key
        ? { key: this.actionArgumentValues[i].key, value: value }
        : this.actionArgumentValues[i]);
    }
    this.actionArgumentValues = next;
  }

  private boolOf(input: Object | undefined): boolean {
    return input === true || input === 1 || input === 'true' || input === '1';
  }

  private optionIndexOf(arg: ActionArgumentDescriptor, value: Object | undefined): number {
    for (let i = 0; i < arg.optionValues.length; i++) {
      if (arg.optionValues[i] === value) {
        return i;
      }
    }
    return -1;
  }

  private argumentInputText(action: ActionControlDescriptor, arg: ActionArgumentDescriptor): string {
    return String(this.getActionArgumentValue(action, arg.piid) ?? '');
  }

  private argumentValueText(arg: ActionArgumentDescriptor, value: Object | undefined): string {
    if (arg.format === 'bool') {
      return this.boolOf(value) ? '开' : '关';
    }
    const optionIndex = this.optionIndexOf(arg, value);
    if (optionIndex >= 0) {
      return arg.options[optionIndex];
    }
    const text = String(value ?? '');
    return text.length > 0 ? text : '未设置';
  }

  private actionSummary(action: ActionControlDescriptor): string {
    if (action.arguments.length !== action.argumentPiids.length) {
      return '缺少参数定义，无法执行';
    }
    if (action.arguments.length === 0) {
      return '无需参数';
    }
    const parts: string[] = [];
    for (let i = 0; i < action.arguments.length; i++) {
      const arg = action.arguments[i];
      parts.push(`${arg.label}：${this.argumentValueText(arg, this.getActionArgumentValue(action, arg.piid))}`);
    }
    return `参数 · ${parts.join('，')}`;
  }

  openAboutDevice(): void {
    const device = this.device;
    if (device === null) {
      return;
    }
    this.pageInfos.pushPathByName('aboutDevice', new AboutDeviceRouteParam(
      DeviceOverrideStore.getDisplayName(device.did, device.name),
      device.manufacturer,
      device.model,
      device.did,
      device.fwVersion
    ));
  }

  private buildManageRoomOptions(): ManageRoomOption[] {
    const options: ManageRoomOption[] = [];
    const rooms = RoomStore.loadRooms();
    for (let i = 0; i < rooms.length; i++) {
      const room = rooms[i];
      const title = room.floor.length > 0 ? `${room.floor}楼 ${room.name}` : room.name;
      options.push({ id: room.id, title: title });
    }
    return options;
  }

  private keyName(channel: SwitchChannel): string {
    return this.names[channelKey(this.did, channel.id)] || channel.label;
  }

  private refreshNames(): void {
    this.names = DeviceOverrideStore.loadNameOverrides();
    this.deviceName = this.names[this.did] || this.device?.name || '';
    const buttons = this.deviceControlSections.find(section => section.id === -1);
    if (buttons) {
      for (const control of buttons.controls) {
        const channel = this.homeChannels.find(item => item.siid === control.siid && item.piid === control.piid);
        if (channel) control.label = this.keyName(channel);
      }
    }
  }

  private openManageSheet(): void {
    const device = this.device;
    if (device === null) {
      return;
    }
    this.manageName = this.deviceName;
    const keys: Record<string, string> = {};
    for (const channel of this.homeChannels) {
      keys[channel.id] = this.names[channelKey(this.did, channel.id)] ?? '';
    }
    this.manageKeys = keys;
    const localRoomOverrides = DeviceOverrideStore.loadRoomOverrides();
    const channelRooms: Record<string, string> = {};
    for (const channel of this.homeChannels) {
      channelRooms[channel.id] = localRoomOverrides[channelKey(this.did, channel.id)] ?? '';
    }
    this.manageChannelRooms = channelRooms;
    this.manageCloudRoomNames = device.roomName.trim().length > 0 ? [device.roomName.trim()] : [];
    this.manageRooms = this.buildManageRoomOptions();
    this.manageRoomId = '';
    this.manageCurrentRoom = this.currentRoomTitle(device);
    this.manageFavorite = DeviceOverrideStore.isFavorite(device.did);
    const rooms = RoomStore.loadRooms();
    for (let i = 0; i < rooms.length; i++) {
      if (rooms[i].dids.indexOf(device.did) >= 0) {
        this.manageRoomId = rooms[i].id;
        break;
      }
    }
    this.showManageSheet = true;
    this.mergeCloudRoomOptions(device);
  }

  /** 当前所在房间：优先本地房间，其次云端房间名 */
  private currentRoomTitle(device: XiaomiDevice): string {
    const rooms = RoomStore.loadRooms();
    for (let i = 0; i < rooms.length; i++) {
      if (rooms[i].dids.indexOf(device.did) >= 0) {
        const room = rooms[i];
        return room.floor.length > 0 ? `${room.floor}楼 ${room.name}` : room.name;
      }
    }
    return device.roomName.length > 0 ? device.roomName : '未分配';
  }

  /** 把设备所在家庭的云端房间并入可选项（标记 cloud: 前缀，保存时映射为同名本地房间） */
  private async mergeCloudRoomOptions(device: XiaomiDevice): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const snapshot = await xiaomiDataService.getHomeSnapshot(context, false);
      const homes = JSON.parse(snapshot.homesJson) as XiaomiHome[];
      // 房间归属反查：房间 → dids 列表包含该设备（roomId/roomName 常为空）
      if (this.manageCurrentRoom === '未分配') {
        for (let h = 0; h < homes.length && this.manageCurrentRoom === '未分配'; h++) {
          const rooms = homes[h].roomList;
          for (let r = 0; r < rooms.length; r++) {
            if (rooms[r].dids.indexOf(device.did) >= 0 && rooms[r].name.trim().length > 0) {
              this.manageCurrentRoom = rooms[r].name.trim();
              break;
            }
          }
        }
      }
      let targetHome: XiaomiHome | null = null;
      for (let i = 0; i < homes.length; i++) {
        if (homes[i].homeId === device.homeId) {
          targetHome = homes[i];
          break;
        }
      }
      if (targetHome === null) {
        return;
      }
      const options = this.manageRooms.slice();
      const cloudNames: string[] = [];
      for (let i = 0; i < targetHome.roomList.length; i++) {
        const room = targetHome.roomList[i];
        if (room.name.trim().length > 0 && cloudNames.indexOf(room.name.trim()) < 0) {
          cloudNames.push(room.name.trim());
        }
        // 按 roomId 解析设备所在房间（设备列表接口可能不带 roomName）
        if (this.manageCurrentRoom === '未分配' && room.roomId === device.roomId && room.name.length > 0) {
          this.manageCurrentRoom = room.name;
        }
        if (room.name.trim().length === 0) {
          continue;
        }
        let exists = false;
        for (let j = 0; j < options.length; j++) {
          if (options[j].title === room.name) {
            exists = true;
            break;
          }
        }
        if (!exists) {
          options.push({ id: `cloud:${room.roomId}`, title: room.name });
        }
      }
      this.manageRooms = options;
      this.manageCloudRoomNames = cloudNames;
    } catch (err) {
      // 云端房间获取失败时仅展示本地房间
    }
  }

  private saveManageSheet(): void {
    const device = this.device;
    if (device === null) {
      this.showManageSheet = false;
      return;
    }
    const trimmed = this.manageName.trim();
    if (trimmed.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '设备名称不能为空' });
      return;
    }
    const changes: Record<string, string> = {};
    if (trimmed !== this.deviceName) changes[device.did] = trimmed;
    for (const channel of this.homeChannels) {
      const key = channelKey(this.did, channel.id);
      const name = this.manageKeys[channel.id]?.trim();
      if (name !== undefined && name !== (this.names[key] ?? '')) changes[key] = name;
    }
    if (Object.keys(changes).length) DeviceOverrideStore.setNameOverrides(changes);
    let roomChanged = false;
    const rooms = RoomStore.loadRooms();
    // 云端房间选项映射为同名本地房间（不存在则自动创建并入库）
    let targetRoomId = this.manageRoomId;
    if (targetRoomId.startsWith('cloud:')) {
      let optionTitle = '';
      for (let i = 0; i < this.manageRooms.length; i++) {
        if (this.manageRooms[i].id === targetRoomId) {
          optionTitle = this.manageRooms[i].title;
          break;
        }
      }
      if (optionTitle.length > 0) {
        let localRoom: UserRoom | null = null;
        for (let i = 0; i < rooms.length; i++) {
          if (rooms[i].name === optionTitle) {
            localRoom = rooms[i];
            break;
          }
        }
        if (localRoom === null) {
          localRoom = {
            id: `local_${Date.now()}`,
            floor: '',
            name: optionTitle,
            homeId: device.homeId,
            homeName: '',
            dids: []
          };
          rooms.push(localRoom);
          RoomStore.upsertRoom(localRoom);
        }
        targetRoomId = localRoom.id;
      }
    }
    for (let i = 0; i < rooms.length; i++) {
      const room = rooms[i];
      const had = room.dids.indexOf(device.did) >= 0;
      const should = room.id === targetRoomId;
      if (had === should) {
        continue;
      }
      const nextDids: string[] = [];
      for (let j = 0; j < room.dids.length; j++) {
        if (room.dids[j] !== device.did) {
          nextDids.push(room.dids[j]);
        }
      }
      if (should) {
        nextDids.push(device.did);
      }
      room.dids = nextDids;
      RoomStore.upsertRoom(room);
      roomChanged = true;
    }
    const existingRoomOverrides = DeviceOverrideStore.loadRoomOverrides();
    const roomChanges: Record<string, string> = {};
    for (const channel of this.homeChannels) {
      const key = channelKey(this.did, channel.id);
      const room = (this.manageChannelRooms[channel.id] ?? '').trim();
      if (room !== (existingRoomOverrides[key] ?? '')) {
        roomChanges[key] = room;
      }
    }
    if (Object.keys(roomChanges).length) {
      DeviceOverrideStore.setRoomOverrides(roomChanges);
    }
    this.showManageSheet = false;
    FeedbackLogService.recordOperation('UI',
      `管理设备 did=${device.did} 已修改名称=${trimmed !== device.name} 换房=${roomChanged ? '是' : '否'}`);
    this.getUIContext().getPromptAction().showToast({ message: '已保存设备管理' });
  }

  private sheetScrollHeight(maxHeight: number): number {
    return Math.min(Math.max(this.sheetScrollBodyHeight, 80), maxHeight);
  }

  /** 官方插件「设为首页常用设备」：复用米居首页收藏置顶（favorite_device_dids_v1） */
  private toggleManageFavorite(isOn: boolean): void {
    if (isOn === this.manageFavorite) {
      return;
    }
    const now = DeviceOverrideStore.toggleFavorite(this.did);
    this.manageFavorite = now;
    FeedbackLogService.recordOperation('UI', `管理设备 did=${this.did} 设为首页常用=${now ? '是' : '否'}`);
    this.getUIContext().getPromptAction().showToast({ message: now ? '已设为首页常用设备' : '已取消首页常用设备' });
  }

  private trackSheetBodyHeight(area: Area): void {
    const height = area.height;
    if (typeof height === 'number' && height > 0 &&
      Math.abs(height - this.sheetScrollBodyHeight) >= 0.5) {
      this.sheetScrollBodyHeight = height;
    }
  }

  @Builder
  manageSheetBuilder() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: '管理设备',
        onClose: () => {
          this.showManageSheet = false;
        }
      })

      Scroll() {
        Column({ space: 14 }) {
          Column({ space: 8 }) {
            Text('设备名称')
              .fontFamily(this.appFontFamily('设备名称'))
              .fontWeight(this.appFontWeight())
              .fontSize(14)
              .fontColor(MijiaOverviewCardText)
            TextInput({ text: this.manageName, placeholder: '输入新的设备名称' })
              .width('100%')
              .height(44)
              .fontSize(16)
              .fontColor(HwColor.textPrimary)
              .placeholderColor(HwColor.textSecondary)
              .backgroundColor(Color.Transparent)
              .caretColor(HwColor.primary)
              .onChange((value: string) => {
                this.manageName = value;
              })
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding(14)
          .borderRadius(HwRadius.large)
          .backgroundColor(MijiaOverviewCard)

          if (this.homeChannels.length) {
            Column({ space: 8 }) {
              Text('按键名称').fontSize(14).fontColor(HwColor.textSecondary)
              ForEach(this.homeChannels, (channel: SwitchChannel) => {
                Column({ space: 6 }) {
                  Row({ space: 8 }) {
                    Text(channel.label).fontSize(14).fontColor(HwColor.textPrimary)
                    TextInput({ text: this.manageKeys[channel.id], placeholder: '留空使用默认名称' })
                      .layoutWeight(1).height(44).fontSize(15)
                      .accessibilityText(channel.label + '名称')
                      .onChange((value: string) => { this.manageKeys[channel.id] = value; })
                  }
                  .width('100%')
                  Text('按键房间（仅保存在本地）').fontSize(12).fontColor(HwColor.textSecondary)
                  if (this.manageCloudRoomNames.length === 0) {
                    Text('暂未获取到云端房间，可先跟随设备房间')
                      .fontSize(12)
                      .fontColor(HwColor.textSecondary)
                  }
                  Flex({ wrap: FlexWrap.Wrap }) {
                    this.manageChannelRoomChip(channel.id, '', '跟随设备房间')
                    ForEach(this.manageCloudRoomNames, (room: string) => {
                      this.manageChannelRoomChip(channel.id, room, room)
                    }, (room: string) => room)
                  }
                  .width('100%')
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }, (channel: SwitchChannel) => channel.id)
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%').padding(14).borderRadius(HwRadius.large)
            .backgroundColor(MijiaOverviewCard)
          }

          Column({ space: 10 }) {
            Text('所在房间')
              .fontFamily(this.appFontFamily('所在房间'))
              .fontWeight(this.appFontWeight())
              .fontSize(14)
              .fontColor(HwColor.textSecondary)
            Text(`当前：${this.manageCurrentRoom}`)
              .fontFamily(this.appFontFamily(`当前：${this.manageCurrentRoom}`))
              .fontWeight(this.appFontWeight())
              .fontSize(14)
              .fontColor(MijiaOverviewCardValue)
            if (this.manageRooms.length === 0) {
              Text('正在加载可选房间…')
                .fontFamily(this.appFontFamily('正在加载可选房间…'))
                .fontWeight(this.appFontWeight())
                .fontSize(14)
                .fontColor(HwColor.textSecondary)
            } else {
              Flex({ wrap: FlexWrap.Wrap }) {
                this.manageRoomChip('', '跟随云端')
                ForEach(this.manageRooms, (room: ManageRoomOption) => {
                  this.manageRoomChip(room.id, room.title)
                }, (room: ManageRoomOption) => room.id)
              }
            }
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')

          Column({ space: 0 }) {
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text('设为首页常用设备')
                  .fontFamily(this.appFontFamily('设为首页常用设备'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(15)
                  .fontColor(HwColor.textPrimary)
                Text('开启后优先显示在首页设备列表顶部')
                  .fontFamily(this.appFontFamily('开启后优先显示在首页设备列表顶部'))
                  .fontSize(12)
                  .fontColor(HwColor.textSecondary)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: this.manageFavorite })
                .selectedColor(HwColor.primary)
                .onChange((isOn: boolean) => {
                  this.toggleManageFavorite(isOn);
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding(14)
          .borderRadius(HwRadius.large)
          .backgroundColor(MijiaOverviewCard)

          Button('保存')
            .width('100%')
            .height(46)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .backgroundColor(HwColor.primary)
            .fontColor(Color.White)
            .stateEffect(true)
            .margin({ top: 6 })
            .onClick(() => {
              this.saveManageSheet();
            })
        }
        .width('100%')
        .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 24 })
        .margin({ top: 12 })
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          this.trackSheetBodyHeight(newArea);
        })
      }
      .width('100%')
      .height(this.sheetScrollHeight(560))
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  @Builder
  manageChannelRoomChip(channelId: string, room: string, title: string) {
    Text(title)
      .fontFamily(this.appFontFamily(title))
      .fontWeight(this.appFontWeight())
      .fontSize(13)
      .fontColor(this.manageChannelRooms[channelId] === room ? Color.White : HwColor.textPrimary)
      .height(30)
      .padding({ left: 12, right: 12 })
      .borderRadius(15)
      .backgroundColor(this.manageChannelRooms[channelId] === room ? HwColor.primary :
        (this.isDarkMode ? HwSurfaceDark : Color.White))
      .margin({ right: 8, bottom: 6 })
      .onClick(() => {
        const next: Record<string, string> = {};
        for (const key of Object.keys(this.manageChannelRooms)) {
          next[key] = this.manageChannelRooms[key];
        }
        next[channelId] = room;
        this.manageChannelRooms = next;
      })
  }

  @Builder
  manageRoomChip(roomId: string, title: string) {
    Text(title)
      .fontFamily(this.appFontFamily(title))
      .fontWeight(this.appFontWeight())
      .fontSize(14)
      // 未选中胶囊为白底，深浅模式下都用固定深色文字保证可读
      .fontColor(this.manageRoomId === roomId ? Color.White : HwColor.textPrimary)
      .height(32)
      .padding({ left: 14, right: 14 })
      .borderRadius(16)
      .backgroundColor(this.manageRoomId === roomId ? HwColor.primary : (this.isDarkMode ? HwSurfaceDark : Color.White))
      .margin({ right: 8, bottom: 8 })
      .onClick(() => {
        this.manageRoomId = roomId;
      })
  }

  private trendTitleText(): string {
    const windowLabel = this.trendWindowLabel();
    return this.trendTitle.length > 0 ? `${windowLabel}趋势：${this.trendTitle}` : `${windowLabel}趋势`;
  }

  @Builder
  trendTab(mode: string, label: string) {
    Text(label)
      .fontFamily(this.appFontFamily(label))
      .fontSize(12)
      .fontWeight(this.trendGranularity === mode ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.trendGranularity === mode ? HwColor.textPrimary : HwColor.textSecondary)
      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
      .borderRadius(14)
      .backgroundColor(this.trendGranularity === mode ? MijiaOverviewCardPressed : Color.Transparent)
      .border({ width: 1, color: this.trendGranularity === mode ? Color.Transparent : '#337A8089' })
      .onClick(() => {
        this.switchTrendGranularity(mode);
      })
  }

  @Builder
  trendChart() {
    if (this.trendPoints.length >= 2) {
      Column({ space: 10 }) {
      Row() {
        Text(this.trendTitleText())
          .fontFamily(this.appFontFamily(this.trendTitleText()))
          .fontWeight(this.appFontWeight())
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')

      Row({ space: 8 }) {
        this.trendTab('day', '近7天')
        this.trendTab('hour', '近24小时')
        this.trendTab('month', '近6个月')
        Blank()
      }
      .width('100%')

      Row({ space: 8 }) {
        ForEach(this.trendPoints, (point: TrendPoint, index: number) => {
          this.trendBar(point, index)
        }, (point: TrendPoint, index: number) => `${index}:${point.label}:${point.value}`)
      }
      .width('100%')
      .height(120)
      .alignItems(VerticalAlign.Bottom)
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(HwSpace.lg)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .clip(true)
    }
  }

  @Builder
  trendBar(point: TrendPoint, index: number) {
    Column({ space: 4 }) {
      if (this.trendPoints.length <= 12) {
        Text(this.formatTrendValue(point.value))
          .fontFamily(this.appFontFamily(this.formatTrendValue(point.value)))
          .fontWeight(this.appFontWeight())
          .fontSize(10)
          .fontColor(MijiaOverviewCardText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      Column()
        .width('100%')
        .height(this.trendBarHeight(point.value))
        .borderRadius(3)
        .backgroundColor(HwColor.primary)
      Text(point.label)
        .fontFamily(this.appFontFamily(point.label))
        .fontWeight(this.appFontWeight())
        .fontSize(10)
        .fontColor(MijiaOverviewCardText)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.End)
  }

  private trendMax(): number {
    let max = 0;
    for (let i = 0; i < this.trendPoints.length; i++) {
      const v = this.trendPoints[i].value;
      if (v > max) {
        max = v;
      }
    }
    return max <= 0 ? 1 : max;
  }

  private trendBarHeight(value: number): number {
    const chartHeight = 84;
    const h = (value / this.trendMax()) * chartHeight;
    return h < 6 ? 6 : h;
  }

  private formatTrendValue(value: number): string {
    if (Number.isInteger(value)) {
      return `${value}`;
    }
    return value.toFixed(1);
  }

  /**
   * 生成属性卡片布局：同服务的只读读数（如电流/电压/功率）合并为 1×2 卡片，
   * 其余控件保持 1×1 卡片。读取不到数值的只读项会被过滤隐藏。
   */
  private buildLayoutItems(controls: PropertyControlDescriptor[]): ControlLayoutItem[] {
    const items: ControlLayoutItem[] = [];
    const groups = new Map<number, PropertyControlDescriptor[]>();
    const singles: PropertyControlDescriptor[] = [];
    for (let i = 0; i < controls.length; i++) {
      const control = controls[i];
      if (control.type === CapabilityControlType.READOUT && !control.writable) {
        let arr = groups.get(control.siid);
        if (arr === undefined) {
          arr = [];
          groups.set(control.siid, arr);
        }
        arr.push(control);
      } else {
        singles.push(control);
      }
    }
    const groupKeys = Array.from(groups.keys());
    for (let i = 0; i < groupKeys.length; i++) {
      const group = groups.get(groupKeys[i]) as PropertyControlDescriptor[];
      if (group.length <= 1) {
        for (let j = 0; j < group.length; j++) {
          singles.push(group[j]);
        }
      } else {
        items.push({
          key: `group_${groupKeys[i]}`,
          kind: 'group',
          controls: group
        });
      }
    }
    for (let i = 0; i < singles.length; i++) {
      const control = singles[i];
      items.push({
        key: `single_${control.siid}_${control.piid}`,
        kind: 'single',
        controls: [control]
      });
    }
    return items;
  }

  private hasReadableValue(control: PropertyControlDescriptor): boolean {
    const value = this.getValue(control);
    return value !== undefined && value !== null && String(value).trim().length > 0;
  }

  private groupValueText(control: PropertyControlDescriptor, value: Object | undefined = this.getValue(control)): string {
    if (value === undefined || value === null) {
      return '--';
    }
    if (control.options.length > 0) {
      const idx = control.optionValues.indexOf(value);
      if (idx >= 0) {
        return control.options[idx];
      }
    }
    if (control.format === 'bool') {
      const state = switchState(value);
      return state === undefined ? '--' : (state ? '开启' : '关闭');
    }
    if (this.temperatureFahrenheit && isCelsiusUnit(control.unit) && Number.isFinite(Number(value))) {
      return String(Math.round(celsiusToFahrenheit(Number(value)) * 10) / 10) + '°F';
    }
    return `${String(value)}${control.unit}`;
  }

  /** 按品类精简明面控制：开关仅保留开关；灯保留开关/模式/亮度/色温/颜色；晾衣架保留升降停止/照明/亮度 */
  private pruneControlsForKind(spec: MIoTSpecInstance): void {
    if (this.detailKind === 'tank') {
      return;
    }
    if (this.detailKind === 'panel' || this.detailKind === 'fan' || this.detailKind === 'air-purifier') {
      this.moveSwitchModeControlsToMore();
      return;
    }
    const text = `${this.device?.model ?? ''} ${this.device?.name ?? ''} ${this.device?.urn ?? ''}`.toLowerCase();
    const isLight = this.detailKind === 'light' || text.includes('.light.') || text.includes('灯');
    const isAirer = text.includes('airer') || text.includes('晾衣');
    const isSwitch = text.includes('switch') || text.includes('plug') || text.includes('socket') ||
      text.includes('outlet') || text.includes('开关') || text.includes('插座');
    if (!isLight && !isAirer && !isSwitch) {
      this.moveSwitchModeControlsToMore();
      return;
    }
    const all: PropertyControlDescriptor[] = this.controls.concat(this.extendedControls);
    const keep: PropertyControlDescriptor[] = [];
    const moved: PropertyControlDescriptor[] = [];
    for (let i = 0; i < all.length; i++) {
      const c = all[i];
      let common = c.isPower;
      if (this.isSwitchModeControl(c)) {
        common = false;
      } else if (isLight) {
        common = common || c.isCommon || c.label === '亮度' || c.label === '色温' || c.label.includes('颜色');
      } else if (isAirer) {
        let lift = c.label.includes('电机') || c.label.includes('上升') || c.label.includes('下降') ||
          c.label.includes('停止') || c.label.includes('照明') || c.label === '亮度' || c.label.includes('位置');
        lift = lift || c.label.includes('色温') || c.unit.toUpperCase() === 'K';
        for (let k = 0; k < c.options.length; k++) {
          const option = c.options[k];
          if (option.includes('上升') || option.includes('下降') || option.includes('暂停')) lift = true;
        }
        common = common || lift;
      }
      if (common) {
        keep.push(c);
      } else {
        moved.push(c);
      }
    }
    if (keep.length === 0) {
      return;
    }
    this.controls = keep;
    this.extendedControls = moved;
    this.partitionLayoutControls(this.controls);
  }

  private isSwitchModeControl(control: PropertyControlDescriptor): boolean {
    if (!control.label.includes('模式')) return false;
    for (let i = 0; i < control.options.length; i++) {
      const option = control.options[i].toLowerCase();
      if (option.includes('有线') || option.includes('无线') ||
        option.includes('wired') || option.includes('wireless')) return true;
    }
    return false;
  }

  private moveSwitchModeControlsToMore(): void {
    const keep: PropertyControlDescriptor[] = [];
    const moved: PropertyControlDescriptor[] = this.extendedControls.slice();
    let changed = false;
    for (let i = 0; i < this.controls.length; i++) {
      const control = this.controls[i];
      if (this.isSwitchModeControl(control)) {
        moved.push(control);
        changed = true;
      } else {
        keep.push(control);
      }
    }
    if (!changed) return;
    this.controls = keep;
    this.extendedControls = moved;
    this.partitionLayoutControls(this.controls);
  }

  private isWideControl(control: PropertyControlDescriptor): boolean {
    return control.type === CapabilityControlType.SLIDER || control.type === CapabilityControlType.TEMPERATURE ||
      control.type === CapabilityControlType.VOLUME || control.type === CapabilityControlType.SELECT ||
      control.type === CapabilityControlType.TEXT;
  }

  private buildDeviceSections(spec: MIoTSpecInstance, controls: PropertyControlDescriptor[]): DeviceControlSection[] {
    if (this.detailKind.length === 0) {
      return [];
    }
    const names = resolveServiceDisplayNames(spec.services);
    const sections: DeviceControlSection[] = [];
    if (this.detailKind === 'panel') {
      const buttons = controls.filter(control =>
        this.homeChannels.some(channel => control.siid === channel.siid && control.piid === channel.piid));
      if (buttons.length) sections.push({ id: -1, title: '独立按键', controls: buttons });
      controls = controls.filter(control => !buttons.includes(control));
    }
    const tank = this.device?.model === 'hfjh.fishbowl.m100';
    for (const service of spec.services) {
      if (tank && [10, 11, 12].includes(service.iid)) continue;
      const serviceControls = controls.filter((control: PropertyControlDescriptor): boolean =>
        control.siid === service.iid && !control.isPower &&
        !(tank && ['4.1', '2.4'].includes(control.siid + '.' + control.piid)));
      if (serviceControls.length > 0) {
        let title = names.get(service.iid) ?? translateMiotText(service.description.trim() || service.name);
        if (this.detailKind === 'fan' || this.detailKind === 'air-purifier') {
          if (service.name === 'fan' || service.name === 'fan-control') title = '风速与送风';
          if (service.name === 'air-purifier') title = '净化模式与风速';
          if (service.name === 'environment') title = '室内空气';
          if (service.name === 'filter') title = names.get(service.iid) ?? '滤芯状态';
        }
        sections.push({ id: service.iid, title: tank ? (tankSectionNames[String(service.iid)] ?? title) : title, controls: serviceControls });
      }
    }
    if (this.detailKind === 'fan' || this.detailKind === 'air-purifier') {
      const order = this.detailKind === 'fan' ? ['风速与送风', '室内空气'] : ['室内空气', '净化模式与风速', '风速与送风', '滤芯状态'];
      sections.sort((a, b) => (order.includes(a.title) ? order.indexOf(a.title) : order.length) -
        (order.includes(b.title) ? order.indexOf(b.title) : order.length));
    }
    if (tank) {
      const order = [2, 15, 7, 8, 9, 6, 5, 4, 14, 13, 16, 17];
      sections.sort((a: DeviceControlSection, b: DeviceControlSection) => order.indexOf(a.id) - order.indexOf(b.id));
    }
    return sections;
  }

  private cardControlKey(control: PropertyControlDescriptor): string {
    return `${control.siid}.${control.piid}`;
  }

  private cardSelectedStorageKey(): string {
    return `device_detail_selected_cards_${this.did}`;
  }

  private cardInitializedStorageKey(): string {
    return `device_detail_selected_cards_init_${this.did}`;
  }

  private allPropertyControls(): PropertyControlDescriptor[] {
    const all = this.controls.concat(this.extendedControls);
    const result: PropertyControlDescriptor[] = [];
    const seen = new Set<string>();
    for (let i = 0; i < all.length; i++) {
      const key = this.cardControlKey(all[i]);
      if (seen.has(key)) continue;
      seen.add(key);
      result.push(all[i]);
    }
    return result;
  }

  private defaultSelectedCardKeys(): string[] {
    const keys: string[] = [];
    if (this.isAirerDevice()) {
      const motor = this.findAirerMotorControl();
      const target = this.findAirerTargetPositionControl();
      const brightness = this.findAirerControl('亮度', true);
      if (motor !== null) keys.push(this.cardControlKey(motor));
      if (target !== null) keys.push(this.cardControlKey(target));
      if (this.powerControlList.length > 0) keys.push(this.cardControlKey(this.powerControlList[0]));
      if (brightness !== null) keys.push(this.cardControlKey(brightness));
      return keys;
    }
    for (let i = 0; i < this.controls.length; i++) {
      keys.push(this.cardControlKey(this.controls[i]));
    }
    return keys;
  }

  private loadCardSelection(): void {
    if (AppSettingsStore.getBoolean(this.cardInitializedStorageKey(), false)) {
      this.selectedCardKeys = AppSettingsStore.getStringArray(this.cardSelectedStorageKey(), []);
      return;
    }
    this.selectedCardKeys = this.defaultSelectedCardKeys();
    AppSettingsStore.setStringArray(this.cardSelectedStorageKey(), this.selectedCardKeys);
    AppSettingsStore.setBoolean(this.cardInitializedStorageKey(), true);
  }

  private isCardSelected(control: PropertyControlDescriptor): boolean {
    return this.selectedCardKeys.indexOf(this.cardControlKey(control)) >= 0;
  }

  private selectedPropertyControls(): PropertyControlDescriptor[] {
    return this.allPropertyControls().filter((control: PropertyControlDescriptor): boolean =>
      this.isCardSelected(control));
  }

  private selectedPowerControl(): PropertyControlDescriptor | null {
    const selected = this.selectedPropertyControls();
    for (let i = 0; i < selected.length; i++) {
      if (selected[i].isPower && selected[i].type === CapabilityControlType.TOGGLE) {
        return selected[i];
      }
    }
    return null;
  }

  private selectedSelectControls(): PropertyControlDescriptor[] {
    return this.selectedPropertyControls().filter((control: PropertyControlDescriptor): boolean =>
      control.type === CapabilityControlType.SELECT);
  }

  private selectedSmallControls(): PropertyControlDescriptor[] {
    return this.selectedPropertyControls().filter((control: PropertyControlDescriptor): boolean => {
      if (control.isPower && control.type === CapabilityControlType.TOGGLE) return false;
      if (control.type === CapabilityControlType.SELECT) return false;
      if (control.type === CapabilityControlType.READOUT && !control.writable) return false;
      return true;
    });
  }

  private selectedReadoutControls(): PropertyControlDescriptor[] {
    return this.selectedPropertyControls().filter((control: PropertyControlDescriptor): boolean =>
      control.type === CapabilityControlType.READOUT && !control.writable);
  }

  private rebuildCardSections(): void {
    if (this.deviceSpec === null) return;
    this.deviceControlSections = this.buildDeviceSections(this.deviceSpec, this.selectedPropertyControls());
  }

  private updateCardSelection(control: PropertyControlDescriptor, selected: boolean): void {
    const key = this.cardControlKey(control);
    let next = this.selectedCardKeys.filter((item: string): boolean => item !== key);
    if (selected) next = next.concat([key]);
    this.selectedCardKeys = next;
    AppSettingsStore.setStringArray(this.cardSelectedStorageKey(), next);
    AppSettingsStore.setBoolean(this.cardInitializedStorageKey(), true);
    this.rebuildCardSections();
  }

  private resetCardSelection(): void {
    this.selectedCardKeys = this.defaultSelectedCardKeys();
    AppSettingsStore.setStringArray(this.cardSelectedStorageKey(), this.selectedCardKeys);
    AppSettingsStore.setBoolean(this.cardInitializedStorageKey(), true);
    this.rebuildCardSections();
  }

  private selectedExistingCardCount(): number {
    let count = 0;
    const all = this.allPropertyControls();
    for (let i = 0; i < all.length; i++) {
      if (this.isCardSelected(all[i])) count++;
    }
    return count;
  }

  private findControlByPredicate(
    list: PropertyControlDescriptor[],
    predicate: (c: PropertyControlDescriptor) => boolean
  ): PropertyControlDescriptor | null {
    for (let i = 0; i < list.length; i++) {
      if (predicate(list[i])) {
        return list[i];
      }
    }
    return null;
  }

  private findTankTempControl(): PropertyControlDescriptor | null {
    const all = this.controls.concat(this.extendedControls);
    return this.findControlByPredicate(all, (c: PropertyControlDescriptor): boolean => {
      const unit = c.unit.toLowerCase();
      return unit.includes('℃') || unit.includes('°c') || unit === 'c' ||
        c.label.includes('水温') || c.label.includes('温度');
    });
  }

  private tankTempValueText(): string {
    const temp = this.findTankTempControl();
    if (temp === null) {
      return '--';
    }
    const v = this.getValue(temp);
    if (v === undefined || v === null) {
      return '--';
    }
    const num = this.temperatureFahrenheit && isCelsiusUnit(temp.unit) ? celsiusToFahrenheit(Number(v)) : Number(v);
    if (Number.isNaN(num)) {
      return String(v);
    }
    return Number.isInteger(num) ? String(num) : num.toFixed(1);
  }

  private findTankLightSection(): DeviceControlSection | null {
    for (let i = 0; i < this.deviceControlSections.length; i++) {
      const s = this.deviceControlSections[i];
      if (!s.title.includes('指示') && (s.title === '灯光' || s.title === '照明' || s.title.includes('灯'))) {
        return s;
      }
    }
    for (let i = 0; i < this.deviceControlSections.length; i++) {
      const s = this.deviceControlSections[i];
      if (s.title.includes('指示')) {
        continue;
      }
      const modeCtrl = this.findSectionModeSelect(s);
      if (modeCtrl !== null && modeCtrl.options.length >= 4) {
        return s;
      }
    }
    return null;
  }

  private nonLightTankSections(): DeviceControlSection[] {
    const lightSection = this.findTankLightSection();
    return this.deviceControlSections.filter((s: DeviceControlSection): boolean =>
      lightSection === null || s.id !== lightSection.id);
  }

  private findSectionToggle(section: DeviceControlSection): PropertyControlDescriptor | null {
    return this.findControlByPredicate(section.controls, (c: PropertyControlDescriptor): boolean =>
      c.type === CapabilityControlType.TOGGLE);
  }

  private findSectionModeSelect(section: DeviceControlSection): PropertyControlDescriptor | null {
    return this.findControlByPredicate(section.controls, (c: PropertyControlDescriptor): boolean =>
      c.type === CapabilityControlType.SELECT && c.options.length > 0);
  }

  private findSectionOtherControls(
    section: DeviceControlSection,
    toggle: PropertyControlDescriptor | null,
    modeSelect: PropertyControlDescriptor | null
  ): PropertyControlDescriptor[] {
    const isFishbowl = this.device?.model === 'hfjh.fishbowl.m100';
    const isStreamMode = Number(this.valueByKey('15.2')) === 1;
    return section.controls.filter((c: PropertyControlDescriptor): boolean => {
      if (toggle !== null && c.siid === toggle.siid && c.piid === toggle.piid) {
        return false;
      }
      if (modeSelect !== null && c.siid === modeSelect.siid && c.piid === modeSelect.piid) {
        return false;
      }
      // 鱼缸流光速度（15.5）仅在「流光」模式下显示，避免平时干扰
      if (isFishbowl && c.siid === 15 && c.piid === 5 && !isStreamMode) {
        return false;
      }
      return c.type !== CapabilityControlType.READOUT || this.hasReadableValue(c);
    });
  }

  private modeChoices(control: PropertyControlDescriptor): TankMode[] {
    if (this.device?.model === 'hfjh.fishbowl.m100' &&
      ((control.siid === 15 && control.piid === 2) || (control.siid === 8 && control.piid === 5))) {
      return this.lightModes.filter((m: TankMode) => control.optionValues.includes(m.id));
    }
    return control.options.map((name: string, i: number): TankMode =>
      ({ id: control.optionValues[i] as number, name: name, color: '' }));
  }

  private swatchColorsForOption(mode: TankMode, index: number): Array<[ResourceColor, number]> {
    if (mode.color) return [[mode.color, 0], [mode.color, 1]];
    const lower = mode.name.toLowerCase();
    if (lower === '南美风') return [['#FFE1C5', 0], ['#FFD5AC', 1]];
    if (lower.includes('流光') || lower.includes('stream') || lower.includes('rainbow')) {
      return [['#7CE8A8', 0.0], ['#FFE066', 0.35], ['#FF6B9D', 0.7], ['#7B61FF', 1.0]];
    }
    if (lower.includes('白光') || lower.includes('white')) {
      return [['#FFFFFF', 0.0], ['#E9EBEF', 1.0]];
    }
    if (lower.includes('水草') || lower.includes('plant')) {
      return [['#FFFCE6', 0.0], ['#F4EDC4', 1.0]];
    }
    if (lower.includes('日光') || lower.includes('day') || lower.includes('sun')) {
      return [['#FFF0D7', 0.0], ['#FFB14A', 1.0]];
    }
    if (lower.includes('夜灯') || lower === 'night') {
      return [['#FFECC7', 0.0], ['#F7D098', 1.0]];
    }
    if (lower.includes('午夜') || lower.includes('midnight')) {
      return [['#E4A6B0', 0.0], ['#CE8A98', 1.0]];
    }
    if (lower.includes('溪流') || lower.includes('stream') || lower.includes('蓝')) {
      return [['#D7E3FF', 0.0], ['#B8CDFA', 1.0]];
    }
    const palettes: Array<Array<[ResourceColor, number]>> = [
      [['#FAD6B8', 0.0], ['#F2B88B', 1.0]],
      [['#D4E2FF', 0.0], ['#B2C8FA', 1.0]],
      [['#E2A4AE', 0.0], ['#CA8491', 1.0]],
      [['#C7F0DF', 0.0], ['#95DEC1', 1.0]],
      [['#DFD1FA', 0.0], ['#C2ABF5', 1.0]],
      [['#FFE7B3', 0.0], ['#FAD07D', 1.0]]
    ];
    return palettes[index % palettes.length];
  }

  private sectionBadgeSymbol(title: string): Resource {
    if (title.includes('灯')) {
      return $r('sys.symbol.lightbulb_fill');
    }
    if (title.includes('水泵') || title.includes('泵') || title.includes('流')) {
      return $r('sys.symbol.drop_fill');
    }
    if (title.includes('喂') || title.includes('食') || title.includes('定时')) {
      return $r('sys.symbol.clock');
    }
    if (title.includes('滤') || title.includes('耗材')) {
      return $r('sys.symbol.archivebox');
    }
    if (title.includes('温')) {
      return $r('sys.symbol.thermometer');
    }
    return $r('sys.symbol.slider_horizontal_2');
  }

  private findLightBrightnessControl(): PropertyControlDescriptor | null {
    return this.findControlByPredicate(this.controls, (c: PropertyControlDescriptor): boolean =>
      c.label.includes('亮度') || c.unit === '%');
  }

  private findLightColorTempControl(): PropertyControlDescriptor | null {
    return this.findControlByPredicate(this.controls, (c: PropertyControlDescriptor): boolean =>
      c.label.includes('色温') || c.unit.toUpperCase() === 'K');
  }

  private findLightModeControl(): PropertyControlDescriptor | null {
    return this.findControlByPredicate(this.controls, (c: PropertyControlDescriptor): boolean =>
      c.type === CapabilityControlType.SELECT && c.options.length > 0);
  }

  private isMainPowerOn(): boolean {
    if (this.powerControlList.length === 0) {
      return false;
    }
    return this.powerState(this.powerControlList[0]) === true;
  }

  private lightHeroSubtitle(): string {
    if (!this.powerControlList.length || this.powerState(this.powerControlList[0]) === undefined) {
      return '下拉刷新设备状态';
    }
    const parts: string[] = [];
    const ct = this.findLightColorTempControl();
    if (ct !== null && this.hasReadableValue(ct)) {
      parts.push(this.groupValueText(ct));
    }
    const mode = this.findLightModeControl();
    if (mode !== null && this.hasReadableValue(mode)) {
      parts.push(this.groupValueText(mode));
    }
    return parts.length > 0 ? parts.join('  ·  ') : (this.isMainPowerOn() ? '照明开启中' : '轻点下方开关开启照明');
  }

  @Builder
  detailMoreMenu() {
    Menu() {
      MenuItem({
        content: '刷新状态',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.arrow_counterclockwise'))
      })
        .onClick(() => {
          this.refreshDevice();
        })
      MenuItem({
        content: '分享设备 / 快捷指令',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.share'))
      })
        .onClick(() => {
          this.shareCurrentDevice();
        })
      MenuItem({
        content: '重命名与房间',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_and_pencil'))
      })
        .onClick(() => {
          this.openManageSheet();
        })
      MenuItem({
        content: '设备信息',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.info_circle'))
      })
        .onClick(() => {
          this.openAboutDevice();
        })
    }
  }

  private tankEditValue(control: PropertyControlDescriptor): Object | undefined {
    const key = control.siid + '.' + control.piid;
    return this.tankDrafts.find((item: PropertyValueState) => item.key === key)?.value ?? this.getValue(control);
  }

  private isTankStagedKey(key: string): boolean {
    return key === '4.5' || key === '7.2' || key === '8.3' || key === '9.4' || key === '9.5';
  }

  private editSetting(control: PropertyControlDescriptor, value: Object): void {
    const key = control.siid + '.' + control.piid;
    if (this.device?.model !== 'hfjh.fishbowl.m100' || control.isCommon || !this.isTankStagedKey(key)) {
      this.setValue(control, value);
      return;
    }
    const rest = this.tankDrafts.filter((item: PropertyValueState) => item.key !== key);
    if (value !== this.getValue(control)) rest.push({ key: key, value: value });
    this.tankDrafts = rest;
  }

  private findExtendedByKey(key: string): PropertyControlDescriptor | null {
    for (let i = 0; i < this.extendedControls.length; i++) {
      const c = this.extendedControls[i];
      if (`${c.siid}.${c.piid}` === key) {
        return c;
      }
    }
    return null;
  }

  private tankTempText(val: Object | undefined): string {
    if (typeof val !== 'number' || Number.isNaN(val)) {
      return '--';
    }
    if (this.temperatureFahrenheit) {
      const f = Math.round(celsiusToFahrenheit(val) * 10) / 10;
      return `${Number.isInteger(f) ? String(f) : f.toFixed(1)}°F`;
    }
    return `${val}°C`;
  }

  private async saveTankTempRange(minCtrl: PropertyControlDescriptor, maxCtrl: PropertyControlDescriptor): Promise<void> {
    const curMin = this.getValue(minCtrl);
    const curMax = this.getValue(maxCtrl);
    const nextMin = Number(this.tankEditValue(minCtrl));
    const nextMax = Number(this.tankEditValue(maxCtrl));
    if (typeof curMin !== 'number' || typeof curMax !== 'number') {
      this.getUIContext().getPromptAction().showToast({ message: '暂未读到完整温度范围，请刷新后重试' });
      return;
    }
    if (!tankRangeValid('9.4', nextMin, nextMax) || !tankRangeValid('9.5', nextMax, nextMin)) {
      this.getUIContext().getPromptAction().showToast({ message: '温度下限需低于温度上限' });
      return;
    }
    const order = tankTempSaveOrder(nextMin, nextMax, curMin, curMax);
    if (order.length === 0) {
      this.cancelTankDraft('9.4');
      this.cancelTankDraft('9.5');
      return;
    }
    for (let i = 0; i < order.length; i++) {
      const key = order[i];
      const ctrl = key === '9.4' ? minCtrl : maxCtrl;
      const target = key === '9.4' ? nextMin : nextMax;
      if (!await this.setValue(ctrl, target)) {
        if (i > 0) {
          this.getUIContext().getPromptAction().showToast({ message: '仅保存了温度' +
            (order[0] === '9.4' ? '下限' : '上限') + '，请核对后重试' });
        }
        return;
      }
    }
  }

  private saveTankEdit(control: PropertyControlDescriptor): void {
    const value = this.tankEditValue(control);
    if (value === undefined || value === this.getValue(control) || !this.hasReadableValue(control)) return;
    this.setValue(control, value);
  }

  private previousSetting(control: PropertyControlDescriptor): Object | undefined {
    const key = control.siid + '.' + control.piid;
    return this.tankPrevious.find((item: PropertyValueState) => item.key === key)?.value;
  }

  private tankSettingText(control: PropertyControlDescriptor, value: Object | undefined): string {
    const key = control.siid + '.' + control.piid;
    if (key === '7.2') return String(value).replace(/:00(?=-|$)/g, '').replace('-', ' 至 ');
    if (key === '8.3') return tankDays(value);
    if (key === '4.5' && typeof value === 'number') return '#' + value.toString(16).padStart(6, '0').toUpperCase();
    if (key === '8.5') return this.lightModes.find((m: TankMode) => m.id === value)?.name ?? '未识别';
    return this.groupValueText(control, value);
  }

  /** 顶栏「更多」：在右上角图标下方弹出小型菜单（promptAction.openMenu） */
  private openMoreMenu(): void {
    const uiContext = this.getUIContext();
    const promptAction = uiContext.getPromptAction();
    const params = new DeviceMoreMenuParams();
    params.onRefresh = () => {
      this.refreshDevice();
    };
    params.onShare = () => {
      this.shareCurrentDevice();
    };
    params.onRename = () => {
      this.openManageSheet();
    };
    params.onAbout = () => {
      this.openAboutDevice();
    };
    params.onFeedback = () => {
      this.getUIContext().getRouter().pushUrl({ url: 'pages/FeedbackPage' });
    };
    params.onCreateScene = () => {
      this.getUIContext().getRouter().pushUrl({
        url: 'pages/SceneCreatePage',
        params: { presetDid: this.did }
      }).catch((): void => {
      });
    };
    params.onWidget = () => {
      this.getUIContext().getRouter().pushUrl({ url: 'pages/WidgetManagePage' }).catch((): void => {
      });
    };
    params.onTimer = () => {
      const power = this.powerControlList.length > 0 ? this.powerControlList[0] : null;
      this.getUIContext().getRouter().pushUrl({
        url: 'pages/DeviceTimerPage',
        params: {
          did: this.did,
          name: this.device !== null ? this.device.name : '设备',
          siid: power !== null ? power.siid : -1,
          piid: power !== null ? power.piid : -1,
          label: power !== null ? power.label : '电源'
        }
      }).catch((): void => {
      });
    };
    params.hasSettings = this.actions.length > 0;
    params.onSettings = () => {
      this.showMoreSheet = true;
    };
    params.isDarkMode = this.isDarkMode;
    if (this.homeChannels.length > 1) {
      params.showSplit = true;
      params.splitOn = this.visibleKeys.length > 0;
      params.onSplitChange = (on: boolean) => {
        this.saveHomeKeys(on ? this.homeChannels.map((channel: SwitchChannel) => channel.id) : []);
      };
    }
    const contentNode = new ComponentContent<DeviceMoreMenuParams>(uiContext, wrapBuilder(deviceMoreMenuBuilder), params);
    try {
      promptAction.openMenu(contentNode, { id: 'deviceMoreMenu' },
        { backgroundColor: this.isDarkMode ? '#1F2023' : '#FFFFFF' })
        .catch((err: Error) => {
          Logger.error('open more menu failed, %{public}s', err.message);
        });
    } catch (err) {
    }
  }

  @Builder
  moreSheetBuilder() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: '设备动作',
        onClose: () => {
          this.showMoreSheet = false;
        }
      })

      Scroll() {
        Column({ space: 10 }) {
          if (this.actions.length > 0) {
            Text('动作')
              .fontSize(14)
              .fontColor(HwColor.textSecondary)
              .width('100%')
              .padding({ left: 4 })
            this.advancedActionsSection()
          } else {
            Text('此设备暂无可执行动作')
              .fontSize(14)
              .fontColor(HwColor.textSecondary)
              .width('100%')
              .padding({ left: 4, top: 10 })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 2, bottom: 24 })
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          this.trackSheetBodyHeight(newArea);
        })
      }
      .width('100%')
      .height(this.sheetScrollHeight(560))
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  @Builder
  cardEditorSheet() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: '编辑卡片',
        onClose: () => {
          this.showCardEditor = false;
        }
      })

      Text(`已显示 ${this.selectedExistingCardCount()} / ${this.allPropertyControls().length} 张卡片 · 不包含动作`)
        .fontSize(13)
        .fontColor(HwColor.textSecondary)
        .width('100%')
        .padding({ left: 20, right: 20, top: 4, bottom: 10 })

      Scroll() {
        Column({ space: 8 }) {
          ForEach(this.allPropertyControls(), (control: PropertyControlDescriptor) => {
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text(control.label)
                  .fontFamily(this.appFontFamily(control.label))
                  .fontWeight(this.appFontWeight())
                  .fontSize(15)
                  .fontColor(HwColor.textPrimary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                Text(control.writable ? '可控制' : '只读状态')
                  .fontSize(11)
                  .fontColor(HwColor.textSecondary)
                  .width('100%')
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: this.isCardSelected(control) })
                .width(50)
                .height(28)
                .selectedColor(HwColor.primary)
                .onChange((isOn: boolean) => {
                  if (this.isCardSelected(control) !== isOn) {
                    this.updateCardSelection(control, isOn);
                  }
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .borderRadius(HwRadius.large)
            .backgroundColor(this.isDarkMode ? '#26FFFFFF' : '#B8FFFFFF')
            .alignItems(VerticalAlign.Center)
          }, (control: PropertyControlDescriptor) => `card_edit_${control.siid}_${control.piid}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 16 })
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          this.trackSheetBodyHeight(newArea);
        })
      }
      .width('100%')
      .height(this.sheetScrollHeight(560))
      .align(Alignment.Top)
      .scrollBar(BarState.Off)

      Row() {
        Text('恢复默认卡片')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.primary)
          .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .onClick(() => {
            this.resetCardSelection();
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 4, bottom: 20 })
    }
    .width('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  @Builder
  cardEditCapsule() {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.square_and_pencil'))
        .fontSize(18)
        .fontColor([HwColor.primary])
      Text('编辑')
        .fontFamily(this.appFontFamily('编辑'))
        .fontWeight(FontWeight.Medium)
        .fontSize(14)
        .fontColor(HwColor.textPrimary)
    }
    .height(42)
    .padding({ left: 16, right: 16 })
    .borderRadius(21)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(
      this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .onClick(() => {
      Haptic.soft();
      this.showCardEditor = true;
    })
    .bindSheet($$this.showCardEditor, this.cardEditorSheet(), immersiveSheetOptions(SheetSize.FIT_CONTENT))
    .accessibilityText('编辑设备卡片')
  }

  @Builder
  moreSheetRow(icon: Resource, label: string, onTap: () => void) {
    Row({ space: 12 }) {
      SymbolGlyph(icon).fontSize(20).fontColor([HwColor.primary])
      Text(label).fontSize(16).fontColor(HwColor.textPrimary).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([HwColor.textSecondary])
    }
    .width('100%')
    .height(52)
    .padding({ left: 20, right: 20 })
    .onClick(() => {
      onTap();
    })
  }

  @Builder
  tankCardHeader(icon: Resource, title: string, subtitle: string) {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(icon).fontSize(18).fontColor([HwColor.primary])
      }
      .width(30)
      .height(30)
      .borderRadius(15)
      .backgroundColor(HwColor.accentFill)

      Column({ space: 2 }) {
        Text(title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
        if (subtitle.length > 0) {
          Text(subtitle)
            .fontSize(12)
            .fontColor(HwColor.textSecondary)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  tankToggleRow(control: PropertyControlDescriptor, title: string, subtitle: string) {
    Row({ space: 12 }) {
      Column({ space: 3 }) {
        Text(title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
        if (subtitle.length > 0) {
          Text(subtitle)
            .fontSize(12)
            .lineHeight(17)
            .fontColor(HwColor.textSecondary)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.writingProperties.includes(`${control.siid}.${control.piid}`)) {
        LoadingProgress().width(20).height(20).color(HwColor.primary)
      }
      Toggle({ type: ToggleType.Switch, isOn: this.powerState(control) === true })
        .selectedColor(HwColor.primary)
        .width(44)
        .height(26)
        .enabled(control.writable && !this.writingProperties.includes(`${control.siid}.${control.piid}`))
        .onChange((isOn: boolean) => {
          if (this.powerState(control) !== isOn) {
            this.setValue(control, isOn);
          }
        })
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  tankSegmentRow(control: PropertyControlDescriptor, title: string) {
    Row({ space: 10 }) {
      Text(title)
        .fontSize(14)
        .fontColor(HwColor.textPrimary)
        .layoutWeight(1)
      Row({ space: 4 }) {
        ForEach(control.options, (label: string, idx?: number) => {
          Text(label)
            .fontSize(12)
            .fontWeight(this.getValue(control) === control.optionValues[idx ?? 0] ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.getValue(control) === control.optionValues[idx ?? 0] ? HwColor.primary : HwColor.textSecondary)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .borderRadius(10)
            .backgroundColor(this.getValue(control) === control.optionValues[idx ?? 0]
              ? (this.isDarkMode ? '#2A2B30' : '#FFFFFF')
              : Color.Transparent)
            .onClick(() => {
              const targetVal = control.optionValues[idx ?? 0];
              if (this.getValue(control) !== targetVal && control.writable) {
                Haptic.soft();
                this.setValue(control, targetVal);
              }
            })
        }, (label: string, idx?: number) => `seg_${control.siid}_${control.piid}_${idx ?? 0}`)
      }
      .padding(3)
      .borderRadius(12)
      .backgroundColor(this.isDarkMode ? '#191A1D' : '#EDF2F7')
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .enabled(!this.writingProperties.includes(`${control.siid}.${control.piid}`))
  }

  @Builder
  tankStepperRow(title: string, displayText: string, canMinus: boolean, canPlus: boolean, onMinus: () => void, onPlus: () => void) {
    Row({ space: 10 }) {
      Text(title)
        .fontSize(14)
        .fontColor(HwColor.textPrimary)
        .layoutWeight(1)
      Row({ space: 8 }) {
        Text('−')
          .width(30)
          .height(30)
          .fontSize(18)
          .textAlign(TextAlign.Center)
          .borderRadius(15)
          .fontColor(canMinus ? HwColor.primary : HwColor.textSecondary)
          .backgroundColor(this.isDarkMode ? '#222327' : '#EDF2F7')
          .opacity(canMinus ? 1 : 0.4)
          .onClick(() => {
            if (canMinus) {
              Haptic.soft();
              onMinus();
            }
          })
        Text(displayText)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
          .constraintSize({ minWidth: 54 })
          .textAlign(TextAlign.Center)
        Text('+')
          .width(30)
          .height(30)
          .fontSize(18)
          .textAlign(TextAlign.Center)
          .borderRadius(15)
          .fontColor(canPlus ? HwColor.primary : HwColor.textSecondary)
          .backgroundColor(this.isDarkMode ? '#222327' : '#EDF2F7')
          .opacity(canPlus ? 1 : 0.4)
          .onClick(() => {
            if (canPlus) {
              Haptic.soft();
              onPlus();
            }
          })
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  tankCompactModeChips(control: PropertyControlDescriptor) {
    Column({ space: 8 }) {
      Text('勿扰灯光模式')
        .fontSize(14)
        .fontColor(HwColor.textPrimary)
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
        ForEach(this.modeChoices(control), (mode: TankMode, index?: number) => {
          Row({ space: 6 }) {
            Column()
              .width(12)
              .height(12)
              .borderRadius(6)
              .linearGradient({
                angle: 135,
                colors: this.swatchColorsForOption(mode, index ?? 0)
              })
              .border({ width: 0.5, color: this.isDarkMode ? '#40FFFFFF' : '#26000000' })
            Text(mode.name)
              .fontSize(12)
              .fontWeight(this.getValue(control) === mode.id ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.getValue(control) === mode.id ? HwColor.primary : HwColor.textSecondary)
          }
          .padding({ left: 10, right: 11, top: 7, bottom: 7 })
          .borderRadius(14)
          .backgroundColor(this.getValue(control) === mode.id
            ? HwColor.accentFill
            : (this.isDarkMode ? '#1B1C1F' : '#F1F5F9'))
          .border({
            width: this.getValue(control) === mode.id ? 1 : 0,
            color: this.getValue(control) === mode.id ? HwColor.primary : Color.Transparent
          })
          .margin({ right: 8, bottom: 8 })
          .onClick(() => {
            if (control.writable && this.getValue(control) !== mode.id) {
              Haptic.soft();
              this.setValue(control, mode.id);
            }
          })
        }, (mode: TankMode) => `dnd_m_${mode.id}_${mode.name}`)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 6, bottom: 2 })
    .enabled(!this.writingProperties.includes(`${control.siid}.${control.piid}`))
  }

  @Builder
  tankReadOnlyRow(label: string, valueText: string) {
    Row({ space: 8 }) {
      Text(label)
        .fontSize(14)
        .fontColor(HwColor.textPrimary)
        .layoutWeight(1)
      Text(valueText)
        .fontSize(14)
        .fontColor(HwColor.textSecondary)
    }
    .width('100%')
    .padding({ top: 9, bottom: 9 })
  }

  private pumpWarningText(dnd: boolean): string {
    if (!this.pumpPlans.length) return '';
    const values: Record<string, Object> = { '7.1': false, '6.3': false };
    for (const key of (dnd ? ['7.1', '7.2', '8.3'] : ['6.3', '6.11'])) {
      const control = this.findExtendedByKey(key);
      const value = control ? this.tankEditValue(control) : undefined;
      if (value !== undefined) values[key] = value;
    }
    return pumpWarnings(this.pumpPlans, this.feedPlans, values).join('\n');
  }

  @Builder
  pumpWarning(dnd: boolean) {
    if (this.pumpWarningText(dnd)) {
      Text(this.pumpWarningText(dnd)).fontSize(14).fontColor(HwColor.danger).width('100%')
    }
  }

  @Builder
  tankFeedingCard() {
    Column({ space: 8 }) {
      this.tankCardHeader($r('sys.symbol.clock'), '喂食设置', '立即喂食请切换上方「动作」页签')

      Row({ space: 8 }) {
        Text(`状态：${this.findExtendedByKey('6.1') !== null ? this.groupValueText(this.findExtendedByKey('6.1') as PropertyControlDescriptor) : '--'}`)
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor(this.isDarkMode ? '#1B1C1F' : '#F1F5F9')
        Text(`今日已喂：${this.findExtendedByKey('6.2') !== null ? this.groupValueText(this.findExtendedByKey('6.2') as PropertyControlDescriptor) : '--'}`)
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor(this.isDarkMode ? '#1B1C1F' : '#F1F5F9')
        if (this.valueByKey('6.10') === 1) {
          Text('水泵暂停中')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#D97706')
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .borderRadius(10)
            .backgroundColor(this.isDarkMode ? '#28F59E0B' : '#1AF59E0B')
        }
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })

      TankPlans({ did: this.did, onPlansChanged: (plans: TankPlan[]) => { this.feedPlans = plans; } })

      if (this.findExtendedByKey('6.3') !== null) {
        Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
        this.tankToggleRow(
          this.findExtendedByKey('6.3') as PropertyControlDescriptor,
          '喂食时暂停水泵',
          '避免水流冲散鱼粮，喂食后自动恢复运行'
        )
        this.pumpWarning(false)
        if (this.powerState(this.findExtendedByKey('6.3') as PropertyControlDescriptor) === true &&
          this.findExtendedByKey('6.11') !== null) {
          this.tankStepperRow(
            '暂停时长',
            `${typeof this.getValue(this.findExtendedByKey('6.11') as PropertyControlDescriptor) === 'number' ? String(this.getValue(this.findExtendedByKey('6.11') as PropertyControlDescriptor)) : '--'} 分钟`,
            typeof this.getValue(this.findExtendedByKey('6.11') as PropertyControlDescriptor) === 'number' &&
              Number(this.getValue(this.findExtendedByKey('6.11') as PropertyControlDescriptor)) > 1,
            typeof this.getValue(this.findExtendedByKey('6.11') as PropertyControlDescriptor) === 'number' &&
              Number(this.getValue(this.findExtendedByKey('6.11') as PropertyControlDescriptor)) < 30,
            () => {
              const c = this.findExtendedByKey('6.11') as PropertyControlDescriptor;
              this.setValue(c, Math.max(1, Number(this.getValue(c)) - 1));
            },
            () => {
              const c = this.findExtendedByKey('6.11') as PropertyControlDescriptor;
              this.setValue(c, Math.min(30, Number(this.getValue(c)) + 1));
            }
          )
        }
      }

    }
    .width('100%')
    .padding(16)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tankTempAlertCard() {
    Column({ space: 8 }) {
      this.tankCardHeader(
        $r('sys.symbol.thermometer'),
        '水温提醒',
        `水温超出范围时提醒 · 当前水温 ${this.tankTempValueText()}${this.temperatureFahrenheit ? '°F' : '°C'}`
      )

      if (this.findExtendedByKey('9.3') !== null) {
        this.tankToggleRow(
          this.findExtendedByKey('9.3') as PropertyControlDescriptor,
          '开启水温异常提醒',
          ''
        )
      }

      if ((this.findExtendedByKey('9.3') === null ||
        this.powerState(this.findExtendedByKey('9.3') as PropertyControlDescriptor) === true) &&
        this.findExtendedByKey('9.4') !== null &&
        this.findExtendedByKey('9.5') !== null) {
        Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
        Row() {
          Text('提醒范围')
            .fontSize(14)
            .fontColor(HwColor.textSecondary)
          Blank()
          Text(`${this.tankTempText(this.tankEditValue(this.findExtendedByKey('9.4') as PropertyControlDescriptor))} ~ ${this.tankTempText(this.tankEditValue(this.findExtendedByKey('9.5') as PropertyControlDescriptor))}`)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(HwColor.primary)
        }
        .width('100%')
        .padding({ top: 2 })

        this.tankStepperRow(
          '低于此温度提醒',
          this.tankTempText(this.tankEditValue(this.findExtendedByKey('9.4') as PropertyControlDescriptor)),
          typeof this.tankEditValue(this.findExtendedByKey('9.4') as PropertyControlDescriptor) === 'number' &&
            Number(this.tankEditValue(this.findExtendedByKey('9.4') as PropertyControlDescriptor)) > 0,
          typeof this.tankEditValue(this.findExtendedByKey('9.4') as PropertyControlDescriptor) === 'number' &&
            typeof this.tankEditValue(this.findExtendedByKey('9.5') as PropertyControlDescriptor) === 'number' &&
            Number(this.tankEditValue(this.findExtendedByKey('9.4') as PropertyControlDescriptor)) + 1 <
              Number(this.tankEditValue(this.findExtendedByKey('9.5') as PropertyControlDescriptor)),
          () => {
            const c = this.findExtendedByKey('9.4') as PropertyControlDescriptor;
            this.editSetting(c, Math.max(0, Number(this.tankEditValue(c)) - 1));
          },
          () => {
            const c = this.findExtendedByKey('9.4') as PropertyControlDescriptor;
            const maxVal = Number(this.tankEditValue(this.findExtendedByKey('9.5') as PropertyControlDescriptor));
            this.editSetting(c, Math.min(maxVal - 1, Number(this.tankEditValue(c)) + 1));
          }
        )

        this.tankStepperRow(
          '高于此温度提醒',
          this.tankTempText(this.tankEditValue(this.findExtendedByKey('9.5') as PropertyControlDescriptor)),
          typeof this.tankEditValue(this.findExtendedByKey('9.5') as PropertyControlDescriptor) === 'number' &&
            typeof this.tankEditValue(this.findExtendedByKey('9.4') as PropertyControlDescriptor) === 'number' &&
            Number(this.tankEditValue(this.findExtendedByKey('9.5') as PropertyControlDescriptor)) - 1 >
              Number(this.tankEditValue(this.findExtendedByKey('9.4') as PropertyControlDescriptor)),
          typeof this.tankEditValue(this.findExtendedByKey('9.5') as PropertyControlDescriptor) === 'number' &&
            Number(this.tankEditValue(this.findExtendedByKey('9.5') as PropertyControlDescriptor)) < 40,
          () => {
            const c = this.findExtendedByKey('9.5') as PropertyControlDescriptor;
            const minVal = Number(this.tankEditValue(this.findExtendedByKey('9.4') as PropertyControlDescriptor));
            this.editSetting(c, Math.max(minVal + 1, Number(this.tankEditValue(c)) - 1));
          },
          () => {
            const c = this.findExtendedByKey('9.5') as PropertyControlDescriptor;
            this.editSetting(c, Math.min(40, Number(this.tankEditValue(c)) + 1));
          }
        )

        if (this.tankEditValue(this.findExtendedByKey('9.4') as PropertyControlDescriptor) !==
            this.getValue(this.findExtendedByKey('9.4') as PropertyControlDescriptor) ||
          this.tankEditValue(this.findExtendedByKey('9.5') as PropertyControlDescriptor) !==
            this.getValue(this.findExtendedByKey('9.5') as PropertyControlDescriptor)) {
          Row({ space: 10 }) {
            Button('取消')
              .height(40).layoutWeight(1).fontSize(14)
              .fontColor(HwColor.textPrimary)
              .backgroundColor(this.isDarkMode ? '#222327' : '#EDF2F7')
              .onClick(() => {
                this.cancelTankDraft('9.4');
                this.cancelTankDraft('9.5');
              })
            Button('保存范围')
              .height(40).layoutWeight(1).fontSize(14)
              .fontColor(Color.White)
              .backgroundColor(HwColor.primary)
              .onClick(() => {
                this.saveTankTempRange(
                  this.findExtendedByKey('9.4') as PropertyControlDescriptor,
                  this.findExtendedByKey('9.5') as PropertyControlDescriptor
                );
              })
          }
          .width('100%')
          .padding({ top: 4 })
        }
      }
    }
    .enabled(!this.writingProperties.includes('9.4') && !this.writingProperties.includes('9.5'))
    .width('100%')
    .padding(16)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tankDndCard() {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.moon_fill')).fontSize(18).fontColor([HwColor.primary])
        }
        .width(30)
        .height(30)
        .borderRadius(15)
        .backgroundColor(HwColor.accentFill)

        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text('勿扰模式')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(HwColor.textPrimary)
            if (this.valueByKey('8.10') !== undefined) {
              Text(this.valueByKey('8.10') === true || this.valueByKey('8.10') === 1 ? '生效中' : '未生效')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.valueByKey('8.10') === true || this.valueByKey('8.10') === 1
                  ? (this.isDarkMode ? '#34D399' : '#059669')
                  : HwColor.textSecondary)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                .borderRadius(8)
                .backgroundColor(this.valueByKey('8.10') === true || this.valueByKey('8.10') === 1
                  ? (this.isDarkMode ? '#2610B981' : '#1810B981')
                  : (this.isDarkMode ? '#1B1C1F' : '#F1F5F9'))
            }
          }
          Text('在设定时段内自动切换为低打扰灯光与水泵')
            .fontSize(12)
            .fontColor(HwColor.textSecondary)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (this.findExtendedByKey('7.1') !== null) {
          Toggle({
            type: ToggleType.Switch,
            isOn: this.powerState(this.findExtendedByKey('7.1') as PropertyControlDescriptor) === true
          })
            .selectedColor(HwColor.primary)
            .width(44)
            .height(26)
            .enabled(!this.writingProperties.includes('7.1'))
            .onChange((isOn: boolean) => {
              const ctrl = this.findExtendedByKey('7.1') as PropertyControlDescriptor;
              if (this.powerState(ctrl) !== isOn) {
                this.setValue(ctrl, isOn);
              }
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.findExtendedByKey('7.1') !== null &&
        this.powerState(this.findExtendedByKey('7.1') as PropertyControlDescriptor) === true) {
        this.pumpWarning(true)
        if (this.findExtendedByKey('7.2') !== null) {
          Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
          Text('勿扰时段')
            .fontSize(14)
            .fontColor(HwColor.textPrimary)
            .padding({ top: 4 })
          this.tankTime(this.findExtendedByKey('7.2') as PropertyControlDescriptor)
          this.tankEditBar(this.findExtendedByKey('7.2') as PropertyControlDescriptor)
        }

        if (this.findExtendedByKey('8.3') !== null) {
          Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
          this.tankWeekdays(this.findExtendedByKey('8.3') as PropertyControlDescriptor)
          this.tankEditBar(this.findExtendedByKey('8.3') as PropertyControlDescriptor)
        }

        if (this.findExtendedByKey('8.4') !== null) {
          Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
          this.tankToggleRow(
            this.findExtendedByKey('8.4') as PropertyControlDescriptor,
            '勿扰期间开启灯光',
            this.powerState(this.findExtendedByKey('8.4') as PropertyControlDescriptor) === true
              ? '按下方模式和亮度显示'
              : '关闭后勿扰时段内自动熄灯'
          )
          if (this.powerState(this.findExtendedByKey('8.4') as PropertyControlDescriptor) === true) {
            if (this.findExtendedByKey('8.5') !== null) {
              this.tankCompactModeChips(this.findExtendedByKey('8.5') as PropertyControlDescriptor)
            }
            if (this.findExtendedByKey('8.6') !== null) {
              PropertyControl({
                control: this.findExtendedByKey('8.6') as PropertyControlDescriptor,
                value: this.getValue(this.findExtendedByKey('8.6') as PropertyControlDescriptor),
                busy: this.writingProperties.includes('8.6'),
                nativeSurface: true,
                onChanged: (value: Object) => {
                  this.setValue(this.findExtendedByKey('8.6') as PropertyControlDescriptor, value);
                }
              })
            }
            if (Number(this.valueByKey('8.5')) === 1 && this.findExtendedByKey('8.7') !== null) {
              this.tankSegmentRow(this.findExtendedByKey('8.7') as PropertyControlDescriptor, '流光速度')
            }
          }
        }

        if (this.findExtendedByKey('8.8') !== null) {
          Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
          this.tankToggleRow(
            this.findExtendedByKey('8.8') as PropertyControlDescriptor,
            '勿扰期间开启水泵',
            this.powerState(this.findExtendedByKey('8.8') as PropertyControlDescriptor) === true
              ? '可调低挡位减少夜间噪音'
              : '关闭后勿扰时段内水泵停止运行'
          )
          if (this.powerState(this.findExtendedByKey('8.8') as PropertyControlDescriptor) === true &&
            this.findExtendedByKey('8.9') !== null) {
            this.tankSegmentRow(this.findExtendedByKey('8.9') as PropertyControlDescriptor, '水泵挡位')
          }
        }
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tankBodySettingsCard() {
    Column({ space: 4 }) {
      this.tankCardHeader($r('sys.symbol.slider_horizontal_2'), '实用与机身设置', '点击开关直接生效')

      if (this.findExtendedByKey('4.7') !== null) {
        this.tankToggleRow(
          this.findExtendedByKey('4.7') as PropertyControlDescriptor,
          '开盖熄灯',
          '打开鱼缸顶盖时自动熄灭灯光'
        )
      }
      if (this.findExtendedByKey('14.1') !== null) {
        Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
        this.tankToggleRow(
          this.findExtendedByKey('14.1') as PropertyControlDescriptor,
          '机身指示灯',
          '显示鱼缸面板状态指示灯'
        )
        if (this.powerState(this.findExtendedByKey('14.1') as PropertyControlDescriptor) === true &&
          this.findExtendedByKey('14.2') !== null) {
          this.tankSegmentRow(this.findExtendedByKey('14.2') as PropertyControlDescriptor, '指示灯亮度')
        }
      }
      if (this.findExtendedByKey('13.1') !== null) {
        Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
        this.tankToggleRow(
          this.findExtendedByKey('13.1') as PropertyControlDescriptor,
          '提示音',
          '操作或提醒时发出提示音'
        )
      }
      if (this.findExtendedByKey('16.1') !== null) {
        Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
        this.tankToggleRow(
          this.findExtendedByKey('16.1') as PropertyControlDescriptor,
          '童锁',
          '锁定机身物理按键，防止误触'
        )
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tankDiagnosticsCard() {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text('运行与调试信息')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(HwColor.textPrimary)
          Text('一般无需手动调整')
            .fontSize(12)
            .fontColor(HwColor.textSecondary)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(14)
          .fontColor([HwColor.textSecondary])
          .rotate({ angle: this.showTankDiagnostics ? 180 : 0 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        Haptic.soft();
        this.showTankDiagnostics = !this.showTankDiagnostics;
      })

      if (this.showTankDiagnostics) {
        Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
        if (this.findExtendedByKey('4.4') !== null) {
          this.tankReadOnlyRow('今日水草灯时长', tankReading('4.4', this.valueByKey('4.4')))
        }
        if (this.findExtendedByKey('5.2') !== null) {
          this.tankReadOnlyRow('温度探头', this.groupValueText(this.findExtendedByKey('5.2') as PropertyControlDescriptor))
        }
        if (this.findExtendedByKey('5.3') !== null) {
          this.tankReadOnlyRow('水泵电流读数', tankReading('5.3', this.valueByKey('5.3')))
        }
        if (this.findExtendedByKey('5.4') !== null) {
          this.tankReadOnlyRow('本周期运行时长', tankReading('5.4', this.valueByKey('5.4')))
        }
        if (this.findExtendedByKey('17.1') !== null) {
          this.tankReadOnlyRow('配网时间', tankReading('17.1', this.valueByKey('17.1')))
        }
        if (this.findExtendedByKey('4.2') !== null || this.findExtendedByKey('4.5') !== null || this.findExtendedByKey('4.6') !== null) {
          Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
          Text('自定义灯效预览（仅编辑自定义模式时使用）')
            .fontSize(12)
            .fontColor(HwColor.textSecondary)
            .padding({ top: 4 })
          if (this.findExtendedByKey('4.2') !== null) {
            this.tankToggleRow(
              this.findExtendedByKey('4.2') as PropertyControlDescriptor,
              '灯光编辑模式',
              '开启后预览参数会实时作用于自定义灯效'
            )
          }
          if (this.findExtendedByKey('4.5') !== null) {
            this.tankColorEditor(this.findExtendedByKey('4.5') as PropertyControlDescriptor)
            this.tankEditBar(this.findExtendedByKey('4.5') as PropertyControlDescriptor)
          }
          if (this.findExtendedByKey('4.6') !== null) {
            PropertyControl({
              control: this.findExtendedByKey('4.6') as PropertyControlDescriptor,
              value: this.getValue(this.findExtendedByKey('4.6') as PropertyControlDescriptor),
              busy: this.writingProperties.includes('4.6'),
              nativeSurface: true,
              onChanged: (value: Object) => {
                this.setValue(this.findExtendedByKey('4.6') as PropertyControlDescriptor, value);
              }
            })
          }
        }
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tankExtendedSettings() {
    Column({ space: 12 }) {
      this.tankTempAlertCard()
      this.tankDndCard()
      this.tankBodySettingsCard()
      this.tankDiagnosticsCard()
    }
    .width('100%')
  }

  @Builder
  tankEditBar(control: PropertyControlDescriptor) {
    if (this.tankEditValue(control) !== this.getValue(control)) {
      Column({ space: 6 }) {
        Text('当前 · ' + this.tankSettingText(control, this.getValue(control)))
          .fontSize(14).fontColor(HwColor.textSecondary)
        Text('待保存 · ' + this.tankSettingText(control, this.tankEditValue(control)))
          .fontSize(14).fontColor(HwColor.accentText)
        Row({ space: 12 }) {
          Button('取消')
            .height(42).layoutWeight(1).fontSize(14)
            .fontColor(HwColor.textPrimary).backgroundColor(MijiaOverviewCard)
            .onClick(() => { this.cancelTankDraft(control.siid + '.' + control.piid); })
          Button('保存')
            .height(42).layoutWeight(1).fontSize(14)
            .fontColor(Color.White).backgroundColor(HwColor.solid)
            .enabled(this.hasReadableValue(control))
            .onClick(() => { this.saveTankEdit(control); })
        }
        .width('100%')
        .enabled(!this.writingProperties.includes(control.siid + '.' + control.piid))
      }
      .width('100%').alignItems(HorizontalAlign.Start)
      .padding(12).borderRadius(14).backgroundColor(HwColor.accentFill).margin({ bottom: 10 })
    } else if (this.previousSetting(control) !== undefined && this.previousSetting(control) !== this.getValue(control)) {
      Text('恢复上次设置 · ' + this.tankSettingText(control, this.previousSetting(control)))
        .fontSize(14).fontColor(HwColor.accentText).constraintSize({ minHeight: 42 })
        .onClick(() => { this.editSetting(control, this.previousSetting(control) as Object); })
    }
  }

  private cancelTankDraft(key: string): void {
    this.tankDrafts = this.tankDrafts.filter((item: PropertyValueState) => item.key !== key);
  }

  private chooseTankTime(control: PropertyControlDescriptor, index: number): void {
    const parts = String(this.tankEditValue(control)).split('-');
    const time = parts[index].split(':');
    const selected = new Date();
    selected.setHours(Number(time[0]), Number(time[1]), Number(time[2]));
    this.getUIContext().showTimePickerDialog({
      selected: selected,
      useMilitaryTime: true,
      onAccept: (result: TimePickerResult) => {
        parts[index] = String(result.hour).padStart(2, '0') + ':' + String(result.minute).padStart(2, '0') + ':00';
        this.editSetting(control, parts.join('-'));
      }
    });
  }

  @Builder
  tankTime(control: PropertyControlDescriptor) {
    Row({ space: 10 }) {
      ForEach([0, 1], (i: number) => {
        Button((i === 0 ? '开始  ' : '结束  ') +
          (String(this.tankEditValue(control)).split('-')[i] ?? '').slice(0, 5))
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor(HwColor.accentText)
          .backgroundColor(HwColor.accentFill)
          .onClick(() => {
            this.chooseTankTime(control, i);
          })
      }, (i: number) => String(i))
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
    .enabled(control.writable && validTankPeriod(String(this.tankEditValue(control))) &&
      !this.writingProperties.includes('7.2'))
  }

  private tankBits(): number {
    return tankMask(this.valueByKey('12.1'), 0xffffffff);
  }

  private filterStatus(id: number): string {
    return tankFilterText(this.valueByKey(id + '.1'), this.valueByKey(id + '.2'),
      (this.tankBits() & (id === 10 ? 128 : 256)) !== 0);
  }

  private filterLifePercent(id: number): number {
    const expired = (this.tankBits() & (id === 10 ? 128 : 256)) !== 0;
    if (expired) {
      return 0;
    }
    const raw = this.valueByKey(id + '.1');
    if (raw === undefined || raw === null) {
      return -1;
    }
    const num = Number(raw);
    if (Number.isNaN(num)) {
      return -1;
    }
    return Math.max(0, Math.min(100, Math.round(num)));
  }

  private filterHealthColor(id: number): ResourceColor {
    const pct = this.filterLifePercent(id);
    if (this.filterStatus(id) === '已过期' || (pct >= 0 && pct < 15)) {
      return '#EF4444';
    }
    if (pct >= 0 && pct < 30) {
      return '#F59E0B';
    }
    return '#10B981';
  }

  private filterHealthLabel(id: number): string {
    const pct = this.filterLifePercent(id);
    if (this.filterStatus(id) === '已过期') {
      return '需更换';
    }
    if (pct >= 0 && pct < 15) {
      return '偏低';
    }
    if (pct >= 0 && pct < 30) {
      return '注意';
    }
    return '健康';
  }

  private tankTempCelsius(): number | undefined {
    const raw = this.tankTempValueText();
    const num = Number(raw);
    if (raw.length === 0 || Number.isNaN(num)) {
      return undefined;
    }
    return this.temperatureFahrenheit ? (num - 32) * 5 / 9 : num;
  }

  private tankTempStatusText(): string {
    const c = this.tankTempCelsius();
    if (c === undefined) {
      return '水温监测中';
    }
    if (c < 18) {
      return '水温偏低';
    }
    if (c > 28) {
      return '水温偏高';
    }
    return '水温适宜';
  }

  private tankTempStatusColor(): ResourceColor {
    const c = this.tankTempCelsius();
    if (c === undefined) {
      return HwColor.textSecondary;
    }
    if (c < 18) {
      return '#0284C7';
    }
    if (c > 28) {
      return '#EF4444';
    }
    return this.isDarkMode ? '#34D399' : '#059669';
  }

  private tankTempStatusBg(): ResourceColor {
    const c = this.tankTempCelsius();
    if (c === undefined) {
      return this.isDarkMode ? '#222327' : '#E8F0F7';
    }
    if (c < 18) {
      return this.isDarkMode ? '#220284C7' : '#1A0EA5E9';
    }
    if (c > 28) {
      return this.isDarkMode ? '#26EF4444' : '#1AEF4444';
    }
    return this.isDarkMode ? '#2610B981' : '#1810B981';
  }

  private lightColorTempKelvin(): number {
    const ct = this.findLightColorTempControl();
    if (ct !== null && this.hasReadableValue(ct)) {
      const n = Number(this.getValue(ct));
      if (!Number.isNaN(n) && n > 0) {
        return n;
      }
    }
    return 4500;
  }

  private lightOrbColors(): Array<[ResourceColor, number]> {
    if (!this.isMainPowerOn()) {
      return this.isDarkMode
        ? [['#283340', 0.0], ['#1B1C1F', 1.0]]
        : [['#E8EFF6', 0.0], ['#D8E2ED', 1.0]];
    }
    const k = this.lightColorTempKelvin();
    if (k <= 3400) {
      return [['#FFE09E', 0.0], ['#FF9F2E', 1.0]];
    }
    if (k >= 5200) {
      return [['#FFFFFF', 0.0], ['#A7D8FF', 1.0]];
    }
    return [['#FFF8DC', 0.0], ['#FFD269', 1.0]];
  }

  private lightTempSwatchColor(): ResourceColor {
    const k = this.lightColorTempKelvin();
    if (k <= 3400) {
      return '#FF9F2E';
    }
    if (k >= 5200) {
      return '#60B6FF';
    }
    return '#FFC94A';
  }

  private isActionArgSegmented(arg: ActionArgumentDescriptor): boolean {
    if (arg.options.length < 2 || arg.options.length > 4) {
      return false;
    }
    const maxLen = arg.options.length <= 3 ? 6 : 4;
    for (let i = 0; i < arg.options.length; i++) {
      if (arg.options[i].trim().length > maxLen) {
        return false;
      }
    }
    return true;
  }

  private toggleTankReminder(bit: number): void {
    const control = this.extendedControls.find((c: PropertyControlDescriptor) => c.siid === 12 && c.piid === 3);
    const muted = this.valueByKey('12.3');
    if (control?.writable && muted === tankMask(muted, 0x7fffffff)) {
      const disabled = (Number(muted) & (1 << bit)) !== 0;
      this.getUIContext().showAlertDialog({
        title: disabled ? '恢复提醒？' : '今天不再提醒？',
        message: tankWarnings[bit] + '。只更改此项提醒，不会重置耗材或清除故障。',
        primaryButton: { value: '取消', action: () => {} },
        secondaryButton: { value: '确认', action: () => {
          if (this.valueByKey('12.3') === muted) this.setValue(control, Number(muted) ^ (1 << bit));
        } }
      });
    }
  }

  @Builder
  tankNotices() {
    if (tankWarningBits(this.tankBits(), this.valueByKey('12.3')).length) {
      Column({ space: 6 }) {
        Text(tankWarningBits(this.tankBits(), this.valueByKey('12.3')).map((i: number) => tankWarnings[i]).join('、'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.isDarkMode ? '#FFCE87' : '#904700')
        if ((this.tankBits() & ~tankMask(this.valueByKey('12.3'), 0x7fffffff) & 384) !== 0) {
          Text('请及时更换滤材，更换后在「动作」中重置对应寿命。')
            .fontSize(14)
            .lineHeight(19)
            .fontColor(HwColor.textPrimary)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(16)
      .borderRadius(HwRadius.large)
      .backgroundColor(this.isDarkMode ? '#362B1F' : '#FFF3DE')
    }
  }

  @Builder
  tankSupplies() {
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.archivebox')).fontSize(18).fontColor([HwColor.primary])
        }
        .width(30)
        .height(30)
        .borderRadius(15)
        .backgroundColor(HwColor.accentFill)

        Text('耗材与维护')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      ForEach([10, 11], (id: number, idx?: number) => {
        if (!this.showExtended || this.filterStatus(id) !== '已过期') {
          Column({ space: 8 }) {
            if ((idx ?? 0) > 0) {
              Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6').margin({ bottom: 4 })
            }
            Row({ space: 8 }) {
              Text(id === 10 ? '物理滤材' : '生化滤材')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(HwColor.textPrimary)
              Row({ space: 4 }) {
                Circle()
                  .width(6)
                  .height(6)
                  .fill(this.filterHealthColor(id))
                Text(this.filterHealthLabel(id))
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.filterHealthColor(id))
              }
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(10)
              .backgroundColor(this.isDarkMode ? '#20FFFFFF' : '#F0F5FA')

              Blank()
              Text(this.filterStatus(id))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.filterStatus(id) === '已过期' ? HwColor.danger : HwColor.textSecondary)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (this.filterLifePercent(id) >= 0) {
              Progress({ value: this.filterLifePercent(id), total: 100, type: ProgressType.Linear })
                .width('100%')
                .height(6)
                .color(this.filterHealthColor(id))
                .backgroundColor(this.isDarkMode ? '#2A2B30' : '#E5EDF5')
                .style({ strokeWidth: 6 })
            }
          }
          .width('100%')
        }
      }, (id: number) => String(id))
      if (!this.showExtended && (this.tankBits() & 512) !== 0) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_triangle_fill')).fontSize(16).fontColor([HwColor.danger])
          Text('请清洗水泵过滤棉').fontSize(14).fontWeight(FontWeight.Medium).fontColor(HwColor.danger)
        }
        .padding({ left: 10, right: 12, top: 6, bottom: 6 })
        .borderRadius(12)
        .backgroundColor(this.isDarkMode ? '#28EF4444' : '#14EF4444')
      }
      if (this.showExtended) {
        ForEach(tankWarningBits(this.tankBits(), 0), (bit: number) => {
          Row({ space: 8 }) {
            Text(tankWarnings[bit]).fontSize(14).fontColor(HwColor.textPrimary).layoutWeight(1)
            if (typeof this.valueByKey('12.3') === 'number') {
              Button((tankMask(this.valueByKey('12.3'), 0x7fffffff) & (1 << bit)) ? '恢复提醒' : '今日不再提醒')
                .fontSize(14)
                .height(40)
                .fontColor(HwColor.accentText)
                .backgroundColor(HwColor.accentFill)
                .enabled(!this.writingProperties.includes('12.3'))
                .onClick(() => { this.toggleTankReminder(bit); })
            }
          }
          .width('100%')
        }, (bit: number) => String(bit))
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(18)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
  }

  private tankRgb(control: PropertyControlDescriptor): number {
    return this.previewRgb ?? tankMask(this.tankEditValue(control), 0xffffff);
  }

  @Builder
  tankColorEditor(control: PropertyControlDescriptor) {
    Column({ space: 6 }) {
      Row({ space: 10 }) {
        Text('预览颜色').fontSize(16).fontColor(HwColor.textPrimary)
        Blank()
        if (this.tankRgb(control) > 0) {
          Circle().width(24).height(24).fill('#' + this.tankRgb(control).toString(16).padStart(6, '0'))
            .stroke(HwColor.textSecondary).strokeWidth(0.5)
        } else {
          Text('暂未读取').fontSize(14).fontColor(HwColor.textSecondary)
        }
      }
      .width('100%')
      if (tankMask(this.tankEditValue(control), 0xffffff) > 0) {
        ForEach(['红', '绿', '蓝'], (name: string, i: number) => {
          Row({ space: 6 }) {
            Text(name).fontSize(14).fontColor(HwColor.textSecondary)
            Slider({ value: (this.tankRgb(control) >> ((2 - i) * 8)) & 255, min: 0, max: 255, step: 1 })
              .layoutWeight(1)
              .selectedColor(['#DB6868', '#359B74', '#598ADA'][i])
              .accessibilityText(name + '色分量')
              .enabled(control.writable && !this.writingProperties.includes('4.5'))
              .onChange((v: number, mode: SliderChangeMode) => {
                const rgb = tankColorChannel(this.tankRgb(control), i, v);
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.previewRgb = undefined;
                  if (rgb < control.min) {
                    this.getUIContext().getPromptAction().showToast({ message: '请至少保留一种颜色' });
                  } else if (rgb !== this.tankEditValue(control)) {
                    this.editSetting(control, rgb);
                  }
                } else {
                  this.previewRgb = rgb;
                }
              })
            Text(String((this.tankRgb(control) >> ((2 - i) * 8)) & 255))
              .fontSize(14).fontColor(HwColor.textSecondary).width(32).textAlign(TextAlign.End)
          }
          .width('100%')
        }, (name: string) => name)
      }
    }
    .padding({ top: 12, bottom: 12 })
  }

  @Builder
  tankWeekdays(control: PropertyControlDescriptor) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('重复日期 · ' + tankDays(this.tankEditValue(control)))
          .fontSize(16).fontColor(HwColor.textPrimary).layoutWeight(1)
        if (this.tankEditValue(control) !== 127) {
          Button('每天')
            .height(40).fontSize(14).fontColor(HwColor.accentText).backgroundColor(HwColor.accentFill)
            .enabled(control.writable && this.getValue(control) === tankMask(this.getValue(control), 127))
            .onClick(() => { this.editSetting(control, 127); })
        }
      }
      .width('100%')
      Row() {
        ForEach(['一', '二', '三', '四', '五', '六', '日'], (day: string, index: number) => {
          Text(day)
            .fontSize(14)
            .textAlign(TextAlign.Center)
            .width('13%')
            .height(40)
            .borderRadius(14)
            .fontColor((tankMask(this.tankEditValue(control), 127) & (1 << index)) ? HwColor.accentText : HwColor.textSecondary)
            .backgroundColor((tankMask(this.tankEditValue(control), 127) & (1 << index)) ? HwColor.accentFill : Color.Transparent)
            .accessibilityText('星期' + day + ((tankMask(this.tankEditValue(control), 127) & (1 << index)) ? '，已选中' : ''))
            .onClick(() => { this.editSetting(control, tankMask(this.tankEditValue(control), 127) ^ (1 << index)); })
        }, (day: string) => day)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .enabled(control.writable && !this.writingProperties.includes('8.3') &&
        this.tankEditValue(control) === tankMask(this.tankEditValue(control), 127))
    }
    .padding({ top: 12, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tankHeroHeader() {
    Column({ space: 8 }) {
      this.deviceImage(120)
      Row({ space: 2 }) {
        Text(this.tankTempValueText())
          .fontSize(50)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
          .lineHeight(56)
        Text(this.temperatureFahrenheit ? '°F' : '°C')
          .fontSize(22)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textSecondary)
          .margin({ top: 10 })
      }
      .alignItems(VerticalAlign.Top)

      Row({ space: 8 }) {
        Row({ space: 5 }) {
          Circle()
            .width(7)
            .height(7)
            .fill(this.tankTempStatusColor())
          Text(this.tankTempStatusText())
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.tankTempStatusColor())
        }
        .padding({ left: 10, right: 11, top: 5, bottom: 5 })
        .borderRadius(14)
        .backgroundColor(this.tankTempStatusBg())

        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.thermometer')).fontSize(14).fontColor([HwColor.primary])
          Text('当前水温')
            .fontSize(12)
            .fontColor(HwColor.textSecondary)
        }
        .padding({ left: 9, right: 10, top: 5, bottom: 5 })
        .borderRadius(14)
        .backgroundColor(this.isDarkMode ? '#1B1C1F' : '#99FFFFFF')
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ top: 6, bottom: 10 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  lightHeroHeader() {
    Column({ space: 10 }) {
      if (this.deviceIconUrl.length > 0 && !this.deviceIconLoadFailed) {
        this.deviceImage(120)
      } else {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(64)
          .height(64)
          .borderRadius(32)
          .linearGradient({
            angle: 135,
            colors: this.lightOrbColors()
          })
          .border({
            width: 1.5,
            color: this.isMainPowerOn()
              ? '#80FFFFFF'
              : (this.isDarkMode ? '#2E2F33' : '#D5E0EB')
          })
          .shadow(this.isMainPowerOn()
            ? { radius: 20, color: '#45FFB830', offsetX: 0, offsetY: 4 }
            : { radius: 6, color: '#10000000', offsetX: 0, offsetY: 2 })
        Image($r('app.media.ic_dev_light'))
          .width(36)
          .height(36)
          .objectFit(ImageFit.Contain)
          .opacity(this.isMainPowerOn() ? 0.98 : 0.45)
      }
      .width(64)
      .height(64)
      }

      if (this.isMainPowerOn()) {
        Row({ space: 2 }) {
          Text(this.findLightBrightnessControl() !== null && this.hasReadableValue(this.findLightBrightnessControl() as PropertyControlDescriptor)
            ? String(this.getValue(this.findLightBrightnessControl() as PropertyControlDescriptor))
            : '已开启')
            .fontSize(this.findLightBrightnessControl() !== null && this.hasReadableValue(this.findLightBrightnessControl() as PropertyControlDescriptor) ? 44 : 28)
            .fontWeight(FontWeight.Medium)
            .fontColor(HwColor.textPrimary)
            .lineHeight(50)
          if (this.findLightBrightnessControl() !== null && this.hasReadableValue(this.findLightBrightnessControl() as PropertyControlDescriptor)) {
            Text('%')
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(HwColor.textSecondary)
              .margin({ top: 10 })
          }
        }
        .alignItems(VerticalAlign.Top)
      } else {
        Text(this.powerControlList.length && this.powerState(this.powerControlList[0]) === false ? '已关闭' : '状态未知')
          .fontSize(28)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textSecondary)
      }

      Row({ space: 8 }) {
        if (this.findLightColorTempControl() !== null &&
          this.hasReadableValue(this.findLightColorTempControl() as PropertyControlDescriptor)) {
          Row({ space: 5 }) {
            Circle()
              .width(7)
              .height(7)
              .fill(this.lightTempSwatchColor())
            Text(this.groupValueText(this.findLightColorTempControl() as PropertyControlDescriptor))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(HwColor.textPrimary)
          }
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(14)
          .backgroundColor(this.isDarkMode ? '#222327' : '#B8FFFFFF')
        }
        if (this.findLightModeControl() !== null &&
          this.hasReadableValue(this.findLightModeControl() as PropertyControlDescriptor)) {
          Text(this.groupValueText(this.findLightModeControl() as PropertyControlDescriptor))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(HwColor.textPrimary)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .borderRadius(14)
            .backgroundColor(this.isDarkMode ? '#222327' : '#FFFFFF')
        }
        if ((this.findLightColorTempControl() === null ||
          !this.hasReadableValue(this.findLightColorTempControl() as PropertyControlDescriptor)) &&
          (this.findLightModeControl() === null ||
          !this.hasReadableValue(this.findLightModeControl() as PropertyControlDescriptor))) {
          Text(this.lightHeroSubtitle())
            .fontSize(14)
            .fontColor(HwColor.textSecondary)
        }
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ top: 4, bottom: 10 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  tankModeGrid(control: PropertyControlDescriptor) {
    Flex({
      wrap: FlexWrap.Wrap,
      justifyContent: FlexAlign.Start,
      alignItems: ItemAlign.Start
    }) {
      ForEach(this.modeChoices(control),
        (mode: TankMode, index?: number) => {
          Column({ space: 8 }) {
            Stack({ alignContent: Alignment.Center }) {
              Column()
                .width(48)
                .height(48)
                .borderRadius(24)
                .clip(true)
                .linearGradient({
                  angle: 135,
                  colors: this.swatchColorsForOption(mode, index ?? 0)
                })
                .border({
                  width: this.tankEditValue(control) ===
                    mode.id ? 2.5 : 1,
                  color: this.tankEditValue(control) ===
                    mode.id
                    ? HwColor.primary
                    : (this.isDarkMode ? '#2E2F33' : '#E6ECF2')
                })
                .shadow(this.tankEditValue(control) === mode.id
                  ? { radius: 10, color: '#330A59F7', offsetX: 0, offsetY: 3 }
                  : { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 })
              if (this.tankEditValue(control) === mode.id) {
                Stack({ alignContent: Alignment.Center }) {
                  SymbolGlyph($r('sys.symbol.checkmark'))
                    .fontSize(14)
                    .fontColor([Color.White])
                }
                .width(22)
                .height(22)
                .borderRadius(11)
                .backgroundColor('#CC0A59F7')
              }
            }
            .width(52)
            .height(52)

            Text(mode.name)
              .fontFamily(this.appFontFamily(mode.name))
              .fontSize(12)
              .fontWeight(this.tankEditValue(control) ===
                mode.id
                ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.tankEditValue(control) ===
                mode.id
                ? HwColor.textPrimary : HwColor.textSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('25%')
          .margin({ bottom: 14 })
          .alignItems(HorizontalAlign.Center)
          .accessibilityText(mode.name + (this.tankEditValue(control) === mode.id ? '，已应用' : ''))
          .onClick(() => {
            if (this.tankEditValue(control) !== mode.id) {
              this.editSetting(control, mode.id);
            }
          })
        }, (mode: TankMode, index?: number) => `sw_${mode.id}_${mode.name}_${mode.color}`)
    }
    .width('100%')
    .enabled(control.writable && !this.writingProperties.includes(`${control.siid}.${control.piid}`))
    .opacity(this.writingProperties.includes(`${control.siid}.${control.piid}`) ? 0.6 : 1)

  }

  @Builder
  tankLightCard(section: DeviceControlSection) {
    Column({ space: 16 }) {
      Row({ space: 10 }) {
        Stack({ alignContent: Alignment.Center }) {
          Image($r('app.media.ic_dev_light'))
            .width(22)
            .height(22)
            .objectFit(ImageFit.Contain)
        }
        .width(32)
        .height(32)
        .borderRadius(16)
        .backgroundColor(HwColor.accentFill)

        Text('灯光')
          .fontFamily(this.appFontFamily('灯光'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
          .layoutWeight(1)
        if (this.findSectionToggle(section) !== null) {
          Toggle({
            type: ToggleType.Switch,
            isOn: this.powerState(this.findSectionToggle(section) as PropertyControlDescriptor) === true
          })
            .selectedColor(HwColor.primary)
            .width(44)
            .height(26)
            .enabled((this.findSectionToggle(section) as PropertyControlDescriptor).writable &&
              !this.writingProperties.includes(`${(this.findSectionToggle(section) as PropertyControlDescriptor).siid}.${(this.findSectionToggle(section) as PropertyControlDescriptor).piid}`))
            .onChange((isOn: boolean) => {
              const toggle = this.findSectionToggle(section) as PropertyControlDescriptor;
              if (this.powerState(toggle) !== isOn) {
                this.setValue(toggle, isOn);
              }
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.findSectionModeSelect(section) !== null) {
        this.tankModeGrid(this.findSectionModeSelect(section) as PropertyControlDescriptor)
      }

      ForEach(
        this.findSectionOtherControls(section, this.findSectionToggle(section), this.findSectionModeSelect(section)),
        (control: PropertyControlDescriptor) => {
          PropertyControl({
            control: control,
            value: this.getValue(control),
            busy: this.writingProperties.includes(`${control.siid}.${control.piid}`),
            cardRadius: HwRadius.large,
            nativeSurface: true,
            onChanged: (value: Object) => { this.setValue(control, value); }
          })
        },
        (control: PropertyControlDescriptor) => `tl_ext_${control.siid}_${control.piid}`
      )
      if (this.device?.model === 'hfjh.fishbowl.m100') {
        TankPlans({ did: this.did, kind: TankTimerKind.Light, modes: this.lightModes })
      }
    }
    .width('100%')
    .padding(18)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
  }

  @Builder
  deviceSection(section: DeviceControlSection) {
    if (section.controls.some((control: PropertyControlDescriptor): boolean =>
      control.type !== CapabilityControlType.READOUT || this.hasReadableValue(control))) {
      Column({ space: 8 }) {
        Row() {
          Text(section.title === '灯' ? '灯光' : section.title)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(HwColor.textPrimary)
        }
        .width('100%')
        .padding({ left: 4, top: 2 })
        .alignItems(VerticalAlign.Center)

        Column() {
          ForEach(section.controls, (control: PropertyControlDescriptor, index?: number) => {
            if (control.type !== CapabilityControlType.READOUT || this.hasReadableValue(control)) {
              Column() {
                if ((index ?? 0) > 0) {
                  Divider().color(this.isDarkMode ? '#26272A' : '#EFF2F6')
                }
                if (this.device?.model === 'hfjh.fishbowl.m100' && control.siid === 7 && control.piid === 2) {
                  this.tankTime(control)
                } else if (this.device?.model === 'hfjh.fishbowl.m100' && control.siid === 8 && control.piid === 3) {
                  this.tankWeekdays(control)
                } else if (this.device?.model === 'hfjh.fishbowl.m100' && control.siid === 4 && control.piid === 5) {
                  this.tankColorEditor(control)
                } else if (this.device?.model === 'hfjh.fishbowl.m100' && control.siid === 8 && control.piid === 5) {
                  Text('勿扰灯光模式').fontSize(16).fontColor(HwColor.textPrimary)
                    .width('100%').padding({ top: 12, bottom: 12 })
                  this.tankModeGrid(control)
                } else if (this.device?.model === 'hfjh.fishbowl.m100' &&
                  ['5.3', '5.4', '4.4', '17.1'].includes(control.siid + '.' + control.piid)) {
                  Row({ space: 8 }) {
                    Text(control.label).fontSize(16).fontColor(HwColor.textPrimary).layoutWeight(1)
                    Text(tankReading(control.siid + '.' + control.piid, this.getValue(control)))
                      .fontSize(14).fontColor(HwColor.textSecondary)
                  }
                  .width('100%')
                  .padding({ top: 12, bottom: 12 })
                } else {
                  PropertyControl({
                    control: control,
                    value: this.tankEditValue(control),
                    busy: this.writingProperties.includes(`${control.siid}.${control.piid}`),
                    cardRadius: HwRadius.large,
                    nativeSurface: true,
                    onChanged: (value: Object) => { this.editSetting(control, value); }
                  })
                }
                if (this.device?.model === 'hfjh.fishbowl.m100' && !control.isCommon && control.writable) {
                  this.tankEditBar(control)
                }
              }
              .enabled(!this.writingProperties.includes(control.siid + '.' + control.piid))
              .width('100%')
            }
          }, (control: PropertyControlDescriptor) => `${control.siid}.${control.piid}`)
          if (this.device?.model === 'hfjh.fishbowl.m100' &&
            section.controls.some((c: PropertyControlDescriptor) => c.siid === 2 && c.piid === 2 && c.writable) &&
            section.controls.some((c: PropertyControlDescriptor) => c.siid === 2 && c.piid === 3 && c.writable)) {
            TankPlans({ did: this.did, kind: TankTimerKind.Pump,
              onPlansChanged: (plans: TankPlan[]) => { this.pumpPlans = plans; } })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 4 })
        .borderRadius(HwRadius.large)
        .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
        .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
        .border({
          width: cardGlassBorderWidth(this.glassCardEnabled),
          color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
        })
        .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  private isOnlyControlCard(): boolean {
    const items = this.buildLayoutItems(this.selectedSmallControls());
    let cards = 0;
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      if (item.kind === 'group') {
        if (this.groupVisibleCount(item.controls) > 0) cards++;
      } else {
        cards++;
      }
    }
    cards += this.selectedSelectControls().length;
    if (this.selectedReadoutControls().length > 0 &&
      this.anyReadableValue(this.selectedReadoutControls())) cards++;
    if (this.selectedPowerControl() !== null) cards++;
    return cards === 1;
  }

  private shouldUseLightingPowerCard(control: PropertyControlDescriptor): boolean {
    if (control.type !== CapabilityControlType.TOGGLE) return false;
    if (!this.isOnlyControlCard()) return false;
    const text = `${this.device?.model ?? ''} ${this.device?.name ?? ''} ${this.device?.urn ?? ''}`.toLowerCase();
    const isLightDevice = this.detailKind === 'light' || text.includes('.light.') || text.includes('灯');
    const label = control.label;
    const isLightingLabel = (label.includes('照明') || label.includes('灯光') || label.includes('光源')) &&
      !label.includes('指示');
    return isLightDevice || isLightingLabel;
  }

  private isIndicatorToggle(control: PropertyControlDescriptor): boolean {
    return control.type === CapabilityControlType.TOGGLE && control.label.includes('指示灯');
  }

  @Builder
  toggleRowCard(control: PropertyControlDescriptor) {
    Row({ space: 12 }) {
      Text(control.label)
        .fontSize(16)
        .fontColor(HwColor.textPrimary)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: switchState(this.getValue(control)) === true })
        .width(52)
        .height(30)
        .responseRegion({ x: -6, y: -8, width: 64, height: 46 })
        .selectedColor(HwColor.primary)
        .enabled(control.writable && !this.writingProperties.includes(`${control.siid}.${control.piid}`))
        .accessibilityText(control.label)
        .onChange((on: boolean) => {
          if (switchState(this.getValue(control)) !== on) {
            this.setValue(control, on);
          }
        })
    }
    .width('100%')
    .padding({ left: 18, right: 16, top: 16, bottom: 16 })
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .margin({ bottom: 10 })
  }

  @Builder
  singleControlCard(control: PropertyControlDescriptor) {
    if (control.type !== CapabilityControlType.READOUT || this.hasReadableValue(control)) {
      Column() {
        PropertyControl({
          control: control,
          value: this.getValue(control),
          compact: !this.isWideControl(control),
          cardRadius: HwRadius.large,
          busy: this.writingProperties.includes(`${control.siid}.${control.piid}`),
          onChanged: (value: Object) => {
            this.setValue(control, value);
          }
        })
      }
      .width((this.isWideControl(control) || this.isOnlyControlCard()) ? '100%' : '48.5%')
      .margin({ bottom: 10 })
    }
  }

  // 1×2 分组卡片：同服务只读读数横向排列，无值的子项隐藏
  @Builder
  readoutGroupCard(controls: PropertyControlDescriptor[]) {
    if (this.groupVisibleCount(controls) > 0) {
      Row({ space: 8 }) {
        ForEach(controls, (control: PropertyControlDescriptor) => {
          if (this.hasReadableValue(control)) {
            Column({ space: 4 }) {
              Text(control.label)
                .fontFamily(this.appFontFamily(control.label))
                .fontWeight(this.appFontWeight())
                .fontSize(12)
                .fontColor(MijiaOverviewCardText)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
              Text(this.groupValueText(control))
                .fontFamily(this.appFontFamily(this.groupValueText(control)))
                .fontWeight(this.appFontWeight())
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(MijiaOverviewCardValue)
                .maxLines(2)
                .minFontSize(12)
                .maxFontSize(18)
                .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
        }, (control: PropertyControlDescriptor) => `${control.siid}.${control.piid}`)
      }
      .width('100%')
      .constraintSize({ minHeight: 96 })
      .alignItems(VerticalAlign.Center)
      .padding(HwSpace.md)
      .borderRadius(HwRadius.large)
      .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
      .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
      .border({
        width: cardGlassBorderWidth(this.glassCardEnabled),
        color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
      })
      .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
      .clip(true)
      .margin({ bottom: 10 })
    }
  }

  private groupVisibleCount(controls: PropertyControlDescriptor[]): number {
    let count = 0;
    for (let i = 0; i < controls.length; i++) {
      if (this.hasReadableValue(controls[i])) {
        count++;
      }
    }
    return count;
  }

  private wirelessPlanForControl(control: PropertyControlDescriptor): WirelessSwitchPlan | null {
    return control.type === CapabilityControlType.TOGGLE ?
      wirelessPlanForPower(this.wirelessPlans, control.siid, control.piid) : null;
  }

  private isWirelessPowerControl(control: PropertyControlDescriptor): boolean {
    const plan = this.wirelessPlanForControl(control);
    if (plan === null || plan.actionAiid < 0) return false;
    return isWirelessModeValue(plan, this.valueByKey(`${plan.modeSiid}.${plan.modePiid}`));
  }

  private batchPowerTargets(controls: PropertyControlDescriptor[]): PropertyControlDescriptor[] {
    const targets: PropertyControlDescriptor[] = [];
    for (let i = 0; i < controls.length; i++) {
      const control = controls[i];
      if (!control.writable || this.isWirelessPowerControl(control)) continue;
      targets.push(control);
    }
    return targets;
  }

  private async setBatchPower(controls: PropertyControlDescriptor[], on: boolean): Promise<void> {
    if (this.controller === null || this.offline) {
      this.errorMessage = '设备离线，请检查电源和网络后下拉刷新';
      return;
    }
    const targets = this.batchPowerTargets(controls);
    if (targets.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '当前按键均为无线开关模式，请逐个单击操作' });
      return;
    }
    Haptic.soft();
    for (let i = 0; i < targets.length; i++) {
      this.setValue(targets[i], on);
    }
  }

  private powerState(control: PropertyControlDescriptor): boolean | undefined {
    return switchState(this.getValue(control));
  }

  /** 温湿度计判断：趋势图仅对温湿度计类设备展示（对齐米家） */
  private isTempHumiditySensor(device: XiaomiDevice): boolean {
    const text = `${device.model} ${device.name}`.toLowerCase();
    return text.includes('sensor') || text.includes('thermometer') || text.includes('hygro') ||
      text.includes('miaomiaoce') || text.includes('温湿度') || text.includes('温度计') ||
      text.includes('湿度计');
  }

  private showTrendChart(): boolean {
    return this.trendPoints.length >= 2 && this.device !== null && this.isTempHumiditySensor(this.device);
  }

  @Builder
  officialSensorHeader() {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.chevron_backward'))
          .fontSize(26)
          .fontColor([Color.White])
      }
      .width(36)
      .height(36)
      .onClick(() => {
        this.pageInfos.pop();
      })
      Image($r('app.media.ico'))
        .width(28)
        .height(28)
        .borderRadius(7)
        .objectFit(ImageFit.Cover)
      Text(this.deviceName)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(Color.White)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Stack({ alignContent: Alignment.Center }) {
        Column({ space: 3 }) {
          Circle().width(4).height(4).fill(Color.White)
          Circle().width(4).height(4).fill(Color.White)
          Circle().width(4).height(4).fill(Color.White)
        }
      }
      .width(36)
      .height(36)
      .onClick(() => {
        this.openMoreMenu();
      })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: this.statusBarHeight + 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  officialSensorHero() {
    Column({ space: 10 }) {
      Row() {
        Column({ space: 6 }) {
          Text(this.officialValueText('温度', false))
            .fontSize(56)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .maxLines(1)
          Text('温度(℃)')
            .fontSize(14)
            .fontColor('#CCFFFFFF')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Column()
          .width(1)
          .height(44)
          .backgroundColor('#66FFFFFF')

        Column({ space: 6 }) {
          Text(this.officialValueText('湿度', true))
            .fontSize(56)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .maxLines(1)
          Text('湿度(%)')
            .fontSize(14)
            .fontColor('#CCFFFFFF')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.officialBatteryText().length > 0) {
        Text(this.officialBatteryText())
          .fontSize(13)
          .fontColor('#CCFFFFFF')
      }
    }
    .width('100%')
    .padding({ top: 6, bottom: 4 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  officialSensorChartCard() {
    Column({ space: 4 }) {
      if (this.trendPoints.length >= 2) {
        Text('温度')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#E6FFFFFF')
          .width('100%')
        Stack() {
          Canvas(this.officialTempCtx)
            .width('100%')
            .height(190)
            .onReady(() => {
              this.scheduleOfficialChartDraw();
            })
        }
        .width('100%')
        .onAreaChange((_oldValue: Area, newValue: Area) => {
          const w = newValue.width;
          if (typeof w === 'number' && w > 0) {
            this.officialChartW = w;
            this.scheduleOfficialChartDraw();
          }
        })
      } else {
        Row() {
          Text(this.trendLoading ? '正在加载趋势…' : '暂无温度趋势数据')
            .fontSize(13)
            .fontColor('#99FFFFFF')
        }
        .width('100%')
        .height(56)
        .justifyContent(FlexAlign.Center)
      }

      if (this.trendPointsHumidity.length >= 2) {
        Text('湿度')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#E6FFFFFF')
          .width('100%')
          .margin({ top: 10 })
        Stack() {
          Canvas(this.officialHumCtx)
            .width('100%')
            .height(190)
            .onReady(() => {
              this.scheduleOfficialChartDraw();
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 16, bottom: 12 })
    .borderRadius(20)
    .backgroundColor('#FF1A1A1A')
  }

  @Builder
  officialSensorFooter() {
    Column({ space: 14 }) {
      Row() {
        Text(this.trendGranularity === 'hour' ? '查看更多' : '收起')
          .fontSize(15)
          .fontColor(Color.White)
      }
      .width('100%')
      .height(48)
      .borderRadius(24)
      .backgroundColor('#FF5F6063')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.switchTrendGranularity(this.trendGranularity === 'hour' ? 'day' : 'hour');
      })

      Text('小米公司出品')
        .fontSize(12)
        .fontColor('#CCFFFFFF')
        .padding({ left: 18, right: 18, top: 6, bottom: 6 })
        .borderRadius(14)
        .backgroundColor('#33FFFFFF')
    }
    .width('100%')
    .margin({ top: 4, bottom: 8 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  officialPurifierHeader() {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.chevron_backward'))
          .fontSize(26)
          .fontColor([this.isDarkMode ? '#FFFFFFFF' : '#FF121212'])
      }
      .width(36)
      .height(36)
      .onClick(() => {
        this.pageInfos.pop();
      })
      Image($r('app.media.ico'))
        .width(28)
        .height(28)
        .borderRadius(7)
        .objectFit(ImageFit.Cover)
      Text(this.deviceName)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.isDarkMode ? '#FFFFFFFF' : '#FF121212')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Stack({ alignContent: Alignment.Center }) {
        Column({ space: 3 }) {
          Circle().width(4).height(4).fill(this.isDarkMode ? '#FFFFFFFF' : '#FF121212')
          Circle().width(4).height(4).fill(this.isDarkMode ? '#FFFFFFFF' : '#FF121212')
          Circle().width(4).height(4).fill(this.isDarkMode ? '#FFFFFFFF' : '#FF121212')
        }
      }
      .width(36)
      .height(36)
      .onClick(() => {
        this.openMoreMenu();
      })
    }
    .width('100%')
    .height(44)
    .alignItems(VerticalAlign.Center)
    .padding({ left: 12, right: 12, top: this.statusBarHeight + 8, bottom: 8 })
  }

  @Builder
  officialPurifierBody() {
    Column({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (!this.offline) {
          Circle()
            .width(216)
            .height(216)
            .fill(this.isDarkMode ? '#FF1F2A3A' : '#FFEAF1F9')
            .stroke(this.officialPurifierRingColor())
            .strokeWidth(8)
        } else {
          Circle()
            .width(216)
            .height(216)
            .fill(this.isDarkMode ? '#FF1F2A3A' : '#FFE4EAF1')
        }
        Column({ space: 6 }) {
          Text(this.offline ? '--' : this.officialPurifierPm25Big())
            .fontSize(46)
            .fontWeight(FontWeight.Regular)
            .fontColor(this.isDarkMode ? '#FFFFFFFF' : '#FF121212')
          Text(this.offline ? '设备离线' : 'PM2.5')
            .fontSize(13)
            .fontColor(this.isDarkMode ? '#99FFFFFF' : '#FF7A8089')
        }
      }
      .width(216)
      .height(216)
      .margin({ top: 16 })

      Column({ space: 2 }) {
        Text(this.officialPurifierPm25Pad())
          .fontSize(30)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.isDarkMode ? '#FFFFFFFF' : '#FF121212')
        Text('PM2.5(μg/m³)')
          .fontSize(11)
          .fontColor(this.isDarkMode ? '#8AFFFFFF' : '#FF8A8F98')
      }
      .margin({ top: -4, bottom: 4 })

      if (this.offline) {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.exclamationmark_triangle_fill'))
              .fontSize(18)
              .fontColor(['#FFF5A623'])
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor(this.isDarkMode ? '#4DF5A623' : '#26F5A623')

          Column({ space: 2 }) {
            Text('设备已离线')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.isDarkMode ? '#FFE6FFFFFF' : '#FF1A1A1A')
            Text('请将设备接通电源，或将设备断电后重新上电')
              .fontSize(11)
              .fontColor(this.isDarkMode ? '#80FFFFFF' : '#FF8A8F98')
              .maxLines(2)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(16)
            .fontColor([this.isDarkMode ? '#66FFFFFF' : '#FFB0B5BD'])
        }
        .width('100%')
        .padding({ left: 14, right: 12, top: 12, bottom: 12 })
        .borderRadius(16)
        .backgroundColor(this.officialPurifierCardBg())
      }

      if (this.officialPurifierPower() !== null) {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.power'))
              .fontSize(24)
              .fontColor([this.officialPurifierPowerOn() ? '#FF33C481' : (this.isDarkMode ? '#FFF09A7E' : '#FFF06A3C')])
          }
          .width(44)
          .height(44)
          .borderRadius(22)
          .backgroundColor(this.officialPurifierPowerOn() ? (this.isDarkMode ? '#3333C481' : '#1F33C481') :
            (this.isDarkMode ? '#FF5A3527' : '#FFFFEDE4'))

          Text(this.officialPurifierPowerOn() ? '已开启' : '关闭')
            .fontSize(15)
            .fontColor(this.isDarkMode ? '#FFE6FFFFFF' : '#FF1A1A1A')
          Blank()
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .borderRadius(16)
        .backgroundColor(this.officialPurifierCardBg())
        .onClick(() => {
          const power = this.officialPurifierPower();
          if (power !== null) {
            this.setValue(power, !this.officialPurifierPowerOn());
          }
        })
      }

      if (this.officialPurifierModes().length > 0) {
        Row() {
          ForEach(this.officialPurifierModes(), (mode: PurifierModeItem) => {
            Column({ space: 8 }) {
              Stack({ alignContent: Alignment.Center }) {
                if (mode.iconKind === 'auto') {
                  Text('A')
                    .fontSize(20)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(mode.selected ? '#FFFFFFFF' : (this.isDarkMode ? '#CCFFFFFF' : '#FF5A5F66'))
                } else if (mode.iconKind === 'moon') {
                  SymbolGlyph($r('sys.symbol.moon_fill'))
                    .fontSize(20)
                    .fontColor([mode.selected ? '#FFFFFFFF' : (this.isDarkMode ? '#CCFFFFFF' : '#FF5A5F66')])
                } else if (mode.iconKind === 'star') {
                  SymbolGlyph($r('sys.symbol.star_fill'))
                    .fontSize(20)
                    .fontColor([mode.selected ? '#FFFFFFFF' : (this.isDarkMode ? '#CCFFFFFF' : '#FF5A5F66')])
                } else {
                  Text(mode.label.substring(0, 1))
                    .fontSize(17)
                    .fontColor(mode.selected ? '#FFFFFFFF' : (this.isDarkMode ? '#CCFFFFFF' : '#FF5A5F66'))
                }
              }
              .width(54)
              .height(54)
              .borderRadius(27)
              .backgroundColor(mode.selected
                ? (this.isDarkMode ? '#FF2E7D6B' : '#FF33C481')
                : (this.isDarkMode ? '#FF2C2C2E' : '#FFF0F2F5'))

              Text(mode.label)
                .fontSize(13)
                .fontColor(mode.selected ? (this.isDarkMode ? '#FFE6FFFFFF' : '#FF1A1A1A') :
                  (this.isDarkMode ? '#99FFFFFF' : '#FF6B7178'))
            }
            .layoutWeight(1)
            .onClick(() => {
              const control = this.officialPurifierMode();
              if (control !== null && control.writable) {
                this.setValue(control, mode.value);
              }
            })
          }, (mode: PurifierModeItem) => mode.key)
        }
        .width('100%')
        .padding({ top: 16, bottom: 16, left: 6, right: 6 })
        .borderRadius(16)
        .backgroundColor(this.officialPurifierCardBg())
      }

      if (this.officialPurifierFilter() !== null) {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.funnel'))
              .fontSize(16)
              .fontColor(['#FFFFFFFF'])
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor('#FF20C08A')

          Text('滤芯')
            .fontSize(15)
            .fontColor(this.isDarkMode ? '#FFE6FFFFFF' : '#FF1A1A1A')
          Blank()
          Text(this.groupValueText(this.officialPurifierFilter() as PropertyControlDescriptor))
            .fontSize(13)
            .fontColor(this.isDarkMode ? '#80FFFFFF' : '#FF8A8F98')
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(16)
            .fontColor([this.isDarkMode ? '#66FFFFFF' : '#FFB0B5BD'])
        }
        .width('100%')
        .padding({ left: 14, right: 12, top: 12, bottom: 12 })
        .borderRadius(16)
        .backgroundColor(this.officialPurifierCardBg())
      }

      Text('小米公司出品')
        .fontSize(12)
        .fontColor(this.isDarkMode ? '#CCFFFFFF' : '#FF8A8F98')
        .padding({ left: 18, right: 18, top: 6, bottom: 6 })
        .borderRadius(14)
        .backgroundColor(this.isDarkMode ? '#33FFFFFF' : '#FFEFF1F4')
        .margin({ top: 14, bottom: 14 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }

  private anyReadableValue(readouts: PropertyControlDescriptor[]): boolean {
    for (let i = 0; i < readouts.length; i++) {
      if (this.hasReadableValue(readouts[i])) {
        return true;
      }
    }
    return false;
  }

  @Builder
  deviceHero() {
    Column({ space: 10 }) {
      this.deviceImage(120)
      if (this.hasHvacTemperaturePanel()) {
        this.hvacTemperaturePanel()
      }
      Text(this.deviceName)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(HwColor.textPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .alignItems(HorizontalAlign.Center)
  }

  private deviceCategoryText(): string {
    return `${this.device?.model ?? ''} ${this.device?.name ?? ''} ${this.device?.urn ?? ''}`.toLowerCase();
  }

  private isBathHeaterDevice(): boolean {
    const text = this.deviceCategoryText();
    return text.includes('bath-heater') || text.includes('bathheater') || text.includes('浴霸');
  }

  private isAirConditionerDevice(): boolean {
    const text = this.deviceCategoryText();
    return text.includes('aircondition') || text.includes('air-conditioner') ||
      text.includes('air conditioner') || text.includes('空调');
  }

  private isTemperatureProperty(control: PropertyControlDescriptor): boolean {
    const label = control.label.toLowerCase();
    const unit = control.unit.toLowerCase();
    return (label.includes('温度') || label.includes('temp')) &&
      !label.includes('色温') && !unit.includes('kelvin') && unit !== 'k';
  }

  private findHvacTargetTemperature(): PropertyControlDescriptor | null {
    const all = this.controls.concat(this.extendedControls);
    let best: PropertyControlDescriptor | null = null;
    let bestScore = -9999;
    for (let i = 0; i < all.length; i++) {
      const control = all[i];
      if (!control.writable || !this.isTemperatureProperty(control)) continue;
      const label = control.label.toLowerCase();
      let score = 0;
      if (label.includes('设定') || label.includes('目标') || label.includes('set') || label.includes('target')) {
        score += 20;
      }
      if (control.type === CapabilityControlType.TEMPERATURE) score += 5;
      if (label.includes('当前') || label.includes('环境') || label.includes('室内') ||
        label.includes('current') || label.includes('ambient') || label.includes('indoor')) {
        score -= 20;
      }
      if (score > bestScore) {
        best = control;
        bestScore = score;
      }
    }
    return best;
  }

  private findHvacCurrentTemperature(target: PropertyControlDescriptor | null): PropertyControlDescriptor | null {
    const all = this.controls.concat(this.extendedControls);
    let best: PropertyControlDescriptor | null = null;
    let bestScore = -9999;
    for (let i = 0; i < all.length; i++) {
      const control = all[i];
      if (!control.readable || !this.isTemperatureProperty(control)) continue;
      if (target !== null && control.siid === target.siid && control.piid === target.piid) continue;
      const label = control.label.toLowerCase();
      if (label.includes('室外') || label.includes('outdoor') || label.includes('pipe')) continue;
      let score = 0;
      if (label.includes('当前') || label.includes('环境') || label.includes('室内') || label.includes('室温') ||
        label.includes('current') || label.includes('ambient') || label.includes('indoor')) {
        score += 20;
      }
      if (!control.writable) score += 5;
      if (label.includes('设定') || label.includes('目标') || label.includes('set') || label.includes('target')) {
        score -= 20;
      }
      if (score > bestScore) {
        best = control;
        bestScore = score;
      }
    }
    return best;
  }

  private hvacTemperatureValue(control: PropertyControlDescriptor | null): string {
    if (control === null || !this.hasReadableValue(control)) return '--';
    const text = this.groupValueText(control);
    const match = /^(-?[0-9]+(?:\.[0-9]+)?)(.*)$/.exec(text);
    return match !== null && match.length > 1 ? match[1] : text;
  }

  private hvacTemperatureUnit(control: PropertyControlDescriptor | null): string {
    if (control === null || !this.hasReadableValue(control)) return '';
    const text = this.groupValueText(control);
    const match = /^(-?[0-9]+(?:\.[0-9]+)?)(.*)$/.exec(text);
    return match !== null && match.length > 2 ? match[2] : '';
  }

  private hasHvacTemperaturePanel(): boolean {
    if (this.isBathHeaterDevice()) {
      const target = this.findHvacTargetTemperature();
      return target !== null || this.findHvacCurrentTemperature(target) !== null;
    }
    if (!this.isAirConditionerDevice()) return false;
    const target = this.findHvacTargetTemperature();
    return target !== null && this.hasReadableValue(target);
  }

  @Builder
  hvacTemperatureLabel(label: string, highlighted: boolean) {
    Text(label)
      .fontFamily(this.appFontFamily(label))
      .fontWeight(FontWeight.Medium)
      .fontSize(13)
      .fontColor(highlighted ? HwColor.primary : HwColor.textSecondary)
      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
      .borderRadius(14)
      .backgroundColor(highlighted ? HwColor.accentFill : (this.isDarkMode ? '#222327' : '#FFFFFF'))
  }

  @Builder
  hvacTemperatureValueText(control: PropertyControlDescriptor | null, fontSize: number) {
    Row({ space: 2 }) {
      Text(this.hvacTemperatureValue(control))
        .fontFamily(this.appFontFamily(this.hvacTemperatureValue(control)))
        .fontWeight(FontWeight.Medium)
        .fontSize(fontSize)
        .fontColor(HwColor.textPrimary)
        .lineHeight(fontSize + 6)
        .maxLines(1)
      if (this.hvacTemperatureUnit(control).length > 0) {
        Text(this.hvacTemperatureUnit(control))
          .fontSize(20)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textSecondary)
          .margin({ top: 8 })
      }
    }
    .alignItems(VerticalAlign.Top)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  hvacTemperaturePanel() {
    if (this.isBathHeaterDevice()) {
      Row({ space: 0 }) {
        Column({ space: 8 }) {
          this.hvacTemperatureValueText(this.findHvacTargetTemperature(), 40)
          this.hvacTemperatureLabel('设定温度', true)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Divider()
          .vertical(true)
          .height(66)
          .strokeWidth(1)
          .color(this.isDarkMode ? '#22FFFFFF' : '#14000000')

        Column({ space: 8 }) {
          this.hvacTemperatureValueText(
            this.findHvacCurrentTemperature(this.findHvacTargetTemperature()), 40)
          this.hvacTemperatureLabel('环境温度', false)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    } else if (this.isAirConditionerDevice()) {
      Column({ space: 8 }) {
        this.hvacTemperatureValueText(this.findHvacTargetTemperature(), 46)
        this.hvacTemperatureLabel('设定温度', true)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
    }
  }

  private isAirerDevice(): boolean {
    const text = `${this.device?.model ?? ''} ${this.device?.name ?? ''} ${this.device?.urn ?? ''}`.toLowerCase();
    return text.includes('airer') || text.includes('晾衣');
  }

  private findAirerControl(keyword: string, exact: boolean = false, sliderOnly: boolean = false): PropertyControlDescriptor | null {
    const all = this.controls.concat(this.extendedControls);
    for (let i = 0; i < all.length; i++) {
      const control = all[i];
      const hit = exact ? control.label === keyword : control.label.includes(keyword);
      if (!hit) continue;
      if (sliderOnly && control.type !== CapabilityControlType.SLIDER &&
        control.type !== CapabilityControlType.TEMPERATURE && control.type !== CapabilityControlType.VOLUME) continue;
      return control;
    }
    return null;
  }

  private airerTextHasWord(text: string, word: string): boolean {
    return airerTextHasWord(text, word);
  }

  private airerMotionKindFromLabel(text: string): string {
    return airerMotionKindFromLabel(text);
  }

  private airerServiceHasStatus(siid: number): boolean {
    const all = this.controls.concat(this.extendedControls);
    for (let i = 0; i < all.length; i++) {
      const control = all[i];
      if (control.siid !== siid || !control.readable || control.options.length === 0) continue;
      let hasUp = false;
      let hasDown = false;
      for (let j = 0; j < control.options.length; j++) {
        const kind = this.airerMotionKindFromLabel(control.options[j]);
        if (kind === 'up') hasUp = true;
        if (kind === 'down') hasDown = true;
      }
      if (hasUp && hasDown) return true;
    }
    return false;
  }

  private airerServiceHasPositionSlider(siid: number): boolean {
    const all = this.controls.concat(this.extendedControls);
    for (let i = 0; i < all.length; i++) {
      const control = all[i];
      if (control.siid === siid && control.readable && this.isAirerPositionSlider(control)) return true;
    }
    return false;
  }

  private findAirerMotorControl(): PropertyControlDescriptor | null {
    const all = this.controls.concat(this.extendedControls);
    // 原版本按“电机”标签找到电机控制。先保留这个稳定路径，避免因厂商用“升高/降低”等文案
    // 而不是“上升/下降”导致整块方向控制消失。
    for (let i = 0; i < all.length; i++) {
      const control = all[i];
      if (!control.writable || control.type !== CapabilityControlType.SELECT || control.options.length === 0) continue;
      const label = control.label.toLowerCase();
      if ((label.includes('电机') || label.includes('motor')) &&
        !label.includes('状态') && !label.includes('status')) {
        return control;
      }
    }
    let best: PropertyControlDescriptor | null = null;
    let bestScore = -9999;
    for (let i = 0; i < all.length; i++) {
      const control = all[i];
      if (!control.writable || control.type !== CapabilityControlType.SELECT || control.options.length === 0) continue;
      const label = control.label.toLowerCase();
      if (label.includes('状态') || label.includes('status')) continue;
      let hasUp = false;
      let hasDown = false;
      for (let j = 0; j < control.options.length; j++) {
        const kind = this.airerMotionKindFromLabel(control.options[j]);
        if (kind === 'up') hasUp = true;
        if (kind === 'down') hasDown = true;
      }
      if (!hasUp || !hasDown) continue;
      let score = 0;
      if (control.label.includes('电机') || label.includes('motor')) score += 6;
      if (!control.readable) score += 3;
      if (this.airerServiceHasStatus(control.siid)) score += 4;
      if (this.airerServiceHasPositionSlider(control.siid)) score += 2;
      if (score > bestScore) {
        best = control;
        bestScore = score;
      }
    }
    return best;
  }

  private findAirerStatusControl(): PropertyControlDescriptor | null {
    const motor = this.findAirerMotorControl();
    const all = this.controls.concat(this.extendedControls);
    let fallback: PropertyControlDescriptor | null = null;
    let fallbackScore = -9999;
    for (let i = 0; i < all.length; i++) {
      const control = all[i];
      if (!control.readable || control.options.length === 0) continue;
      let hasUp = false;
      let hasDown = false;
      for (let j = 0; j < control.options.length; j++) {
        const kind = this.airerMotionKindFromLabel(control.options[j]);
        if (kind === 'up') hasUp = true;
        if (kind === 'down') hasDown = true;
      }
      if (!hasUp || !hasDown) continue;
      if (motor !== null && control.siid === motor.siid) return control;
      const label = control.label.toLowerCase();
      let score = 0;
      if (label.includes('工作状态') || label.includes('状态') || label.includes('status')) score += 10;
      if (motor !== null && control.siid === motor.siid) score += 5;
      if (score > fallbackScore) {
        fallback = control;
        fallbackScore = score;
      }
    }
    return fallback;
  }

  private currentAirerMotionKind(): string {
    const status = this.findAirerStatusControl();
    if (status === null) return '';
    const value = this.getValue(status);
    if (value === undefined || value === null) return '';
    for (let i = 0; i < status.optionValues.length; i++) {
      if (String(status.optionValues[i]) === String(value)) {
        return this.airerMotionKindFromLabel(status.options[i]);
      }
    }
    return '';
  }

  private airerExtraControls(): PropertyControlDescriptor[] {
    const standard: string[] = [];
    const motor = this.findAirerMotorControl();
    const target = this.findAirerTargetPositionControl();
    const brightness = this.findAirerControl('亮度', true);
    if (motor !== null) standard.push(this.cardControlKey(motor));
    if (target !== null) standard.push(this.cardControlKey(target));
    if (this.powerControlList.length > 0) standard.push(this.cardControlKey(this.powerControlList[0]));
    if (brightness !== null) standard.push(this.cardControlKey(brightness));
    return this.selectedPropertyControls().filter((control: PropertyControlDescriptor): boolean =>
      standard.indexOf(this.cardControlKey(control)) < 0);
  }

  private isAirerPositionSlider(control: PropertyControlDescriptor): boolean {
    if (control.type !== CapabilityControlType.SLIDER && control.type !== CapabilityControlType.TEMPERATURE &&
      control.type !== CapabilityControlType.VOLUME && control.type !== CapabilityControlType.READOUT) return false;
    return control.label.includes('位置') || control.label.toLowerCase().includes('position');
  }

  private findAirerCurrentPositionControl(): PropertyControlDescriptor | null {
    const motor = this.findAirerMotorControl();
    const all = this.controls.concat(this.extendedControls);
    let best: PropertyControlDescriptor | null = null;
    let bestScore = -9999;
    for (let i = 0; i < all.length; i++) {
      const control = all[i];
      if (!control.readable || !this.isAirerPositionSlider(control)) continue;
      const label = control.label.toLowerCase();
      let score = 0;
      if (motor !== null && control.siid === motor.siid) score += 20;
      if (label.includes('当前') || label.includes('current') || label.includes('实际') || label.includes('actual')) score += 12;
      if (!control.writable) score += 3;
      if (label.includes('目标') || label.includes('target') || label.includes('设定') || label.includes('set')) score -= 8;
      if (label.includes('起点') || label.includes('终点') || label.includes('start') ||
        label.includes('end') || label.includes('motion')) score -= 20;
      score += 1;
      if (score > bestScore) {
        best = control;
        bestScore = score;
      }
    }
    return best;
  }

  private findAirerTargetPositionControl(): PropertyControlDescriptor | null {
    const current = this.findAirerCurrentPositionControl();
    const motor = this.findAirerMotorControl();
    const all = this.controls.concat(this.extendedControls);
    let best: PropertyControlDescriptor | null = null;
    let bestScore = -9999;
    for (let i = 0; i < all.length; i++) {
      const control = all[i];
      if (!control.writable || !this.isAirerPositionSlider(control)) continue;
      if (current !== null && control.siid === current.siid && control.piid === current.piid) continue;
      const label = control.label.toLowerCase();
      if (label.includes('起点') || label.includes('终点') || label.includes('start') ||
        label.includes('end') || label.includes('motion')) continue;
      let score = 0;
      if (motor !== null && control.siid === motor.siid) score += 20;
      if (label.includes('目标') || label.includes('target') || label.includes('设定') || label.includes('set')) score += 10;
      if (score > bestScore) {
        best = control;
        bestScore = score;
      }
    }
    return best;
  }

  private airerMotorMatchScore(option: string, keyword: string): number {
    return airerMotorMatchScore(option, keyword);
  }

  private airerMotorValue(control: PropertyControlDescriptor, kind: string): Object | undefined {
    return airerMotorValue(control, kind);
  }

  private airerStatusKindFromValue(value: Object | undefined): string {
    const status = this.findAirerStatusControl();
    if (status === null || value === undefined || value === null) return '';
    for (let i = 0; i < status.optionValues.length; i++) {
      if (String(status.optionValues[i]) === String(value)) {
        return this.airerMotionKindFromLabel(status.options[i]);
      }
    }
    return '';
  }

  private startAirerFastPolling(resetStart: boolean = true): void {
    if (this.airerFastPollTimer >= 0) {
      if (resetStart) {
        this.airerPollStartedAt = Date.now();
      }
      return;
    }
    this.airerFastPolling = true;
    this.airerPollStartedAt = Date.now();
    this.airerFastPollTimer = setInterval(() => {
      this.fastPollAirer();
    }, 300);
    this.fastPollAirer();
  }

  private stopAirerFastPolling(): void {
    if (this.airerFastPollTimer >= 0) {
      clearInterval(this.airerFastPollTimer);
      this.airerFastPollTimer = -1;
    }
    this.airerFastPolling = false;
    this.airerFastPollInFlight = false;
  }

  private stopAirerSmooth(): void {
    if (this.airerSmoothTimer >= 0) {
      clearInterval(this.airerSmoothTimer);
      this.airerSmoothTimer = -1;
    }
  }

  private startAirerSmooth(): void {
    if (this.airerSmoothTimer >= 0) return;
    this.airerSmoothTimer = setInterval(() => {
      const target = this.airerSmoothTarget;
      if (target === undefined) {
        this.stopAirerSmooth();
        return;
      }
      const current = this.airerDisplayPosition;
      if (current === undefined) {
        this.airerDisplayPosition = target;
        this.stopAirerSmooth();
        return;
      }
      const delta = target - current;
      if (Math.abs(delta) < 0.08) {
        this.airerDisplayPosition = target;
        this.stopAirerSmooth();
        return;
      }
      const eased = delta * 0.24;
      const step = Math.abs(eased) < 0.2 ? Math.sign(delta) * Math.min(Math.abs(delta), 0.2) : eased;
      this.airerDisplayPosition = current + step;
    }, 40);
  }

  private aimAirerSmoothPosition(value: number, animate: boolean): void {
    const clamped = Math.max(0, Math.min(100, value));
    if (!animate || (this.airerSmoothTimer < 0 && this.airerDisplayPosition === undefined)) {
      this.airerDisplayPosition = clamped;
      this.airerSmoothTarget = clamped;
      return;
    }
    if (this.airerDisplayPosition === undefined || Math.abs((this.airerDisplayPosition as number) - clamped) < 0.05) {
      this.airerDisplayPosition = clamped;
      this.airerSmoothTarget = clamped;
      return;
    }
    this.airerSmoothTarget = clamped;
    this.startAirerSmooth();
  }

  private onAirerValuesRefreshed(): void {
    const position = this.findAirerCurrentPositionControl() ?? this.findAirerTargetPositionControl();
    if (position !== null) {
      const raw = this.getValue(position);
      if (raw !== undefined && raw !== null && Number.isFinite(Number(raw))) {
        const next = Number(raw);
        const animate = this.airerFastPolling || this.airerSmoothTimer >= 0;
        this.aimAirerSmoothPosition(next, animate);
      }
    }
    const statusKind = this.currentAirerMotionKind();
    if (statusKind === 'up' || statusKind === 'down') {
      this.airerMotionKind = statusKind;
      this.airerObservedMoving = true;
      if (!this.airerFastPolling) {
        this.startAirerFastPolling();
      }
    } else if (statusKind === 'pause' && this.airerMotionKind.length === 0) {
      this.airerMotionKind = 'pause';
    } else if (this.airerMotionKind.length === 0) {
      this.airerMotionKind = 'pause';
    }
  }

  private prepareAirerCommand(kind: string): void {
    const wasMoving = this.airerMotionKind === 'up' || this.airerMotionKind === 'down';
    if (kind === 'up' || kind === 'down') {
      this.airerMotionKind = kind;
      this.airerObservedMoving = false;
      this.airerStablePositionPolls = 0;
      this.airerLastPolledPosition = undefined;
      this.startAirerFastPolling();
      return;
    }
    this.airerMotionKind = 'pause';
    if (wasMoving || this.airerFastPolling) {
      this.airerObservedMoving = true;
      this.airerPollStartedAt = Date.now();
      if (!this.airerFastPolling) {
        this.startAirerFastPolling();
      }
    }
  }

  private async fastPollAirer(): Promise<void> {
    if (this.airerFastPollInFlight || !this.isPageAlive || this.offline || this.controller === null) return;
    const status = this.findAirerStatusControl();
    const position = this.findAirerCurrentPositionControl() ?? this.findAirerTargetPositionControl();
    const params: DevicePropertyParam[] = [];
    if (status !== null && status.readable) {
      params.push({ did: this.did, siid: status.siid, piid: status.piid });
    }
    if (position !== null && position.readable &&
      (status === null || position.siid !== status.siid || position.piid !== status.piid)) {
      params.push({ did: this.did, siid: position.siid, piid: position.piid });
    }
    if (params.length === 0) {
      this.airerObservedMoving = false;
      this.stopAirerFastPolling();
      return;
    }
    this.airerFastPollInFlight = true;
    try {
      const results = await this.controller.getProperties(this.did, params);
      if (!this.isPageAlive) return;
      let statusValue: Object | undefined = undefined;
      let positionValue: Object | undefined = undefined;
      for (let i = 0; i < results.length; i++) {
        const result = results[i];
        this.updateValueState(`${result.siid}.${result.piid}`, result.value);
        if (status !== null && result.siid === status.siid && result.piid === status.piid) {
          statusValue = result.value;
        }
        if (position !== null && result.siid === position.siid && result.piid === position.piid) {
          positionValue = result.value;
        }
      }
      if (positionValue !== undefined && positionValue !== null && Number.isFinite(Number(positionValue))) {
        const nextPosition = Number(positionValue);
        const previous = this.airerLastPolledPosition;
        if (previous === undefined || Math.abs(nextPosition - previous) > 0.05) {
          if (previous !== undefined) {
            this.airerObservedMoving = true;
            this.airerStablePositionPolls = 0;
            if (this.airerMotionKind !== 'pause') {
              this.airerMotionKind = nextPosition >= previous ? 'up' : 'down';
            }
          }
          this.airerLastPolledPosition = nextPosition;
        } else {
          this.airerStablePositionPolls++;
        }
        this.aimAirerSmoothPosition(nextPosition, true);
      } else {
        this.airerStablePositionPolls++;
      }
      const kind = this.airerStatusKindFromValue(statusValue);
      if (kind === 'up' || kind === 'down') {
        this.airerMotionKind = kind;
        this.airerObservedMoving = true;
        this.airerStablePositionPolls = 0;
      } else if (kind === 'pause') {
        if ((this.airerObservedMoving && this.airerStablePositionPolls >= 1) ||
          Date.now() - this.airerPollStartedAt >= 2500) {
          this.airerMotionKind = 'pause';
          this.stopAirerFastPolling();
          return;
        }
      } else if (Date.now() - this.airerPollStartedAt >= 1200 && this.airerStablePositionPolls >= 2) {
        this.airerMotionKind = 'pause';
        this.stopAirerFastPolling();
        return;
      }
      if (Date.now() - this.airerPollStartedAt >= 15000) {
        this.airerMotionKind = 'pause';
        this.stopAirerFastPolling();
      }
    } catch (err) {
      Logger.warn('airer fast poll failed: %{public}s', String(err));
    } finally {
      this.airerFastPollInFlight = false;
    }
  }

  @Builder
  airerLayout() {
    Column({ space: 14 }) {
      if (this.findAirerMotorControl() !== null &&
        this.isCardSelected(this.findAirerMotorControl() as PropertyControlDescriptor)) {
        this.airerMotorCard(this.findAirerMotorControl() as PropertyControlDescriptor)
      }
      // 只保留一个位置滑块：运行时显示当前实际位置，拖动时写入设定位置。
      if (this.findAirerTargetPositionControl() !== null &&
        this.isCardSelected(this.findAirerTargetPositionControl() as PropertyControlDescriptor)) {
        this.airerPositionCard(this.findAirerTargetPositionControl() as PropertyControlDescriptor)
      }
      if (this.powerControlList.length > 0 && this.isCardSelected(this.powerControlList[0])) {
        this.powerCard(this.powerControlList[0])
      }
      if (this.findAirerControl('亮度', true) !== null &&
        this.isCardSelected(this.findAirerControl('亮度', true) as PropertyControlDescriptor)) {
        this.airerSliderCard(this.findAirerControl('亮度', true) as PropertyControlDescriptor)
      }
      if (this.airerExtraControls().length > 0) {
        Flex({
          wrap: FlexWrap.Wrap,
          justifyContent: FlexAlign.SpaceBetween,
          alignItems: ItemAlign.Start
        }) {
          ForEach(this.airerExtraControls(), (control: PropertyControlDescriptor) => {
            if (control.type === CapabilityControlType.TOGGLE) {
              this.toggleRowCard(control)
            } else {
              this.singleControlCard(control)
            }
          }, (control: PropertyControlDescriptor) => `airer_extra_${control.siid}_${control.piid}`)
        }
        .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  airerMotorCard(control: PropertyControlDescriptor) {
    Row({ space: 8 }) {
      this.airerMotorButton(control, '升高', $r('sys.symbol.chevron_up'), 'up')
      this.airerMotorButton(control, '暂停', $r('sys.symbol.pause'), 'pause')
      this.airerMotorButton(control, '降低', $r('sys.symbol.chevron_down'), 'down')
    }
    .width('100%')
    .padding(16)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
  }

  @Builder
  airerMotorButton(control: PropertyControlDescriptor, label: string, icon: Resource, kind: string) {
    Column({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(icon)
          .fontSize(20)
          .fontColor([this.airerMotionKind === kind ? Color.White : HwColor.textSecondary])
      }
      .width(48)
      .height(48)
      .borderRadius(24)
      .backgroundColor(this.airerMotionKind === kind ? HwColor.primary :
        (this.isDarkMode ? '#222327' : '#F0F4F8'))
      Text(label)
        .fontWeight(this.airerMotionKind === kind ? FontWeight.Medium : this.appFontWeight())
        .fontSize(14)
        .fontColor(this.airerMotionKind === kind ? HwColor.primary : HwColor.textSecondary)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
    .enabled(control.writable)
    .onClick(() => {
      const value = this.airerMotorValue(control, kind);
      if (value !== undefined) {
        Haptic.soft();
        this.prepareAirerCommand(kind);
        this.setValue(control, value);
      }
    })
  }

  @Builder
  airerPositionCard(control: PropertyControlDescriptor) {
    Column() {
      PropertyControl({
        control: control,
        value: this.airerDisplayPosition !== undefined ? this.airerDisplayPosition : this.getValue(control),
        cardRadius: HwRadius.large,
        busy: this.writingProperties.includes(`${control.siid}.${control.piid}`),
        onChanged: (value: Object) => {
          if (Number.isFinite(Number(value))) {
            this.aimAirerSmoothPosition(Number(value), false);
            this.startAirerFastPolling();
          }
          this.setValue(control, value);
        }
      })
    }
    .width('100%')
  }

  @Builder
  airerSliderCard(control: PropertyControlDescriptor) {
    Column() {
      PropertyControl({
        control: control,
        value: this.getValue(control),
        cardRadius: HwRadius.large,
        busy: this.writingProperties.includes(`${control.siid}.${control.piid}`),
        onChanged: (value: Object) => {
          this.setValue(control, value);
        }
      })
    }
    .width('100%')
  }

  @Builder
  switchChannelSection(controls: PropertyControlDescriptor[]) {
    if (controls.length === 1) {
      this.powerCard(controls[0])
    } else {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          ForEach(controls, (control: PropertyControlDescriptor) => {
            Column() {
              this.channelPowerCard(control)
            }
            .layoutWeight(1)
          }, (control: PropertyControlDescriptor) => `${control.siid}.${control.piid}`)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        if (this.batchPowerTargets(controls).length > 0) {
          Row({ space: 8 }) {
            this.batchPowerButton('全开', $r('sys.symbol.checkmark_circle'), true, controls)
            this.batchPowerButton('全关', $r('sys.symbol.minus_circle'), false, controls)
          }
          .width('100%')
        }
      }
      .width('100%')
    }
  }

  @Builder
  batchPowerButton(label: string, icon: Resource, target: boolean, controls: PropertyControlDescriptor[]) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(icon)
          .fontSize(24)
          .fontColor([HwColor.primary])
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .backgroundColor(HwColor.accentFill)

      Text(label)
        .fontFamily(this.appFontFamily(label))
        .fontWeight(FontWeight.Medium)
        .fontSize(16)
        .fontColor(HwColor.textPrimary)
    }
    .layoutWeight(1)
    .height(72)
    .padding({ left: 16, right: 16 })
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .onClick(() => {
      this.setBatchPower(controls, target);
    })
  }

  @Builder
  channelPowerCard(control: PropertyControlDescriptor) {
    Column({ space: 6 }) {
      Text(control.label)
        .fontSize(14)
        .fontColor(HwColor.textSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .textAlign(TextAlign.Center)
      Text(this.isWirelessPowerControl(control) ? '单击' :
        (this.powerState(control) === undefined ? (control.readable ? '状态未知' : '仅发送指令') :
          (this.powerState(control) ? '已开启' : '已关闭')))
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.isWirelessPowerControl(control) || this.powerState(control) ? HwColor.textPrimary : HwColor.textSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .textAlign(TextAlign.Center)
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(this.isWirelessPowerControl(control) ? $r('sys.symbol.hand_tap') : $r('sys.symbol.power'))
          .fontSize(18)
          .fontColor([this.isWirelessPowerControl(control) ? HwColor.primary :
            (this.powerState(control) === true ? Color.White : HwColor.textSecondary)])
      }
      .width(42)
      .height(42)
      .borderRadius(21)
      .backgroundColor(this.isWirelessPowerControl(control) ? HwColor.accentFill :
        (this.powerState(control) === true ? HwColor.primary : (this.isDarkMode ? '#2A2B30' : '#EAF0F5')))
    }
    .width('100%')
    .padding(12)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode,
      this.powerState(control) === true, true))
    .enabled(control.writable && !this.writingProperties.includes(`${control.siid}.${control.piid}`))
    .onClick(() => {
      const state = this.powerState(control);
      if (this.isWirelessPowerControl(control) || state !== undefined) {
        Haptic.soft();
        this.setValue(control, this.isWirelessPowerControl(control) ? true : !state);
      }
    })
  }

  @Builder
  powerCard(control: PropertyControlDescriptor) {
    Row({ space: 12 }) {
      Column({ space: 4 }) {
        Text(control.label)
          .fontSize(14)
          .fontColor(HwColor.textSecondary)
          .maxLines(1)
        if (this.isWirelessPowerControl(control)) {
          Text('单击操作')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(HwColor.textPrimary)
        } else if (this.powerState(control) === undefined) {
          Text(control.readable ? '状态未知' : '仅发送指令')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(HwColor.textPrimary)
        } else {
          Text(this.powerState(control) ? '已开启' : '已关闭')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.powerState(control) ? HwColor.textPrimary : HwColor.textSecondary)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(this.isWirelessPowerControl(control) ? $r('sys.symbol.hand_tap') : $r('sys.symbol.power'))
          .fontSize(26)
          .fontColor([this.isWirelessPowerControl(control) ? HwColor.primary :
            (this.powerState(control) === true ? Color.White : HwColor.textSecondary)])
      }
      .width(56)
      .height(56)
      .borderRadius(28)
      .backgroundColor(this.isWirelessPowerControl(control) ? HwColor.accentFill :
        (this.powerState(control) === true ? HwColor.primary : (this.isDarkMode ? '#2A2B30' : '#EAF0F5')))
    }
    .width('100%')
    .padding(20)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(
      this.glassCardEnabled,
      this.immersiveLightEnabled,
      this.isDarkMode,
      this.powerState(control) === true,
      true
    ))
    .smartGestureShortcut({ action: GestureShortcut.PRIMARY })
    .accessibilityDescription(this.isWirelessPowerControl(control) ? '轻触发送单击操作' :
      (this.powerState(control) === undefined ? '' : (this.powerState(control) ? '轻触关闭' : '轻触开启')))
    .enabled(control.writable && !this.writingProperties.includes(`${control.siid}.${control.piid}`))
    .onClick(() => {
      const state = this.powerState(control);
      if (this.writingProperties.includes(`${control.siid}.${control.piid}`)) {
        return;
      }
      Haptic.soft();
      this.setValue(control, this.isWirelessPowerControl(control) ? true : (state === undefined ? true : !state));
    })
  }

  // 只读读数合并大卡：当前温度/湿度/功率等并排展示（对齐米家用电信息卡）
  @Builder
  readoutSummaryCard(readouts: PropertyControlDescriptor[]) {
    Flex({
      wrap: FlexWrap.Wrap,
      justifyContent: FlexAlign.SpaceBetween
    }) {
      ForEach(readouts, (readout: PropertyControlDescriptor) => {
        if (this.hasReadableValue(readout)) {
          Column({ space: 4 }) {
            Text(readout.label)
              .fontFamily(this.appFontFamily(readout.label))
              .fontWeight(this.appFontWeight())
              .fontSize(12)
              .fontColor(MijiaOverviewCardText)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
            Text(this.groupValueText(readout))
              .fontFamily(this.appFontFamily(this.groupValueText(readout)))
              .fontWeight(this.appFontWeight())
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(MijiaOverviewCardValue)
              .maxLines(2)
              .minFontSize(12)
              .maxFontSize(20)
              .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          .alignItems(HorizontalAlign.Start)
          .constraintSize({ minWidth: '30%' })
          .margin({ bottom: 8 })
        }
      }, (readout: PropertyControlDescriptor) => `ro_${readout.siid}_${readout.piid}`)
    }
    .width('100%')
    .padding(HwSpace.lg)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .clip(true)
  }

  private saveHomeKeys(keys: string[]): void {
    AppSettingsStore.setStringArray(splitSetting(this.did), keys);
    this.visibleKeys = keys;
    this.homeSwitchVersion++;
  }

  @Builder
  homeSwitchSettings() {
    Column({ space: 10 }) {
      Row() {
        Text('首页按键拆分')
          .fontFamily(this.appFontFamily('首页按键拆分'))
          .fontSize(16).fontColor(HwColor.textPrimary).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.visibleKeys.length > 0 })
          .accessibilityText('首页按键拆分')
          .onChange((enabled: boolean) => {
            this.saveHomeKeys(enabled ? this.homeChannels.map(channel => channel.id) : []);
          })
      }.width('100%')
      if (this.visibleKeys.length > 0) {
        Text('选择要在首页显示的按键，至少保留一个。')
          .fontSize(14).fontColor(HwColor.textSecondary).width('100%')
        ForEach(this.homeChannels, (channel: SwitchChannel) => {
          Row() {
            Text(this.keyName(channel)).fontSize(15).fontColor(HwColor.textPrimary).layoutWeight(1)
            Checkbox()
              .select(this.visibleKeys.includes(channel.id))
              .enabled(this.visibleKeys.length > 1 || !this.visibleKeys.includes(channel.id))
              .accessibilityText('首页显示' + this.keyName(channel))
              .onChange((checked: boolean) => {
                if (checked === this.visibleKeys.includes(channel.id)) return;
                const next = checked ? this.visibleKeys.concat([channel.id]) :
                  this.visibleKeys.filter(id => id !== channel.id);
                if (next.length) this.saveHomeKeys(next);
              })
          }.width('100%')
        }, (channel: SwitchChannel) => channel.id)
      }
    }
    .width('100%')
    .padding(HwSpace.md)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
  }

  // 「更多功能」折叠入口：样式对齐页面既有 MijiaOverviewCard 卡片，
  // 行为对齐米家扩展键——默认收起，点击展开扩展属性网格。
  @Builder
  extendedToggleRow() {
    Row({ space: 10 }) {
      Text(this.device?.model === 'hfjh.fishbowl.m100' ? '更多功能' : `更多功能 (${this.extendedControls.length})`)
        .fontFamily(this.appFontFamily(`更多功能 (${this.extendedControls.length})`))
        .fontWeight(this.appFontWeight())
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(HwColor.textPrimary)
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_down'))
        .fontSize(16)
        .fontColor([HwColor.textSecondary])
        .rotate({ angle: this.showExtended ? 180 : 0 })
    }
    .width('100%')
    .padding(HwSpace.md)
    .borderRadius(HwRadius.large)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, true))
    .clip(true)
    .onClick(() => {
      Haptic.soft();
      this.showExtended = !this.showExtended;
    })
  }

  // 动作区：仅在「动作」页签下展示，集中收纳设备 spec 声明的动作（aiid）。
  @Builder
  advancedActionsSection() {
    Column() {
      ForEach(this.actions, (action: ActionControlDescriptor, index?: number) => {
        if ((index ?? 0) > 0) {
          Divider()
            .color(this.isDarkMode ? '#26272A' : '#EFF2F6')
            .margin({ left: 16, right: 16 })
        }
        this.actionItem(action)
      }, (action: ActionControlDescriptor) => `${action.siid}.${action.aiid}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .borderRadius(HwRadius.large)
    .backgroundColor(MijiaOverviewCard)
    .clip(true)
  }

  // 单个动作：标题 + 参数摘要 + 参数控件 + 右侧执行文字，作为系统设置式分组卡片的一行
  @Builder
  actionItem(action: ActionControlDescriptor) {
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text(action.label)
              .fontFamily(this.appFontFamily(action.label))
              .fontWeight(FontWeight.Medium)
              .fontSize(16)
              .fontColor(MijiaOverviewCardText)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.actionSummary(action))
              .fontFamily(this.appFontFamily(this.actionSummary(action)))
              .fontWeight(this.appFontWeight())
              .fontSize(12)
              .fontColor(HwColor.textSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          this.actionExecuteButton(action)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        ForEach(action.arguments, (arg: ActionArgumentDescriptor) => {
          this.actionArgumentEditor(action, arg)
        }, (arg: ActionArgumentDescriptor) => `${arg.piid}`)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 16, right: 16, top: 14, bottom: 14 })
  }

  @Builder
  actionExecuteButton(action: ActionControlDescriptor) {
    Row({ space: 6 }) {
      if (this.actionLoadingKey === `${action.siid}.${action.aiid}`) {
        LoadingProgress()
          .width(14)
          .height(14)
          .color(HwColor.accentText)
        Text('执行中')
          .fontFamily(this.appFontFamily('执行中'))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(HwColor.primary)
      } else {
        Text('执行')
          .fontFamily(this.appFontFamily('执行'))
          .fontWeight(FontWeight.Medium)
          .fontSize(15)
          .fontColor(HwColor.primary)
      }
    }
    .alignItems(VerticalAlign.Center)
    .height(36)
    .padding({ left: 10, right: 4 })
    .enabled(this.actionLoadingKey.length === 0 && action.arguments.length === action.argumentPiids.length)
    .accessibilityText('执行' + action.label)
    .onClick(() => {
      if (this.routerDevice) {
        this.getUIContext().showAlertDialog({
          title: '执行「' + action.label + '」？',
          message: '路由器操作可能影响网络连接。',
          primaryButton: { value: '取消', action: () => {} },
          secondaryButton: { value: '执行', action: () => { this.callAction(action); } }
        });
      } else if (this.device?.model === 'hfjh.fishbowl.m100' && action.siid === 2 && action.aiid === 1) {
        const amount = this.getActionArgumentValue(action, 5);
        if (amount === undefined) {
          this.getUIContext().getPromptAction().showToast({ message: '请先选择喂食份数' });
          return;
        }
        this.getUIContext().showAlertDialog({
          title: '确认喂食 ' + amount + ' 份？',
          message: '确认后喂食器将立即出粮。',
          primaryButton: { value: '取消', action: () => {} },
          secondaryButton: { value: '确认喂食', action: () => { this.callAction(action); } }
        });
      } else if (this.device?.model === 'hfjh.fishbowl.m100' && [10, 11].includes(action.siid)) {
        this.getUIContext().showAlertDialog({
          title: action.siid === 10 ? '已更换物理滤材？' : '已更换生化滤材？',
          message: '重置后将重新计算滤材寿命。请在更换完成后操作。',
          primaryButton: { value: '取消', action: () => {} },
          secondaryButton: { value: '确认重置', action: () => { this.callAction(action); } }
        });
      } else {
        this.callAction(action);
      }
    })
  }

  // 参数行：标明参数名与当前值；bool 为开关、枚举为选项、其它为输入框
  @Builder
  actionArgumentEditor(action: ActionControlDescriptor, arg: ActionArgumentDescriptor) {
    if (arg.format === 'bool') {
      Row({ space: 10 }) {
        Text(arg.label)
          .fontFamily(this.appFontFamily(arg.label))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(MijiaOverviewCardText)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.boolOf(this.getActionArgumentValue(action, arg.piid)) })
          .selectedColor(HwColor.primary)
          .width(44)
          .height(26)
          .onChange((isOn: boolean) => {
            this.updateActionArgumentValue(action, arg.piid, isOn);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    } else if (arg.options.length > 0) {
      Text(arg.label)
        .fontFamily(this.appFontFamily(arg.label))
        .fontWeight(this.appFontWeight())
        .fontSize(14)
        .fontColor(MijiaOverviewCardText)
      if (this.isActionArgSegmented(arg)) {
        Row({ space: 4 }) {
          ForEach(arg.options, (option: string, index?: number) => {
            Text(option)
              .fontFamily(this.appFontFamily(option))
              .fontWeight(this.optionIndexOf(arg, this.getActionArgumentValue(action, arg.piid)) === (index ?? -1)
                ? FontWeight.Medium : this.appFontWeight())
              .fontSize(14)
              .fontColor(this.optionIndexOf(arg, this.getActionArgumentValue(action, arg.piid)) === (index ?? -1)
                ? HwColor.primary : HwColor.textSecondary)
              .textAlign(TextAlign.Center)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .height(38)
              .borderRadius(12)
              .backgroundColor(this.optionIndexOf(arg, this.getActionArgumentValue(action, arg.piid)) === (index ?? -1)
                ? (this.isDarkMode ? '#2A2B30' : '#FFFFFF')
                : Color.Transparent)
              .shadow(this.optionIndexOf(arg, this.getActionArgumentValue(action, arg.piid)) === (index ?? -1)
                ? { radius: 6, color: this.isDarkMode ? '#38000000' : '#14000000', offsetX: 0, offsetY: 2 }
                : { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 })
              .animation({ duration: 160, curve: Curve.EaseOut })
              .onClick(() => {
                Haptic.soft();
                this.updateActionArgumentValue(action, arg.piid, arg.optionValues[index ?? 0]);
              })
          }, (option: string, index?: number) => String(index) + option)
        }
        .width('100%')
        .padding(4)
        .borderRadius(16)
        .backgroundColor(this.isDarkMode ? '#1B1C1F' : '#EEF3F8')
      } else {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(arg.options, (option: string, index?: number) => {
            Text(option)
              .fontFamily(this.appFontFamily(option))
              .fontWeight(this.optionIndexOf(arg, this.getActionArgumentValue(action, arg.piid)) === (index ?? -1)
                ? FontWeight.Medium : this.appFontWeight())
              .fontSize(14)
              .fontColor(this.optionIndexOf(arg, this.getActionArgumentValue(action, arg.piid)) === (index ?? -1)
                ? HwColor.primary : MijiaOverviewCardText)
              .textAlign(TextAlign.Center)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ left: 14, right: 14, top: 8, bottom: 8 })
              .borderRadius(13)
              .backgroundColor(this.optionIndexOf(arg, this.getActionArgumentValue(action, arg.piid)) === (index ?? -1)
                ? HwColor.accentFill : (this.isDarkMode ? '#222327' : '#F0F4F8'))
              .border({
                width: 1,
                color: this.optionIndexOf(arg, this.getActionArgumentValue(action, arg.piid)) === (index ?? -1)
                  ? (this.isDarkMode ? '#5538BDF8' : '#400A59F7')
                  : Color.Transparent
              })
              .constraintSize({ minWidth: 68, minHeight: 38 })
              .margin({ right: 8, bottom: 6 })
              .onClick(() => {
                Haptic.soft();
                this.updateActionArgumentValue(action, arg.piid, arg.optionValues[index ?? 0]);
              })
          }, (option: string, index?: number) => String(index) + option)
        }
        .width('100%')
      }
    } else {
      Text(arg.label)
        .fontFamily(this.appFontFamily(arg.label))
        .fontWeight(this.appFontWeight())
        .fontSize(14)
        .fontColor(MijiaOverviewCardText)
      TextInput({
        text: this.argumentInputText(action, arg),
        placeholder: arg.step > 0 ? `${arg.min}～${arg.max}${arg.unit}，步长 ${arg.step}` :
          (arg.format === 'int' ? '请输入整数' : (arg.format === 'float' ? '请输入数值' : '请输入内容'))
      })
        .type(arg.format === 'int' && arg.step > 0 && arg.min >= 0 ? InputType.Number : InputType.Normal)
        .onChange((text: string) => {
          this.updateActionArgumentValue(action, arg.piid, text);
        })
    }
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (!this.purifierPageMode) {
          AppBackground()
        }

        if (this.detailKind === 'tank') {
          Column()
            .width('100%')
            .height(240)
            .linearGradient({
              angle: 180,
              colors: this.isDarkMode
                ? [['#0E2838', 0.0], ['#12202B', 0.6], ['#0011161C', 1.0]]
                : [['#E1F1FA', 0.0], ['#E2F3FC', 0.6], ['#00F5F7FA', 1.0]]
            })
        } else if (this.detailKind === 'light') {
          Column()
            .width('100%')
            .height(240)
            .linearGradient({
              angle: 180,
              colors: this.isDarkMode
                ? (this.isMainPowerOn()
                  ? [['#2B2418', 0.0], ['#1D1B19', 0.6], ['#0011161C', 1.0]]
                  : [['#151C24', 0.0], ['#121820', 0.6], ['#0011161C', 1.0]])
                : (this.isMainPowerOn()
                  ? [['#FFF2D6', 0.0], ['#FAF7F0', 0.6], ['#00F5F7FA', 1.0]]
                  : [['#E6EDF5', 0.0], ['#EFF3F7', 0.6], ['#00F5F7FA', 1.0]])
            })
        }

        Refresh({ refreshing: $$this.refreshing }) {
        Scroll(this.scroller) {
          Column({ space: 14 }) {
            if (this.sensorPageMode) {
              this.officialSensorHeader()
            }
            if (this.purifierPageMode) {
              this.officialPurifierHeader()
            }
            Blank().height(this.sensorPageMode ? 6 : (this.purifierPageMode ? 0 : this.topOffset()))

            if (this.loading && !this.routerDevice) {
              Row({ space: 10 }) {
                LoadingProgress().width(22).height(22).color(HwColor.primary)
                Text('正在加载设备').fontSize(16).fontColor(HwColor.textPrimary)
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .padding(HwSpace.lg)
            }

            if (this.routerDevice) {
              RouterPanel({
                device: this.routerDevice, status: this.routerReading, refreshId: this.routerRefresh,
                cloudLoading: this.loading || this.refreshing,
                onRefresh: () => { this.refreshDevice(); }
              })
            }

            if (this.offline && !this.routerDevice && !this.purifierPageMode) {
              Row({ space: 12 }) {
                Stack({ alignContent: Alignment.Center }) {
                  SymbolGlyph($r('sys.symbol.exclamationmark_triangle_fill')).fontSize(22).fontColor([HwColor.danger])
                }
                .width(40)
                .height(40)
                .borderRadius(14)
                .backgroundColor(this.isDarkMode ? '#28EF4444' : '#18EF4444')

                Column({ space: 3 }) {
                  Text('设备当前离线')
                    .fontFamily(this.appFontFamily('设备当前离线'))
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(HwColor.danger)
                  Text('请检查设备电源与网络连接后下拉刷新重试')
                    .fontFamily(this.appFontFamily('请检查设备电源与网络连接后下拉刷新重试'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(HwColor.textSecondary)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .width('100%')
              .padding(16)
              .borderRadius(HwRadius.large)
              .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
              .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
              .border({
                width: cardGlassBorderWidth(this.glassCardEnabled),
                color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
              })
              .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
            }

            if (this.errorMessage.length > 0) {
              Text(this.errorMessage)
                .fontFamily(this.appFontFamily(this.errorMessage))
                .fontWeight(this.appFontWeight())
                .fontSize(14)
                .fontColor(HwColor.danger)
              if (!this.loading && this.controller === null && !this.offline) {
                Button('重新加载').onClick(() => { this.loadDevice(); })
              }
            }

            if (!this.loading && (this.offline || this.controller !== null)) {
              if (this.writingProperties.length || this.actionLoadingKey.length) {
                Row({ space: 8 }) {
                  LoadingProgress().width(16).height(16).color(HwColor.primary)
                  Text('同步中').fontSize(14).fontColor(HwColor.primary)
                }.width('100%')
              }
              if (this.isCameraDevice()) {
                this.cameraNoticeBanner()
              }
              if (this.actions.length > 0 && this.controls.length === 0 && this.extendedControls.length === 0) {
                Text('此设备只支持发送指令，请在右上角「更多」中执行动作')
                  .fontSize(14)
                  .fontColor(HwColor.textSecondary)
                  .width('100%')
              }

              if (!this.purifierPageMode) {
              Column({ space: 14 }) {
              if (this.detailKind === 'tank') {
                if (this.device?.model === 'hfjh.fishbowl.m100') {
                  this.tankNotices()
                }
                this.tankHeroHeader()
              } else if (this.detailKind === 'light') {
                this.lightHeroHeader()
              }

              if (!this.routerDevice && this.controls.length === 0 && this.extendedControls.length === 0 && this.actions.length === 0) {
                Text('暂无可显示的设备功能')
                  .fontSize(16)
                  .fontColor(HwColor.textSecondary)
                  .padding(HwSpace.lg)
              }

              if (this.sensorPageMode) {
                this.officialSensorHero()
                this.officialSensorChartCard()
                this.officialSensorFooter()
              }

              if (this.detailKind !== 'tank' && this.detailKind !== 'light' && !this.sensorPageMode) {
                this.deviceHero()
              }

              if (this.isAirerDevice()) {
                this.airerLayout()
              }

              if (this.selectedPowerControl() !== null && !this.isAirerDevice()) {
                this.powerCard(this.selectedPowerControl() as PropertyControlDescriptor)
              }

              if (this.detailKind === 'tank') {
                if (this.findTankLightSection() !== null) {
                  this.tankLightCard(this.findTankLightSection() as DeviceControlSection)
                }
                ForEach(this.nonLightTankSections(), (section: DeviceControlSection) => {
                  this.deviceSection(section)
                }, (section: DeviceControlSection) => `tnk_${section.id}`)
              } else if (this.detailKind.length > 0) {
                ForEach(this.deviceControlSections, (section: DeviceControlSection) => {
                  if (this.detailKind === 'panel' && section.id === -1) {
                    this.switchChannelSection(section.controls)
                  } else {
                    this.deviceSection(section)
                  }
                }, (section: DeviceControlSection) => section.id === -1 ? `buttons_${this.deviceNameVersion}` : `section_${section.id}`)
              }

              if (this.detailKind.length === 0 && this.selectedSelectControls().length > 0 && !this.isAirerDevice()) {
                ForEach(this.selectedSelectControls(), (select: PropertyControlDescriptor) => {
                  PropertyControl({
                    control: select,
                    value: this.getValue(select),
                    compact: false,
                    cardRadius: HwRadius.large,
                    busy: this.writingProperties.includes(`${select.siid}.${select.piid}`),
                    onChanged: (value: Object) => {
                      this.setValue(select, value);
                    }
                  })
                }, (select: PropertyControlDescriptor) => `sel_${select.siid}_${select.piid}`)
              }

              if (this.detailKind.length === 0 && this.selectedSmallControls().length > 0 && !this.isAirerDevice()) {
                Flex({
                  wrap: FlexWrap.Wrap,
                  justifyContent: FlexAlign.SpaceBetween,
                  alignItems: ItemAlign.Start
                }) {
                  ForEach(this.buildLayoutItems(this.selectedSmallControls()), (item: ControlLayoutItem) => {
                    if (item.kind === 'group') {
                      this.readoutGroupCard(item.controls)
                    } else if (item.controls[0].type === CapabilityControlType.TOGGLE) {
                      this.toggleRowCard(item.controls[0])
                    } else if (this.shouldUseLightingPowerCard(item.controls[0])) {
                      this.powerCard(item.controls[0])
                    } else {
                      this.singleControlCard(item.controls[0])
                    }
                  }, (item: ControlLayoutItem) => item.key)
                }
                .width('100%')
              }

              if (this.detailKind.length === 0 && !this.officialSensorPage() && this.selectedReadoutControls().length > 0 && !this.isAirerDevice() &&
                this.anyReadableValue(this.selectedReadoutControls())) {
                this.readoutSummaryCard(this.selectedReadoutControls())
              }

              if (this.showPowerInfo) {
                Column({ space: 14 }) {
                  Row({ space: 10 }) {
                    Stack({ alignContent: Alignment.Center }) {
                      SymbolGlyph($r('sys.symbol.power')).fontSize(18).fontColor([HwColor.primary])
                    }
                    .width(30)
                    .height(30)
                    .borderRadius(15)
                    .backgroundColor(HwColor.accentFill)
                    Text('用电信息')
                      .fontFamily(this.appFontFamily('用电信息'))
                      .fontSize(16)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(HwColor.textPrimary)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)

                  Row({ space: 8 }) {
                    Column({ space: 4 }) {
                      Text(this.todayEnergy)
                        .fontFamily(this.appFontFamily(this.todayEnergy))
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(HwColor.textPrimary)
                        .maxLines(1)
                      Text('今日用电')
                        .fontSize(12)
                        .fontColor(HwColor.textSecondary)
                    }
                    .layoutWeight(1)
                    .padding({ top: 10, bottom: 10, left: 6, right: 6 })
                    .borderRadius(14)
                    .backgroundColor(this.isDarkMode ? '#1B1C1F' : '#F3F7FB')

                    Column({ space: 4 }) {
                      Text(this.monthEnergy)
                        .fontFamily(this.appFontFamily(this.monthEnergy))
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(HwColor.textPrimary)
                        .maxLines(1)
                      Text('近一月')
                        .fontSize(12)
                        .fontColor(HwColor.textSecondary)
                    }
                    .layoutWeight(1)
                    .padding({ top: 10, bottom: 10, left: 6, right: 6 })
                    .borderRadius(14)
                    .backgroundColor(this.isDarkMode ? '#1B1C1F' : '#F3F7FB')

                    Column({ space: 4 }) {
                      Text(this.currentPower)
                        .fontFamily(this.appFontFamily(this.currentPower))
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(HwColor.primary)
                        .maxLines(1)
                      Text('当前功率')
                        .fontSize(12)
                        .fontColor(HwColor.textSecondary)
                    }
                    .layoutWeight(1)
                    .padding({ top: 10, bottom: 10, left: 6, right: 6 })
                    .borderRadius(14)
                    .backgroundColor(this.isDarkMode ? '#1B1C1F' : '#F3F7FB')
                  }
                  .width('100%')
                }
                .alignItems(HorizontalAlign.Start)
                .width('100%')
                .padding(HwSpace.lg)
                .borderRadius(HwRadius.large)
                .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
                .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
                .border({
                  width: cardGlassBorderWidth(this.glassCardEnabled),
                  color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
                })
                .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
                .clip(true)
              }

              // 趋势图仅温湿度计展示
              if (this.showTrendChart() && !this.officialSensorPage()) {
                this.trendChart()
              }

              if (this.device?.model === 'hfjh.fishbowl.m100') {
                if (this.device?.model === 'hfjh.fishbowl.m100') {
                  this.tankFeedingCard()
                }
                this.tankSupplies()
              }

              }
              .width('100%')
              .enabled(!this.offline)
              .hitTestBehavior(this.offline ? HitTestMode.None : HitTestMode.Default)
              .grayscale(this.offline ? 1 : 0)
              .opacity(this.offline ? 0.45 : 1)
              }
              if (this.purifierPageMode) {
                this.officialPurifierBody()
              }
            }

            // 编辑入口与卡片一起随页面滚动，放在卡片列表最底部；
            // 不放进离线禁用的卡片容器，设备离线时仍可调整卡片。
            if (this.allPropertyControls().length > 0 && !this.purifierPageMode) {
              Row() {
                this.cardEditCapsule()
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .margin({ top: 2, bottom: 2 })
            }

            Blank()
              .height(this.navigationBarHeight + 24)
          }
          .width('100%')
          .padding({ left: this.detailPadding(), right: this.detailPadding() })
        }
        .width('100%')
        .height('100%')
        .align(this.cardsFromTop ? Alignment.Top : Alignment.Center)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
        }
        .width('100%')
        .height('100%')
        .onRefreshing(() => {
          this.refreshDevice();
        })
        .linearGradient({
          angle: 180,
          colors: this.sensorPageMode
            ? [['#FF2E63C7', 0.0], ['#FF3B7FE5', 0.3], ['#FF6E9FE5', 0.72], ['#FF92B7E5', 1.0]]
            : [['#00000000', 0.0], ['#00000000', 1.0]]
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .bindSheet($$this.showManageSheet, this.manageSheetBuilder(), immersiveSheetOptions(SheetSize.FIT_CONTENT))
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.sensorPageMode ? '#FF3B7FE5' : (this.purifierPageMode ? (this.isDarkMode ? '#FF000000' : '#FFF5F6F8') : (this.isDarkMode ? HwColor.backgroundDark : HwColor.background)))
    .clip(this.isWearable)
    .borderRadius(this.isWearable ? '50%' : 0)
    .systemBarStyle({ statusBarContentColor: (this.isDarkMode || this.sensorPageMode) ? '#FFFFFF' : '#181C24' },
      { statusBarContentColor: (this.isDarkMode || this.sensorPageMode) ? '#FFFFFF' : '#181C24' })
    .hideTitleBar(this.sensorPageMode || this.purifierPageMode)
    .hideBackButton(false)
    .hideToolBar(true, true)
    .titleBar({
      avoidLayoutSafeArea: true,
      style: gradientBlurStyle(this.isDarkMode),
      content: {
        title: {
          mainTitle: this.writingProperties.length > 0 ? '正在同步设备状态…' : this.deviceName
        },
        menu: {
          value: [{
            content: {
              label: '更多',
              icon: $r('sys.symbol.dot_grid_2x2'),
              isEnabled: true,
              componentId: 'deviceMoreMenu',
              action: () => {
                this.openMoreMenu();
              }
            }
          }]
        },
        backIcon: {
          label: '返回',
          icon: $r('sys.symbol.chevron_backward'),
          type: IconStyleMode.NORMAL,
          isEnabled: true,
          action: () => {
            this.pageInfos.pop();
          }
        }
      }
    })
    .bindToScrollable([this.scroller])
    .bindSheet($$this.showMoreSheet, this.moreSheetBuilder(), immersiveSheetOptions(SheetSize.FIT_CONTENT))
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .keyboardShortcut(FunctionKey.ESC, [], () => {
      this.pageInfos.pop();
    })
  }
}

class PropertyCandidate {
  readonly siid: number;
  readonly piid: number;
  readonly key: string;

  constructor(siid: number, piid: number, key: string) {
    this.siid = siid;
    this.piid = piid;
    this.key = key;
  }
}

class DeviceMoreMenuParams {
  onRefresh: () => void = () => {};
  onShare: () => void = () => {};
  onRename: () => void = () => {};
  onAbout: () => void = () => {};
  onFeedback: () => void = () => {};
  onCreateScene: () => void = () => {};
  onWidget: () => void = () => {};
  onTimer: () => void = () => {};
  onSettings: () => void = () => {};
  onSplitChange: (on: boolean) => void = () => {};
  hasSettings: boolean = false;
  showSplit: boolean = false;
  splitOn: boolean = false;
  isDarkMode: boolean = false;
}

@Builder
function deviceMoreMenuSplitItem(params: DeviceMoreMenuParams) {
  Row({ space: 8 }) {
    SymbolGlyph($r('sys.symbol.rectangle_split_2x1'))
      .fontSize(24)
      .fontColor([params.isDarkMode ? '#FFFFFF' : '#E6000000'])
    Text('首页按键拆分')
      .fontSize(16)
      .fontWeight(FontWeight.Medium)
      .fontColor(params.isDarkMode ? '#FFFFFF' : '#E6000000')
      .layoutWeight(1)
    Toggle({ type: ToggleType.Switch, isOn: params.splitOn })
      .width(48)
      .height(28)
      .selectedColor('#0A59F7')
      .onChange((on: boolean) => {
        params.onSplitChange(on);
      })
  }
  .width('100%')
  .height(48)
  .padding({ left: 12, right: 12 })
  .alignItems(VerticalAlign.Center)
}

@Builder
function deviceMoreMenuBuilder(params: DeviceMoreMenuParams) {
  Menu() {
    MenuItem({
      content: '刷新状态',
      symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.arrow_counterclockwise'))
    })
      .onClick(() => { params.onRefresh(); })
    MenuItem({
      content: '分享设备 / 快捷指令',
      symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.share'))
    })
      .onClick(() => { params.onShare(); })
    MenuItem({
      content: '重命名与房间',
      symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_and_pencil'))
    })
      .onClick(() => { params.onRename(); })
    MenuItem({
      content: '设备信息',
      symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.info_circle'))
    })
      .onClick(() => { params.onAbout(); })
    if (params.showSplit) {
      MenuItem(deviceMoreMenuSplitItem(params))
    }
    if (params.hasSettings) {
      MenuItem({
        content: '设备动作',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.play'))
      })
        .onClick(() => { params.onSettings(); })
    }
    MenuItem({
      content: '创建智能',
      symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.plus'))
    })
      .onClick(() => { params.onCreateScene(); })
    MenuItem({
      content: '添加到桌面卡片',
      symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_grid_2x2'))
    })
      .onClick(() => { params.onWidget(); })
    MenuItem({
      content: '设备定时',
      symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.clock'))
    })
      .onClick(() => { params.onTimer(); })
    MenuItem({
      content: '帮助与反馈',
      symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.info_circle'))
    })
      .onClick(() => { params.onFeedback(); })
  }
  .width(240)
}
