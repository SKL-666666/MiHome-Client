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

import { HomeCard, homeCardName, homeCards, reportedKey, splitSetting, SwitchChannel, selectedChannels,
  switchTarget } from '../utils/HomeSwitch';
import {
  isSwitchCategoryDevice,
  isWirelessModeValue,
  switchModeCacheKey,
  switchModePlans,
  triggerWirelessClick,
  wirelessPlanForPower,
  WirelessSwitchPlan
} from '../utils/SwitchMode';
import { common } from '@kit.AbilityKit';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { SymbolGlyphModifier } from '@kit.ArkUI';
import {
  HdsNavigation,
  HdsNavigationTitleMode,
  HdsTabs,
  HdsTabsController,
  hdsMaterial
} from '@kit.UIDesignKit';
import { gradientBlurStyle, immersiveLightLevel } from '../utils/NavTitleBar';
import { SheetTitleBar } from '../components/SheetTitleBar';
import { RouterStatus, routerMetrics, routerStatus } from '../utils/RouterStatus';
import { isRouterDevice, isLightDevice, XiaomiDevice, XiaomiHome, XiaomiRoom, XiaomiScene, InfoExcludeOption, LocalScene, ALL_HOMES_ID, ALL_HOMES_NAME } from '../models/XiaomiHomeModels';
import { xiaomiDataService } from '../services/XiaomiDataService';
import { LocalSceneStore } from '../storage/LocalSceneStore';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { deviceIconService } from '../services/DeviceIconService';
import { WidgetSyncService } from '../services/WidgetSyncService';
import {
  findInfoProperty, isEnvironmentSensorDevice, widgetSensorTargets, widgetWaterTemperature,
  StoredSensorProp,
  StoredSensorReading,
  parseFiniteSensorNumber
} from '../utils/WidgetSensorUtils';
import { Logger } from '../utils/Logger';
import { DataSourceState } from '../models/CacheState';
import { userMessage, XiaomiAuthError } from '../models/XiaomiErrors';
import { MijiaMessageItem } from '../cloud/MijiaApiClient';
import {
  HwColor,
  HwRadius,
  HwSpace,
  MijiaHeaderGradient,
  HwSurfaceLight,
  HwSurfaceDark,
  HwHomeCardLight,
  HwHomeCardDark,
  MijiaOverviewCard,
  MijiaOverviewCardPressed,
  MijiaOverviewCardText,
  MijiaOverviewCardValue,
  MijiaSheetBackground
} from '../utils/DesignTokens';
import { isCelsiusUnit, celsiusToFahrenheit } from '../utils/TemperatureDisplay';
import {
  buildServiceControls,
  CapabilityControlType,
  findPrimaryPower,
  PropertyControlDescriptor,
  resolveServiceDisplayNames,
  switchState,
  translateMiotUnit
} from '../components/CapabilityRenderer';
import { IconCircleButton } from '../components/IconCircleButton';
import { HomeSections, homeSections, isAirer, isTank } from '../utils/HomeLayout';
import { airerMotorValue, airerMotionKindFromLabel } from '../utils/AirerControl';
import { HomeDeviceCard } from '../components/HomeDeviceCard';
import { HomeLocalSceneCard, HomeCloudSceneCard } from '../components/HomeSceneCard';
import { HomeCloudMessageCard, HomeDeviceAlertCard } from '../components/HomeAlertCard';
import { AppSettingsStore } from '../storage/AppSettingsStore';
import { wallpaperSource } from '../utils/HomeWallpaper';
import { AppBackground } from '../components/AppBackground';
import {
  RoomCandidate,
  RoomChip,
  InfoPropertyTarget,
  InfoMetricRange,
  InfoDeviceEntry,
  InfoMetricResult,
  InfoMetricCardConfig,
  OverviewCardConfig,
  AlertItem,
  AlertPropertyInfo
} from '../models/HomePageModels';
import { DeviceDetailRouteParam, DeviceManageRouteParam } from '../models/NavRouteParams';
import { DeviceEvent } from '../events/DeviceEventBus';
import { DeviceController } from '../controllers/DeviceController';
import { DevicePropertyParam, DevicePropertyResult } from '../controllers/DeviceTransport';
import { MIoTSpecInstance } from '../models/MIotSpecModels';
import { RoomStore, UserRoom } from '../storage/RoomStore';
import { DeviceRemovalStore } from '../storage/DeviceRemovalStore';
import { DeviceOverrideStore } from '../storage/DeviceOverrideStore';
import { MessageReadStore } from '../storage/MessageReadStore';
import { Haptic } from '../utils/Haptic';
import {
  buildCardPointLightEffect,
  buildPillSystemMaterial,
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  deviceCardBackground,
  immersiveSheetOptions,
  pillMaterialModifier,
  safeMaterialModifier,
  sheetSurfaceGradient,
  surfaceCardBackground
} from '../utils/SystemMaterial';

const TITLE_BAR_HEIGHT_FREE: number = 137;
const CONTENT_TOP_OFFSET: number = 137;
const BOTTOM_BAR_HEIGHT: number = 56;
const BOTTOM_BAR_MARGIN: number = 12;
const INFO_CARD_HEIGHT: number = 128;
const SIDE_BAR_WIDTH_DEFAULT: number = 96;
const SIDE_BAR_WIDTH_MIN: number = 80;
const SIDE_BAR_WIDTH_MAX: number = 320;
const MAX_CONTENT_WIDTH: number = 1080;
const ROOM_ALL_KEY: string = '__all_rooms__';
const ROOM_ACTIVE_KEY: string = '__active_on__';
const ROOM_UNROOMED_KEY: string = '__unroomed__';

interface HomeSwitchPendingState {
  cardKey: string;
  did: string;
  power: DevicePropertyParam;
  target: boolean;
  previous: boolean | undefined;
  attempts: number;
  generation: number;
  lastActual: boolean | undefined;
  sendError: string;
  timer: number;
}

interface HomeAirerPlan {
  motorSiid: number;
  motorPiid: number;
  statusSiid: number;
  statusPiid: number;
  upValue: Object | undefined;
  downValue: Object | undefined;
  stopValue: Object | undefined;
  statusOptions: string[];
  statusOptionValues: Object[];
}

interface SmartTemplate {
  key: string;
  title: string;
  subtitle: string;
  tag: string;
  iconKey: string;
}

@Entry
@Component
struct HomePage {
  @StorageLink('cardsFromTop') cardsFromTop: boolean = true;
  @StorageLink('homeSmoothSwitch') homeSmoothSwitch: boolean = false;
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;
  @StorageLink('smartHoldingEnabled') smartHoldingEnabled: boolean = true;
  @StorageProp('holdingHandSide') holdingHandSide: string = 'right';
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

  private textPrimaryColor(): ResourceColor {
    return HwColor.textPrimary;
  }

  private textSecondaryColor(): ResourceColor {
    return HwColor.textSecondary;
  }
  @Provide('pageInfos') pageInfos: NavPathStack = new NavPathStack();
  private tabsController: HdsTabsController = new HdsTabsController();
  private homeScroller: Scroller = new Scroller();
  /** 首页卡片手动顺序与置顶（本地持久化，key 同卡片 card.key） */
  @State homeCardOrder: string[] = [];
  @State homePinnedCardKeys: string[] = [];
  @State cardSortMode: boolean = false;
  @State draggingCardKey: string = '';
  private mineScroller: Scroller = new Scroller();
  private smartScroller: Scroller = new Scroller();
  private alertScroller: Scroller = new Scroller();
  private familyDevices: XiaomiDevice[] = [];
  private allVisibleDevices: XiaomiDevice[] = [];
  private infoFetching: boolean = false;
  @StorageLink('selectedHomeId') selectedHomeId: string = '';
  @StorageLink('selectedHomeName') selectedHomeName: string = '';
  @StorageProp('deviceVisibilityVersion') @Watch('onVisibilityChanged') deviceVisibilityVersion: number = 0;
  @StorageLink('homeSelectionVersion') @Watch('onHomeSelectionChanged') homeSelectionVersion: number = 0;
  @State homes: XiaomiHome[] = [];
  @State devices: XiaomiDevice[] = [];
  @State loading: boolean = true;
  @State statusMessage: string = '';
  @State errorMessage: string = '';
  @State dataState: DataSourceState = DataSourceState.ONLINE;
  @State activeTab: number = 0;
  @State accountUserId: string = '';
  @State accountNickname: string = '';
  @State accountAvatarUrl: string = '';
  @State accountDeviceCount: number = 0;
  @State consumableLowCount: number = 0;
  private lastConsumableBadgeAt: number = 0;
  private consumableBadgeHomeId: string = '';
  @State homeMemberCount: number = 0;
  private homeMembersHomeId: string = '';
  private homeMembersLoading: boolean = false;
  @StorageLink('hideOfflineDevices') @Watch('onHideOfflineDevicesChanged') hideOfflineDevices: boolean = false;
  @StorageLink('dualColumnMode') dualColumnMode: boolean = false;
  @StorageLink('autoMultiColumn') autoMultiColumn: boolean = false;
  @StorageProp('is2in1') is2in1: boolean = false;
  @StorageProp('isWearable') isWearable: boolean = false;
  @StorageProp('currentWidthBreakpoint') @Watch('onBreakpointChange')
  widthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;
  @StorageProp('screenWidthVp') screenWidthVp: number = 0;
  @StorageLink('pcLayoutEnabled') @Watch('onBreakpointChange') pcLayoutEnabled: boolean = false;
  @State isWideScreen: boolean = false;
  @State sideBarWidth: number = SIDE_BAR_WIDTH_DEFAULT;
  @State dragHovered: boolean = false;
  private dragStartWidth: number = SIDE_BAR_WIDTH_DEFAULT;
  @StorageLink('temperatureFahrenheit') @Watch('onTemperatureUnitChanged') temperatureFahrenheit: boolean = false;
  // 概览卡片显示开关（设置页控制）
  @StorageLink('showOverviewCards') showOverviewCards: boolean = true;
  @StorageProp('navigationBarHeight') navigationBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageLink('infoExcludedDevices') infoExcludedDevices: string[] = [];
  @StorageLink('backgroundImage') wallpaperImage: string = '';
  @StorageLink('wallpaperPreset') wallpaperPreset: string = '';
  @StorageLink('infoShowMoreContent') infoShowMoreContent: boolean = true;
  @StorageLink('sortDevicesByRoom') @Watch('onSortDevicesByRoomChanged') sortDevicesByRoom: boolean = false;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageLink('defaultHomeTab') defaultHomeTab: string = 'home';
  @StorageLink('infoRefreshInterval') @Watch('onInfoRefreshIntervalChanged') infoRefreshInterval: string = '30';
  @State localRooms: UserRoom[] = [];
  @State selectedRoomKey: string = ROOM_ALL_KEY;
  @State roomChips: RoomChip[] = [];
  // 快捷开关：did → 电源开关状态；未知的显示灰灯
  @State quickPowerStates: Record<string, boolean> = {};
  // 电源属性装载版本号：Map 本身不是状态，属性更新后靠它触发卡片重渲染
  @State quickPowerVersion: number = 0;
  private quickPowerProps: Map<string, AlertPropertyInfo> = new Map();
  @State quickPending: string[] = [];
  @State routerReadings: Record<string, RouterStatus> = {};
  private confirmedPower: Set<string> = new Set();
  private quickReadVersion: Map<string, number> = new Map();
  private unsubscribePower?: () => void;
  // 房间排序：长按拖动中（跟手偏移 + 交换动画）
  @State draggingRoomKey: string = '';
  @State roomDragDx: number = 0;
  private roomDragConsumed: number = 0;
  private roomChipWidths: Map<string, number> = new Map();
  @StorageProp('homeWallpapers') homeWallpapers: Record<string, string> = {};
  @StorageProp('homeLayout') @Watch('onLayoutChanged') homeLayout: string = 'classic';
  @StorageProp('tankLargeCard') @Watch('updateFilteredDevices') tankLargeCard: boolean = false;
  @State sections: HomeSections = homeSections([], false, false);
  @State offlineExpanded: boolean = false;
  @State offlineOnly: boolean = false;
  private sceneFilterTop: number = 0;
  @State sceneFilterOffset: number = 0;
  @StorageProp('homeSwitchVersion') @Watch('onHomeSwitchChanged') homeSwitchVersion: number = 0;
  private splitChannels: Map<string, SwitchChannel[]> = new Map();
  private refreshKeysPending: boolean = false;
  @State searchKeyword: string = '';
  @State showHomeSearch: boolean = false;
  @State failedIconDids: string[] = [];
  @State deviceIconUrls: Record<string, string> = {};
  @State deviceIconVersion: number = 0;
  @State favoriteDevices: string[] = [];
  /** 详情页「设为首页常用设备」切换后由 DeviceOverrideStore 自增，首页即使被 NavDestination 盖住也能即时重排 */
  @StorageProp('favoriteVersion') @Watch('onFavoriteVersionChanged') favoriteVersion: number = 0;
  @State nameOverrides: Record<string, string> = {};
  @State roomOverrides: Record<string, string> = {};
  @State deviceSortMode: string = 'smart';
  @State showRenameSheet: boolean = false;
  @State sheetScrollBodyHeight: number = 200;
  @StorageProp('deviceNameVersion') @Watch('onDeviceNamesChanged') deviceNameVersion: number = 0;
  @State renameChannel: boolean = false;
  @State renameKey: string = '';
  @State renameValue: string = '';
  @State renameRoomValue: string = '';
  @State renameRoomOptions: string[] = [];
  private pendingDeviceDid: string = '';
  private infoRefreshTimer: number = -1;
  private lastInfoRefreshAt: number = 0;
  @State infoLoading: boolean = false;
  @State infoError: string = '';
  @State temperatureRangeText: string = '--';
  @State humidityRangeText: string = '--';
  @State pm25RangeText: string = '--';
  @State temperatureMoreText: string = '';
  @State humidityMoreText: string = '';
  @State pm25MoreText: string = '';
  @State onDeviceCount: number = 0;
  @State infoDeviceCount: number = 0;
  @State temperatureDevices: InfoDeviceEntry[] = [];
  @State humidityDevices: InfoDeviceEntry[] = [];
  @State pm25Devices: InfoDeviceEntry[] = [];
  @State onDevices: InfoDeviceEntry[] = [];
  @State showTemperatureSheet: boolean = false;
  @State showHumiditySheet: boolean = false;
  @State showPm25Sheet: boolean = false;
  @State showOnSheet: boolean = false;
  @State showExcludeSheet: boolean = false;
  @State showHomeSheet: boolean = false;
  @State homeSheetKind: string = 'family';
  @State homeRefreshing: boolean = false;
  @State smartRefreshing: boolean = false;
  @State alertRefreshing: boolean = false;
  @State homeRefreshText: string = '下拉刷新';
  @State smartRefreshText: string = '下拉刷新';
  @State alertRefreshText: string = '下拉刷新';
  @State scenes: XiaomiScene[] = [];
  @State localScenes: LocalScene[] = [];
  @State scenesLoading: boolean = false;
  @State scenesError: string = '';
  @State sceneToggleBusyId: string = '';
  @State sceneCategory: string = 'auto';
  /** 智能页分段：探索（官方模板灵感）/ 我的智能（场景与自动化） */
  @State smartSegment: string = 'explore';
  @State lightsOffing: boolean = false;
  @State alerts: AlertItem[] = [];
  @State alertsLoading: boolean = false;
  @State cloudMessages: MijiaMessageItem[] = [];
  @State cloudMessageLoading: boolean = false;
  @State cloudMessageError: string = '';
  @State unreadMessageIds: string[] = [];
  /** 消息中心筛选：all=全部，device=设备消息，system=系统消息，unread=未读 */
  @State messageFilter: string = 'all';
  @State skeletonPlaceholders: number[] = [0, 1, 2, 3, 4, 5];
  @State overviewSkeletonPlaceholders: number[] = [0, 1, 2, 3];
  // 通知点击直达：EntryAbility 解析 want 后写入，首页消费后清空
  @StorageProp('pendingDeviceDetailDid') @Watch('onPendingDeviceDidChanged') pendingDeviceDetailDid: string = '';
  @StorageProp('pendingHomeTab') @Watch('onPendingHomeTabChanged') pendingHomeTab: number = -1;
  @StorageProp('pendingActionToast') @Watch('onPendingActionToastChanged') pendingActionToast: string = '';
  private homeSwitchInFlight: boolean = false;
  private loadDataSeq: number = 0;
  private timerTickerId: number = -1;
  private lastQuickRefreshAt: number = 0;
  private quickRefreshInFlight: boolean = false;
  private lastSwitchModeRefreshAt: number = 0;
  private lastSpecLoadAt: number = 0;
  private switchPlans: Map<string, WirelessSwitchPlan[]> = new Map();
  private switchModeValues: Map<string, Object> = new Map();
  private homePendingWrites: Map<string, HomeSwitchPendingState> = new Map();
  private airerPlans: Map<string, HomeAirerPlan> = new Map();
  private airerPlanFailed: Set<string> = new Set();
  @State airerStatusMap: Record<string, string> = {};
  @State airerBusyDids: string[] = [];
  private homeStateTimer: number = -1;
  private homePageVisible: boolean = false;
  @State quickModeVersion: number = 0;
  /** 单手布局在进入页面时锁定一次，避免智感握姿传感器抖动导致首页卡片按钮/贴图左右闪烁 */
  @State homeLeftHandMode: boolean = false;

  aboutToAppear(): void {
    this.homePageVisible = true;
    this.homeLeftHandMode = this.smartHoldingEnabled && this.holdingHandSide === 'left';
    const initialPendingTab = AppStorage.get<number>('pendingHomeTab');
    if (initialPendingTab === undefined || initialPendingTab < 0) {
      this.activeTab = this.resolveDefaultHomeTab();
    }
    FeedbackLogService.setCurrentPage('首页');
    this.onBreakpointChange();
    this.localRooms = RoomStore.loadRooms();
    this.loadDeviceOverrides();
    this.loadHomeCardPreferences();
    // 快捷开关：恢复上次的电源属性与状态，按钮冷启动立即可见
    this.loadPersistedQuickPower();
    this.unsubscribePower = xiaomiDataService.getEventBus().subscribe('property_changed', (event: DeviceEvent) => {
      const prop = event.payload as DevicePropertyResult;
      const key = this.reportKey(prop);
      if (key !== undefined) {
        this.updateQuickState(key, switchState(prop.value), event.did);
        this.persistQuickPowerStates();
        try {
          WidgetSyncService.refreshAllWidgets(this.getUIContext().getHostContext() as common.UIAbilityContext);
        } catch (_err) {
        }
      }
    });
    this.loadData(true).then(() => {
      if (!this.isWearable && this.allVisibleDevices.length) {
        this.refreshInfoOnEnter();
      }
    });
    this.loadAccount();
    if (!this.isWearable) {
      this.startInfoRefreshTimer();
      this.startHomeSilentRefreshTimer();
    }
    this.checkDueTimers();
    this.checkConditionTriggers();
    this.startTimerTicker();
    // 冷启动经通知或快捷方式点入：等待首页与导航栈就绪后消费待处理跳转与提示
    const pendingDid = AppStorage.get<string>('pendingDeviceDetailDid');
    const pendingTab = AppStorage.get<number>('pendingHomeTab');
    const pendingToast = AppStorage.get<string>('pendingActionToast');
    if ((pendingDid !== undefined && pendingDid.length > 0) ||
      (pendingTab !== undefined && pendingTab >= 0) ||
      (pendingToast !== undefined && pendingToast.length > 0)) {
      setTimeout((): void => {
        this.consumePendingHomeTab();
        this.consumePendingDeviceDetail();
        this.consumePendingActionToast();
      }, 600);
    }
  }

  aboutToDisappear(): void {
    this.homePageVisible = false;
    this.unsubscribePower?.();
    this.stopInfoRefreshTimer();
    this.stopHomeSilentRefreshTimer();
    this.clearHomePendingWrites();
    this.stopTimerTicker();
  }

  onPageShow(): void {
    this.homePageVisible = true;
    this.homeLeftHandMode = this.smartHoldingEnabled && this.holdingHandSide === 'left';
    if (this.activeTab === 0) {
      this.startHomeSilentRefreshTimer();
    }
    this.localRooms = RoomStore.loadRooms();
    this.loadDeviceOverrides();
    this.rebuildRoomChips();
    this.applyDeviceVisibility();
    // 从详情页返回时同步本地智能、补检到期定时，并按节流刷新快捷开关状态
    this.loadLocalScenes();
    this.checkDueTimers();
    this.checkConditionTriggers();
    this.loadQuickSwitchStates(false);
  }

  onPageHide(): void {
    this.homePageVisible = false;
    this.stopHomeSilentRefreshTimer();
  }

  /** 同步本地设备覆盖数据（改名 / 收藏 / 排序模式），详情页修改后返回时刷新 */
  private loadDeviceOverrides(): void {
    this.favoriteDevices = DeviceOverrideStore.loadFavorites();
    this.nameOverrides = DeviceOverrideStore.loadNameOverrides();
    this.roomOverrides = DeviceOverrideStore.loadRoomOverrides();
    const storedMode = AppSettingsStore.getString('deviceSortMode', '');
    if (storedMode === 'smart' || storedMode === 'name' || storedMode === 'room') {
      this.deviceSortMode = storedMode;
    } else {
      this.deviceSortMode = this.sortDevicesByRoom ? 'room' : 'smart';
    }
  }

  /** 收藏变化（详情页「设为首页常用设备」/ 卡片长按收藏）→ 重新加载收藏并重排列表 */
  onFavoriteVersionChanged(): void {
    this.favoriteDevices = DeviceOverrideStore.loadFavorites();
    this.applyDeviceVisibility();
  }

  /** 设置页「按房间排序」开关变化时同步排序模式 */
  onSortDevicesByRoomChanged(): void {
    const nextMode = this.sortDevicesByRoom ? 'room'
      : (this.deviceSortMode === 'room' ? 'smart' : this.deviceSortMode);
    if (nextMode !== this.deviceSortMode) {
      this.deviceSortMode = nextMode;
      AppSettingsStore.setString('deviceSortMode', nextMode);
    }
  }

  onHideOfflineDevicesChanged(): void {
    this.applyDeviceVisibility();
  }

  private applyDeviceVisibility(): void {
    let visible = this.allVisibleDevices;
    if (this.hideOfflineDevices) {
      visible = visible.filter((device: XiaomiDevice) => device.online);
    }
    this.devices = this.sortVisibleDevices(visible);
    this.updateFilteredDevices();
  }

  async loadData(forceRefresh: boolean, silent: boolean = false): Promise<void> {
    const seq = ++this.loadDataSeq;
    if (!silent && seq === this.loadDataSeq) {
      this.loading = true;
    }
    this.errorMessage = '';
    this.statusMessage = '';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const snapshot = await xiaomiDataService.getHomeSnapshot(context, forceRefresh);
      if (seq !== this.loadDataSeq) {
        return;
      }
      const homes = JSON.parse(snapshot.homesJson) as XiaomiHome[];
      const deviceMap = JSON.parse(snapshot.devicesJson) as Record<string, XiaomiDevice>;
      this.dataState = snapshot.state;
      this.homes = homes;
      if (this.selectedHomeId.length === 0 && homes.length > 0) {
        this.selectedHomeId = homes[0].homeId;
        this.selectedHomeName = homes[0].name;
        AppSettingsStore.setString('selectedHomeId', homes[0].homeId);
        AppSettingsStore.setString('selectedHomeName', homes[0].name);
      }
      const allDevices: XiaomiDevice[] = [];
      const dids = Object.keys(deviceMap);
      for (let i = 0; i < dids.length; i++) {
        allDevices.push(deviceMap[dids[i]]);
      }
      this.accountDeviceCount = allDevices.length;
      let visibleDevices: XiaomiDevice[] = [];
      if (this.selectedHomeId.length === 0) {
        visibleDevices = [];
      } else if (this.selectedHomeId === ALL_HOMES_ID) {
        visibleDevices = allDevices;
      } else {
        visibleDevices = allDevices.filter((device: XiaomiDevice) => device.homeId === this.selectedHomeId);
      }
      this.familyDevices = visibleDevices;
      this.rebuildVisibleDevices();
      void this.loadConsumableBadge(forceRefresh);
      void this.loadHomeMembers();
      if (this.scenes.length === 0 && !this.scenesLoading) {
        this.loadScenes(false);
      }
    } catch (err) {
      if (seq !== this.loadDataSeq) {
        return;
      }
      this.errorMessage = userMessage(err as Error, '加载家庭数据失败');
      if (err instanceof XiaomiAuthError && await xiaomiDataService.sessionExpired() && seq === this.loadDataSeq) {
        await this.confirmLogout();
        return;
      }
      Logger.error('load home data failed, %{public}s', this.errorMessage);
    } finally {
      if (!silent && seq === this.loadDataSeq) {
        this.loading = false;
      }
    }
  }

  async loadAccount(): Promise<void> {
    try {
      const auth = await xiaomiDataService.getMijiaAuth();
      if (auth !== null && auth.userId.length > 0) {
        this.accountUserId = auth.userId;
      }
      const profile = await xiaomiDataService.getUserProfile();
      if (profile !== null) {
        if (profile.uid.length > 0) {
          this.accountUserId = profile.uid;
        }
        if (profile.nickname.length > 0) {
          this.accountNickname = profile.nickname;
        }
        if (profile.avatarUrl.length > 0) {
          this.accountAvatarUrl = profile.avatarUrl;
        }
      }
    } catch (err) {
      Logger.warn('load account profile failed, %{public}s', String(err));
    }
  }

  /** 我的页「耗材中心」入口的「不足（N）」角标：取当前家庭耗材中余量低于 30% 的项数 */
  private async loadConsumableBadge(force: boolean = false): Promise<void> {
    const now = Date.now();
    const homeId = this.selectedHomeId;
    if (!force && homeId === this.consumableBadgeHomeId && now - this.lastConsumableBadgeAt < 120000) {
      return;
    }
    this.lastConsumableBadgeAt = now;
    if (homeId.length === 0) {
      this.consumableLowCount = 0;
      return;
    }
    this.consumableBadgeHomeId = homeId;
    try {
      const items = await xiaomiDataService.getConsumableItems(homeId);
      if (homeId !== this.selectedHomeId) {
        return;
      }
      let low = 0;
      for (let i = 0; i < items.length; i++) {
        for (let j = 0; j < items[i].details.length; j++) {
          const detail = items[i].details[j];
          if (detail.state >= 2 ||
            (detail.percent >= 0 && detail.inadequatePercent > 0 && detail.percent <= detail.inadequatePercent)) {
            low++;
          }
        }
      }
      this.consumableLowCount = low;
    } catch (err) {
      this.lastConsumableBadgeAt = 0;
      Logger.warn('load consumable badge failed, %{public}s', err instanceof Error ? err.message : String(err));
    }
  }

  /** 我的页家庭卡片取数：优先当前选中家庭；选中「全部设备」时取第一个家庭。 */
  private familyHome(): XiaomiHome | null {
    const current = this.currentHome();
    if (current !== null) {
      return current;
    }
    return this.homes.length > 0 ? this.homes[0] : null;
  }

  private familyHomeName(): string {
    const home = this.familyHome();
    if (home !== null && home.name.length > 0) {
      return home.name;
    }
    return this.selectedHomeName.length > 0 ? this.selectedHomeName : '我的家庭';
  }

  private memberAvatarSlots(): number[] {
    const slots: number[] = [];
    const count = Math.min(Math.max(this.homeMemberCount, 0), 4);
    for (let i = 0; i < count; i++) {
      slots.push(i);
    }
    return slots;
  }

  /** 家庭卡片成员数：官方 /v2/homeroom/member_list（body: home_owner / home_id）。 */
  private async loadHomeMembers(): Promise<void> {
    const home = this.familyHome();
    if (home === null || home.homeId.length === 0) {
      this.homeMemberCount = 0;
      this.homeMembersHomeId = '';
      return;
    }
    if (this.homeMembersLoading || this.homeMembersHomeId === home.homeId) {
      return;
    }
    this.homeMembersLoading = true;
    if (this.homeMembersHomeId !== home.homeId) {
      this.homeMemberCount = 0;
    }
    try {
      const members = await xiaomiDataService.getHomeMembers(home.homeId, home.uid);
      const nowHome = this.familyHome();
      if (nowHome === null || nowHome.homeId !== home.homeId) {
        return;
      }
      this.homeMemberCount = members.length;
      this.homeMembersHomeId = home.homeId;
    } catch (err) {
      Logger.warn('load home members failed, %{public}s', err instanceof Error ? err.message : String(err));
    } finally {
      this.homeMembersLoading = false;
    }
  }

  async loadScenes(force: boolean = false): Promise<void> {
    if (this.scenesLoading) {
      return;
    }
    this.scenesLoading = true;
    this.scenesError = '';
    this.loadLocalScenes();
    try {
      const list: XiaomiScene[] = [];
      // 只加载用户当前选择家庭的自动化（含共享家庭场景）
      const targetHomes: XiaomiHome[] = [];
      if (this.selectedHomeId === ALL_HOMES_ID) {
        for (let i = 0; i < this.homes.length; i++) {
          targetHomes.push(this.homes[i]);
        }
      } else {
        const home = this.currentHome();
        if (home !== null) {
          targetHomes.push(home);
        }
      }
      if (targetHomes.length === 0 && this.selectedHomeId.length > 0 &&
        this.selectedHomeId !== ALL_HOMES_ID) {
        const snapshot = await xiaomiDataService.getHomeSnapshot(this.getUIContext().getHostContext() as common.UIAbilityContext,
          false);
        const homeList = JSON.parse(snapshot.homesJson) as XiaomiHome[];
        for (let i = 0; i < homeList.length; i++) {
          if (homeList[i].homeId === this.selectedHomeId) {
            targetHomes.push(homeList[i]);
            break;
          }
        }
      }
      const seenSceneIds: string[] = [];
      for (let i = 0; i < targetHomes.length; i++) {
        const scenes = await xiaomiDataService.getScenes(targetHomes[i].homeId);
        for (let j = 0; j < scenes.length; j++) {
          if (seenSceneIds.indexOf(scenes[j].sceneId) < 0) {
            seenSceneIds.push(scenes[j].sceneId);
            list.push(scenes[j]);
          }
        }
      }
      this.scenes = list;
      WidgetSyncService.cacheManualScenes(this.getUIContext().getHostContext() as common.UIAbilityContext, list);
      FeedbackLogService.recordOperation('PAGE', `智能页自动化: ${list.length} 条`);
    } catch (err) {
      this.scenesError = userMessage(err as Error, '加载自动化失败');
      Logger.error('load scenes failed, %{public}s', this.scenesError);
    } finally {
      this.scenesLoading = false;
    }
  }

  private runSceneById(scene: XiaomiScene): void {
    this.getUIContext().showAlertDialog({
      title: scene.type === 'auto' ? '执行自动化' : '执行手动场景',
      message: `确定执行「${scene.name}」吗？`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '执行',
        fontColor: HwColor.primary,
        action: () => {
          this.execScene(scene);
        }
      }
    });
  }

  private async execScene(scene: XiaomiScene): Promise<void> {
    try {
      await xiaomiDataService.runScene(scene.sceneId, scene.homeId);
      this.getUIContext().getPromptAction().showToast({ message: `已执行「${scene.name}」` });
    } catch (err) {
      Logger.error('run scene failed, %{public}s',
        err instanceof Error ? err.message : String(err));
      this.getUIContext().getPromptAction().showToast({
        message: userMessage(err as Error, '执行自动化失败')
      });
    }
  }

  private sceneWithEnabled(scene: XiaomiScene, enabled: boolean): XiaomiScene {
    return {
      sceneId: scene.sceneId,
      name: scene.name,
      icon: scene.icon,
      isEnabled: enabled,
      homeId: scene.homeId,
      type: scene.type
    };
  }

  /** 官方智能页自动化卡片同款：卡内 Toggle 启停云端自动化（AppSceneService/SetSceneStatus） */
  private async toggleCloudScene(scene: XiaomiScene, enable: boolean): Promise<void> {
    if (this.sceneToggleBusyId.length > 0) {
      return;
    }
    const previous = scene.isEnabled;
    this.sceneToggleBusyId = scene.sceneId;
    this.scenes = this.scenes.map((item: XiaomiScene): XiaomiScene =>
      item.sceneId === scene.sceneId ? this.sceneWithEnabled(item, enable) : item);
    try {
      await xiaomiDataService.setSceneEnabled(scene.sceneId, scene.homeId, enable);
      FeedbackLogService.recordOperation('SCENE', `云端自动化 ${enable ? '启用' : '停用'}: ${scene.name}`);
      this.getUIContext().getPromptAction().showToast({ message: `已${enable ? '启用' : '停用'}「${scene.name}」` });
    } catch (err) {
      this.scenes = this.scenes.map((item: XiaomiScene): XiaomiScene =>
        item.sceneId === scene.sceneId ? this.sceneWithEnabled(item, previous) : item);
      Logger.error('set scene enabled failed, %{public}s',
        err instanceof Error ? err.message : String(err));
      this.getUIContext().getPromptAction().showToast({
        message: userMessage(err as Error, enable ? '启用自动化失败' : '停用自动化失败')
      });
    } finally {
      this.sceneToggleBusyId = '';
    }
  }

  loadLocalScenes(): void {
    this.localScenes = LocalSceneStore.load();
  }

  openSceneCreatePage(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/SceneCreatePage' });
  }

  private async execLocalScene(scene: LocalScene): Promise<void> {
    if (scene.actions.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '该智能没有可执行的动作' });
      return;
    }
    try {
      let failed = 0;
      for (let i = 0; i < scene.actions.length; i++) {
        const action = scene.actions[i];
        try {
          const device = this.allVisibleDevices.find((d: XiaomiDevice): boolean => d.did === action.did);
          const controller = await xiaomiDataService.getDeviceController(device);
          await controller.setProperty(action.did, action.siid, action.piid, action.value);
        } catch (err) {
          failed++;
          Logger.error('local scene action failed, %{public}s',
            err instanceof Error ? err.message : String(err));
        }
      }
      this.getUIContext().getPromptAction().showToast({
        message: failed === 0 ? `已执行「${scene.name}」` : `执行「${scene.name}」失败 ${failed} 项`
      });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({
        message: userMessage(err as Error, '执行智能失败')
      });
    }
  }

  private confirmDeleteLocalScene(scene: LocalScene): void {
    this.getUIContext().showAlertDialog({
      title: '删除智能',
      message: `确定删除「${scene.name}」吗？`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: HwColor.danger,
        action: () => {
          LocalSceneStore.delete(scene.sceneId);
          this.loadLocalScenes();
        }
      }
    });
  }

  private startTimerTicker(): void {
    this.stopTimerTicker();
    this.timerTickerId = setInterval(() => {
      this.checkDueTimers();
      this.checkConditionTriggers();
    }, 30000);
  }

  private stopTimerTicker(): void {
    if (this.timerTickerId >= 0) {
      clearInterval(this.timerTickerId);
      this.timerTickerId = -1;
    }
  }

  private todayKey(now: Date): string {
    const month = now.getMonth() + 1;
    const day = now.getDate();
    return `${now.getFullYear()}-${month < 10 ? '0' + month : month}-${day < 10 ? '0' + day : day}`;
  }

  /** 心跳检查本地智能定时：整分钟匹配 + 重复日掩码 + lastFireDay 防同日重复触发 */
  private checkDueTimers(): void {
    const now = new Date();
    const today = this.todayKey(now);
    const weekday = (now.getDay() + 6) % 7;
    const scenes = this.localScenes;
    for (let i = 0; i < scenes.length; i++) {
      const scene = scenes[i];
      if (scene.triggerMode === 'device' || scene.triggerMode === 'manual') {
        continue;
      }
      if (!scene.timerEnabled || scene.lastFireDay === today) {
        continue;
      }
      if (scene.timerDays.length === 7 && scene.timerDays.charAt(weekday) !== '1') {
        continue;
      }
      if (scene.timerHour !== now.getHours() || scene.timerMinute !== now.getMinutes()) {
        continue;
      }
      const fired: LocalScene = this.copyLocalScene(scene);
      fired.lastFireDay = today;
      LocalSceneStore.update(fired);
      this.localScenes = LocalSceneStore.load();
      this.execLocalScene(fired);
    }
  }

  /** 复制本地智能所有字段（含设备状态触发条件），避免更新时丢字段 */
  private copyLocalScene(scene: LocalScene): LocalScene {
    const copy: LocalScene = {
      sceneId: scene.sceneId,
      name: scene.name,
      actions: scene.actions,
      timerEnabled: scene.timerEnabled,
      timerHour: scene.timerHour,
      timerMinute: scene.timerMinute,
      timerDays: scene.timerDays,
      lastFireDay: scene.lastFireDay,
      triggerMode: scene.triggerMode,
      conditionDid: scene.conditionDid,
      conditionDeviceName: scene.conditionDeviceName,
      conditionSiid: scene.conditionSiid,
      conditionPiid: scene.conditionPiid,
      conditionLabel: scene.conditionLabel,
      conditionOp: scene.conditionOp,
      conditionValue: scene.conditionValue,
      conditionLastMet: scene.conditionLastMet
    };
    return copy;
  }

  private conditionChecking: boolean = false;

  /** 设备状态触发：每 30 秒读取监测属性，条件由不满足变为满足时执行一次（边沿触发） */
  private async checkConditionTriggers(): Promise<void> {
    if (this.conditionChecking) {
      return;
    }
    const scenes = this.localScenes;
    const pending: LocalScene[] = [];
    for (let i = 0; i < scenes.length; i++) {
      const s = scenes[i];
      if (s.triggerMode === 'device' && s.conditionDid !== undefined && s.conditionDid.length > 0 &&
        s.conditionSiid !== undefined && s.conditionPiid !== undefined && s.conditionValue !== undefined) {
        pending.push(s);
      }
    }
    if (pending.length === 0) {
      return;
    }
    this.conditionChecking = true;
    try {
      for (let i = 0; i < pending.length; i++) {
        const scene = pending[i];
        const did = scene.conditionDid as string;
        const device = this.allVisibleDevices.find((d: XiaomiDevice): boolean => d.did === did);
        if (device === undefined || !device.online) {
          continue;
        }
        try {
          const controller = await xiaomiDataService.getDeviceController(device);
          const params: DevicePropertyParam[] = [{
            did: did,
            siid: scene.conditionSiid as number,
            piid: scene.conditionPiid as number
          }];
          const results = await controller.getProperties(did, params);
          if (results.length === 0) {
            continue;
          }
          const raw = results[0].value;
          let current = 0;
          if (typeof raw === 'number') {
            current = raw as number;
          } else if (typeof raw === 'string') {
            current = Number.parseFloat(raw as string);
          } else {
            continue;
          }
          if (Number.isNaN(current)) {
            continue;
          }
          const threshold = scene.conditionValue as number;
          let met = false;
          if (scene.conditionOp === 'lt') {
            met = current < threshold;
          } else if (scene.conditionOp === 'eq') {
            met = Math.abs(current - threshold) < 0.001;
          } else {
            met = current > threshold;
          }
          const lastMet = scene.conditionLastMet === true;
          if (met !== lastMet) {
            const updated = this.copyLocalScene(scene);
            updated.conditionLastMet = met;
            LocalSceneStore.update(updated);
            this.localScenes = LocalSceneStore.load();
            if (met) {
              this.execLocalScene(updated);
            }
          }
        } catch (err) {
          Logger.error('condition trigger check failed, %{public}s',
            err instanceof Error ? err.message : String(err));
        }
      }
    } finally {
      this.conditionChecking = false;
    }
  }

  private sceneTimerText(scene: LocalScene): string {
    if (scene.triggerMode === 'device') {
      const opText = scene.conditionOp === 'lt' ? '低于' : (scene.conditionOp === 'eq' ? '等于' : '高于');
      const condText = scene.conditionValue === undefined ? '' : `${scene.conditionValue}`;
      return `本地智能 · 当${scene.conditionDeviceName !== undefined ? scene.conditionDeviceName : '设备'}${scene.conditionLabel !== undefined ? scene.conditionLabel : ''}${opText}${condText}时 · ${scene.actions.length} 个动作`;
    }
    if (scene.triggerMode === 'manual') {
      return `本地智能 · 手动执行 · ${scene.actions.length} 个动作`;
    }
    if (!scene.timerEnabled) {
      return `本地智能 · ${scene.actions.length} 个动作`;
    }
    const minute = scene.timerMinute;
    const timeText = `${scene.timerHour < 10 ? '0' + scene.timerHour : scene.timerHour}:${minute < 10 ? '0' + minute : minute}`;
    let daysText = '每天';
    if (scene.timerDays !== '1111111') {
      const names: string[] = ['一', '二', '三', '四', '五', '六', '日'];
      daysText = '周';
      for (let i = 0; i < 7; i++) {
        if (scene.timerDays.charAt(i) === '1') {
          daysText += names[i];
        }
      }
    }
    return `本地智能 · 定时 ${timeText} ${daysText} · ${scene.actions.length} 个动作`;
  }

  private sceneTypeLabel(scene: XiaomiScene): string {
    const typeText = scene.type === 'auto' ? '自动化' : '手动执行';
    return `${typeText} · ${scene.isEnabled ? '已启用' : '已停用'}`;
  }

  private scenesForCategory(category: string): XiaomiScene[] {
    const result: XiaomiScene[] = [];
    for (let i = 0; i < this.scenes.length; i++) {
      if (this.scenes[i].type === category) {
        result.push(this.scenes[i]);
      }
    }
    return result;
  }

  private categoryCount(key: string): number {
    return key === 'local' ? this.localScenes.length : this.scenesForCategory(key).length;
  }

  // 已选择拆分但规格尚未就绪时，保留详情入口，禁止退回第一路控制。
  private syncSplitSelection(): void {
    for (const device of this.allVisibleDevices) {
      const selected = AppSettingsStore.getStringArray(splitSetting(device.did), []);
      const previous = this.splitChannels.get(device.did);
      if (!selected.length && !previous) continue;
      if (previous && previous.length === selected.length && previous.every(item => selected.includes(item.id)) &&
        selected.length > 0) continue;
      for (const card of this.cardsFor(device)) this.confirmedPower.delete(card.key);
      if (selected.length) this.splitChannels.set(device.did, []);
      else this.splitChannels.delete(device.did);
    }
  }

  private onHomeSwitchChanged(): void {
    this.syncSplitSelection();
    this.updateFilteredDevices();
    this.loadQuickSwitchStates();
  }

  private cardsFor(device: XiaomiDevice): HomeCard[] {
    return homeCards(device, this.splitChannels.get(device.did));
  }

  private reportKey(item: DevicePropertyParam): string | undefined {
    return reportedKey(item, this.splitChannels.get(item.did), this.quickPowerProps.get(item.did));
  }

  private hasQuickSwitch(card: HomeCard): boolean {
    return card.device.online && !isRouterDevice(card.device) && switchTarget(card, this.quickPowerProps.get(card.device.did)) !== undefined;
  }

  private anyKeyOn(device: XiaomiDevice): boolean {
    return this.cardsFor(device).some(card => this.confirmedPower.has(card.key) && this.quickPowerStates[card.key] === true);
  }

  /** 恢复持久化的快捷开关属性与状态（冷启动按钮立即可见，颜色为上次已知状态） */
  private loadPersistedQuickPower(): void {
    try {
      const propsRaw = AppSettingsStore.getString('quick_power_props_v2', '');
      if (propsRaw.length > 0) {
        const props = JSON.parse(propsRaw) as Record<string, AlertPropertyInfo>;
        const dids = Object.keys(props);
        for (let i = 0; i < dids.length; i++) {
          this.quickPowerProps.set(dids[i], props[dids[i]]);
        }
      }
      const statesRaw = AppSettingsStore.getString('quick_power_states_v2', '');
      if (statesRaw.length > 0) {
        this.quickPowerStates = JSON.parse(statesRaw) as Record<string, boolean>;
      }
      this.quickPowerVersion++;
    } catch (err) {
      // 持久化数据损坏时忽略，等待重新加载
    }
  }

  private persistQuickPowerProps(): void {
    const payload: Record<string, AlertPropertyInfo> = {};
    this.quickPowerProps.forEach((value: AlertPropertyInfo, did: string) => {
      payload[did] = value;
    });
    try {
      AppSettingsStore.setString('quick_power_props_v2', JSON.stringify(payload));
    } catch (err) {
      Logger.warn('快捷开关属性缓存写入失败');
    }
  }

  private persistQuickPowerStates(): void {
    try {
      AppSettingsStore.setString('quick_power_states_v2', JSON.stringify(this.quickPowerStates));
    } catch (err) {
      Logger.warn('快捷开关状态缓存写入失败');
    }
  }

  /** 首页快捷开关：分批解析未知规格 + 合并批量读取在线设备电源状态 */
  async loadQuickSwitchStates(force: boolean = true, minIntervalMs: number = 3000,
    silent: boolean = false): Promise<void> {
    if (this.quickRefreshInFlight) {
      if (force) this.refreshKeysPending = true;
      return;
    }
    const now = Date.now();
    if (!force && this.lastQuickRefreshAt > 0 && now - this.lastQuickRefreshAt < minIntervalMs) {
      return;
    }
    this.quickRefreshInFlight = true;
    try {
      const onlineDevices: XiaomiDevice[] = [];
      const needSpec: XiaomiDevice[] = [];
      let airerSpecNeeded = false;
      for (let i = 0; i < this.allVisibleDevices.length; i++) {
        const device = this.allVisibleDevices[i];
        const needsChannels = this.splitChannels.get(device.did)?.length === 0;
        const needsPlan = device.online && !isRouterDevice(device) && !this.switchPlans.has(device.did) &&
          isSwitchCategoryDevice(device.urn, device.model, device.name);
        const needsAirerPlan = device.online && isAirer(device) && !this.airerPlans.has(device.did) &&
          !this.airerPlanFailed.has(device.did);
        if (needsAirerPlan) airerSpecNeeded = true;
        if (!device.online) {
          for (const card of this.cardsFor(device)) this.confirmedPower.delete(card.key);
        } else {
          onlineDevices.push(device);
        }
        if (needsChannels || needsPlan || needsAirerPlan ||
          (device.online && !this.quickPowerProps.has(device.did) && !isRouterDevice(device))) {
          needSpec.push(device);
        }
      }

      // 1) 分批解析尚未缓存电源属性的设备规格（最多 4 路并发）
      const allowSpecLoad = !silent || airerSpecNeeded || this.lastSpecLoadAt === 0 ||
        now - this.lastSpecLoadAt >= 15000;
      let specLoaded = false;
      if (needSpec.length > 0 && allowSpecLoad) {
        specLoaded = true;
        this.lastSpecLoadAt = Date.now();
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
        let propsAdded = false;
        const specBatchSize = 4;
        for (let start = 0; start < needSpec.length; start += specBatchSize) {
          const batch = needSpec.slice(start, start + specBatchSize);
          await Promise.all(batch.map(async (device: XiaomiDevice): Promise<void> => {
            try {
              const spec = await xiaomiDataService.getDeviceSpecForDeviceCached(device, context);
              const selected = AppSettingsStore.getStringArray(splitSetting(device.did), []);
              if (selected.length) {
                const channels = selectedChannels(spec, selected);
                this.splitChannels.set(device.did, channels);
              }
              const found = this.findPowerProperty(spec);
              // 无电源属性（传感器/网关/IR 虚拟设备等）标记为不可开关，不再重试
              const power: AlertPropertyInfo = found === null ? { siid: -1, piid: -1, used: false } : found;
              this.quickPowerProps.set(device.did, power);
              if (power.used) {
                propsAdded = true;
              }
              const plans = switchModePlans(spec);
              if (isSwitchCategoryDevice(device.urn, device.model, device.name) || plans.length > 0) {
                this.switchPlans.set(device.did, plans);
              }
              if (isAirer(device)) {
                const airerPlan = this.buildHomeAirerPlan(spec);
                if (airerPlan !== null) {
                  this.airerPlans.set(device.did, airerPlan);
                } else {
                  this.airerPlanFailed.add(device.did);
                }
              }
            } catch (_err) {
              // spec 加载失败，下次进入首页重试
            }
          }));
        }
        if (propsAdded) {
          this.quickPowerVersion++;
        }
        this.persistQuickPowerProps();
      }

      if (!silent || specLoaded) {
        this.updateFilteredDevices();
      }
      // 2) 收集所有具备电源开关的在线设备，合并批量读取
      const params: DevicePropertyParam[] = [];
      const deviceByDid = new Map<string, XiaomiDevice>();
      const readVersions = new Map<string, number>();
      for (let i = 0; i < onlineDevices.length; i++) {
        const device = onlineDevices[i];
        for (const card of this.cardsFor(device)) {
          const target = switchTarget(card, this.quickPowerProps.get(device.did));
          if (!target) continue;
          const version = (this.quickReadVersion.get(card.key) ?? 0) + 1;
          this.quickReadVersion.set(card.key, version);
          readVersions.set(card.key, version);
          deviceByDid.set(device.did, device);
          params.push(target);
        }
      }

      let quickStatesChanged = false;
      if (params.length > 0) {
        const updatedValues = new Map<string, boolean | undefined>();
        let batchUpdated = false;
        const controller = await xiaomiDataService.getDeviceController();
        const chunkSize = 20;
        for (let start = 0; start < params.length; start += chunkSize) {
          const chunk = params.slice(start, start + chunkSize);
          try {
            const results = await controller.getProperties(chunk[0].did, chunk);
            for (let j = 0; j < results.length; j++) {
              const item = results[j];
              const key = this.reportKey(item);
              if (!key || !readVersions.has(key) || this.quickReadVersion.get(key) !== readVersions.get(key) ||
                this.homePendingWrites.has(key)) continue;
              updatedValues.set(key, switchState(item.value));
              batchUpdated = true;
            }
          } catch (_err) {
            // 批量失败时仅回退当前批次单台读取
            await Promise.all(chunk.map(async (p: DevicePropertyParam): Promise<void> => {
              const dev = deviceByDid.get(p.did);
              const key = this.reportKey(p);
              if (dev && key && this.quickReadVersion.get(key) === readVersions.get(key)) {
                await this.refreshQuickSwitchState(dev, p, key);
              }
            }));
          }
        }
        if (batchUpdated) {
          const nextStates: Record<string, boolean> = {};
          for (const key of Object.keys(this.quickPowerStates)) {
            if (!updatedValues.has(key) || this.quickReadVersion.get(key) !== readVersions.get(key)) {
              nextStates[key] = this.quickPowerStates[key];
            }
          }
          updatedValues.forEach((val: boolean | undefined, key: string) => {
            if (this.quickReadVersion.get(key) !== readVersions.get(key)) return;
            this.confirmedPower.add(key);
            if (val !== undefined) nextStates[key] = val;
          });
          const previousStates = this.quickPowerStates;
          let changed = Object.keys(nextStates).length !== Object.keys(previousStates).length;
          if (!changed) {
            const keys = Object.keys(nextStates);
            for (let i = 0; i < keys.length; i++) {
              if (previousStates[keys[i]] !== nextStates[keys[i]]) {
                changed = true;
                break;
              }
            }
          }
          quickStatesChanged = changed;
          if (changed) {
            this.quickPowerStates = nextStates;
            if (this.selectedRoomKey === ROOM_ACTIVE_KEY) {
              this.updateFilteredDevices();
            }
            this.syncOnDevicesFromQuickStates();
          }
        }
      }
      await this.refreshSwitchModes(onlineDevices, force || !silent);
      await this.refreshHomeAirerStatuses(onlineDevices);
      this.lastQuickRefreshAt = Date.now();
      if (!silent || quickStatesChanged) {
        this.persistQuickPowerStates();
      }
      if (params.length > 0 && (!silent || quickStatesChanged)) {
        try {
          WidgetSyncService.refreshAllWidgets(this.getUIContext().getHostContext() as common.UIAbilityContext);
        } catch (_err) {
        }
      }
    } finally {
      this.quickRefreshInFlight = false;
      if (this.refreshKeysPending) {
        this.refreshKeysPending = false;
        this.loadQuickSwitchStates();
      }
    }
  }

  /** 读取开关当前的工作模式；无线模式只在用户操作时按需读取，避免每秒增加请求。 */
  private async refreshSwitchModes(devices: XiaomiDevice[], force: boolean): Promise<void> {
    const now = Date.now();
    if (!force && this.lastSwitchModeRefreshAt > 0 && now - this.lastSwitchModeRefreshAt < 5000) {
      return;
    }
    const params: DevicePropertyParam[] = [];
    const keys = new Set<string>();
    for (let i = 0; i < devices.length; i++) {
      const device = devices[i];
      const plans = this.switchPlans.get(device.did);
      if (plans === undefined) continue;
      for (let j = 0; j < plans.length; j++) {
        const plan = plans[j];
        const key = switchModeCacheKey(device.did, plan.modeSiid, plan.modePiid);
        if (keys.has(key)) continue;
        keys.add(key);
        params.push({ did: device.did, siid: plan.modeSiid, piid: plan.modePiid });
      }
    }
    if (params.length === 0) {
      this.lastSwitchModeRefreshAt = Date.now();
      return;
    }
    let changed = false;
    try {
      const controller = await xiaomiDataService.getDeviceController();
      const chunkSize = 20;
      for (let start = 0; start < params.length; start += chunkSize) {
        const chunk = params.slice(start, start + chunkSize);
        try {
          const results = await controller.getProperties(chunk[0].did, chunk);
          for (let i = 0; i < results.length; i++) {
            const result = results[i];
            const key = switchModeCacheKey(result.did, result.siid, result.piid);
            if (!keys.has(key)) continue;
            const previous = this.switchModeValues.get(key);
            if (previous === undefined || String(previous) !== String(result.value)) {
              changed = true;
            }
            if (result.value === undefined || result.value === null) {
              this.switchModeValues.delete(key);
            } else {
              this.switchModeValues.set(key, result.value);
            }
          }
        } catch (_err) {
          // 模式读取失败时保留上次结果，下次刷新重试
        }
      }
    } catch (_err) {
    }
    this.lastSwitchModeRefreshAt = Date.now();
    if (changed) {
      this.quickModeVersion++;
    }
  }

  private buildHomeAirerPlan(spec: MIoTSpecInstance): HomeAirerPlan | null {
    const names = resolveServiceDisplayNames(spec.services);
    const all: PropertyControlDescriptor[] = [];
    for (const service of spec.services) {
      const controls = buildServiceControls(service, names);
      for (const control of controls) all.push(control);
    }
    let motor: PropertyControlDescriptor | null = null;
    let motorScore = -1;
    for (const control of all) {
      if (!control.writable || control.type !== CapabilityControlType.SELECT || control.options.length === 0) continue;
      const label = control.label.toLowerCase();
      if (label.includes('状态') || label.includes('status')) continue;
      if (airerMotorValue(control, 'up') === undefined || airerMotorValue(control, 'down') === undefined) continue;
      let score = 0;
      if (label.includes('电机') || label.includes('motor')) score += 10;
      if (!control.readable) score += 2;
      if (score > motorScore) {
        motorScore = score;
        motor = control;
      }
    }
    if (motor === null) return null;
    let status: PropertyControlDescriptor | null = null;
    let statusScore = -1;
    for (const control of all) {
      if (!control.readable || control.options.length === 0) continue;
      let hasUp = false;
      let hasDown = false;
      for (const option of control.options) {
        const kind = airerMotionKindFromLabel(option);
        if (kind === 'up') hasUp = true;
        if (kind === 'down') hasDown = true;
      }
      if (!hasUp || !hasDown) continue;
      const label = control.label.toLowerCase();
      let score = 0;
      if (control.siid === motor.siid) score += 20;
      if (label.includes('工作状态') || label.includes('状态') || label.includes('status')) score += 8;
      if (score > statusScore) {
        statusScore = score;
        status = control;
      }
    }
    return {
      motorSiid: motor.siid,
      motorPiid: motor.piid,
      statusSiid: status === null ? -1 : status.siid,
      statusPiid: status === null ? -1 : status.piid,
      upValue: airerMotorValue(motor, 'up'),
      downValue: airerMotorValue(motor, 'down'),
      stopValue: airerMotorValue(motor, 'pause'),
      statusOptions: status === null ? [] : status.options.slice(),
      statusOptionValues: status === null ? [] : status.optionValues.slice()
    };
  }

  private async ensureHomeAirerPlan(device: XiaomiDevice): Promise<HomeAirerPlan | null> {
    const cached = this.airerPlans.get(device.did);
    if (cached !== undefined) return cached;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const spec = await xiaomiDataService.getDeviceSpecForDeviceCached(device, context);
      const plan = this.buildHomeAirerPlan(spec);
      if (plan !== null) {
        this.airerPlans.set(device.did, plan);
      } else {
        this.airerPlanFailed.add(device.did);
      }
      return plan;
    } catch (_err) {
      return null;
    }
  }

  private airerStatusKindForValue(plan: HomeAirerPlan, value: Object | undefined): string {
    if (value === undefined || value === null) return '';
    for (let i = 0; i < plan.statusOptionValues.length; i++) {
      if (String(plan.statusOptionValues[i]) === String(value)) {
        return airerMotionKindFromLabel(plan.statusOptions[i]);
      }
    }
    return '';
  }

  private setHomeAirerStatus(did: string, kind: string): void {
    if (this.airerStatusMap[did] === kind) return;
    const next: Record<string, string> = {};
    const keys = Object.keys(this.airerStatusMap);
    for (let i = 0; i < keys.length; i++) {
      next[keys[i]] = this.airerStatusMap[keys[i]];
    }
    next[did] = kind;
    this.airerStatusMap = next;
  }

  private async refreshHomeAirerStatuses(devices: XiaomiDevice[]): Promise<void> {
    const targets: XiaomiDevice[] = [];
    for (const device of devices) {
      const plan = this.airerPlans.get(device.did);
      if (plan === undefined || plan.statusSiid < 0) continue;
      if (!this.airerBusyDids.includes(device.did)) targets.push(device);
    }
    if (targets.length === 0) return;
    try {
      const controller = await xiaomiDataService.getDeviceController();
      for (const device of targets) {
        const plan = this.airerPlans.get(device.did);
        if (plan === undefined) continue;
        try {
          const params: DevicePropertyParam[] = [{
            did: device.did,
            siid: plan.statusSiid,
            piid: plan.statusPiid
          }];
          const results = await controller.getProperties(device.did, params);
          for (const result of results) {
            if (result.siid === plan.statusSiid && result.piid === plan.statusPiid) {
              const kind = this.airerStatusKindForValue(plan, result.value);
              if (kind.length > 0) {
                this.setHomeAirerStatus(device.did, kind);
              }
            }
          }
        } catch (_err) {
        }
      }
    } catch (_err) {
    }
  }

  private async controlHomeAirer(device: XiaomiDevice, kind: string): Promise<void> {
    if (!device.online || this.airerBusyDids.includes(device.did)) return;
    const plan = await this.ensureHomeAirerPlan(device);
    if (plan === null) {
      this.getUIContext().getPromptAction().showToast({ message: '晾衣架控制项尚未加载，请稍后重试' });
      return;
    }
    const value = kind === 'up' ? plan.upValue : (kind === 'down' ? plan.downValue : plan.stopValue);
    if (value === undefined) {
      this.getUIContext().getPromptAction().showToast({ message: '晾衣架不支持该方向操作' });
      return;
    }
    this.airerBusyDids = this.airerBusyDids.concat([device.did]);
    this.setHomeAirerStatus(device.did, kind);
    Haptic.soft();
    try {
      const controller = await xiaomiDataService.getDeviceController(device);
      await controller.setProperty(device.did, plan.motorSiid, plan.motorPiid, value);
      setTimeout((): void => {
        this.refreshHomeAirerStatuses([device]).catch((): void => {
        });
      }, 700);
      setTimeout((): void => {
        this.refreshHomeAirerStatuses([device]).catch((): void => {
        });
      }, 2000);
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({
        message: userMessage(err as Error, '晾衣架操作失败，请稍后重试')
      });
      this.refreshHomeAirerStatuses([device]).catch((): void => {
      });
    } finally {
      this.airerBusyDids = this.airerBusyDids.filter((did: string): boolean => did !== device.did);
    }
  }

  private wirelessPlanForCard(card: HomeCard): WirelessSwitchPlan | null {
    const power = switchTarget(card, this.quickPowerProps.get(card.device.did));
    if (!power) return null;
    const plans = this.switchPlans.get(card.device.did);
    if (plans === undefined) return null;
    return wirelessPlanForPower(plans, power.siid, power.piid);
  }

  private wirelessModeValue(did: string, plan: WirelessSwitchPlan): Object | undefined {
    return this.switchModeValues.get(switchModeCacheKey(did, plan.modeSiid, plan.modePiid));
  }

  private isWirelessCard(card: HomeCard): boolean {
    const plan = this.wirelessPlanForCard(card);
    if (plan === null || plan.actionAiid < 0) return false;
    return isWirelessModeValue(plan, this.wirelessModeValue(card.device.did, plan));
  }

  private async ensureSwitchModeValue(device: XiaomiDevice, plan: WirelessSwitchPlan): Promise<Object | undefined> {
    const key = switchModeCacheKey(device.did, plan.modeSiid, plan.modePiid);
    const cached = this.switchModeValues.get(key);
    if (cached !== undefined) return cached;
    try {
      const controller = await xiaomiDataService.getDeviceController(device);
      const value = await controller.getProperty(device.did, plan.modeSiid, plan.modePiid);
      if (value !== undefined) {
        this.switchModeValues.set(key, value);
        this.quickModeVersion++;
      }
      return value;
    } catch (_err) {
      return undefined;
    }
  }

  private updateQuickState(cardKey: string, value: boolean | undefined, deviceId: string,
    force: boolean = false): void {
    if (!force && this.homePendingWrites.has(cardKey)) return;
    this.confirmedPower.add(cardKey);
    this.quickReadVersion.set(cardKey, (this.quickReadVersion.get(cardKey) ?? 0) + 1);
    const next: Record<string, boolean> = {};
    for (const key of Object.keys(this.quickPowerStates)) {
      if (key !== cardKey) {
        next[key] = this.quickPowerStates[key];
      }
    }
    if (value !== undefined) {
      next[cardKey] = value;
    }
    this.quickPowerStates = next;
    if (this.selectedRoomKey === ROOM_ACTIVE_KEY) {
      this.updateFilteredDevices();
    }
    const device = this.allVisibleDevices.find(item => item.did === deviceId);
    if (device) this.syncOnDeviceEntry(deviceId, this.anyKeyOn(device));
  }

  private syncOnDeviceEntry(did: string, value: boolean | undefined): void {
    if (this.isDeviceExcluded(did)) {
      return;
    }
    const existingIdx = this.onDevices.findIndex((entry: InfoDeviceEntry): boolean => entry.did === did);
    if (value === true && existingIdx < 0) {
      const device = this.allVisibleDevices.find((d: XiaomiDevice): boolean => d.did === did);
      if (device !== undefined && device.online) {
        const next = this.onDevices.slice();
        next.push({
          did: device.did,
          name: device.name,
          roomName: device.roomName,
          valueText: '开启'
        });
        this.onDevices = next;
        this.onDeviceCount = next.length;
      }
    } else if (value === false && existingIdx >= 0) {
      const next = this.onDevices.filter((entry: InfoDeviceEntry): boolean => entry.did !== did);
      this.onDevices = next;
      this.onDeviceCount = next.length;
    }
  }

  private syncOnDevicesFromQuickStates(): void {
    if (this.infoDeviceCount === 0 && this.onDevices.length === 0) {
      return;
    }
    const next: InfoDeviceEntry[] = [];
    for (let i = 0; i < this.allVisibleDevices.length; i++) {
      const device = this.allVisibleDevices[i];
      if (!device.online || this.isDeviceExcluded(device.did)) {
        continue;
      }
      if (this.anyKeyOn(device)) {
        next.push({
          did: device.did,
          name: device.name,
          roomName: device.roomName,
          valueText: '开启'
        });
      }
    }
    this.onDevices = next;
    this.onDeviceCount = next.length;
  }

  async refreshQuickSwitchState(device: XiaomiDevice, power: DevicePropertyParam, key: string): Promise<void> {
    const did = device.did;
    const version = (this.quickReadVersion.get(key) ?? 0) + 1;
    this.quickReadVersion.set(key, version);
    let state: boolean | undefined = undefined;
    try {
      const controller = await xiaomiDataService.getDeviceController(device);
      state = switchState(await controller.getProperty(did, power.siid, power.piid));
    } catch (err) {
      Logger.warn('未能读取快捷开关状态');
    }
    if (this.quickReadVersion.get(key) === version && this.reportKey(power) === key) {
      this.updateQuickState(key, state, did);
    }
  }

  async toggleQuickSwitch(card: HomeCard): Promise<void> {
    const device = card.device;
    const cardKey = card.key;
    const did = device.did;
    const power = switchTarget(card, this.quickPowerProps.get(did));
    const current = this.quickPowerStates[cardKey];
    if (DeviceRemovalStore.isRemoved(did) || !device.online || !power || this.quickPending.includes(cardKey)) {
      return;
    }
    this.quickPending = this.quickPending.concat([cardKey]);
    Haptic.soft();
    try {
      const controller = await xiaomiDataService.getDeviceController(device);
      if (DeviceRemovalStore.isRemoved(did) || this.reportKey(power) !== cardKey) return;
      const plan = this.wirelessPlanForCard(card);
      if (plan !== null && plan.actionAiid >= 0) {
        const modeValue = await this.ensureSwitchModeValue(device, plan);
        if (isWirelessModeValue(plan, modeValue)) {
          await triggerWirelessClick(controller, did, plan);
          this.getUIContext().getPromptAction().showToast({ message: '已发送无线开关单击操作' });
          return;
        }
      }
      // 状态缺失时只刷新，避免误开设备。
      if (current === undefined || !this.confirmedPower.has(cardKey)) {
        await this.refreshQuickSwitchState(device, power, cardKey);
        this.getUIContext().getPromptAction().showToast({
          message: this.quickPowerStates[cardKey] === undefined ? '未读取到电源状态，请进入详情操作' : '状态已刷新，再点一次切换'
        });
        return;
      }
      const target = !current;
      this.updateQuickState(cardKey, target, did, true);
      let pending = this.homePendingWrites.get(cardKey);
      if (pending === undefined) {
        pending = {
          cardKey: cardKey,
          did: did,
          power: power,
          target: target,
          previous: current,
          attempts: 0,
          generation: 1,
          lastActual: undefined,
          sendError: '',
          timer: -1
        };
        this.homePendingWrites.set(cardKey, pending);
      } else {
        if (pending.timer >= 0) {
          clearTimeout(pending.timer);
          pending.timer = -1;
        }
        pending.power = power;
        pending.target = target;
        pending.attempts = 0;
        pending.generation++;
        pending.lastActual = undefined;
        pending.sendError = '';
      }
      try {
        await controller.setProperty(did, power.siid, power.piid, target);
      } catch (err) {
        pending.sendError = userMessage(err as Error, '发送失败');
        Logger.warn('home optimistic write failed: %{public}s', String(err));
      }
      if (this.homePendingWrites.get(cardKey) === pending) {
        this.scheduleHomePendingCheck(cardKey);
      }
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: userMessage(err as Error, '开关操作未确认，请核对设备状态') });
      await this.refreshQuickSwitchState(device, power, cardKey);
    } finally {
      this.quickPending = this.quickPending.filter((key: string): boolean => key !== cardKey);
    }
  }

  private scheduleHomePendingCheck(cardKey: string): void {
    const pending = this.homePendingWrites.get(cardKey);
    if (pending === undefined) return;
    if (pending.timer >= 0) {
      clearTimeout(pending.timer);
    }
    pending.timer = setTimeout(() => {
      pending.timer = -1;
      this.verifyHomePendingWrite(cardKey);
    }, 500);
  }

  private async verifyHomePendingWrite(cardKey: string): Promise<void> {
    const pending = this.homePendingWrites.get(cardKey);
    if (pending === undefined) return;
    const generation = pending.generation;
    pending.attempts++;
    let actual: boolean | undefined = undefined;
    try {
      const controller = await xiaomiDataService.getDeviceController();
      actual = switchState(await controller.getProperty(pending.did, pending.power.siid, pending.power.piid));
    } catch (err) {
      Logger.warn('home pending switch verify failed: %{public}s', String(err));
    }
    if (this.homePendingWrites.get(cardKey) !== pending || pending.generation !== generation) return;
    if (actual !== undefined) {
      pending.lastActual = actual;
    }
    if (actual === pending.target) {
      this.confirmHomePendingWrite(cardKey, pending, actual);
      return;
    }
    if (pending.attempts >= 5) {
      this.failHomePendingWrite(cardKey, pending);
      return;
    }
    pending.timer = setTimeout(() => {
      pending.timer = -1;
      this.verifyHomePendingWrite(cardKey);
    }, 500);
  }

  private confirmHomePendingWrite(cardKey: string, pending: HomeSwitchPendingState, actual: boolean): void {
    if (pending.timer >= 0) clearTimeout(pending.timer);
    if (this.homePendingWrites.get(cardKey) === pending) {
      this.homePendingWrites.delete(cardKey);
    }
    this.updateQuickState(cardKey, actual, pending.did);
    this.persistQuickPowerStates();
    try {
      WidgetSyncService.refreshAllWidgets(this.getUIContext().getHostContext() as common.UIAbilityContext);
    } catch (_err) {
    }
  }

  private failHomePendingWrite(cardKey: string, pending: HomeSwitchPendingState): void {
    if (pending.timer >= 0) clearTimeout(pending.timer);
    if (this.homePendingWrites.get(cardKey) === pending) {
      this.homePendingWrites.delete(cardKey);
    }
    const rollback = pending.lastActual !== undefined ? pending.lastActual : pending.previous;
    this.updateQuickState(cardKey, rollback, pending.did);
    this.persistQuickPowerStates();
    const message = pending.sendError.length > 0 ? `开关控制失败：${pending.sendError}` : '开关控制失败，已恢复原状态';
    Logger.warn('home pending switch write failed: %{public}s', message);
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private clearHomePendingWrites(): void {
    this.homePendingWrites.forEach((pending: HomeSwitchPendingState): void => {
      if (pending.timer >= 0) clearTimeout(pending.timer);
    });
    this.homePendingWrites.clear();
  }

  private findPowerProperty(spec: MIoTSpecInstance): AlertPropertyInfo | null {
    const power = findPrimaryPower(spec);
    return power === null || !power.readable ? null : { siid: power.siid, piid: power.piid, used: true };
  }

  private confirmLightsOff(): void {
    this.getUIContext().showAlertDialog({
      title: '一键关灯',
      message: '将关闭当前家庭所有在线灯光设备，确定继续吗？',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '关灯',
        fontColor: HwColor.primary,
        action: () => {
          this.turnOffAllLights();
        }
      }
    });
  }

  private async turnOffAllLights(): Promise<void> {
    if (this.lightsOffing) {
      return;
    }
    const lights: XiaomiDevice[] = [];
    for (let i = 0; i < this.allVisibleDevices.length; i++) {
      const device = this.allVisibleDevices[i];
      if (device.online && isLightDevice(device)) {
        lights.push(device);
      }
    }
    if (lights.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '没有找到在线的灯光设备' });
      return;
    }
    this.lightsOffing = true;
    let failed = 0;
    try {
      for (let i = 0; i < lights.length; i++) {
        const light = lights[i];
        try {
          const spec = await xiaomiDataService.getDeviceSpecForDeviceCached(light, this.getUIContext().getHostContext() as common.UIAbilityContext);
          const power = this.findPowerProperty(spec);
          if (power === null) {
            failed++;
            continue;
          }
          const controller = await xiaomiDataService.getDeviceController(light);
          if (DeviceRemovalStore.isRemoved(light.did)) {
            failed++;
            continue;
          }
          await controller.setProperty(light.did, power.siid, power.piid, false);
        } catch (err) {
          failed++;
          Logger.error('light off failed, %{public}s', err instanceof Error ? err.message : String(err));
        }
      }
      const offCount = lights.length - failed;
      this.getUIContext().getPromptAction().showToast({
        message: failed === 0 ? `已关闭 ${lights.length} 盏灯` : `已关闭 ${offCount} 盏灯，${failed} 盏失败`
      });
    } finally {
      this.lightsOffing = false;
    }
  }

  private findBatteryProperty(spec: MIoTSpecInstance): AlertPropertyInfo | null {
    for (let i = 0; i < spec.services.length; i++) {
      const service = spec.services[i];
      for (let j = 0; j < service.properties.length; j++) {
        const prop = service.properties[j];
        if (!prop.readable) {
          continue;
        }
        const format = prop.format.toLowerCase();
        if (format !== 'float' && format !== 'int') {
          continue;
        }
        const unitKey = prop.unit.trim().toLowerCase();
        if (unitKey !== 'percentage' && unitKey !== 'percent') {
          continue;
        }
        const text = `${prop.name} ${prop.description} ${prop.type} ${prop.unit}`.toLowerCase();
        if (!text.includes('battery') && !text.includes('电量') && !text.includes('剩余电量')) {
          continue;
        }
        if (text.includes('state') || text.includes('status') || text.includes('charging') ||
          text.includes('low') || text.includes('health')) {
          continue;
        }
        return { siid: service.iid, piid: prop.iid, used: false };
      }
    }
    return null;
  }

  private findFilterProperty(spec: MIoTSpecInstance): AlertPropertyInfo | null {
    for (let i = 0; i < spec.services.length; i++) {
      const service = spec.services[i];
      for (let j = 0; j < service.properties.length; j++) {
        const prop = service.properties[j];
        if (!prop.readable) {
          continue;
        }
        const format = prop.format.toLowerCase();
        if (format !== 'float' && format !== 'int') {
          continue;
        }
        const text = `${prop.name} ${prop.description} ${prop.type} ${prop.unit}`.toLowerCase();
        const isFilter = text.includes('filter') || text.includes('consumable') ||
          text.includes('replacement') || text.includes('maintenance') ||
          text.includes('尘盒') || text.includes('滤芯') || text.includes('耗材');
        if (!isFilter) {
          continue;
        }
        const unitKey = prop.unit.trim().toLowerCase();
        const isLifeMetric = text.includes('percent') || text.includes('remaining') ||
          text.includes('life') || text.includes('left') || text.includes('remain') ||
          unitKey === 'percentage' || unitKey === 'percent';
        if (!isLifeMetric) {
          continue;
        }
        const used = text.includes('used') || text.includes('consumption') ||
          text.includes('耗材') || text.includes('累计');
        return { siid: service.iid, piid: prop.iid, used: used };
      }
    }
    return null;
  }

  private async buildAlerts(): Promise<void> {
    if (this.alertsLoading) {
      return;
    }
    this.alertsLoading = true;
    try {
      // use all devices of current home (incl. offline) for alerts, ignore hide-offline setting
      let familyDevices = this.allVisibleDevices;
      if (familyDevices.length === 0 && !this.familyDevices.length) {
        await this.loadData(false);
        familyDevices = this.allVisibleDevices;
      }
      const items: AlertItem[] = [];
      const batteryTargets: InfoPropertyTarget[] = [];
      const filterTargets: InfoPropertyTarget[] = [];
      for (let i = 0; i < familyDevices.length; i++) {
        const device = familyDevices[i];
        if (!device.online) {
          items.push({
            did: device.did,
            deviceName: device.name,
            roomName: device.roomName,
            type: 'offline',
            title: '设备离线',
            detail: `${device.name} 当前离线，请检查电源与网络`,
            level: 'info'
          });
          continue;
        }
        let spec: MIoTSpecInstance;
        try {
          spec = await xiaomiDataService.getDeviceSpecForDeviceCached(device, this.getUIContext().getHostContext() as common.UIAbilityContext);
        } catch (err) {
          Logger.warn('load alert spec failed for %{public}s, %{public}s',
            device.did, err instanceof Error ? err.message : String(err));
          continue;
        }
        const batteryProp = this.findBatteryProperty(spec);
        if (batteryProp !== null) {
          batteryTargets.push({
            did: device.did,
            name: device.name,
            roomName: device.roomName,
            siid: batteryProp.siid,
            piid: batteryProp.piid,
            unit: 'percentage'
          });
        }
        const filterProp = this.findFilterProperty(spec);
        if (filterProp !== null) {
          filterTargets.push({
            did: device.did,
            name: device.name,
            roomName: device.roomName,
            siid: filterProp.siid,
            piid: filterProp.piid,
            unit: filterProp.used ? 'used' : 'remaining'
          });
        }
      }
      const alertFirstDid = batteryTargets.length > 0 ? batteryTargets[0].did
        : (filterTargets.length > 0 ? filterTargets[0].did : '');
      let alertFirstDevice: XiaomiDevice | undefined = undefined;
      if (alertFirstDid.length > 0) {
        for (let i = 0; i < this.allVisibleDevices.length; i++) {
          if (this.allVisibleDevices[i].did === alertFirstDid) {
            alertFirstDevice = this.allVisibleDevices[i];
            break;
          }
        }
      }
      const controller = await xiaomiDataService.getDeviceController(alertFirstDevice);
      if (batteryTargets.length > 0) {
        const values = await this.fetchAlertValues(controller, batteryTargets);
        for (let i = 0; i < batteryTargets.length; i++) {
          const target = batteryTargets[i];
          const value = Number(values.get(`${target.did}.${target.siid}.${target.piid}`));
          if (Number.isNaN(value) || value >= 20) {
            continue;
          }
          items.push({
            did: target.did,
            deviceName: target.name,
            roomName: target.roomName,
            type: 'battery',
            title: '电量不足',
            detail: `${target.name} 电量仅剩 ${Math.round(value)}%，请及时充电`,
            level: 'warn'
          });
        }
      }
      if (filterTargets.length > 0) {
        const values = await this.fetchAlertValues(controller, filterTargets);
        for (let i = 0; i < filterTargets.length; i++) {
          const target = filterTargets[i];
          const value = Number(values.get(`${target.did}.${target.siid}.${target.piid}`));
          if (Number.isNaN(value)) {
            continue;
          }
          const exhausted = target.unit === 'used' ? value >= 90 : value <= 10;
          if (!exhausted) {
            continue;
          }
          items.push({
            did: target.did,
            deviceName: target.name,
            roomName: target.roomName,
            type: 'consumable',
            title: '耗材不足',
            detail: `${target.name} 滤芯/耗材需关注，建议及时更换`,
            level: 'warn'
          });
        }
      }
      this.alerts = items;
      FeedbackLogService.recordOperation('PAGE', `信息页: ${items.length} 条提醒`);
    } catch (err) {
      Logger.error('build alerts failed, %{public}s',
        err instanceof Error ? err.message : String(err));
    } finally {
      this.alertsLoading = false;
    }
  }

  private async refreshCloudMessages(): Promise<void> {
    if (this.cloudMessageLoading || this.selectedHomeId.length === 0) {
      return;
    }
    this.cloudMessageLoading = true;
    this.cloudMessageError = '';
    const homeId = this.selectedHomeId;
    try {
      const items = await xiaomiDataService.getCloudMessageList(homeId);
      if (homeId !== this.selectedHomeId) {
        return;
      }
      this.cloudMessages = items;
      this.refreshUnreadMessages();
    } catch (err) {
      if (homeId !== this.selectedHomeId) {
        return;
      }
      this.cloudMessageError = userMessage(err as Error, '云端消息加载失败');
      Logger.warn('load cloud messages failed, %{public}s',
        err instanceof Error ? err.message : String(err));
    } finally {
      this.cloudMessageLoading = false;
      if (homeId !== this.selectedHomeId && this.activeTab === 2) {
        this.refreshCloudMessages();
      }
    }
  }

  /** 根据本地已读集合刷新未读消息列表 */
  private refreshUnreadMessages(): void {
    const readIds = MessageReadStore.loadReadIds();
    const unread: string[] = [];
    for (let i = 0; i < this.cloudMessages.length; i++) {
      if (readIds.indexOf(this.cloudMessages[i].messageId) < 0) {
        unread.push(this.cloudMessages[i].messageId);
      }
    }
    this.unreadMessageIds = unread;
  }

  private isMessageUnread(messageId: string): boolean {
    return this.unreadMessageIds.indexOf(messageId) >= 0;
  }

  private deviceMessageCount(): number {
    let count = 0;
    for (let i = 0; i < this.cloudMessages.length; i++) {
      if (this.cloudMessages[i].did.length > 0) {
        count++;
      }
    }
    return count;
  }

  private systemMessageCount(): number {
    let count = 0;
    for (let i = 0; i < this.cloudMessages.length; i++) {
      if (this.cloudMessages[i].did.length === 0) {
        count++;
      }
    }
    return count;
  }

  /** 按筛选条件过滤云端消息：全部 / 设备消息（带 did）/ 系统消息（无 did）/ 未读 */
  private filteredCloudMessages(): MijiaMessageItem[] {
    const result: MijiaMessageItem[] = [];
    for (let i = 0; i < this.cloudMessages.length; i++) {
      const msg = this.cloudMessages[i];
      if (this.messageFilter === 'device' && msg.did.length === 0) {
        continue;
      }
      if (this.messageFilter === 'system' && msg.did.length > 0) {
        continue;
      }
      if (this.messageFilter === 'unread' && !this.isMessageUnread(msg.messageId)) {
        continue;
      }
      result.push(msg);
    }
    return result;
  }

  /** 点击消息：标记已读，若消息关联设备则直达详情 */
  private markMessageRead(messageId: string): void {
    MessageReadStore.markRead(messageId);
    if (this.unreadMessageIds.indexOf(messageId) >= 0) {
      this.unreadMessageIds = this.unreadMessageIds.filter((id: string): boolean => id !== messageId);
    }
  }

  private markAllMessagesRead(): void {
    const ids: string[] = [];
    for (let i = 0; i < this.cloudMessages.length; i++) {
      ids.push(this.cloudMessages[i].messageId);
    }
    MessageReadStore.markAllRead(ids);
    this.unreadMessageIds = [];
  }

  /** 消费通知深链的待处理设备 did：跳转详情并清空标记 */
  private consumePendingDeviceDetail(): void {
    const did = this.pendingDeviceDetailDid;
    if (did === undefined || did.length === 0) {
      return;
    }
    AppStorage.setOrCreate('pendingDeviceDetailDid', '');
    if (DeviceRemovalStore.isRemoved(did)) return;
    this.pageInfos.pushPathByName('deviceDetail', new DeviceDetailRouteParam(did));
  }

  /** 热启动经通知点入时由 @Watch 触发 */
  onPendingDeviceDidChanged(): void {
    this.consumePendingDeviceDetail();
  }

  /** 消费快捷方式 / 快捷链接的待切标签页 */
  private consumePendingHomeTab(): void {
    const tab = this.pendingHomeTab;
    if (tab === undefined || tab < 0) {
      return;
    }
    AppStorage.setOrCreate('pendingHomeTab', -1);
    if (this.isWearable || tab > 3) {
      return;
    }
    try {
      this.pageInfos.clear();
      this.tabsController.changeIndex(tab);
    } catch (_err) {
    }
    this.onTabSelected(tab);
  }

  onPendingHomeTabChanged(): void {
    this.consumePendingHomeTab();
  }

  /** 消费冷启动快捷指令结果提示 */
  private consumePendingActionToast(): void {
    const msg = this.pendingActionToast;
    if (msg === undefined || msg.length === 0) {
      return;
    }
    AppStorage.setOrCreate('pendingActionToast', '');
    try {
      this.getUIContext().getPromptAction().showToast({ message: msg });
    } catch (_err) {
    }
  }

  onPendingActionToastChanged(): void {
    this.consumePendingActionToast();
  }

  private formatCloudMessageTime(timeSec: number): string {
    if (timeSec <= 0) {
      return '';
    }
    const date = new Date(timeSec * 1000);
    const now = new Date();
    const hh = `${date.getHours()}`.padStart(2, '0');
    const mm = `${date.getMinutes()}`.padStart(2, '0');
    if (date.getFullYear() === now.getFullYear() && date.getMonth() === now.getMonth()
      && date.getDate() === now.getDate()) {
      return `${hh}:${mm}`;
    }
    const month = date.getMonth() + 1;
    const day = date.getDate();
    if (date.getFullYear() === now.getFullYear()) {
      return `${month}月${day}日 ${hh}:${mm}`;
    }
    return `${date.getFullYear()}年${month}月${day}日`;
  }

  private async fetchAlertValues(
    controller: DeviceController,
    targets: InfoPropertyTarget[]
  ): Promise<Map<string, Object | undefined>> {
    const dids: string[] = [];
    const paramsByDid = new Map<string, DevicePropertyParam[]>();
    for (let i = 0; i < targets.length; i++) {
      const target = targets[i];
      let params = paramsByDid.get(target.did);
      if (!params) {
        params = [];
        paramsByDid.set(target.did, params);
        dids.push(target.did);
      }
      params.push({
        did: target.did,
        siid: target.siid,
        piid: target.piid
      });
    }
    const valueMap = new Map<string, Object | undefined>();
    for (let i = 0; i < dids.length; i++) {
      const did = dids[i];
      const params = paramsByDid.get(did);
      if (!params || params.length === 0) {
        continue;
      }
      try {
        const results: DevicePropertyResult[] = await controller.getProperties(did, params);
        for (let j = 0; j < results.length; j++) {
          const key = `${String(results[j].did)}.${results[j].siid}.${results[j].piid}`;
          valueMap.set(key, results[j].value);
        }
      } catch (err) {
        Logger.warn('fetch alert properties failed, %{public}s',
          err instanceof Error ? err.message : String(err));
      }
    }
    return valueMap;
  }

  private rebuildVisibleDevices(): void {
    this.allVisibleDevices = DeviceRemovalStore.filter(this.familyDevices);
    AppStorage.setOrCreate('homeHasTank', this.allVisibleDevices.some(isTank));
    this.syncSplitSelection();
    this.rebuildRoomChips();
    if (this.selectedRoomKey !== ROOM_ALL_KEY && this.findChip(this.selectedRoomKey) === null) {
      this.selectedRoomKey = ROOM_ALL_KEY;
    }
    this.applyDeviceVisibility();
    this.loadQuickSwitchStates();
    this.loadDeviceIcons(this.devices);
    this.statusMessage = '';
    FeedbackLogService.recordOperation('PAGE',
      `首页设备列表: 共 ${this.devices.length} 台`);
    const excludeOptions: InfoExcludeOption[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      excludeOptions.push({
        did: this.devices[i].did,
        name: this.devices[i].name,
        roomName: this.devices[i].roomName
      });
    }
    AppStorage.setOrCreate('infoDeviceOptions', excludeOptions);

    if (this.selectedHomeId.length === 0) {
      this.statusMessage = '请先选择家庭';
    } else if (this.dataState === DataSourceState.STALE) {
      this.statusMessage = '网络不可用，当前显示过期缓存';
    } else if (this.dataState === DataSourceState.CACHED) {
      this.statusMessage = '网络不可用，当前显示最近缓存';
    } else if (this.devices.length === 0) {
      this.statusMessage = this.selectedHomeId === ALL_HOMES_ID ? '没有设备' : '当前家庭没有设备';
    }
  }

  onVisibilityChanged(): void {
    this.rebuildVisibleDevices();
    if (!this.isWearable && this.activeTab === 0) this.loadInfoData(true);
  }

  async onHomeSelectionChanged(): Promise<void> {
    if (this.selectedHomeId.length === 0) {
      return;
    }
    if (this.homeSwitchInFlight) {
      return;
    }
    this.homeSwitchInFlight = true;
    AppStorage.setOrCreate('homeHasTank', false);
    this.offlineOnly = false;
    this.offlineExpanded = false;
    this.cloudMessages = [];
    this.cloudMessageError = '';
    this.unreadMessageIds = [];
    try {
      // 先等设备列表加载完成，再刷新智能与信息提醒，避免用到旧家庭数据
      await this.loadData(true);
      await this.loadScenes(false);
      if (this.activeTab === 2) {
        this.refreshCloudMessages();
      }
      await this.buildAlerts();
      if (this.activeTab === 0) {
        this.loadInfoData(false);
      }
    } finally {
      this.homeSwitchInFlight = false;
    }
  }

  showLogoutDialog(): void {
    this.getUIContext().showAlertDialog({
      title: '退出登录',
      message: '确定要退出当前账号吗？',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '退出',
        fontColor: HwColor.danger,
        action: () => {
          this.confirmLogout();
        }
      }
    });
  }

  async confirmLogout(): Promise<void> {
    FeedbackLogService.recordOperation('UI', '退出登录');
    await xiaomiDataService.clearSession();
    this.getUIContext().getRouter().replaceUrl({ url: 'pages/LoginPage' });
  }

  private async loadRouterReading(device: XiaomiDevice, context: common.UIAbilityContext): Promise<void> {
    if (device.did.startsWith('miwifi.')) return;
    try {
      const spec = await xiaomiDataService.getDeviceSpecForDeviceCached(device, context);
      const targets = routerMetrics(spec, device.did);
      if (!targets.length) return;
      const controller = await xiaomiDataService.getDeviceController();
      const results = await controller.getProperties(device.did, targets);
      this.routerReadings[device.did] = routerStatus(targets, results);
    } catch {
      this.routerReadings[device.did] = {};
    }
  }

  async loadInfoData(silent: boolean = false): Promise<void> {
    if (this.infoFetching) {
      return;
    }
    this.infoFetching = true;
    if (!silent) {
      this.infoLoading = true;
      this.infoError = '';
      this.temperatureRangeText = '--';
      this.humidityRangeText = '--';
      this.pm25RangeText = '--';
      this.temperatureMoreText = '';
      this.humidityMoreText = '';
      this.pm25MoreText = '';
      this.onDeviceCount = 0;
      this.temperatureDevices = [];
      this.humidityDevices = [];
      this.pm25Devices = [];
      this.onDevices = [];
      this.infoDeviceCount = 0;
    }
    try {
      // use all devices of current home (incl. offline) for alerts, ignore hide-offline setting
      let familyDevices = this.allVisibleDevices;
      if (familyDevices.length === 0 && !this.familyDevices.length) {
        await this.loadData(false);
        familyDevices = this.allVisibleDevices;
      }
      const temperatureTargets: InfoPropertyTarget[] = [];
      const humidityTargets: InfoPropertyTarget[] = [];
      const widgetExtraTempTargets: InfoPropertyTarget[] = [];
      const widgetExtraHumTargets: InfoPropertyTarget[] = [];
      const widgetSensorProps: Record<string, StoredSensorProp> = {};
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const pinnedWidgetDids = new Set<string>();
      for (const compact of [true, false]) {
        for (const id of WidgetSyncService.deviceFormIds(context, compact)) {
          for (const did of WidgetSyncService.devicePins(context, id, compact)) pinnedWidgetDids.add(did);
        }
      }
      for (const id of WidgetSyncService.deviceFormIdsByDimension(context, 1)) {
        for (const did of WidgetSyncService.devicePinsForDimension(context, id, 1)) pinnedWidgetDids.add(did);
      }
      const pm25Targets: InfoPropertyTarget[] = [];
      const switchTargets: InfoPropertyTarget[] = [];
      for (let i = 0; i < familyDevices.length; i++) {
        const device = familyDevices[i];
        if (!device.online) {
          continue;
        }
        if (isRouterDevice(device)) {
          this.loadRouterReading(device, context);
          continue;
        }
        if (this.isDeviceExcluded(device.did)) {
          continue;
        }
        // 温湿度指标仅来自温度计/温湿度计/空气净化器等环境设备，
        // 避免饮水机、灭蚊灯、插座等带温度属性的设备污染数据；
        // 水温只供桌面卡片使用，即使设备被改名为“温度计”也不计入室温。
        const waterTemp = widgetWaterTemperature(device.model);
        const environmentOnly = waterTemp === null && isEnvironmentSensorDevice(device);
        const isPinnedWidget = pinnedWidgetDids.has(device.did);
        let spec: MIoTSpecInstance;
        try {
          spec = await xiaomiDataService.getDeviceSpecForDeviceCached(device, this.getUIContext().getHostContext() as common.UIAbilityContext);
        } catch (err) {
          Logger.warn('load info spec failed did=%{public}s, %{public}s',
            device.did, err instanceof Error ? err.message : String(err));
          continue;
        }
        const switchProp = findPrimaryPower(spec);
        const probeWidgetSensor = environmentOnly || (isPinnedWidget && switchProp === null);
        const targets = widgetSensorTargets(device.model, spec, probeWidgetSensor);
        const temperatureProp = targets.temperature;
        if (temperatureProp !== null) {
          const temperatureTarget: InfoPropertyTarget = {
            did: device.did,
            name: device.name,
            roomName: device.roomName,
            siid: temperatureProp.siid,
            piid: temperatureProp.piid,
            unit: temperatureProp.unit
          };
          if (environmentOnly) {
            temperatureTargets.push(temperatureTarget);
          } else {
            widgetExtraTempTargets.push(temperatureTarget);
          }
        }
        const humidityProp = targets.humidity;
        if (humidityProp !== null) {
          const humidityTarget: InfoPropertyTarget = {
            did: device.did,
            name: device.name,
            roomName: device.roomName,
            siid: humidityProp.siid,
            piid: humidityProp.piid,
            unit: humidityProp.unit
          };
          if (environmentOnly) {
            humidityTargets.push(humidityTarget);
          } else {
            widgetExtraHumTargets.push(humidityTarget);
          }
        }
        if (temperatureProp !== null || humidityProp !== null) {
          widgetSensorProps[device.did] = {
            tempSiid: temperatureProp !== null ? temperatureProp.siid : undefined,
            tempPiid: temperatureProp !== null ? temperatureProp.piid : undefined,
            tempUnit: temperatureProp !== null ? temperatureProp.unit : undefined,
            humSiid: humidityProp !== null ? humidityProp.siid : undefined,
            humPiid: humidityProp !== null ? humidityProp.piid : undefined,
            humUnit: humidityProp !== null ? humidityProp.unit : undefined
          };
        }
        const pm25Prop = findInfoProperty(spec, ['pm25', 'pm25density', 'pm25concentration', 'pm25浓度']);
        if (pm25Prop !== null) {
          const pm25Target: InfoPropertyTarget = {
            did: device.did,
            name: device.name,
            roomName: device.roomName,
            siid: pm25Prop.siid,
            piid: pm25Prop.piid,
            unit: pm25Prop.unit
          };
          pm25Targets.push(pm25Target);
        }
        const selected = AppSettingsStore.getStringArray(splitSetting(device.did), []);
        const channels = selectedChannels(spec, selected);
        if (channels.length) {
          for (const channel of channels) {
            switchTargets.push({ did: device.did, name: device.name, roomName: device.roomName,
              siid: channel.siid, piid: channel.piid, unit: '' });
          }
        } else if (!selected.length && switchProp !== null && switchProp.readable) {
          const switchTarget: InfoPropertyTarget = {
            did: device.did,
            name: device.name,
            roomName: device.roomName,
            siid: switchProp.siid,
            piid: switchProp.piid,
            unit: ''
          };
          switchTargets.push(switchTarget);
        }
      }
      this.infoDeviceCount = temperatureTargets.length + humidityTargets.length +
        pm25Targets.length + switchTargets.length;
      const infoAllTargets: InfoPropertyTarget[] = [];
      for (let i = 0; i < temperatureTargets.length; i++) {
        infoAllTargets.push(temperatureTargets[i]);
      }
      for (let i = 0; i < humidityTargets.length; i++) {
        infoAllTargets.push(humidityTargets[i]);
      }
      for (let i = 0; i < pm25Targets.length; i++) {
        infoAllTargets.push(pm25Targets[i]);
      }
      for (let i = 0; i < switchTargets.length; i++) {
        infoAllTargets.push(switchTargets[i]);
      }
      let infoFirstDevice: XiaomiDevice | undefined = undefined;
      if (infoAllTargets.length > 0) {
        for (let i = 0; i < this.allVisibleDevices.length; i++) {
          if (this.allVisibleDevices[i].did === infoAllTargets[0].did) {
            infoFirstDevice = this.allVisibleDevices[i];
            break;
          }
        }
      }
      const controller = await xiaomiDataService.getDeviceController(infoFirstDevice);
      const rawTempValues: Record<string, number> = {};
      const rawHumValues: Record<string, number> = {};
      const temperatureResult = await this.fetchInfoMetric(controller, temperatureTargets, rawTempValues);
      const humidityResult = await this.fetchInfoMetric(controller, humidityTargets, rawHumValues);
      if (widgetExtraTempTargets.length > 0) {
        await this.fetchInfoMetric(controller, widgetExtraTempTargets, rawTempValues);
      }
      if (widgetExtraHumTargets.length > 0) {
        await this.fetchInfoMetric(controller, widgetExtraHumTargets, rawHumValues);
      }
      const widgetSensorReadings: Record<string, StoredSensorReading> = {};
      const sensorDids = Object.keys(widgetSensorProps);
      const nowMs = Date.now();
      for (let i = 0; i < sensorDids.length; i++) {
        const did = sensorDids[i];
        const prop = widgetSensorProps[did];
        const tempVal = rawTempValues[did];
        const humVal = rawHumValues[did];
        if (tempVal !== undefined || humVal !== undefined) {
          widgetSensorReadings[did] = {
            tempValue: tempVal,
            tempUnit: prop.tempUnit,
            humValue: humVal,
            humUnit: prop.humUnit,
            tempUpdatedAt: tempVal !== undefined ? nowMs : undefined,
            humUpdatedAt: humVal !== undefined ? nowMs : undefined
          };
        }
      }
      if (sensorDids.length > 0) {
        WidgetSyncService.saveSensorSnapshot(
          this.getUIContext().getHostContext() as common.UIAbilityContext,
          widgetSensorProps,
          widgetSensorReadings
        );
      }
      const pm25Result = await this.fetchInfoMetric(controller, pm25Targets);
      this.temperatureRangeText = this.formatInfoAverage(temperatureResult.range,
        this.infoUnitText(this.firstTargetUnit(temperatureTargets)));
      this.humidityRangeText = this.formatInfoAverage(humidityResult.range,
        this.infoUnitText(this.firstTargetUnit(humidityTargets)));
      this.pm25RangeText = this.formatInfoAverage(pm25Result.range,
        this.infoUnitText(this.firstTargetUnit(pm25Targets)));
      this.temperatureMoreText = this.formatInfoMore(temperatureResult.range,
        temperatureTargets.length, this.firstTargetUnit(temperatureTargets));
      this.humidityMoreText = this.formatInfoMore(humidityResult.range,
        humidityTargets.length, this.firstTargetUnit(humidityTargets));
      this.pm25MoreText = this.formatInfoMore(pm25Result.range,
        pm25Targets.length, this.firstTargetUnit(pm25Targets));
      this.temperatureDevices = temperatureResult.entries;
      this.humidityDevices = humidityResult.entries;
      this.pm25Devices = pm25Result.entries;
      const onEntries = await this.fetchSwitchOnDevices(controller, switchTargets);
      this.onDevices = onEntries;
      this.onDeviceCount = onEntries.length;
      FeedbackLogService.recordOperation('PAGE',
        `信息页内容: 温度=${this.temperatureRangeText} 湿度=${this.humidityRangeText} PM2.5=${this.pm25RangeText} 在线设备=${this.onDeviceCount} 设备总数=${familyDevices.length}`);
    } catch (err) {
      if (!silent) {
        this.infoError = userMessage(err as Error, '加载信息页数据失败');
      }
      Logger.error('load info data failed, %{public}s',
        err instanceof Error ? err.message : String(err));
    } finally {
      this.infoFetching = false;
      if (!silent) {
        this.infoLoading = false;
      }
    }
  }

  private async fetchSwitchOnDevices(
    controller: DeviceController,
    targets: InfoPropertyTarget[]
  ): Promise<InfoDeviceEntry[]> {
    if (targets.length === 0) {
      return [];
    }
    const params: DevicePropertyParam[] = [];
    for (let i = 0; i < targets.length; i++) {
      const param: DevicePropertyParam = {
        did: targets[i].did,
        siid: targets[i].siid,
        piid: targets[i].piid
      };
      params.push(param);
    }
    let results: DevicePropertyResult[] = [];
    try {
      results = await controller.getProperties(targets[0].did, params);
    } catch (err) {
      Logger.warn('fetch switch properties failed, %{public}s',
        err instanceof Error ? err.message : String(err));
    }
    const valueMap = new Map<string, Object | undefined>();
    for (let i = 0; i < results.length; i++) {
      const key = `${String(results[i].did)}.${results[i].siid}.${results[i].piid}`;
      valueMap.set(key, results[i].value);
    }
    const entries: InfoDeviceEntry[] = [];
    const counted = new Set<string>();
    for (let i = 0; i < targets.length; i++) {
      const target = targets[i];
      const key = `${target.did}.${target.siid}.${target.piid}`;
      if (counted.has(target.did) || switchState(valueMap.get(key)) !== true) {
        continue;
      }
      const entry: InfoDeviceEntry = {
        did: target.did,
        name: target.name,
        roomName: target.roomName,
        valueText: '开启'
      };
      counted.add(target.did);
      entries.push(entry);
    }
    return entries;
  }

  private async fetchInfoMetric(
    controller: DeviceController,
    targets: InfoPropertyTarget[],
    outRawValues?: Record<string, number>
  ): Promise<InfoMetricResult> {
    if (targets.length === 0) {
      return {
        range: { min: 0, max: 0, count: 0, average: 0 },
        entries: []
      };
    }
    const dids: string[] = [];
    const paramsByDid = new Map<string, DevicePropertyParam[]>();
    for (let i = 0; i < targets.length; i++) {
      const target = targets[i];
      let params = paramsByDid.get(target.did);
      if (!params) {
        params = [];
        paramsByDid.set(target.did, params);
        dids.push(target.did);
      }
      params.push({
        did: target.did,
        siid: target.siid,
        piid: target.piid
      });
    }
    const valueMap = new Map<string, Object | undefined>();
    for (let i = 0; i < dids.length; i++) {
      const did = dids[i];
      const params = paramsByDid.get(did);
      if (!params || params.length === 0) {
        continue;
      }
      try {
        const results: DevicePropertyResult[] = await controller.getProperties(did, params);
        for (let j = 0; j < results.length; j++) {
          const key = `${String(results[j].did)}.${results[j].siid}.${results[j].piid}`;
          valueMap.set(key, results[j].value);
        }
      } catch (err) {
        Logger.warn('fetch info properties failed, %{public}s',
          err instanceof Error ? err.message : String(err));
      }
    }
    const entries: InfoDeviceEntry[] = [];
    let min = 0;
    let max = 0;
    let count = 0;
    let sum = 0;
    for (let i = 0; i < targets.length; i++) {
      const target = targets[i];
      const key = `${target.did}.${target.siid}.${target.piid}`;
      const value = parseFiniteSensorNumber(valueMap.get(key));
      if (value === undefined) {
        continue;
      }
      if (outRawValues !== undefined) {
        outRawValues[target.did] = value;
      }
      const displayValue = this.displayTemperature(value, target.unit);
      const entry: InfoDeviceEntry = {
        did: target.did,
        name: target.name,
        roomName: target.roomName,
        valueText: `${this.formatInfoValue(displayValue)}${this.infoUnitText(this.displayTemperatureUnit(target.unit))}`
      };
      entries.push(entry);
      if (count === 0) {
        min = value;
        max = value;
      } else {
        min = Math.min(min, value);
        max = Math.max(max, value);
      }
      count++;
      sum += value;
    }
    let range: InfoMetricRange = { min: 0, max: 0, count: 0, average: 0 };
    if (count > 0) {
      range = { min: min, max: max, count: count, average: sum / count };
    }
    return {
      range: range,
      entries: entries
    };
  }

  private formatInfoRange(range: InfoMetricRange, unit: string): string {
    if (range.count === 0) {
      return '--';
    }
    const minText = this.formatInfoValue(this.displayTemperature(range.min, unit));
    const maxText = this.formatInfoValue(this.displayTemperature(range.max, unit));
    const displayUnit = this.infoUnitText(this.displayTemperatureUnit(unit));
    if (displayUnit.length === 0) {
      return `${minText} - ${maxText}`;
    }
    return `${minText}${displayUnit} - ${maxText}${displayUnit}`;
  }

  /** 概览卡主数值：取全部设备平均值 */
  /** 概览卡主数值：显示 min~max 范围（不再用平均值） */
  private formatInfoAverage(range: InfoMetricRange, unit: string): string {
    if (range.count === 0) {
      return '--';
    }
    const min = this.displayTemperature(range.min, unit);
    const max = this.displayTemperature(range.max, unit);
    const displayUnit = this.infoUnitText(this.displayTemperatureUnit(unit));
    if (Math.abs(max - min) < 0.05) {
      return `${this.formatInfoValue(min)}${displayUnit}`;
    }
    return `${this.formatInfoValue(min)}~${this.formatInfoValue(max)}${displayUnit}`;
  }

  private formatInfoMore(range: InfoMetricRange, deviceCount: number, unit: string): string {
    if (deviceCount === 0 || range.count === 0) {
      return '';
    }
    return `共 ${deviceCount} 台设备`;
  }

  private formatInfoValue(value: number): string {
    return Number.isInteger(value) ? String(value) : value.toFixed(1);
  }

  private firstTargetUnit(targets: InfoPropertyTarget[]): string {
    return targets.length > 0 ? targets[0].unit : '';
  }

  private displayTemperature(value: number, unit: string): number {
    if (!this.temperatureFahrenheit) {
      return value;
    }
    return isCelsiusUnit(unit) ? celsiusToFahrenheit(value) : value;
  }

  private displayTemperatureUnit(unit: string): string {
    if (!this.temperatureFahrenheit) {
      return unit;
    }
    return isCelsiusUnit(unit) ? 'fahrenheit' : unit;
  }

  private infoUnitText(unit: string): string {
    return translateMiotUnit(unit);
  }

  private openDeviceFromSheet(did: string): void {
    if (this.pendingDeviceDid.length > 0) {
      return;
    }
    this.pendingDeviceDid = did;
    this.closeInfoSheets();
    setTimeout(() => {
      this.pendingDeviceDid = '';
      this.pageInfos.pushPathByName('deviceDetail', new DeviceDetailRouteParam(did));
    }, 300);
  }

  private closeInfoSheets(): void {
    this.showTemperatureSheet = false;
    this.showHumiditySheet = false;
    this.showPm25Sheet = false;
    this.showOnSheet = false;
  }

  /** 环境数据设备判断：温度计/温湿度计/空气净化器等（概览温湿度只取这些设备） */
  private isDeviceExcluded(did: string): boolean {
    return this.infoExcludedDevices.indexOf(did) >= 0;
  }

  private setDeviceExcluded(did: string, excluded: boolean): void {
    const next: string[] = this.infoExcludedDevices.slice();
    const idx = next.indexOf(did);
    if (excluded && idx < 0) {
      next.push(did);
    }
    if (!excluded && idx >= 0) {
      next.splice(idx, 1);
    }
    this.infoExcludedDevices = next;
    AppSettingsStore.setStringArray('infoExcludedDevices', next);
  }

  private selectAllHomesFromSheet(): void {
    this.selectedHomeId = ALL_HOMES_ID;
    this.selectedHomeName = ALL_HOMES_NAME;
    AppSettingsStore.setString('selectedHomeId', ALL_HOMES_ID);
    AppSettingsStore.setString('selectedHomeName', ALL_HOMES_NAME);
    this.homeSelectionVersion = this.homeSelectionVersion + 1;
    this.showHomeSheet = false;
  }

  private selectHomeFromSheet(home: XiaomiHome): void {
    this.selectedHomeId = home.homeId;
    this.selectedHomeName = home.name;
    AppSettingsStore.setString('selectedHomeId', home.homeId);
    AppSettingsStore.setString('selectedHomeName', home.name);
    this.homeSelectionVersion = this.homeSelectionVersion + 1;
    this.showHomeSheet = false;
  }

  private refreshInfoOnEnter(): void {
    const now = Date.now();
    if (now - this.lastInfoRefreshAt < 1000) {
      return;
    }
    this.lastInfoRefreshAt = now;
    this.loadInfoData(true);
  }

  private startInfoRefreshTimer(): void {
    this.stopInfoRefreshTimer();
    const seconds = this.infoRefreshIntervalSeconds();
    this.infoRefreshTimer = setInterval(() => {
      if (this.activeTab === 0) {
        this.refreshInfoOnEnter();
      }
    }, seconds * 1000);
  }

  private stopInfoRefreshTimer(): void {
    if (this.infoRefreshTimer >= 0) {
      clearInterval(this.infoRefreshTimer);
      this.infoRefreshTimer = -1;
    }
  }

  /** 前台首页 1 秒静默刷新设备状态；只读状态，不弹提示、不重复写偏好和刷桌面卡片。 */
  private startHomeSilentRefreshTimer(): void {
    if (this.isWearable) return;
    this.stopHomeSilentRefreshTimer();
    this.homeStateTimer = setInterval(() => {
      if (!this.homePageVisible || this.activeTab !== 0 || this.homeRefreshing) return;
      this.loadQuickSwitchStates(false, 100, true);
    }, 1000);
  }

  private stopHomeSilentRefreshTimer(): void {
    if (this.homeStateTimer >= 0) {
      clearInterval(this.homeStateTimer);
      this.homeStateTimer = -1;
    }
  }

  private infoRefreshIntervalSeconds(): number {
    const value = Number(this.infoRefreshInterval);
    // 实时状态与推送频率不低于 30 秒，防止高频请求压垮设备/云端
    return Number.isNaN(value) || value < 30 ? 30 : value;
  }

  private topOffset(): number {
    return (this.isWearable ? 64 : CONTENT_TOP_OFFSET) + this.statusBarHeight;
  }

  private contentPadding(): number {
    return this.isWearable ? 12 : 16;
  }

  onInfoRefreshIntervalChanged(): void {
    if (this.activeTab === 0) {
      this.startInfoRefreshTimer();
    }
  }

  onTemperatureUnitChanged(): void {
    if (this.activeTab === 0) {
      this.loadInfoData(true);
    }
  }

  deviceLocation(device: XiaomiDevice): string {
    if (this.selectedHomeId === ALL_HOMES_ID) {
      const homeTitle = this.homeTitleForDevice(device);
      const localTitle = this.localRoomTitleForDevice(device);
      if (localTitle.length > 0) {
        return `${homeTitle} · ${localTitle}`;
      }
      if (device.roomName.length > 0) {
        return `${homeTitle} · ${device.roomName}`;
      }
      return homeTitle;
    }
    const localTitle = this.localRoomTitleForDevice(device);
    if (localTitle.length > 0) {
      return localTitle;
    }
    return device.roomName;
  }

  private homeTitleForDevice(device: XiaomiDevice): string {
    const homeName = device.homeName;
    if (homeName.length === 0) {
      return '我的家';
    }
    if (homeName.endsWith('家')) {
      return homeName;
    }
    return `${homeName}的家`;
  }

  private localRoomTitleForDevice(device: XiaomiDevice): string {
    for (let i = 0; i < this.localRooms.length; i++) {
      const room = this.localRooms[i];
      if (room.dids.indexOf(device.did) >= 0) {
        return room.floor.length > 0 ? `${room.floor}楼 ${room.name}` : room.name;
      }
    }
    return '';
  }

  private sortVisibleDevices(devices: XiaomiDevice[]): XiaomiDevice[] {
    const favorites: XiaomiDevice[] = [];
    const others: XiaomiDevice[] = [];
    for (let i = 0; i < devices.length; i++) {
      if (this.favoriteDevices.indexOf(devices[i].did) >= 0) {
        favorites.push(devices[i]);
      } else {
        others.push(devices[i]);
      }
    }
    const result: XiaomiDevice[] = this.applyDeviceBaseSort(favorites);
    const rest = this.applyDeviceBaseSort(others);
    for (let k = 0; k < rest.length; k++) {
      result.push(rest[k]);
    }
    return result;
  }

  /** 收藏组内/非收藏组内各自应用的基准排序（在线优先 / 按名称 / 按房间分组） */
  private applyDeviceBaseSort(devices: XiaomiDevice[]): XiaomiDevice[] {
    const working = devices.slice();
    const byOnlineDesc = (a: XiaomiDevice, b: XiaomiDevice): number => {
      const aOnline = a.online ? 1 : 0;
      const bOnline = b.online ? 1 : 0;
      return bOnline - aOnline;
    };
    if (this.deviceSortMode === 'name') {
      working.sort((a: XiaomiDevice, b: XiaomiDevice): number => {
        return this.homeDisplayName(a).localeCompare(this.homeDisplayName(b), 'zh-CN');
      });
      return working;
    }
    if (this.deviceSortMode !== 'room') {
      working.sort(byOnlineDesc);
      return working;
    }
    const result: XiaomiDevice[] = [];
    const added = new Set<string>();
    for (let i = 0; i < this.localRooms.length; i++) {
      const room = this.localRooms[i];
      const roomDevices: XiaomiDevice[] = [];
      for (let j = 0; j < room.dids.length; j++) {
        const did = room.dids[j];
        if (added.has(did)) {
          continue;
        }
        const matched = this.findDeviceByDid(working, did);
        if (matched !== null) {
          roomDevices.push(matched);
          added.add(did);
        }
      }
      roomDevices.sort(byOnlineDesc);
      for (let k = 0; k < roomDevices.length; k++) {
        result.push(roomDevices[k]);
      }
    }
    const rest: XiaomiDevice[] = [];
    for (let i = 0; i < working.length; i++) {
      if (!added.has(working[i].did)) {
        rest.push(working[i]);
      }
    }
    rest.sort(byOnlineDesc);
    for (let k = 0; k < rest.length; k++) {
      result.push(rest[k]);
    }
    return result;
  }

  private findDeviceByDid(devices: XiaomiDevice[], did: string): XiaomiDevice | null {
    for (let i = 0; i < devices.length; i++) {
      if (devices[i].did === did) {
        return devices[i];
      }
    }
    return null;
  }

  /** 设备显示名：本地覆盖名优先，其次云端名称 */
  private homeDisplayName(device: XiaomiDevice): string {
    const override = this.nameOverrides[device.did];
    if (override !== undefined && override.length > 0) {
      return override;
    }
    return device.name;
  }

  private isFavoriteDevice(did: string): boolean {
    return this.favoriteDevices.indexOf(did) >= 0;
  }

  private deviceSortMenu(): MenuElement[] {
    const items: MenuElement[] = [
      {
        value: this.deviceSortMode === 'smart' ? '✓ 在线优先' : '在线优先',
        action: () => {
          this.setDeviceSortMode('smart');
        }
      },
      {
        value: this.deviceSortMode === 'name' ? '✓ 按名称' : '按名称',
        action: () => {
          this.setDeviceSortMode('name');
        }
      },
      {
        value: this.deviceSortMode === 'room' ? '✓ 按房间分组' : '按房间分组',
        action: () => {
          this.setDeviceSortMode('room');
        }
      }
    ];
    return items;
  }

  private setDeviceSortMode(mode: string): void {
    this.deviceSortMode = mode;
    AppSettingsStore.setString('deviceSortMode', mode);
    const roomFlag = mode === 'room';
    if (this.sortDevicesByRoom !== roomFlag) {
      AppSettingsStore.setBoolean('sortDevicesByRoom', roomFlag);
      this.sortDevicesByRoom = roomFlag;
    }
    FeedbackLogService.recordOperation('UI', `切换设备排序为 ${mode}`);
    this.applyDeviceVisibility();
  }

  /** 首页标题栏搜索按钮：显示/隐藏搜索框，再次点击收起时清空关键词 */
  private toggleHomeSearch(): void {
    this.showHomeSearch = !this.showHomeSearch;
    if (!this.showHomeSearch && this.searchKeyword.length > 0) {
      this.searchKeyword = '';
      this.updateFilteredDevices();
    }
  }

  private toggleDeviceFavorite(did: string): void {
    Haptic.soft();
    const favorite = DeviceOverrideStore.toggleFavorite(did);
    this.favoriteDevices = DeviceOverrideStore.loadFavorites();
    this.applyDeviceVisibility();
    this.getUIContext().getPromptAction().showToast({
      message: favorite ? '已收藏，设备将置顶展示' : '已取消收藏'
    });
  }

  private onDeviceNamesChanged(): void {
    this.nameOverrides = DeviceOverrideStore.loadNameOverrides();
    this.roomOverrides = DeviceOverrideStore.loadRoomOverrides();
    this.rebuildRoomChips();
    if (this.selectedRoomKey !== ROOM_ALL_KEY && this.selectedRoomKey !== ROOM_ACTIVE_KEY &&
      this.findChip(this.selectedRoomKey) === null) {
      this.selectedRoomKey = ROOM_ALL_KEY;
    }
    this.applyDeviceVisibility();
  }

  private sheetScrollHeight(maxHeight: number): number {
    return Math.min(Math.max(this.sheetScrollBodyHeight, 80), maxHeight);
  }

  private trackSheetBodyHeight(area: Area): void {
    const height = area.height;
    if (typeof height === 'number' && height > 0 &&
      Math.abs(height - this.sheetScrollBodyHeight) >= 0.5) {
      this.sheetScrollBodyHeight = height;
    }
  }

  private openRenameSheet(card: HomeCard): void {
    this.renameChannel = card.channel !== undefined;
    this.renameKey = card.channel ? card.key : card.device.did;
    this.renameValue = card.channel ? (this.nameOverrides[card.key] ?? '') : this.homeDisplayName(card.device);
    this.renameRoomValue = card.channel ? (this.roomOverrides[card.key] ?? '') : '';
    this.renameRoomOptions = card.channel ? this.cloudRoomNamesForDevice(card.device) : [];
    this.showRenameSheet = true;
  }

  private saveDeviceRename(): void {
    const name = this.renameValue.trim();
    const room = this.renameRoomValue.trim();
    if (!name && !this.renameChannel) {
      this.getUIContext().getPromptAction().showToast({ message: '设备名称不能为空' });
      return;
    }
    const nameChanged = this.renameChannel
      ? name !== (this.nameOverrides[this.renameKey] ?? '')
      : true;
    const roomChanged = this.renameChannel && room !== (this.roomOverrides[this.renameKey] ?? '');
    if (!nameChanged && !roomChanged) {
      this.showRenameSheet = false;
      return;
    }
    if (nameChanged) {
      const changes: Record<string, string> = {};
      changes[this.renameKey] = name;
      DeviceOverrideStore.setNameOverrides(changes);
      this.nameOverrides = DeviceOverrideStore.loadNameOverrides();
    }
    if (this.renameChannel && roomChanged) {
      const roomChanges: Record<string, string> = {};
      roomChanges[this.renameKey] = room;
      DeviceOverrideStore.setRoomOverrides(roomChanges);
      this.roomOverrides = DeviceOverrideStore.loadRoomOverrides();
      this.rebuildRoomChips();
      this.updateFilteredDevices();
    }
    this.showRenameSheet = false;
    this.getUIContext().getPromptAction().showToast({
      message: this.renameChannel ? '按键名称和房间已保存到本地' : (name ? '已重命名' : '已恢复默认名称')
    });
  }

  /** 首页长按设备卡片 → 添加到桌面卡片：把设备固定到当前已发布的所有设备卡片（1×2 / 2×2 / 2×4） */
  private addDeviceToWidget(did: string): void {
    const context = this.getUIContext().getHostContext() as common.Context;
    const forms: string[] = [];
    for (const compact of [false, true]) {
      for (const id of WidgetSyncService.deviceFormIds(context, compact)) {
        if (!forms.includes(id)) {
          forms.push(id);
        }
      }
    }
    for (const id of WidgetSyncService.deviceFormIdsByDimension(context, 1)) {
      if (!forms.includes(id)) {
        forms.push(id);
      }
    }
    if (forms.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请先在桌面添加米居卡片' });
      return;
    }
    for (const id of forms) {
      WidgetSyncService.pinDeviceToForm(context, id, did);
    }
    Haptic.soft();
    this.getUIContext().getPromptAction().showToast({ message: '已添加到桌面卡片' });
  }

  /** 智能页长按场景卡片 → 添加到桌面卡片：把场景放到场景卡片最前面 */
  private addSceneToWidget(sceneId: string): void {
    const context = this.getUIContext().getHostContext() as common.Context;
    WidgetSyncService.pinSceneToWidget(context, sceneId);
    Haptic.soft();
    this.getUIContext().getPromptAction().showToast({ message: '已添加到桌面卡片' });
  }

  @Builder
  sceneWidgetMenu(sceneId: string) {
    Menu() {
      MenuItem({
        content: '添加到桌面卡片',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_grid_2x2'))
      })
        .onClick(() => {
          this.addSceneToWidget(sceneId);
        })
    }
  }

  @Builder
  deviceContextMenu(device: XiaomiDevice, card: HomeCard) {
    Menu() {
      MenuItem({
        content: this.isFavoriteDevice(device.did) ? '取消收藏' : '收藏',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.star_fill'))
      })
        .onClick(() => {
          this.toggleDeviceFavorite(device.did);
        })
      MenuItem({
        content: '添加到桌面卡片',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_grid_2x2'))
      })
        .onClick(() => {
          this.addDeviceToWidget(device.did);
        })
      MenuItem({
        content: this.isHomeCardPinned(card.key) ? '取消置顶' : '置顶卡片',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.pin_fill'))
      })
        .onClick(() => {
          this.toggleHomeCardPin(card);
        })
      MenuItem({
        content: card.channel ? '编辑按键' : '重命名',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_and_pencil'))
      })
        .onClick(() => {
          this.openRenameSheet(card);
        })
      MenuItem({
        content: '设备详情',
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.info_circle'))
      })
        .onClick(() => {
          this.pageInfos.pushPathByName('deviceDetail', new DeviceDetailRouteParam(device.did));
        })
    }
  }

  @Builder
  renameRoomChip(room: string, label: string) {
    Text(label)
      .fontFamily(this.appFontFamily(label))
      .fontWeight(this.appFontWeight())
      .fontSize(14)
      .fontColor(this.renameRoomValue === room ? Color.White : HwColor.textPrimary)
      .height(32)
      .padding({ left: 14, right: 14 })
      .borderRadius(16)
      .backgroundColor(this.renameRoomValue === room ? HwColor.primary :
        (this.isDarkMode ? HwSurfaceDark : Color.White))
      .margin({ right: 8, bottom: 8 })
      .onClick(() => {
        this.renameRoomValue = room;
      })
  }

  @Builder
  renameDeviceSheet() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: this.renameChannel ? '编辑按键' : '重命名设备',
        onClose: () => {
          this.showRenameSheet = false;
        }
      })

      Scroll() {
        Column({ space: 14 }) {
          Column({ space: 8 }) {
            Text(this.renameChannel ? '按键名称' : '设备名称')
              .fontFamily(this.appFontFamily('设备名称'))
              .fontWeight(this.appFontWeight())
              .fontSize(14)
              .fontColor(MijiaOverviewCardText)
            TextInput({ text: this.renameValue, placeholder: this.renameChannel ? '留空恢复默认名称' : '输入新的设备名称' })
              .width('100%')
              .height(44)
              .fontSize(16)
              .fontColor(HwColor.textPrimary)
              .placeholderColor(HwColor.textSecondary)
              .backgroundColor(Color.Transparent)
              .caretColor(HwColor.primary)
              .onChange((value: string) => {
                this.renameValue = value;
              })
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding(14)
          .borderRadius(HwRadius.card)
          .backgroundColor(MijiaOverviewCard)

          if (this.renameChannel) {
            Column({ space: 8 }) {
              Text('按键房间（仅保存在本地）')
                .fontFamily(this.appFontFamily('按键房间（仅保存在本地）'))
                .fontWeight(this.appFontWeight())
                .fontSize(14)
                .fontColor(MijiaOverviewCardText)
              if (this.renameRoomOptions.length === 0) {
                Text('暂未获取到云端房间，可先使用“跟随设备房间”')
                  .fontSize(12)
                  .fontColor(HwColor.textSecondary)
              }
              Flex({ wrap: FlexWrap.Wrap }) {
                this.renameRoomChip('', '跟随设备房间')
                ForEach(this.renameRoomOptions, (room: string) => {
                  this.renameRoomChip(room, room)
                }, (room: string) => room)
              }
              .width('100%')
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .padding(14)
            .borderRadius(HwRadius.card)
            .backgroundColor(MijiaOverviewCard)
          }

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
              this.saveDeviceRename();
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
      .height(this.sheetScrollHeight(520))
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  private currentHome(): XiaomiHome | null {
    for (let i = 0; i < this.homes.length; i++) {
      if (this.homes[i].homeId === this.selectedHomeId) {
        return this.homes[i];
      }
    }
    return null;
  }

  private findChip(key: string): RoomChip | null {
    for (let i = 0; i < this.roomChips.length; i++) {
      if (this.roomChips[i].key === key) {
        return this.roomChips[i];
      }
    }
    return null;
  }

  private deviceMatchesCandidate(device: XiaomiDevice, candidate: RoomCandidate): boolean {
    if (candidate.roomId.length > 0 && device.roomId === candidate.roomId) {
      return true;
    }
    if (candidate.name.length > 0 && device.roomName === candidate.name) {
      return true;
    }
    if (candidate.dids.indexOf(device.did) >= 0) {
      return true;
    }
    return false;
  }

  private rebuildRoomChips(): void {
    const chips: RoomChip[] = [];
    const cards: HomeCard[] = [];
    for (let i = 0; i < this.allVisibleDevices.length; i++) {
      const deviceCards = this.cardsFor(this.allVisibleDevices[i]);
      for (let j = 0; j < deviceCards.length; j++) {
        cards.push(deviceCards[j]);
      }
    }
    chips.push({
      key: ROOM_ALL_KEY,
      name: '全屋',
      roomId: '',
      dids: [],
      cardKeys: [],
      count: cards.length
    });
    const source = this.allVisibleDevices;
    const candidates: RoomCandidate[] = [];
    const knownNames = new Set<string>();
    const home = this.currentHome();
    if (home !== null) {
      for (let i = 0; i < home.roomList.length; i++) {
        const room = home.roomList[i];
        if (knownNames.has(room.name)) {
          continue;
        }
        knownNames.add(room.name);
        candidates.push({
          key: `room_${room.roomId}`,
          name: room.name,
          roomId: room.roomId,
          dids: room.dids.slice()
        });
      }
    }
    for (let i = 0; i < source.length; i++) {
      const name = source[i].roomName.trim();
      if (name.length === 0 || knownNames.has(name)) {
        continue;
      }
      knownNames.add(name);
      candidates.push({
        key: `name_${name}`,
        name: name,
        roomId: '',
        dids: []
      });
    }
    for (let i = 0; i < cards.length; i++) {
      const card = cards[i];
      if (card.channel === undefined) continue;
      const override = (this.roomOverrides[card.key] ?? '').trim();
      if (override.length === 0 || knownNames.has(override)) continue;
      knownNames.add(override);
      candidates.push({
        key: `override_${override}`,
        name: override,
        roomId: '',
        dids: []
      });
    }
    const consumed = new Set<string>();
    for (let i = 0; i < candidates.length; i++) {
      const candidate = candidates[i];
      const cardKeys: string[] = [];
      const dids: string[] = [];
      for (let j = 0; j < cards.length; j++) {
        const card = cards[j];
        if (consumed.has(card.key)) continue;
        const override = card.channel === undefined ? '' : (this.roomOverrides[card.key] ?? '').trim();
        const matches = override.length > 0
          ? candidate.name === override
          : this.deviceMatchesCandidate(card.device, candidate);
        if (!matches) continue;
        cardKeys.push(card.key);
        if (dids.indexOf(card.device.did) < 0) dids.push(card.device.did);
        consumed.add(card.key);
      }
      if (cardKeys.length > 0) {
        chips.push({
          key: candidate.key,
          name: candidate.name,
          roomId: candidate.roomId,
          dids: dids,
          cardKeys: cardKeys,
          count: cardKeys.length
        });
      }
    }
    const unroomedCards: string[] = [];
    const unroomed: string[] = [];
    for (let i = 0; i < cards.length; i++) {
      if (!consumed.has(cards[i].key)) {
        unroomedCards.push(cards[i].key);
        if (unroomed.indexOf(cards[i].device.did) < 0) {
          unroomed.push(cards[i].device.did);
        }
      }
    }
    if (unroomedCards.length > 0) {
      chips.push({
        key: ROOM_UNROOMED_KEY,
        name: '未分类',
        roomId: '',
        dids: unroomed,
        cardKeys: unroomedCards,
        count: unroomedCards.length
      });
    }
    this.roomChips = this.sortRoomChipsByPreference(chips);
    // 首页房间胶囊不再包含「开启中」，旧会话若停留在该筛选则回到全屋
    if (this.selectedRoomKey === ROOM_ACTIVE_KEY) {
      this.selectedRoomKey = ROOM_ALL_KEY;
    }
  }

  private cardLocation(card: HomeCard): string {
    const device = card.device;
    if (card.channel !== undefined) {
      const custom = this.roomOverrides[card.key];
      if (custom !== undefined && custom.length > 0) {
        return custom;
      }
    }
    const label = this.deviceLocation(device);
    if (label || this.homeLayout === 'classic') return label || '未分配房间';
    const room = this.roomChips.find(chip => chip.key !== ROOM_UNROOMED_KEY &&
      chip.cardKeys.includes(card.key));
    return room?.name || '未分配房间';
  }

  /** 云端房间候选项：取设备所在家庭房间，不包含本地自建房间名。 */
  private cloudRoomNamesForDevice(device: XiaomiDevice): string[] {
    let target: XiaomiHome | null = null;
    for (let i = 0; i < this.homes.length; i++) {
      const home = this.homes[i];
      if ((device.homeId.length > 0 && home.homeId === device.homeId) ||
        home.roomList.some((room: XiaomiRoom): boolean => room.dids.indexOf(device.did) >= 0)) {
        target = home;
        break;
      }
    }
    if (target === null && this.selectedHomeId !== ALL_HOMES_ID) {
      for (let i = 0; i < this.homes.length; i++) {
        if (this.homes[i].homeId === this.selectedHomeId) {
          target = this.homes[i];
          break;
        }
      }
    }
    if (target === null && this.homes.length > 0) {
      target = this.homes[0];
    }
    const names: string[] = [];
    if (target !== null) {
      for (let i = 0; i < target.roomList.length; i++) {
        const name = target.roomList[i].name.trim();
        if (name.length > 0 && names.indexOf(name) < 0) {
          names.push(name);
        }
      }
    }
    if (names.length === 0 && device.roomName.trim().length > 0) {
      names.push(device.roomName.trim());
    }
    return names;
  }

  private onLayoutChanged(): void {
    this.offlineExpanded = false;
    this.sceneFilterOffset = 0;
    this.updateFilteredDevices();
  }

  private updateFilteredDevices(): void {
    if (this.selectedRoomKey === ROOM_ACTIVE_KEY && !this.hasAnyLightOn()) {
      this.selectedRoomKey = ROOM_ALL_KEY;
    }
    if (this.homeLayout !== 'scenes' || this.hideOfflineDevices) this.offlineOnly = false;
    const keyword = this.searchKeyword.trim().toLowerCase();
    let selectedChip: RoomChip | null = null;
    if (this.selectedRoomKey !== ROOM_ACTIVE_KEY && this.selectedRoomKey !== ROOM_ALL_KEY) {
      selectedChip = this.findChip(this.selectedRoomKey);
    }
    const next: HomeCard[] = [];
    for (const device of this.devices) {
      if (this.offlineOnly && device.online) continue;
      for (const card of this.cardsFor(device)) {
        if (selectedChip !== null && selectedChip.cardKeys.indexOf(card.key) < 0) continue;
        if (this.selectedRoomKey === ROOM_ACTIVE_KEY && (!device.online || !this.quickPowerStates[card.key])) continue;
        if (!keyword || this.cardName(card).toLowerCase().includes(keyword) ||
          this.homeDisplayName(device).toLowerCase().includes(keyword) ||
          device.name.toLowerCase().includes(keyword) || device.model.toLowerCase().includes(keyword) ||
          this.cardLocation(card).toLowerCase().includes(keyword) ||
          (isRouterDevice(device) && '路由器'.includes(keyword)) ||
          this.localRoomTitleForDevice(device).toLowerCase().includes(keyword)) next.push(card);
      }
    }
    const featureInRoom = this.homeLayout === 'rooms' && this.tankLargeCard && next.some(card => isTank(card.device));
    this.sections = homeSections(next, this.tankLargeCard,
      (this.homeLayout === 'scenes' || featureInRoom) && !this.offlineOnly && !keyword);
  }

  private cardName(card: HomeCard): string {
    return homeCardName(card, this.nameOverrides);
  }

  private selectRoom(key: string, offline: boolean = false): void {
    if (this.selectedRoomKey === key && this.offlineOnly === offline) return;
    this.offlineOnly = offline;
    this.offlineExpanded = false;
    this.selectedRoomKey = key;
    FeedbackLogService.recordOperation('UI', `切换房间 ${key}`);
    this.updateFilteredDevices();
    if (key === ROOM_ALL_KEY) {
      this.refreshInfoOnEnter();
    }
  }

  private resolveDefaultHomeTab(): number {
    const value = AppStorage.get<string>('defaultHomeTab') ?? 'home';
    if (this.isWearable) {
      return value === 'mine' ? 1 : 0;
    }
    if (value === 'smart') {
      return 1;
    }
    if (value === 'info') {
      return 2;
    }
    if (value === 'mine') {
      return 3;
    }
    return 0;
  }

  pageTitle(): string {
    if (this.activeTab === 0) {
      return this.selectedHomeName.length > 0 ? this.selectedHomeName : '我的家庭';
    }
    if (this.activeTab === 1) {
      return '智能';
    }
    if (this.activeTab === 2) {
      return '信息';
    }
    return '我的';
  }

  onBreakpointChange(): void {
    const wideBp: boolean = this.widthBp === WidthBreakpoint.WIDTH_LG ||
      this.widthBp === WidthBreakpoint.WIDTH_XL;
    const wide: boolean = wideBp && this.pcLayoutEnabled;
    if (wide !== this.isWideScreen) {
      this.isWideScreen = wide;
      if (wide) {
        this.sideBarWidth = SIDE_BAR_WIDTH_DEFAULT;
      }
    }
  }

  private refreshCurrentTab(): void {
    if (this.isWearable && this.activeTab === 1) {
      this.loadData(true, true);
      this.loadAccount();
      return;
    }
    if (this.activeTab === 1) {
      this.loadScenes(false);
    } else if (this.activeTab === 2) {
      this.buildAlerts();
      this.refreshCloudMessages();
    } else if (this.activeTab === 3) {
      this.loadData(true, true);
      this.loadAccount();
    } else {
      this.refreshHomeData();
    }
  }

  private tabLabel(index: number): string {
    if (index === 0) {
      return '首页';
    }
    if (index === 1 && this.isWearable) {
      return '我的';
    }
    if (index === 1) {
      return '智能';
    }
    if (index === 2) {
      return '信息';
    }
    return '我的';
  }

  private tabTint(index: number): ResourceColor | undefined {
    if (this.isWearable || this.isWideScreen || this.homeLayout === 'classic') return undefined;
    const night = this.activeTab === 0 && this.isDarkMode;
    if (this.activeTab === index) return night ? '#36CDFC' : HwColor.primary;
    return night ? '#D2DDEB' : HwColor.textSecondary;
  }

  @Builder
  tabIcon(index: number) {
    if (index === 0) {
      SymbolGlyph(this.activeTab === 0 ? $r('sys.symbol.house_fill') : $r('sys.symbol.house'))
        .fontSize(24)
        .fontColor([this.tabTint(index) ?? (this.activeTab === 0 ? HwColor.primary : this.textSecondaryColor())])
    } else if (index === 1 && this.isWearable) {
      SymbolGlyph((this.activeTab === 1 || this.activeTab === 3)
        ? $r('sys.symbol.person_fill') : $r('sys.symbol.person'))
        .fontSize(24)
        .fontColor([this.tabTint(index) ??
          ((this.activeTab === 1 || this.activeTab === 3) ? HwColor.primary : this.textSecondaryColor())])
    } else if (index === 1) {
      SymbolGlyph(this.activeTab === 1 ? $r('sys.symbol.lightbulb_fill') : $r('sys.symbol.lightbulb'))
        .fontSize(24)
        .fontColor([this.tabTint(index) ?? (this.activeTab === 1 ? HwColor.primary : this.textSecondaryColor())])
    } else if (index === 2) {
      Stack({ alignContent: Alignment.TopEnd }) {
        SymbolGlyph(this.activeTab === 2 ? $r('sys.symbol.bell_fill') : $r('sys.symbol.bell'))
          .fontSize(24)
          .fontColor([this.tabTint(index) ?? (this.activeTab === 2 ? HwColor.primary : this.textSecondaryColor())])
        if (this.cloudMessages.length > 0 && this.activeTab !== 2) {
          Circle()
            .width(8)
            .height(8)
            .fill(HwColor.danger)
            .margin({ top: 1, right: 1 })
        }
      }
    } else {
      SymbolGlyph(this.activeTab === 3 ? $r('sys.symbol.person_fill') : $r('sys.symbol.person'))
        .fontSize(24)
        .fontColor([this.tabTint(index) ?? (this.activeTab === 3 ? HwColor.primary : this.textSecondaryColor())])
    }
  }

  @Builder
  tabItem(index: number) {
    Column({ space: 4 }) {
      this.tabIcon(index)
      Text(this.tabLabel(index))
        .fontFamily(this.appFontFamily(this.tabLabel(index)))
        .fontWeight(this.appFontWeight())
        .fontSize(12)
        .fontColor(this.tabTint(index) ?? (this.activeTab === index ? HwColor.primary : this.textSecondaryColor()))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(this.isWideScreen ? 64 : 56)
    .justifyContent(FlexAlign.Center)
  }

  /** 底部 Tab 官方系统 Symbol 图标（普通态/选中态） */
  private tabSymbol(normal: Resource, selected: Resource): TabBarSymbol {
    return {
      normal: new SymbolGlyphModifier(normal).fontSize(24).fontColor([this.textSecondaryColor()]),
      selected: new SymbolGlyphModifier(selected).fontSize(24).fontColor([HwColor.primary])
    };
  }

  tabBarStyle(index: number): BottomTabBarStyle {
    if (index === 0) {
      return new BottomTabBarStyle(
        this.tabSymbol($r('sys.symbol.house'), $r('sys.symbol.house_fill')),
        '首页'
      );
    }
    if (index === 1 && this.isWearable) {
      return new BottomTabBarStyle(
        this.tabSymbol($r('sys.symbol.person'), $r('sys.symbol.person_fill')),
        '我的'
      );
    }
    if (index === 1) {
      return new BottomTabBarStyle(
        this.tabSymbol($r('sys.symbol.lightbulb'), $r('sys.symbol.lightbulb_fill')),
        '智能'
      );
    }
    if (index === 2) {
      return new BottomTabBarStyle(
        this.tabSymbol($r('sys.symbol.bell'), $r('sys.symbol.bell_fill')),
        '信息'
      );
    }
    return new BottomTabBarStyle(
      this.tabSymbol($r('sys.symbol.person'), $r('sys.symbol.person_fill')),
      '我的'
    );
  }

  /** HdsNavigation 原生标题栏（MINI 模式）总高度：状态栏 + 56vp，用于内容顶部留白 */
  private tabHeaderHeight(): number {
    return 56 + this.statusBarHeight;
  }

  private hasCustomBackground(): boolean {
    return this.wallpaperImage.length > 0 || this.wallpaperPreset.length > 0;
  }

  private useLightHomeHeaderText(): boolean {
    return this.isDarkMode || this.homeLayout !== 'classic' || !!this.homeWallpapers['classic'];
  }

  private roomPhotoHeight(): number {
    if (this.showHomeSearch) return 0;
    return Math.min(this.sections.featured.length ? 152 : 174, this.screenWidthVp * 0.45);
  }

  private homeHeaderHeight(): number {
    if (this.homeLayout === 'rooms') return this.statusBarHeight + 114 + this.roomPhotoHeight();
    if (this.homeLayout === 'scenes') return this.statusBarHeight + 62;
    return this.statusBarHeight + (this.roomChips.length > 1 ? 104 : 62);
  }

  private useCustomHomeHeader(): boolean {
    return !this.isWearable && !this.isWideScreen &&
      (this.homeLayout !== 'classic' || !!this.homeWallpapers['classic']);
  }

  /** 官方米家首页皮肤：窄屏 + 经典布局 + 首页 tab + 浅色 + 无自定义背景时启用 */
  private useOfficialHomeSkin(): boolean {
    return !this.isWearable && !this.isWideScreen && this.homeLayout === 'classic' &&
      this.activeTab === 0 && !this.isDarkMode && !this.hasCustomBackground();
  }

  @Builder
  roomChip(chip: RoomChip) {
    Column({ space: 5 }) {
      Text(chip.name)
        .fontFamily(this.appFontFamily(chip.name))
        .fontWeight(this.selectedRoomKey === chip.key ? FontWeight.Medium : FontWeight.Normal)
        .fontSize(this.useOfficialHomeSkin() ? 14 : 16)
        .fontColor(this.selectedRoomKey === chip.key ? HwColor.primary : HwColor.textSecondary)
        .maxLines(1)
      Row()
        .width(this.useOfficialHomeSkin() ? 12 : (this.homeLayout === 'rooms' ? 35 : 20))
        .height(3)
        .borderRadius(2)
        .backgroundColor(this.selectedRoomKey === chip.key ? HwColor.primary : Color.Transparent)
    }
    .height(this.useOfficialHomeSkin() ? 40 : 36)
    .padding({
      left: this.useOfficialHomeSkin() ? 12 : 6,
      right: this.useOfficialHomeSkin() ? 12 : 6,
      top: 4
    })
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.End)
    .opacity(this.draggingRoomKey === chip.key ? 0.92 : 1)
    .scale(this.draggingRoomKey === chip.key ? { x: 1.06, y: 1.06 } : { x: 1, y: 1 })
    .translate({ x: this.draggingRoomKey === chip.key ? this.roomDragDx : 0 })
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const widthValue = newArea.width;
      this.roomChipWidths.set(chip.key, typeof widthValue === 'number' ? widthValue : 60);
    })
    .zIndex(this.draggingRoomKey === chip.key ? 10 : 1)
    .onClick(() => {
      this.selectRoom(chip.key);
    })
    .gesture(GestureGroup(GestureMode.Sequence,
      LongPressGesture({ repeat: false, duration: 350 })
        .onAction(() => {
          if (chip.key === ROOM_ALL_KEY || chip.key === ROOM_ACTIVE_KEY || chip.key === ROOM_UNROOMED_KEY) {
            return;
          }
          this.draggingRoomKey = chip.key;
          this.roomDragConsumed = 0;
          Haptic.soft();
        }),
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 5 })
        .onActionUpdate((event: GestureEvent) => {
          this.handleRoomDrag(event.offsetX);
        })
        .onActionEnd(() => {
          this.endRoomDrag();
        })
    ))
  }

  /** 长按拖动排序：胶囊跟手移动，拖过相邻房间中线即交换（带滑动过渡） */
  private handleRoomDrag(offsetX: number): void {
    if (this.draggingRoomKey.length === 0) {
      return;
    }
    const chips = this.roomChips;
    let index = -1;
    for (let i = 0; i < chips.length; i++) {
      if (chips[i].key === this.draggingRoomKey) {
        index = i;
        break;
      }
    }
    if (index < 0) {
      return;
    }
    const effective = offsetX - this.roomDragConsumed;
    this.roomDragDx = effective;
    const target = effective > 0 ? index + 1 : index - 1;
    const headCount = this.fixedHeadChipCount(chips);
    const hasUnroomed = chips.length > 0 && chips[chips.length - 1].key === ROOM_UNROOMED_KEY;
    const maxSortableIndex = hasUnroomed ? chips.length - 2 : chips.length - 1;
    if (target < headCount || target > maxSortableIndex) {
      // 不越过「全屋」/「开启中」/「未分类」
      return;
    }
    const draggedWidth = this.roomChipWidths.get(chips[index].key) ?? 60;
    const neighborWidth = this.roomChipWidths.get(chips[target].key) ?? 60;
    const threshold = (draggedWidth + neighborWidth) / 2 + 4;
    if (Math.abs(effective) < threshold) {
      return;
    }
    const next = chips.slice();
    const tmp = next[index];
    next[index] = next[target];
    next[target] = tmp;
    // 拖拽基准随交换平移（进同一动画闭包：整排平滑滑动且拖拽胶囊不脱手）
    const newConsumed = this.roomDragConsumed + (effective > 0 ? (draggedWidth + 8) : -(neighborWidth + 8));
    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseInOut }, (): void => {
      this.roomChips = next;
      this.roomDragDx = offsetX - newConsumed;
    });
    this.roomDragConsumed = newConsumed;
    Haptic.soft();
  }

  private endRoomDrag(): void {
    if (this.draggingRoomKey.length === 0) {
      return;
    }
    this.draggingRoomKey = '';
    this.roomDragConsumed = 0;
    // 松手后跟手位移平滑归位
    this.getUIContext().animateTo({ duration: 150, curve: Curve.EaseOut }, (): void => {
      this.roomDragDx = 0;
    });
    const headCount = this.fixedHeadChipCount(this.roomChips);
    const hasUnroomed = this.roomChips.length > 0 && this.roomChips[this.roomChips.length - 1].key === ROOM_UNROOMED_KEY;
    const endIdx = hasUnroomed ? this.roomChips.length - 1 : this.roomChips.length;
    const order: string[] = [];
    for (let i = headCount; i < endIdx; i++) {
      order.push(this.roomChips[i].name);
    }
    AppSettingsStore.setStringArray('home_room_order_v1', order);
  }

  private fixedHeadChipCount(chips: RoomChip[]): number {
    let count = 0;
    while (count < chips.length && (chips[count].key === ROOM_ALL_KEY || chips[count].key === ROOM_ACTIVE_KEY)) {
      count++;
    }
    return count;
  }

  /** 按保存的顺序排列房间胶囊（全屋/开启中固定最前、未分类固定最后） */
  private sortRoomChipsByPreference(chips: RoomChip[]): RoomChip[] {
    const saved = AppSettingsStore.getStringArray('home_room_order_v1', []);
    const headCount = this.fixedHeadChipCount(chips);
    if (saved.length === 0 || chips.length <= headCount + 1) {
      return chips;
    }
    const order = new Map<string, number>();
    for (let i = 0; i < saved.length; i++) {
      order.set(saved[i], i);
    }
    const hasUnroomed = chips[chips.length - 1].key === ROOM_UNROOMED_KEY;
    const head: RoomChip[] = chips.slice(0, headCount);
    const tail: RoomChip[] = hasUnroomed ? [chips[chips.length - 1]] : [];
    const middle = chips.slice(headCount, chips.length - (hasUnroomed ? 1 : 0));
    middle.sort((a: RoomChip, b: RoomChip): number => {
      const ai = order.has(a.name) ? (order.get(a.name) as number) : 9999;
      const bi = order.has(b.name) ? (order.get(b.name) as number) : 9999;
      return ai - bi;
    });
    const result: RoomChip[] = head;
    for (let i = 0; i < middle.length; i++) {
      result.push(middle[i]);
    }
    for (let i = 0; i < tail.length; i++) {
      result.push(tail[i]);
    }
    return result;
  }

  @Builder
  roomChipBar() {
    Row() {
      Scroll() {
        Row({ space: this.useOfficialHomeSkin() ? 8 : 18 }) {
          ForEach(this.roomChipsForBar(), (chip: RoomChip) => {
            this.roomChip(chip)
          }, (chip: RoomChip) => chip.key)
        }
        .height(38)
        .alignItems(VerticalAlign.Center)
        .padding({ left: 0, right: 0 })
      }
      .layoutWeight(1)
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
      .height(38)

      // 官方房间标签行右端的 ≡：进入房间管理
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.line_3_horizontal'))
          .fontSize(20)
          .fontColor([this.useLightHomeHeaderText() ? Color.White : HwColor.textSecondary])
      }
      .width(34)
      .height(38)
      .accessibilityText('房间管理')
      .onClick(() => {
        FeedbackLogService.recordOperation('UI', '首页房间行进入房间管理');
        this.getUIContext().getRouter().pushUrl({ url: 'pages/RoomsPage' });
      })
    }
    .width('100%')
    .height(38)
    .alignItems(VerticalAlign.Center)
  }

  private hasAnyLightOn(): boolean {
    for (let i = 0; i < this.allVisibleDevices.length; i++) {
      const device = this.allVisibleDevices[i];
      if (!device.online || !isLightDevice(device)) continue;
      const deviceCards = this.cardsFor(device);
      for (let j = 0; j < deviceCards.length; j++) {
        if (this.quickPowerStates[deviceCards[j].key] === true) return true;
      }
    }
    return false;
  }

  private roomChipsForBar(): RoomChip[] {
    const active = this.roomChips.filter((chip: RoomChip): boolean => chip.key === ROOM_ACTIVE_KEY);
    const rest = this.roomChips.filter((chip: RoomChip): boolean => chip.key !== ROOM_ACTIVE_KEY);
    if (!this.hasAnyLightOn()) return rest;
    return active.concat(rest);
  }

  @Builder
  homeHeader() {
    Column({ space: 6 }) {
      Row({ space: 14 }) {
        Row({ space: 6 }) {
          Text(this.pageTitle())
            .fontFamily(this.appFontFamily(this.pageTitle()))
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.useLightHomeHeaderText() ? Color.White : HwColor.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(14)
            .fontColor([this.useLightHomeHeaderText() ? '#D9FFFFFF' : HwColor.textSecondary])
        }
        .height(42)
        .alignItems(VerticalAlign.Center)
        .layoutWeight(1)
        .onClick(() => {
          FeedbackLogService.recordOperation('UI', '点击家庭名选择家庭');
          this.homeSheetKind = 'family'; this.showHomeSheet = true;
        })

        // 官方首页顶部四个无底线性图标：搜索 / 设备 / 消息 / ＋
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(22)
            .fontColor([this.useLightHomeHeaderText() ? Color.White : HwColor.textPrimary])
        }
        .width(34)
        .height(36)
        .onClick(() => {
          this.showHomeSearch = !this.showHomeSearch;
          if (this.showHomeSearch && this.homeLayout !== 'classic') {
            this.homeScroller.scrollEdge(Edge.Top);
          }
          if (!this.showHomeSearch && this.searchKeyword.length > 0) {
            this.searchKeyword = '';
            this.updateFilteredDevices();
          }
        })

        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.square_grid_2x2'))
            .fontSize(22)
            .fontColor([this.useLightHomeHeaderText() ? Color.White : HwColor.textPrimary])
        }
        .width(34)
        .height(36)
        .accessibilityText('房间与设备管理')
        .onClick(() => {
          FeedbackLogService.recordOperation('UI', '首页顶部进入房间管理');
          this.getUIContext().getRouter().pushUrl({ url: 'pages/RoomsPage' });
        })

        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.bell'))
            .fontSize(22)
            .fontColor([this.useLightHomeHeaderText() ? Color.White : HwColor.textPrimary])
        }
        .width(34)
        .height(36)
        .accessibilityText('消息')
        .onClick(() => {
          this.onTabSelected(2);
        })

        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(22)
            .fontColor([this.useLightHomeHeaderText() ? Color.White : HwColor.textPrimary])
        }
        .width(34)
        .height(36)
        .accessibilityText('设备排序与显示')
        .bindMenu(this.deviceSortMenu())
      }
      .width('100%')
      .height(48)
      .padding({ left: 20, right: this.homeLayout === 'classic' ? 20 : 12 })
      .alignItems(VerticalAlign.Center)

      if (this.homeLayout === 'rooms' && !this.showHomeSearch) {
        Column({ space: 2 }) {
          Text(this.findChip(this.selectedRoomKey)?.name ?? '全屋')
            .fontSize(31).fontColor(Color.White).fontWeight(FontWeight.Bold)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.sections.deviceCount + ' 台设备').fontSize(14).fontColor(Color.White)
        }
        .alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.End)
        .width('100%').height(this.roomPhotoHeight()).padding({ left: 22, bottom: 18, right: 20 })
      }
      if (this.homeLayout !== 'scenes' && this.roomChips.length > 1) {
        this.roomChipBar()
      }
    }
    .width('100%')
    .linearGradient({
      angle: 180,
      colors: this.homeLayout !== 'classic' || this.homeWallpapers['classic'] ? [[Color.Transparent, 0], [Color.Transparent, 1]] :
        this.hasCustomBackground()
        ? (this.isDarkMode ? [['#660C1117', 0.0], ['#000C1117', 1.0]] : [['#33F6F9FC', 0.0], ['#00F6F9FC', 1.0]])
        : (this.isDarkMode
          ? [['#FF191A1D', 0.0], ['#FF1E1F22', 0.86], ['#001E1F22', 1.0]]
          : [['#FFE3EEFA', 0.0], ['#FFE7F0FB', 0.86], ['#00E8F1FB', 1.0]])
    })
    .height(this.homeHeaderHeight())
    .padding({ top: this.statusBarHeight + 6, bottom: 4 })
  }

  @Styles
  overviewCardPressedStyle() {
    .backgroundColor(MijiaOverviewCardPressed)
  }

  /** 按设备型号/名称映射自定义双色质感图标 */
  private deviceFallbackIcon(device: XiaomiDevice): Resource {
    const text = `${device.model} ${device.name}`.toLowerCase();
    if (text.includes('fishbowl') || text.includes('fish-tank') || text.includes('鱼缸')) {
      return $r('app.media.ic_dev_fishbowl');
    }
    if (text.includes('light') || text.includes('lamp') || text.includes('bulb') || text.includes('灯')) {
      return $r('app.media.ic_dev_light');
    }
    if (text.includes('acpartner') || text.includes('airconditioner') || text.includes('air_conditioner') ||
      text.includes('空调')) {
      return $r('app.media.ic_dev_ac');
    }
    if (text.includes('airpurifier') || text.includes('air_purifier') || text.includes('humidifier') ||
      text.includes('净化') || text.includes('加湿') || text.includes('除湿')) {
      return $r('app.media.ic_dev_purifier');
    }
    if (text.includes('socket') || text.includes('plug') || text.includes('插座') || text.includes('排插')) {
      return $r('app.media.ic_dev_plug');
    }
    if (text.includes('camera') || text.includes('ipc') || text.includes('cctv') || text.includes('摄像头') ||
      text.includes('监控')) {
      return $r('app.media.ic_dev_camera');
    }
    if (text.includes('lock') || text.includes('门锁')) {
      return $r('app.media.ic_dev_lock');
    }
    if (text.includes('speaker') || text.includes('sound') || text.includes('aiplayer') || text.includes('音箱') ||
      text.includes('音响')) {
      return $r('app.media.ic_dev_speaker');
    }
    if (text.includes('curtain') || text.includes('窗帘')) {
      return $r('app.media.ic_dev_curtain');
    }
    if (isRouterDevice(device)) {
      return $r('app.media.ic_dev_router');
    }
    if (text.includes('sensor') || text.includes('传感器') || text.includes('感应')) {
      return $r('app.media.ic_dev_sensor');
    }
    return $r('app.media.ic_dev_generic');
  }

  /** 按设备型号/名称关键字映射系统符号，避免设备图标全是灯泡 */
  private deviceSymbol(device: XiaomiDevice): Resource {
    const text = `${device.model} ${device.name}`.toLowerCase();
    if (text.includes('fishbowl') || text.includes('fish-tank') || text.includes('鱼缸')) {
      return $r('sys.symbol.drop_fill');
    }
    if (text.includes('acpartner') || text.includes('airconditioner') || text.includes('air_conditioner') ||
      text.includes('空调')) {
      return $r('sys.symbol.snowflake');
    }
    if (text.includes('humidifier') || text.includes('dehumidifier') || text.includes('加湿') || text.includes('除湿')) {
      return $r('sys.symbol.drop_fill');
    }
    if (text.includes('airpurifier') || text.includes('air_purifier') || text.includes('净化')) {
      return $r('sys.symbol.air');
    }
    if (text.includes('vacuum') || text.includes('rockrobo') || text.includes('mop') || text.includes('扫地') ||
      text.includes('拖地')) {
      return $r('sys.symbol.robot');
    }
    if (text.includes('camera') || text.includes('ipc') || text.includes('cctv') || text.includes('摄像头') ||
      text.includes('监控')) {
      return $r('sys.symbol.video');
    }
    if (text.includes('lock') || text.includes('门锁')) {
      return $r('sys.symbol.lock');
    }
    if (text.includes('speaker') || text.includes('sound') || text.includes('aiplayer') || text.includes('play') ||
      text.includes('音箱') || text.includes('音响')) {
      return $r('sys.symbol.speaker');
    }
    if (text.includes('curtain') || text.includes('窗帘')) {
      return $r('sys.symbol.curtain');
    }
    if (text.includes('socket') || text.includes('plug') || text.includes('插座') || text.includes('排插')) {
      return $r('sys.symbol.power');
    }
    if (isRouterDevice(device)) {
      return $r('sys.symbol.wifi_router');
    }
    if (text.includes('washer') || text.includes('洗衣') || text.includes('烘干')) {
      return $r('sys.symbol.washer');
    }
    if (text.includes('projector') || text.includes('投影')) {
      return $r('sys.symbol.display');
    }
    if (text.includes('tv ') || text.endsWith('tv') || text.includes('television') || text.includes('电视')) {
      return $r('sys.symbol.display');
    }
    if (text.includes('fan') || text.includes('风扇')) {
      return $r('sys.symbol.wind');
    }
    if (text.includes('heater') || text.includes('暖') || text.includes('加热')) {
      return $r('sys.symbol.thermometer');
    }
    if (text.includes('bath') || text.includes('浴') || text.includes('热水器') || text.includes('花洒')) {
      return $r('sys.symbol.bath');
    }
    if (text.includes('toilet') || text.includes('马桶')) {
      return $r('sys.symbol.toilet');
    }
    if (text.includes('fridge') || text.includes('冰箱')) {
      return $r('sys.symbol.snowflake');
    }
    if (text.includes('kettle') || text.includes('烧水') || text.includes('水壶')) {
      return $r('sys.symbol.thermometer');
    }
    if (text.includes('bed') || text.includes('床')) {
      return $r('sys.symbol.moon_fill');
    }
    if (text.includes('sensor') || text.includes('传感器') || text.includes('感应')) {
      return $r('sys.symbol.signal');
    }
    if (text.includes('switch') || text.includes('开关')) {
      return $r('sys.symbol.light');
    }
    if (text.includes('lamp') || text.includes('light') || text.includes('yeelight') || text.includes('bulb') ||
      text.includes('灯')) {
      return $r('sys.symbol.lightbulb');
    }
    return $r('sys.symbol.lightbulb');
  }

  @Builder
  overviewCard($$: OverviewCardConfig) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        SymbolGlyph($$.icon).fontSize(18).fontColor([HwColor.primary])
        Text($$.title)
          .fontFamily(this.appFontFamily($$.title))
          .fontWeight(FontWeight.Medium)
          .fontSize(14)
          .fontColor(this.textSecondaryColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(VerticalAlign.Center)

      Text($$.rangeText)
        .fontFamily(this.appFontFamily($$.rangeText))
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.textPrimaryColor())
        .maxLines(1)
        .minFontSize(15)
        .maxFontSize(22)
        .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      if (this.infoShowMoreContent && $$.moreText.length > 0) {
        Text($$.moreText)
          .fontFamily(this.appFontFamily($$.moreText))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(this.textSecondaryColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 100 })
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.SpaceBetween)
    .padding(14)
    .borderRadius(20)
    .backgroundColor(deviceCardBackground(this.glassCardEnabled, this.isDarkMode, false))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
    .visualEffect(buildCardPointLightEffect(this.immersiveLightEnabled, this.isDarkMode))
    .stateStyles({
      pressed: { .opacity(0.84) },
      normal: { .opacity(1) }
    })
  }

  /** 设备加载中的骨架屏：先模拟概览卡占位（仅全屋视图），再模拟设备卡片布局的灰色占位块 */
  @Builder
  deviceGridSkeleton() {
    Flex({
      wrap: FlexWrap.Wrap,
      justifyContent: FlexAlign.SpaceBetween,
      alignItems: ItemAlign.Start
    }) {
      if (this.selectedRoomKey === ROOM_ALL_KEY) {
        ForEach(this.overviewSkeletonPlaceholders, (item: number) => {
          Column({ space: 8 }) {
            Column()
              .width(24)
              .height(24)
              .borderRadius(8)
              .backgroundColor('#5C6876')

            Column()
              .height(12)
              .borderRadius(4)
              .backgroundColor('#5C6876')
              .width('40%')

            Column()
              .height(22)
              .borderRadius(4)
              .backgroundColor('#5C6876')
              .width('62%')
          }
          .width('48.5%')
          .margin({ bottom: 12 })
          .constraintSize({ minHeight: 118 })
          .alignItems(HorizontalAlign.Start)
          .padding(12)
          .borderRadius(HwRadius.card)
          .backgroundColor(MijiaOverviewCard)
          .opacity(0.55)
        }, (item: number) => `overview_skeleton_${item}`)
      }
      ForEach(this.skeletonPlaceholders, (item: number) => {
        Column({ space: 10 }) {
          Row() {
            Column()
              .width(48)
              .height(48)
              .borderRadius(12)
              .backgroundColor('#5C6876')
            Blank()
          }
          .width('100%')

          Column()
            .height(14)
            .borderRadius(4)
            .backgroundColor('#5C6876')
            .width('72%')

          Column()
            .height(10)
            .borderRadius(4)
            .backgroundColor('#5C6876')
            .width('46%')
        }
        .width('48.5%')
        .margin({ bottom: 12 })
        .padding(12)
        .borderRadius(HwRadius.card)
        .backgroundColor(MijiaOverviewCard)
        .opacity(0.55)
      }, (item: number) => `skeleton_${item}`)
    }
    .width('100%')
  }

  private resolvedDeviceIcon(device: XiaomiDevice): string {
    if (device.icon.length > 0) {
      return device.icon;
    }
    const cached = this.deviceIconUrls[device.model];
    return cached !== undefined ? cached : '';
  }

  private loadDeviceIcons(devices: XiaomiDevice[]): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const nextUrls: Record<string, string> = {};
    const existingKeys = Object.keys(this.deviceIconUrls);
    for (let i = 0; i < existingKeys.length; i++) {
      nextUrls[existingKeys[i]] = this.deviceIconUrls[existingKeys[i]];
    }
    const toFetch: string[] = [];
    const seen = new Set<string>();
    let changed = false;
    for (let i = 0; i < devices.length; i++) {
      const device = devices[i];
      if (device.icon.length > 0 || device.model.length === 0 || seen.has(device.model)) {
        continue;
      }
      seen.add(device.model);
      const cached = deviceIconService.getCachedIconUrl(device.model, context);
      if (cached.length > 0) {
        if (nextUrls[device.model] !== cached) {
          nextUrls[device.model] = cached;
          changed = true;
        }
      } else if (!deviceIconService.hasCacheEntry(device.model, context)) {
        toFetch.push(device.model);
      }
    }
    if (changed) {
      this.deviceIconUrls = nextUrls;
      this.deviceIconVersion++;
    }
    if (toFetch.length === 0) {
      return;
    }
    this.fetchDeviceIconsInBatches(toFetch, context).catch(() => {
    });
  }

  private async fetchDeviceIconsInBatches(
    models: string[],
    context: common.UIAbilityContext
  ): Promise<void> {
    const batchSize = 4;
    for (let start = 0; start < models.length; start += batchSize) {
      const batch = models.slice(start, start + batchSize);
      const resolved = await Promise.all(batch.map(async (model: string): Promise<[string, string]> => {
        const url = await deviceIconService.resolveIconUrl(model, context);
        return [model, url];
      }));
      let batchChanged = false;
      const updated: Record<string, string> = {};
      const keys = Object.keys(this.deviceIconUrls);
      for (let i = 0; i < keys.length; i++) {
        updated[keys[i]] = this.deviceIconUrls[keys[i]];
      }
      for (let i = 0; i < resolved.length; i++) {
        const model = resolved[i][0];
        const url = resolved[i][1];
        if (url.length > 0 && updated[model] !== url) {
          updated[model] = url;
          batchChanged = true;
        }
      }
      if (batchChanged) {
        this.deviceIconUrls = updated;
        this.deviceIconVersion++;
      }
    }
  }

  private homeManualScenes(): XiaomiScene[] {
    return this.scenes.filter((s: XiaomiScene): boolean => s.type === 'manual');
  }

  private hasOverviewMetric(text: string): boolean {
    const trimmed = text.trim();
    return trimmed.length > 0 && trimmed !== '--';
  }

  private hasAnyOverviewCard(): boolean {
    return this.hasOverviewMetric(this.temperatureRangeText) ||
      this.hasOverviewMetric(this.humidityRangeText) ||
      this.hasOverviewMetric(this.pm25RangeText) ||
      (this.homeLayout !== 'scenes' && this.onDeviceCount > 0);
  }

  private sceneRoomMenu(): MenuElement[] {
    return this.roomChips.filter(chip => chip.key !== ROOM_ACTIVE_KEY).map((chip: RoomChip): MenuElement => {
      return {
        value: (chip.key === this.selectedRoomKey && !this.offlineOnly ? '✓ ' : '') + chip.name,
        action: () => this.selectRoom(chip.key)
      };
    });
  }

  private sceneFilterTitle(key: string, offline: boolean): string {
    if (offline) return '离线 ' + this.devices.filter(device => !device.online).length;
    if (key === ROOM_ACTIVE_KEY) {
      return '开启中 ' + this.devices.filter(device => device.online &&
        this.cardsFor(device).some(card => this.quickPowerStates[card.key])).length;
    }
    return '全部设备';
  }

  @Builder
  sceneFilter(key: string, offline: boolean) {
    Column({ space: 8 }) {
      Text(this.sceneFilterTitle(key, offline)).fontSize(15).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontWeight(this.selectedRoomKey === key && this.offlineOnly === offline ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.selectedRoomKey === key && this.offlineOnly === offline ? HwColor.textPrimary : HwColor.textSecondary)
      Row().width(35).height(3).borderRadius(2)
        .backgroundColor(this.selectedRoomKey === key && this.offlineOnly === offline ? '#21C2FE' : Color.Transparent)
    }
    .height(44).justifyContent(FlexAlign.End).flexShrink(1)
    .onClick(() => this.selectRoom(key, offline))
  }

  @Builder
  sceneFilters() {
    Row({ space: 22 }) {
      this.sceneFilter(ROOM_ALL_KEY, false)
      this.sceneFilter(ROOM_ACTIVE_KEY, false)
      if (!this.hideOfflineDevices) {
        this.sceneFilter(ROOM_ALL_KEY, true)
      }
      Blank().layoutWeight(1)
      Row({ space: 3 }) {
        if (this.selectedRoomKey !== ROOM_ALL_KEY && this.selectedRoomKey !== ROOM_ACTIVE_KEY) {
          Text(this.findChip(this.selectedRoomKey)?.name ?? '').fontColor(HwColor.accentText)
            .fontSize(13).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 60 })
        }
        SymbolGlyph($r('sys.symbol.funnel')).fontSize(18).fontColor([HwColor.textPrimary])
      }.height(44).padding({ left: 4, right: 5 }).accessibilityText('筛选房间')
      .bindMenu(this.sceneRoomMenu())
    }
    .width('100%').padding({ left: 6 })
    .border({ width: { bottom: 0.5 }, color: this.isDarkMode ? '#24FFFFFF' : '#12000000' })
    .backgroundColor(this.isDarkMode ? HwColor.backgroundDark : HwColor.surface)
    .onAreaChange((_old: Area, area: Area) => {
      this.sceneFilterTop = Number(area.position.y);
    })
    .translate({ y: this.sceneFilterOffset }).zIndex(1)
  }

  private nightScene(name: string): boolean {
    return name.includes('晚') || name.includes('睡') || name.includes('夜');
  }

  @Builder
  largeScene(name: string, run: () => void, local?: LocalScene) {
    Stack({ alignContent: Alignment.BottomEnd }) {
      if (this.homeLayout === 'scenes') {
        Image(wallpaperSource(this.nightScene(name) ? 'moon' : 'sunset', 'scenes', this.isDarkMode))
          .width('100%').height('100%').objectFit(ImageFit.Cover).accessibilityLevel('no')
      } else {
        Column().width('100%').height('100%')
          .linearGradient({ angle: 120, colors: !this.isDarkMode ?
            (this.nightScene(name) ? [['#4384B4', 0], ['#2C6599', 1]] : [['#B87344', 0], ['#965434', 1]]) : this.nightScene(name) ?
            [['#2B2C30', 0], ['#141518', 1]] : [['#764E34', 0], ['#1F1E1D', 1]] })
      }
      Row({ space: 10 }) {
        if (this.homeLayout === 'rooms') {
          SymbolGlyph(this.nightScene(name) ? $r('sys.symbol.moon_fill') : $r('sys.symbol.house'))
            .fontSize(21).fontColor([Color.White])
        }
        Text(name).fontFamily(this.appFontFamily(name)).fontSize(this.homeLayout === 'rooms' ? 14 : 16)
          .fontWeight(FontWeight.Medium).fontColor(Color.White).maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      }
      .width('100%').height('100%').alignItems(this.homeLayout === 'rooms' ? VerticalAlign.Center : VerticalAlign.Bottom)
      .padding({ left: 14, right: 46, bottom: this.homeLayout === 'rooms' ? 0 : 15 })
      .linearGradient({ angle: 180, colors: this.homeLayout === 'rooms' ? [[Color.Transparent, 0], [Color.Transparent, 1]] :
        [['#00000000', 0.35], [this.isDarkMode ? '#F0121214' : '#CC153147', 1]] })
      .onClick(() => {
        if (local) {
          this.getUIContext().showAlertDialog({
            title: name,
            message: local.actions.map(action => action.deviceName + ' · ' + action.label +
              ' ' + (action.valueText || String(action.value))).join('\n'),
            confirm: { value: '关闭', action: () => {} }
          });
        } else {
          run();
        }
      })
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.play_fill')).fontSize(12).fontColor([Color.White])
      }.width(26).height(26).padding(0).backgroundColor('#40FFFFFF').margin({ right: 11, bottom: this.homeLayout === 'rooms' ? 14 : 12 })
      .responseRegion({ x: -11, y: -11, width: 48, height: 48 })
      .accessibilityText('执行场景，' + name)
      .onClick(() => {
        Haptic.soft();
        run();
      })
    }
    .width(Math.min(260, Math.max(135, (this.screenWidthVp - 36) / 2)))
    .height(this.homeLayout === 'rooms' ? 54 : Math.min(178, Math.max(96, (this.screenWidthVp - 36) / 2.9)))
    .borderRadius(16).clip(true).border({ width: 0.5, color: '#28FFFFFF' })
  }

  @Builder
  largeSceneStrip() {
    if (this.homeManualScenes().length > 0 || this.localScenes.length > 0) {
      if (this.homeLayout === 'scenes') {
        Row() {
          Text('常用场景').fontSize(18).fontWeight(FontWeight.Bold).fontColor(HwColor.textPrimary)
          Blank().layoutWeight(1)
          Row({ space: 4 }) {
            Text('全部').fontSize(13).fontColor(HwColor.textSecondary)
            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(12).fontColor([HwColor.textSecondary])
          }.height(36).onClick(() => { this.tabsController.changeIndex(1); })
        }.width('100%').padding({ left: 6, right: 4 }).margin({ top: 4 })
      }
      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.homeManualScenes(), (scene: XiaomiScene) => {
            this.largeScene(scene.name, () => this.runSceneById(scene))
          }, (scene: XiaomiScene) => scene.sceneId + '_' + scene.name)
          ForEach(this.localScenes, (scene: LocalScene) => {
            this.largeScene(scene.name, () => this.execLocalScene(scene), scene)
          }, (scene: LocalScene) => scene.sceneId + '_' + scene.name)
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
    }
  }

  @Builder
  homeSceneShortcutStrip() {
    if (this.homeManualScenes().length > 0 || this.localScenes.length > 0) {
      Scroll() {
        Row({ space: 10 }) {
          ForEach(this.homeManualScenes(), (scene: XiaomiScene) => {
            Row({ space: 8 }) {
              SymbolGlyph(scene.name.includes('晚安') || scene.name.includes('睡')
                ? $r('sys.symbol.moon_fill') : $r('sys.symbol.bolt_fill')).fontSize(18).fontColor([HwColor.primary])
              Text(scene.name)
                .fontFamily(this.appFontFamily(scene.name))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.textPrimaryColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .height(44)
            .padding({ left: 16, right: 18 })
            .borderRadius(16)
            .backgroundColor(deviceCardBackground(this.glassCardEnabled, this.isDarkMode, false))
            .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
            .border({
              width: cardGlassBorderWidth(this.glassCardEnabled),
              color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
            })
            .visualEffect(buildCardPointLightEffect(this.immersiveLightEnabled, this.isDarkMode))
            .attributeModifier(pillMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode))
            .alignItems(VerticalAlign.Center)
            .stateStyles({
              pressed: { .opacity(0.75) },
              normal: { .opacity(1) }
            })
            .onClick(() => {
              Haptic.soft();
              this.runSceneById(scene);
            })
          }, (scene: XiaomiScene) => `hs_${scene.sceneId}`)

          ForEach(this.localScenes, (scene: LocalScene) => {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.bolt_fill')).fontSize(18).fontColor([HwColor.primary])
              Text(scene.name)
                .fontFamily(this.appFontFamily(scene.name))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.textPrimaryColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .height(44)
            .padding({ left: 16, right: 18 })
            .borderRadius(16)
            .backgroundColor(deviceCardBackground(this.glassCardEnabled, this.isDarkMode, false))
            .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
            .border({
              width: cardGlassBorderWidth(this.glassCardEnabled),
              color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
            })
            .visualEffect(buildCardPointLightEffect(this.immersiveLightEnabled, this.isDarkMode))
            .attributeModifier(pillMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode))
            .alignItems(VerticalAlign.Center)
            .stateStyles({
              pressed: { .opacity(0.75) },
              normal: { .opacity(1) }
            })
            .onClick(() => {
              Haptic.soft();
              this.execLocalScene(scene);
            })
          }, (scene: LocalScene) => `hl_${scene.sceneId}`)
        }
        .alignItems(VerticalAlign.Center)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
      .width('100%')
    }
  }

  private quickStatus(card: HomeCard): string {
    if (!card.device.online) {
      return '离线';
    }
    if (this.quickModeVersion >= 0 && this.isWirelessCard(card)) {
      return this.quickPending.includes(card.key) ? '发送中' : '单击操作';
    }
    if (this.quickPending.includes(card.key) && !this.confirmedPower.has(card.key)) {
      return '同步中';
    }
    const state = this.quickPowerStates[card.key];
    if (state !== undefined && !this.confirmedPower.has(card.key)) {
      return state ? '上次开启' : '上次关闭';
    }
    return state === undefined ? '待刷新' : (state ? '已开启' : '已关闭');
  }

  /** 官方首页卡片第二行读数：温湿度计等环境设备的当前温度/湿度/PM2.5（取自已加载的信息指标） */
  private deviceReadoutText(did: string): string {
    let text = '';
    for (let i = 0; i < this.temperatureDevices.length; i++) {
      if (this.temperatureDevices[i].did === did) {
        text = this.temperatureDevices[i].valueText;
        break;
      }
    }
    for (let i = 0; i < this.humidityDevices.length; i++) {
      if (this.humidityDevices[i].did === did) {
        text = text.length > 0 ? text + ' ' + this.humidityDevices[i].valueText : this.humidityDevices[i].valueText;
        break;
      }
    }
    if (text.length === 0) {
      for (let i = 0; i < this.pm25Devices.length; i++) {
        if (this.pm25Devices[i].did === did) {
          text = 'PM2.5 ' + this.pm25Devices[i].valueText;
          break;
        }
      }
    }
    // 官方读数文案用单字符温标符号（如 27.6℃ 63%）
    return text.split('°C').join('℃').split('°F').join('℉');
  }

  @Builder
  deviceGridCard(device: XiaomiDevice, card: HomeCard, appearance: string) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column() {
        HomeDeviceCard({
        appearance: appearance === 'classic' && this.useOfficialHomeSkin() ? 'official' : appearance,
        router: isRouterDevice(device),
        displayName: this.cardName(card),
        locationText: this.cardLocation(card),
        statusText: this.quickStatus(card),
        readoutText: this.useOfficialHomeSkin() ? this.deviceReadoutText(device.did) : '',
        showStatus: !device.online,
        iconUrl: this.deviceIconVersion >= 0 ? this.resolvedDeviceIcon(device) : '',
        fallbackIcon: this.deviceFallbackIcon(device),
        online: device.online,
        isFavorite: this.isFavoriteDevice(device.did),
        hasQuickSwitch: this.quickPowerVersion >= 0 && this.hasQuickSwitch(card),
        routerReading: device.online ? this.routerReadings[device.did] : undefined,
        isPowerKnown: this.quickPowerVersion >= 0 && this.quickPowerStates[card.key] !== undefined && this.confirmedPower.has(card.key),
        isPowerOn: this.quickPowerStates[card.key] === true,
        isPending: this.quickPending.includes(card.key),
        isWirelessSwitch: this.quickModeVersion >= 0 && this.isWirelessCard(card),
        airerMotionKind: this.airerStatusMap[device.did] ?? '',
        airerBusy: this.airerBusyDids.includes(device.did),
        isDarkMode: this.isDarkMode,
        glassCardEnabled: this.glassCardEnabled,
        immersiveLightEnabled: this.immersiveLightEnabled,
        leftHandMode: this.homeLeftHandMode,
        nameFontFamily: this.appFontFamily(this.cardName(card)),
        textPrimaryColor: this.homeLayout === 'scenes' && this.isDarkMode ? '#F6F9FF' : this.textPrimaryColor(),
        textSecondaryColor: this.homeLayout === 'scenes' && this.isDarkMode ? '#C4CEDB' : this.textSecondaryColor(),
        onOpen: () => {
          Haptic.soft();
          FeedbackLogService.recordOperation('UI', `点击设备 did=${device.did}`);
          this.pageInfos.pushPathByName('deviceDetail', new DeviceDetailRouteParam(device.did));
        },
        onToggle: () => {
          this.toggleQuickSwitch(card);
        },
        onAirerCommand: (kind: string) => {
          this.controlHomeAirer(device, kind);
        }
        })
      }
      .width('100%')
      .hitTestBehavior(this.cardSortMode ? HitTestMode.None : HitTestMode.Default)
      if (this.cardSortMode) {
        this.homeCardOverlay(card)
      }
    }
    .width('100%')
    .opacity(this.draggingCardKey === card.key ? 0 : 1)
    .bindContextMenu(this.deviceContextMenu(device, card),
      this.cardSortMode ? ResponseType.RightClick : ResponseType.LongPress)
    .draggable(this.cardSortMode && !this.showHomeSearch)
    .dragPreviewOptions({
      mode: [DragPreviewMode.DISABLE_SCALE, DragPreviewMode.ENABLE_DEFAULT_SHADOW]
    })
    .onDragStart((_event: DragEvent) => {
      this.beginHomeCardDrag(card);
      return { builder: () => { this.cardDragPreview(card) } };
    })
    .onDragEnter((event: DragEvent) => {
      event.setResult(DragResult.DROP_ENABLED);
      this.reorderHomeCardBefore(card);
    })
    .onDrop((event: DragEvent) => {
      event.setResult(DragResult.DRAG_SUCCESSFUL);
      this.finishHomeCardDrag();
    })
    .onDragEnd((_event: DragEvent) => {
      this.finishHomeCardDrag();
    })
  }

  @Builder
  officialOverviewPill(icon: Resource, value: string) {
    Column({ space: 6 }) {
      SymbolGlyph(icon)
        .fontSize(20)
        .fontColor(['#FFFFFF'])
      Text(value)
        .fontFamily(this.appFontFamily(value))
        .fontWeight(FontWeight.Medium)
        .fontSize(12)
        .fontColor('#F0FFFFFF')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
    }
    .layoutWeight(1)
    .height(60)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 6, right: 6 })
    .borderRadius(16)
    .backgroundColor('#E6152532')
  }

  /** 在线灯光状态文案：无在线灯光返回空串 */
  private officialLightPillText(): string {
    let total = 0;
    let on = 0;
    for (let i = 0; i < this.allVisibleDevices.length; i++) {
      const device = this.allVisibleDevices[i];
      if (!device.online || !isLightDevice(device)) {
        continue;
      }
      const cards = this.cardsFor(device);
      let hasState = false;
      for (let j = 0; j < cards.length; j++) {
        const key = cards[j].key;
        if (this.quickPowerStates[key] === undefined) {
          continue;
        }
        hasState = true;
        if (this.confirmedPower.has(key) && this.quickPowerStates[key] === true) {
          on++;
          break;
        }
      }
      if (hasState) {
        total++;
      }
    }
    if (total === 0) {
      return '';
    }
    if (on === 0) {
      return '灯全关着';
    }
    if (on === total) {
      return '灯全开着';
    }
    return `${on} 盏灯亮着`;
  }

  /** 官方胶囊：按品类统计开启中的在线设备数（purifier=空气净化器，fan=风扇） */
  private officialRunningCount(kind: string): number {
    let count = 0;
    for (let i = 0; i < this.allVisibleDevices.length; i++) {
      const device = this.allVisibleDevices[i];
      if (!device.online) {
        continue;
      }
      const text = `${device.model} ${device.name} ${device.urn}`.toLowerCase();
      const matched = kind === 'purifier'
        ? (text.includes('airpurifier') || text.includes('purifier') || text.includes('净化器') || text.includes('空气净化'))
        : (text.includes('.fan.') || text.includes('fan.f') || text.includes('电风扇') || text.includes('循环扇') || text.includes('吹风'));
      if (matched && this.anyKeyOn(device)) {
        count++;
      }
    }
    return count;
  }

  private officialConsumableCount(): number {
    return this.alerts.filter((alert: AlertItem): boolean => alert.type === 'consumable').length;
  }

  private officialAirQualityLabel(): string {
    const cleaned = this.pm25RangeText.replace(/[^0-9.~]/g, '');
    if (cleaned.length === 0) {
      return '';
    }
    const parts = cleaned.split('~');
    const highest = Number(parts[parts.length - 1]);
    if (Number.isNaN(highest)) {
      return '';
    }
    if (highest <= 35) {
      return '优';
    }
    if (highest <= 75) {
      return '良';
    }
    if (highest <= 115) {
      return '轻度污染';
    }
    if (highest <= 150) {
      return '中度污染';
    }
    return '重度污染';
  }

  private hasAnyOfficialPill(): boolean {
    return this.hasOverviewMetric(this.temperatureRangeText) ||
      this.hasOverviewMetric(this.humidityRangeText) ||
      this.hasOverviewMetric(this.pm25RangeText) ||
      this.officialLightPillText().length > 0 ||
      this.officialConsumableCount() > 0 ||
      this.officialRunningCount('purifier') > 0 ||
      this.officialRunningCount('fan') > 0;
  }

  @Builder
  officialOverviewRow() {
    // 官方首页概览行：温度范围 / 湿度范围 / 灯光状态 / 净化中（无净化时依次回退空气质量、耗材不足、吹风中）
    Row({ space: 8 }) {
      if (this.hasOverviewMetric(this.temperatureRangeText)) {
        this.officialOverviewPill($r('sys.symbol.thermometer'), this.temperatureRangeText)
      }
      if (this.hasOverviewMetric(this.humidityRangeText)) {
        this.officialOverviewPill($r('sys.symbol.drop_fill'), this.humidityRangeText)
      }
      if (this.officialLightPillText().length > 0) {
        this.officialOverviewPill($r('sys.symbol.lightbulb_fill'), this.officialLightPillText())
      }
      if (this.officialRunningCount('purifier') > 0) {
        this.officialOverviewPill($r('sys.symbol.air'), '净化中')
      } else if (this.hasOverviewMetric(this.pm25RangeText)) {
        this.officialOverviewPill($r('sys.symbol.archivebox'),
          this.officialAirQualityLabel().length > 0 ? '空气' + this.officialAirQualityLabel() : this.pm25RangeText)
      } else if (this.officialConsumableCount() > 0) {
        this.officialOverviewPill($r('sys.symbol.archivebox'), '耗材不足')
      } else if (this.officialRunningCount('fan') > 0) {
        this.officialOverviewPill($r('sys.symbol.wind'), '吹风中')
      }
    }
    .width('100%')
    .padding({ left: 4, right: 4 })
  }

  @Builder
  homeTabContent() {
    Column({ space: this.homeLayout === 'classic' ? 12 : 10 }) {
      Blank().height(this.isWideScreen ? 12 : (this.isWearable ? this.topOffset() : 4))

      if (!this.isWearable && this.roomChips.length > 1) {
        this.roomChipBar()
      }

      if (this.showHomeSearch || this.searchKeyword.length > 0) {
        Search({ value: this.searchKeyword, placeholder: '搜索设备名称、型号或房间' })
          .id('homeSearch')
          .width('100%')
          .height(48)
          .textFont({ size: 14 })
          .placeholderFont({ size: 14 })
          .fontColor(this.textPrimaryColor())
          .placeholderColor(this.textSecondaryColor())
          .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
          .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
          .border({
            width: cardGlassBorderWidth(this.glassCardEnabled),
            color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
          })
          .borderRadius(24)
          .clip(true)
          .attributeModifier(pillMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode))
          .onChange((value: string) => {
            this.searchKeyword = value;
            this.updateFilteredDevices();
          })
      }

      if (this.loading) {
        this.deviceGridSkeleton()
      }
      if (this.errorMessage.length > 0) {
        Text(this.errorMessage)
          .fontFamily(this.appFontFamily(this.errorMessage))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(HwColor.danger)
      }
      if (this.statusMessage.length > 0) {
        Text(this.statusMessage)
          .fontFamily(this.appFontFamily(this.statusMessage))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(HwColor.primary)
      }
      if (this.homeLayout === 'classic' && this.showOverviewCards && !this.offlineOnly &&
        this.selectedRoomKey === ROOM_ALL_KEY && this.searchKeyword.trim().length === 0 &&
        this.hasAnyOfficialPill()) {
        this.officialOverviewRow()
      }
      if (this.homeLayout === 'scenes') {
        if (!this.searchKeyword.trim()) {
          this.largeSceneStrip()
        }
        this.sceneFilters()
      }

      if (!this.loading && this.errorMessage.length === 0 && this.sections.deviceCount === 0) {
        Text(this.searchKeyword.trim().length > 0 ? '没有匹配的设备，换个关键词试试' : (this.offlineOnly ? '没有离线设备' : (this.selectedRoomKey === ROOM_ALL_KEY ? '没有设备' : '该房间暂无设备')))
          .fontFamily(this.appFontFamily(this.searchKeyword.trim().length > 0 ? '没有匹配的设备，换个关键词试试' : (this.offlineOnly ? '没有离线设备' : (this.selectedRoomKey === ROOM_ALL_KEY ? '没有设备' : '该房间暂无设备'))))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(this.homeLayout === 'scenes' && this.isDarkMode ? '#BACADA' : this.textSecondaryColor())
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 24, bottom: 24 })
      }

      if (this.homeLayout === 'rooms') {
        this.featuredTanks()
      }
      if (this.selectedRoomKey === ROOM_ALL_KEY && this.searchKeyword.trim().length === 0) {
        if (this.homeLayout === 'classic') {
          this.homeSceneShortcutStrip()
        } else if (this.homeLayout === 'rooms' && this.sections.featured.length > 0) {
          this.largeSceneStrip()
        }
      }
      if (this.homeLayout !== 'rooms') {
        this.featuredTanks()
      }

      if (this.sections.regular.length > 0) {
        if (this.homeLayout === 'classic') {
          this.homeDeviceGrid()
        } else {
          if (this.homeLayout === 'rooms' && !this.sections.featured.length) {
            Row() {
              Text('设备').fontSize(18).fontWeight(FontWeight.Bold).fontColor(HwColor.textPrimary)
              Blank().layoutWeight(1)
              Row({ space: 6 }) {
                Text(this.deviceSortMode === 'room' ? '按房间分组' : (this.deviceSortMode === 'name' ? '按名称' : '在线优先'))
                  .fontSize(13).fontColor(HwColor.textSecondary)
                SymbolGlyph($r('sys.symbol.line_3_horizontal')).fontSize(13).fontColor([HwColor.textSecondary])
              }.height(36).bindMenu(this.deviceSortMenu())
            }.width('100%').padding({ left: 6, right: 6 })
          }
          this.deviceRows(false)
        }
      }
      if (this.sections.offline.length > 0) {
        this.offlineGroup()
      }
      if (this.homeLayout === 'rooms' && !this.sections.featured.length &&
        this.selectedRoomKey === ROOM_ALL_KEY && !this.searchKeyword.trim()) {
        this.largeSceneStrip()
      }
      if (this.showOverviewCards && this.homeLayout !== 'classic' && !this.offlineOnly && this.selectedRoomKey === ROOM_ALL_KEY &&
        this.searchKeyword.trim().length === 0 && this.hasAnyOverviewCard()) {
        Flex({
          wrap: FlexWrap.Wrap,
          justifyContent: FlexAlign.SpaceBetween,
          alignItems: ItemAlign.Start
        }) {
          if (this.hasOverviewMetric(this.temperatureRangeText)) {
            Column() {
              this.overviewCard({
                title: '温度',
                rangeText: this.temperatureRangeText,
                moreText: this.temperatureMoreText,
                sheetIndex: 0,
                icon: $r('sys.symbol.thermometer')
              })
            }
            .width('48.5%')
            .margin({ bottom: 12 })
            .onClick(() => {
              this.showTemperatureSheet = true;
            })
            .bindSheet(this.showTemperatureSheet, this.temperatureDeviceSheet(),
              immersiveSheetOptions(SheetSize.FIT_CONTENT, () => { this.showTemperatureSheet = false; }))
          }

          if (this.hasOverviewMetric(this.humidityRangeText)) {
            Column() {
              this.overviewCard({
                title: '湿度',
                rangeText: this.humidityRangeText,
                moreText: this.humidityMoreText,
                sheetIndex: 1,
                icon: $r('sys.symbol.drop_fill')
              })
            }
            .width('48.5%')
            .margin({ bottom: 12 })
            .onClick(() => {
              this.showHumiditySheet = true;
            })
            .bindSheet(this.showHumiditySheet, this.humidityDeviceSheet(),
              immersiveSheetOptions(SheetSize.FIT_CONTENT, () => { this.showHumiditySheet = false; }))
          }

          if (this.hasOverviewMetric(this.pm25RangeText)) {
            Column() {
              this.overviewCard({
                title: 'PM2.5',
                rangeText: this.pm25RangeText,
                moreText: this.pm25MoreText,
                sheetIndex: 2,
                icon: $r('sys.symbol.archivebox')
              })
            }
            .width('48.5%')
            .margin({ bottom: 12 })
            .onClick(() => {
              this.showPm25Sheet = true;
            })
            .bindSheet(this.showPm25Sheet, this.pm25DeviceSheet(),
              immersiveSheetOptions(SheetSize.FIT_CONTENT, () => { this.showPm25Sheet = false; }))
          }

          if (this.homeLayout !== 'scenes' && this.onDeviceCount > 0) {
            Column() {
              this.overviewCard({
                title: '开启中',
                rangeText: `${this.onDeviceCount} 台`,
                moreText: '',
                sheetIndex: 3,
                icon: $r('sys.symbol.power')
              })
            }
            .width('48.5%')
            .margin({ bottom: 12 })
            .onClick(() => {
              this.showOnSheet = true;
            })
            .bindSheet(this.showOnSheet, this.onDeviceSheet(),
              immersiveSheetOptions(SheetSize.FIT_CONTENT, () => { this.showOnSheet = false; }))
          }
        }
        .width('100%')
      }

      Blank()
        .height(this.isWideScreen ? 24 : BOTTOM_BAR_HEIGHT + BOTTOM_BAR_MARGIN + this.navigationBarHeight + 24)
    }
    .width('100%')
    .constraintSize({
      maxWidth: this.isWideScreen ? MAX_CONTENT_WIDTH : '100%'
    })
    .padding({ left: this.homeLayout === 'classic' ? this.contentPadding() : 14,
      right: this.homeLayout === 'classic' ? this.contentPadding() : 14 })
    .bindSheet(this.showRenameSheet, this.renameDeviceSheet(),
      immersiveSheetOptions(SheetSize.FIT_CONTENT, () => { this.showRenameSheet = false; }))
  }

  private cardIdentity(card: HomeCard): string {
    return `${card.key}_${card.device.online}_${card.device.name}_${card.device.roomId}_${card.device.roomName}`;
  }

  @Builder
  featuredTanks() {
    ForEach(this.sections.featured, (card: HomeCard) => {
      this.deviceGridCard(card.device, card, 'tank')
    }, (card: HomeCard) => this.cardIdentity(card))
  }

  @Builder
  deviceRows(offline: boolean) {
    Column() {
      ForEach(offline ? this.sections.offline : this.sections.regular, (card: HomeCard, index: number) => {
        if (index > 0) {
          Divider().color(this.isDarkMode ? '#18FFFFFF' : '#12000000').margin({ left: 16, right: 16 })
        }
        this.deviceGridCard(card.device, card, this.homeLayout)
      }, (card: HomeCard, index: number) => this.homeLayout + '_' + index + '_' + this.cardIdentity(card))
    }
    .width('100%').borderRadius(16).clip(true)
    .linearGradient({ angle: 135, colors: this.isDarkMode
      ? [['#17283B', 0], ['#0D1B2D', 1]] : [[HwColor.surface, 0], [HwColor.surface, 1]] })
  }

  @Builder
  offlineGroup() {
    Column() {
      Row({ space: 10 }) {
        ForEach(this.sections.offline.slice(0, 2), (card: HomeCard) => {
          Image(this.resolvedDeviceIcon(card.device) || this.deviceFallbackIcon(card.device))
            .width(36).height(36).objectFit(ImageFit.Contain)
            .opacity(0.7).accessibilityLevel('no')
        }, (card: HomeCard) => this.cardIdentity(card))
        Text(this.sections.offlineCount + ' 台离线设备').fontSize(14)
          .fontColor(this.isDarkMode ? Color.White : HwColor.textPrimary).layoutWeight(1)
        SymbolGlyph(this.offlineExpanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
          .fontSize(16).fontColor([this.isDarkMode ? '#C4CEDB' : HwColor.textSecondary])
      }
      .width('100%').height(64).padding({ left: 16, right: 16 })
      .onClick(() => { this.offlineExpanded = !this.offlineExpanded; })
      if (this.offlineExpanded) {
        this.deviceRows(true)
      }
    }.width('100%').borderRadius(16).linearGradient({ angle: 135, colors: this.isDarkMode
      ? [['#17283B', 0], ['#0D1B2D', 1]] : [[HwColor.surface, 0], [HwColor.surface, 1]] })
  }

  @Builder
  homeDeviceGrid() {
    Flex({
      wrap: FlexWrap.Wrap,
      justifyContent: FlexAlign.SpaceBetween,
      alignItems: ItemAlign.Start
    }) {
      ForEach(this.classicGridCards(), (card: HomeCard) => {
        if (isAirer(card.device)) {
          Column() {
            this.deviceGridCard(card.device, card, 'airer')
          }
          .width('100%')
          .margin({ bottom: 12 })
        } else {
          Column() {
            this.deviceGridCard(card.device, card, 'classic')
          }
          .width('48.5%')
          .margin({ bottom: 12 })
        }
      }, (card: HomeCard) => this.cardIdentity(card))
    }
    .width('100%')
  }

  /** 晾衣架大卡保持原顺序；若它前面一行只占了一格，用其后的下一张普通卡片补满该行。 */
  private classicGridCards(): HomeCard[] {
    let source = this.sections.regular.slice();
    if (this.deviceSortMode === 'room') {
      const roomRank = new Map<string, number>();
      for (let i = 0; i < this.roomChips.length; i++) {
        roomRank.set(this.roomChips[i].name, i);
      }
      source.sort((a: HomeCard, b: HomeCard): number => {
        const aName = this.cardLocation(a);
        const bName = this.cardLocation(b);
        const aRank = roomRank.has(aName) ? roomRank.get(aName) as number : 9999;
        const bRank = roomRank.has(bName) ? roomRank.get(bName) as number : 9999;
        if (aRank !== bRank) return aRank - bRank;
        return aName.localeCompare(bName, 'zh-CN');
      });
    }
    source = this.applyHomeCardOrder(source);
    const result: HomeCard[] = [];
    let columns = 0;
    for (let i = 0; i < source.length; i++) {
      const card = source[i];
      if (isAirer(card.device)) {
        if (columns === 1) {
          let fillerIndex = i + 1;
          while (fillerIndex < source.length && isAirer(source[fillerIndex].device)) {
            fillerIndex++;
          }
          if (fillerIndex < source.length) {
            result.push(source[fillerIndex]);
            source.splice(fillerIndex, 1);
            columns = 0;
          }
        }
        result.push(card);
        columns = 0;
      } else {
        result.push(card);
        columns = (columns + 1) % 2;
      }
    }
    return result;
  }

  @Builder
  mineCustomIconRow(icon: Resource, label: string, onTap: () => void, trailing: string = '') {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(icon).fontSize(22).fontColor([HwColor.primary])
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .backgroundColor(HwColor.accentFill)

      Text(label)
        .fontFamily(this.appFontFamily(label))
        .fontWeight(FontWeight.Medium)
        .fontSize(16)
        .fontColor(HwColor.textPrimary)
        .layoutWeight(1)

      if (trailing.length > 0) {
        Text(trailing)
          .fontFamily(this.appFontFamily(trailing))
          .fontWeight(this.appFontWeight())
          .fontSize(13)
          .fontColor(HwColor.danger)
          .margin({ right: 2 })
      }

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([HwColor.textSecondary])
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Center)
    .stateStyles({
      pressed: { .backgroundColor(MijiaOverviewCardPressed) },
      normal: { .backgroundColor(Color.Transparent) }
    })
    .onClick(onTap)
  }

  @Builder
  mineMenuRow(symbol: Resource, label: string, onTap: () => void) {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(symbol)
          .fontSize(18)
          .fontColor([HwColor.primary])
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .backgroundColor(HwColor.accentFill)

      Text(label)
        .fontFamily(this.appFontFamily(label))
        .fontWeight(FontWeight.Medium)
        .fontSize(16)
        .fontColor(HwColor.textPrimary)
        .layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([HwColor.textSecondary])
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Center)
    .stateStyles({
      pressed: { .backgroundColor(MijiaOverviewCardPressed) },
      normal: { .backgroundColor(Color.Transparent) }
    })
    .onClick(onTap)
  }

  @Builder
  mineTabContent() {
    Column({ space: 14 }) {
      Blank().height(this.isWideScreen ? 12 : (this.isWearable ? this.topOffset() : 8))

      Column({ space: 0 }) {
        Row({ space: 14 }) {
          if (this.accountAvatarUrl.length > 0) {
            Image(this.accountAvatarUrl)
              .width(56)
              .height(56)
              .borderRadius(28)
              .objectFit(ImageFit.Cover)
          } else {
            SymbolGlyph($r('sys.symbol.person_crop_circle_fill')).fontSize(56).borderRadius(28).fontColor([HwColor.primary])
          }
          Column({ space: 4 }) {
            Text(this.accountUserId || this.accountNickname || '已登录用户')
              .fontFamily(this.appFontFamily(this.accountUserId || this.accountNickname || '已登录用户'))
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(HwColor.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.accountUserId ? '管理账号、会员权益等' : (this.accountNickname ? `小米 ID：${this.accountNickname}` : '未获取到账号'))
              .fontFamily(this.appFontFamily(this.accountUserId ? '管理账号、会员权益等' : (this.accountNickname ? '小米 ID' : '未获取到账号')))
              .fontWeight(this.appFontWeight())
              .fontSize(14)
              .fontColor(HwColor.textSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.homes.length > 0 || this.accountDeviceCount > 0) {
              Row({ space: 8 }) {
                Text(`${this.homes.length} 个家庭`)
                  .fontFamily(this.appFontFamily('个家庭'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(12)
                  .fontColor(HwColor.textSecondary)
                Divider().vertical(true).height(10).color(this.isDarkMode ? '#33FFFFFF' : '#33000000')
                Text(`${this.accountDeviceCount} 个智能设备`)
                  .fontFamily(this.appFontFamily('个智能设备'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(12)
                  .fontColor(HwColor.textSecondary)
              }
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .borderRadius(12)
              .backgroundColor(this.isDarkMode ? '#1FFFFFFF' : '#0D000000')
              .margin({ top: 4 })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .padding(18)
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .borderRadius(20)
      .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
      .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
      .border({
        width: cardGlassBorderWidth(this.glassCardEnabled),
        color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
      })
      .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
      .clip(true)

      if (this.homes.length > 0) {
        Row({ space: 12 }) {
          Column({ space: 6 }) {
            Text(this.familyHomeName())
              .fontFamily(this.appFontFamily(this.familyHomeName()))
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(HwColor.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.homeMemberCount > 0) {
              Text(`${this.homeMemberCount} 个成员`)
                .fontFamily(this.appFontFamily('个成员'))
                .fontWeight(this.appFontWeight())
                .fontSize(14)
                .fontColor(HwColor.textSecondary)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Row() {
            ForEach(this.memberAvatarSlots(), (slot: number) => {
              Stack() {
                SymbolGlyph($r('sys.symbol.person_fill'))
                  .fontSize(20)
                  .fontColor([this.isDarkMode ? '#B9B9BF' : '#7C8798'])
              }
              .width(44)
              .height(44)
              .borderRadius(22)
              .backgroundColor(this.isDarkMode ? '#3A3A40' : '#E3E8F0')
              .border({ width: 2, color: this.isDarkMode ? '#242428' : '#FFFFFF' })
              .margin({ left: slot === 0 ? 0 : -12 })
            }, (slot: number) => `member_slot_${slot}`)

            Stack() {
              SymbolGlyph($r('sys.symbol.plus'))
                .fontSize(18)
                .fontColor([this.isDarkMode ? '#A0A0A6' : '#4B5563'])
            }
            .width(44)
            .height(44)
            .borderRadius(22)
            .backgroundColor(this.isDarkMode ? '#26262A' : '#E3E8F0')
            .border({ width: 2, color: this.isDarkMode ? '#242428' : '#FFFFFF' })
            .margin({ left: -12 })
            .onClick(() => {
              this.getUIContext().getRouter().pushUrl({ url: 'pages/FamilyMembersPage' });
            })
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 20, right: 16, top: 18, bottom: 18 })
        .alignItems(VerticalAlign.Center)
        .borderRadius(20)
        .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
        .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
        .border({
          width: cardGlassBorderWidth(this.glassCardEnabled),
          color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
        })
        .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
        .clip(true)
        .onClick(() => {
          FeedbackLogService.recordOperation('UI', '进入家庭成员页');
          this.getUIContext().getRouter().pushUrl({ url: 'pages/FamilyMembersPage' });
        })
      }

      Column() {
        this.mineCustomIconRow($r('sys.symbol.archivebox'), '耗材中心', () => {
          FeedbackLogService.recordOperation('UI', '进入耗材中心');
          this.getUIContext().getRouter().pushUrl({ url: 'pages/ConsumablesPage' });
        }, this.consumableLowCount > 0 ? `不足（${this.consumableLowCount}）` : '')
        Divider().color(this.isDarkMode ? '#22FFFFFF' : '#14000000').margin({ left: 66, right: 16 })
        this.mineCustomIconRow($r('sys.symbol.house'), '家庭管理', () => {
          FeedbackLogService.recordOperation('UI', '进入家庭管理页');
          this.getUIContext().getRouter().pushUrl({ url: 'pages/HomeManagePage' });
        })
        Divider().color(this.isDarkMode ? '#22FFFFFF' : '#14000000').margin({ left: 66, right: 16 })
        this.mineCustomIconRow($r('sys.symbol.person_2'), '家庭成员', () => {
          FeedbackLogService.recordOperation('UI', '进入家庭成员页');
          this.getUIContext().getRouter().pushUrl({ url: 'pages/FamilyMembersPage' });
        })
        Divider().color(this.isDarkMode ? '#22FFFFFF' : '#14000000').margin({ left: 66, right: 16 })
        this.mineCustomIconRow($r('sys.symbol.house'), '房间管理', () => {
          FeedbackLogService.recordOperation('UI', '进入房间管理页');
          this.getUIContext().getRouter().pushUrl({ url: 'pages/RoomsPage' });
        })
        Divider().color(this.isDarkMode ? '#22FFFFFF' : '#14000000').margin({ left: 66, right: 16 })
        this.mineCustomIconRow($r('sys.symbol.square_grid_2x2'), '设备管理', () => {
          FeedbackLogService.recordOperation('UI', '进入设备管理页');
          this.pageInfos.pushPathByName('deviceManage', new DeviceManageRouteParam());
        })
        Divider().color(this.isDarkMode ? '#22FFFFFF' : '#14000000').margin({ left: 66, right: 16 })
        this.mineCustomIconRow($r('sys.symbol.wifi_router'), '中枢与网关', () => {
          FeedbackLogService.recordOperation('UI', '进入中枢与网关页');
          this.getUIContext().getRouter().pushUrl({ url: 'pages/GatewaysPage' });
        })
        Divider().color(this.isDarkMode ? '#22FFFFFF' : '#14000000').margin({ left: 66, right: 16 })
        this.mineCustomIconRow($r('sys.symbol.square_on_square_fill'), '连接三方平台', () => {
          FeedbackLogService.recordOperation('UI', '进入连接三方平台页');
          this.getUIContext().getRouter().pushUrl({ url: 'pages/ThirdPartyPlatformsPage' });
        })
      }
      .width('100%')
      .borderRadius(20)
      .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
      .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
      .border({
        width: cardGlassBorderWidth(this.glassCardEnabled),
        color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
      })
      .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
      .clip(true)

      Column() {
        this.mineCustomIconRow($r('sys.symbol.gearshape'), '更多设置', () => {
          FeedbackLogService.recordOperation('UI', '进入更多设置页');
          this.getUIContext().getRouter().pushUrl({ url: 'pages/SettingsPage' });
        })
        Divider().color(this.isDarkMode ? '#22FFFFFF' : '#14000000').margin({ left: 66, right: 16 })
        this.mineCustomIconRow($r('sys.symbol.square_and_pencil'), '反馈', () => {
          FeedbackLogService.recordOperation('UI', '进入反馈页');
          this.getUIContext().getRouter().pushUrl({ url: 'pages/FeedbackPage' });
        })
        Divider().color(this.isDarkMode ? '#22FFFFFF' : '#14000000').margin({ left: 66, right: 16 })
        this.mineCustomIconRow($r('sys.symbol.info_circle'), '关于', () => {
          FeedbackLogService.recordOperation('UI', '进入关于页');
          this.getUIContext().getRouter().pushUrl({ url: 'pages/AboutPage' });
        })
      }
      .width('100%')
      .borderRadius(20)
      .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
      .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
      .border({
        width: cardGlassBorderWidth(this.glassCardEnabled),
        color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
      })
      .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
      .clip(true)

      Text('退出登录')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(HwColor.danger)
        .textAlign(TextAlign.Center)
        .width('100%')
        .height(52)
        .borderRadius(20)
        .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
        .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
        .border({
          width: cardGlassBorderWidth(this.glassCardEnabled),
          color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
        })
        .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, true))
        .onClick(() => { this.showLogoutDialog(); })

      Blank()
        .height(this.isWideScreen ? 24 : BOTTOM_BAR_HEIGHT + BOTTOM_BAR_MARGIN + this.navigationBarHeight + 24)
    }
    .width('100%')
    .constraintSize({
      maxWidth: this.isWideScreen ? MAX_CONTENT_WIDTH : '100%'
    })
    .padding({ left: this.contentPadding(), right: this.contentPadding() })
  }

  @Builder
  infoMetricCard($$: InfoMetricCardConfig) {
    Stack({ alignContent: Alignment.Center }) {
      Column({ space: 6 }) {
        Text($$.title)
          .fontFamily(this.appFontFamily($$.title))
          .fontSize(20)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
        Text($$.rangeText)
          .fontFamily(this.appFontFamily($$.rangeText))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(HwColor.textSecondary)
        if (this.infoShowMoreContent && $$.moreText.length > 0) {
          Text($$.moreText)
            .fontFamily(this.appFontFamily($$.moreText))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .fontColor(HwColor.textSecondary)
        }
      }
      .width('100%')
      .padding({ left: HwSpace.lg, right: HwSpace.lg })
    }
    .width('100%')
    .constraintSize({ minHeight: INFO_CARD_HEIGHT })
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
  infoDeviceRow(entry: InfoDeviceEntry) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(entry.name)
          .fontFamily(this.appFontFamily(entry.name))
          .fontWeight(this.appFontWeight())
          .fontSize(16)
          .fontColor(HwColor.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (entry.roomName.length > 0) {
          Text(entry.roomName)
            .fontFamily(this.appFontFamily(entry.roomName))
            .fontWeight(this.appFontWeight())
            .fontSize(12)
            .fontColor(MijiaOverviewCardText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text(entry.valueText)
        .fontFamily(this.appFontFamily(entry.valueText))
        .fontWeight(this.appFontWeight())
        .fontSize(16)
        .fontColor(MijiaOverviewCardValue)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([MijiaOverviewCardText])
    }
    .width('100%')
    .padding(HwSpace.md)
    .borderRadius(HwRadius.control)
    .backgroundColor(MijiaOverviewCard)
    .stateStyles({ pressed: this.overviewCardPressedStyle })
    .onClick(() => {
      this.openDeviceFromSheet(entry.did);
    })
  }

  @Builder
  temperatureDeviceSheet() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: `提供温度的设备（${this.temperatureDevices.length}）`,
        onClose: () => {
          this.showTemperatureSheet = false;
        }
      })

      Column({ space: 10 }) {
        if (this.temperatureDevices.length === 0) {
          Text('暂无提供温度的设备')
            .fontFamily(this.appFontFamily('暂无提供温度的设备'))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .fontColor(this.textSecondaryColor())
            .padding({ top: 12, bottom: 12 })
        }
        ForEach(this.temperatureDevices, (entry: InfoDeviceEntry) => {
          this.infoDeviceRow(entry)
        }, (entry: InfoDeviceEntry) => entry.did)
      }
      .width('100%')
      .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 24 })
      .margin({ top: 12 })
    }
    .width('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  @Builder
  humidityDeviceSheet() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: `提供湿度的设备（${this.humidityDevices.length}）`,
        onClose: () => {
          this.showHumiditySheet = false;
        }
      })

      Column({ space: 10 }) {
        if (this.humidityDevices.length === 0) {
          Text('暂无提供湿度的设备')
            .fontFamily(this.appFontFamily('暂无提供湿度的设备'))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .fontColor(this.textSecondaryColor())
            .padding({ top: 12, bottom: 12 })
        }
        ForEach(this.humidityDevices, (entry: InfoDeviceEntry) => {
          this.infoDeviceRow(entry)
        }, (entry: InfoDeviceEntry) => entry.did)
      }
      .width('100%')
      .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 24 })
      .margin({ top: 12 })
    }
    .width('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  @Builder
  pm25DeviceSheet() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: `提供PM2.5的设备（${this.pm25Devices.length}）`,
        onClose: () => {
          this.showPm25Sheet = false;
        }
      })

      Column({ space: 10 }) {
        if (this.pm25Devices.length === 0) {
          Text('暂无提供PM2.5的设备')
            .fontFamily(this.appFontFamily('暂无提供PM2.5的设备'))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .fontColor(this.textSecondaryColor())
            .padding({ top: 12, bottom: 12 })
        }
        ForEach(this.pm25Devices, (entry: InfoDeviceEntry) => {
          this.infoDeviceRow(entry)
        }, (entry: InfoDeviceEntry) => entry.did)
      }
      .width('100%')
      .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 24 })
      .margin({ top: 12 })
    }
    .width('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  @Builder
  onDeviceSheet() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: `开启中的设备（${this.onDevices.length}）`,
        onClose: () => {
          this.showOnSheet = false;
        }
      })

      Column({ space: 10 }) {
        if (this.onDevices.length === 0) {
          Text('当前没有开启中的设备')
            .fontFamily(this.appFontFamily('当前没有开启中的设备'))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .fontColor(this.textSecondaryColor())
            .padding({ top: 12, bottom: 12 })
        }
        ForEach(this.onDevices, (entry: InfoDeviceEntry) => {
          this.infoDeviceRow(entry)
        }, (entry: InfoDeviceEntry) => entry.did)
      }
      .width('100%')
      .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 24 })
      .margin({ top: 12 })
    }
    .width('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  @Builder
  excludeDeviceRow(device: XiaomiDevice) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(device.name)
          .fontFamily(this.appFontFamily(device.name))
          .fontWeight(this.appFontWeight())
          .fontSize(16)
          .fontColor(HwColor.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (device.roomName.length > 0) {
          Text(device.roomName)
            .fontFamily(this.appFontFamily(device.roomName))
            .fontWeight(this.appFontWeight())
            .fontSize(12)
            .fontColor(MijiaOverviewCardText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Checkbox()
        .select(this.isDeviceExcluded(device.did))
        .selectedColor(HwColor.primary)
        .onChange((checked: boolean) => {
          this.setDeviceExcluded(device.did, checked);
        })
    }
    .width('100%')
    .padding(HwSpace.md)
    .borderRadius(HwRadius.control)
    .backgroundColor(MijiaOverviewCard)
    .stateStyles({ pressed: this.overviewCardPressedStyle })
  }

  @Builder
  excludeDeviceSheet() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: '信息页排除设备',
        onClose: () => {
          this.showExcludeSheet = false;
        }
      })

      Text('勾选后该设备的数据不再计入信息页')
        .fontFamily(this.appFontFamily('勾选后该设备的数据不再计入信息页'))
        .fontWeight(this.appFontWeight())
        .fontSize(12)
        .fontColor(this.textSecondaryColor())
        .width('100%')
        .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 8 })

      if (this.devices.length === 0) {
        Text('暂无设备')
          .fontFamily(this.appFontFamily('暂无设备'))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(this.textSecondaryColor())
          .padding({ top: 24, bottom: 24 })
      } else {
        Scroll() {
          Column({ space: 8 }) {
            ForEach(this.devices, (device: XiaomiDevice) => {
              this.excludeDeviceRow(device)
            }, (device: XiaomiDevice) => device.did)
          }
          .width('100%')
          .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 24 })
          .margin({ top: 12 })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  @Builder
  familyHomeRow(home: XiaomiHome, selected: boolean) {
    Row({ space: 10 }) {
      Column({ space: 4 }) {
        Text(home.name)
          .fontFamily(this.appFontFamily(home.name))
          .fontWeight(this.appFontWeight())
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
        Text(`${home.roomList.length} 个房间`)
          .fontFamily(this.appFontFamily(`${home.roomList.length} 个房间`))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(MijiaOverviewCardText)
      }
      .alignItems(HorizontalAlign.Start)
      Blank()
      if (selected) {
        Text('当前')
          .fontFamily(this.appFontFamily('当前'))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(MijiaOverviewCardValue)
      }
    }
    .width('100%')
    .padding(HwSpace.lg)
    .borderRadius(HwRadius.card)
    .backgroundColor(MijiaOverviewCard)
    .border({
      width: selected ? 1 : 0,
      color: selected ? MijiaOverviewCardValue : '#00000000'
    })
    .stateStyles({ pressed: this.overviewCardPressedStyle })
    .onClick(() => {
      this.selectHomeFromSheet(home);
    })
  }

  @Builder
    homeSheetContent() {
      if (this.homeSheetKind === 'sort') {
        this.deviceSortSheet()
      } else {
        this.familySelectSheet()
      }
    }

  @Builder
  familySelectSheet() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: '选择家庭',
        onClose: () => {
          this.showHomeSheet = false;
        }
      })

      if (this.homes.length === 0) {
        Text('暂无家庭，请先下拉刷新')
          .fontFamily(this.appFontFamily('暂无家庭，请先下拉刷新'))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(this.textSecondaryColor())
          .padding({ top: 24, bottom: 24 })
      } else {
        Scroll() {
          Column({ space: 10 }) {
            Row({ space: 10 }) {
              Column({ space: 4 }) {
                Text(ALL_HOMES_NAME)
                  .fontFamily(this.appFontFamily(ALL_HOMES_NAME))
                  .fontWeight(this.appFontWeight())
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(HwColor.textPrimary)
                Text('显示账号下所有家庭的所有设备')
                  .fontFamily(this.appFontFamily('显示账号下所有家庭的所有设备'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(14)
                  .fontColor(MijiaOverviewCardText)
              }
              .alignItems(HorizontalAlign.Start)
              Blank()
              if (this.selectedHomeId === ALL_HOMES_ID) {
                Text('当前')
                  .fontFamily(this.appFontFamily('当前'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(12)
                  .fontColor(MijiaOverviewCardValue)
              }
            }
            .width('100%')
            .padding(HwSpace.lg)
            .borderRadius(HwRadius.card)
            .backgroundColor(MijiaOverviewCard)
            .border({
              width: this.selectedHomeId === ALL_HOMES_ID ? 1 : 0,
              color: this.selectedHomeId === ALL_HOMES_ID ? MijiaOverviewCardValue : '#00000000'
            })
            .stateStyles({ pressed: this.overviewCardPressedStyle })
            .onClick(() => {
              this.selectAllHomesFromSheet();
            })

            ForEach(this.homes, (home: XiaomiHome) => {
              this.familyHomeRow(home, this.selectedHomeId === home.homeId)
            }, (home: XiaomiHome) => home.homeId)
          }
          .width('100%')
          .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 24 })
          .margin({ top: 12 })
          .onAreaChange((_oldArea: Area, newArea: Area) => {
            this.trackSheetBodyHeight(newArea);
          })
        }
        .width('100%')
        .height(this.sheetScrollHeight(520))
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  @Builder
  deviceSortSheet() {
    Column({ space: 0 }) {
      SheetTitleBar({
        title: '设备排序',
        onClose: () => {
          this.showHomeSheet = false;
        }
      })

      Column({ space: 10 }) {
        this.deviceSortRow('smart', '在线优先', '在线设备优先展示');
        this.deviceSortRow('name', '按名称', '按设备名称排序');
        this.deviceSortRow('room', '按房间分组', '按设备所在房间分组展示');
        this.cardSortEntryRow()
        if (this.homeCardOrder.length > 0 || this.homePinnedCardKeys.length > 0) {
          this.cardSortResetRow()
        }
      }
      .width('100%')
      .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 24 })
    }
    .width('100%')
    .linearGradient(sheetSurfaceGradient(this.isDarkMode))
  }

  @Builder
  deviceSortRow(mode: string, title: string, description: string) {
    Row({ space: 10 }) {
      Column({ space: 4 }) {
        Text(title)
          .fontFamily(this.appFontFamily(title))
          .fontWeight(this.appFontWeight())
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
        Text(description)
          .fontFamily(this.appFontFamily(description))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(MijiaOverviewCardText)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.deviceSortMode === mode) {
        Text('当前')
          .fontFamily(this.appFontFamily('当前'))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(MijiaOverviewCardValue)
      }
    }
    .width('100%')
    .padding(HwSpace.lg)
    .borderRadius(HwRadius.card)
    .backgroundColor(MijiaOverviewCard)
    .border({
      width: this.deviceSortMode === mode ? 1 : 0,
      color: this.deviceSortMode === mode ? MijiaOverviewCardValue : '#00000000'
    })
    .onClick(() => {
      this.setDeviceSortMode(mode);
      this.showHomeSheet = false;
    })
  }

  // ===== 首页卡片手动排序与置顶（本地持久化） =====
  private loadHomeCardPreferences(): void {
    this.homeCardOrder = AppSettingsStore.getStringArray('homeCardOrder.v1', []);
    this.homePinnedCardKeys = AppSettingsStore.getStringArray('homePinnedCards.v1', []);
  }

  private isHomeCardPinned(key: string): boolean {
    return this.homePinnedCardKeys.indexOf(key) >= 0;
  }

  private toggleHomeCardPin(card: HomeCard): void {
    const key = card.key;
    const pinned = this.isHomeCardPinned(key);
    let nextPinned: string[] = this.homePinnedCardKeys.slice();
    let nextOrder: string[] = this.homeCardOrder.slice();
    if (pinned) {
      nextPinned = nextPinned.filter((k: string) => k !== key);
    } else {
      nextPinned = [key].concat(nextPinned.filter((k: string) => k !== key));
      nextOrder = [key].concat(nextOrder.filter((k: string) => k !== key));
    }
    this.homePinnedCardKeys = nextPinned;
    this.homeCardOrder = nextOrder;
    AppSettingsStore.setStringArray('homePinnedCards.v1', nextPinned);
    AppSettingsStore.setStringArray('homeCardOrder.v1', nextOrder);
    Haptic.soft();
    this.updateFilteredDevices();
    this.getUIContext().getPromptAction().showToast({
      message: pinned ? `已取消置顶「${this.cardName(card)}」` : `已置顶「${this.cardName(card)}」`
    });
  }

  private applyHomeCardOrder(cards: HomeCard[]): HomeCard[] {
    if (this.homeCardOrder.length === 0 && this.homePinnedCardKeys.length === 0) {
      return cards;
    }
    const orderRank = new Map<string, number>();
    for (let i = 0; i < this.homeCardOrder.length; i++) {
      if (!orderRank.has(this.homeCardOrder[i])) {
        orderRank.set(this.homeCardOrder[i], i);
      }
    }
    const pinRank = new Map<string, number>();
    for (let i = 0; i < this.homePinnedCardKeys.length; i++) {
      if (!pinRank.has(this.homePinnedCardKeys[i])) {
        pinRank.set(this.homePinnedCardKeys[i], i);
      }
    }
    const sourceIndex = new Map<string, number>();
    for (let i = 0; i < cards.length; i++) {
      sourceIndex.set(cards[i].key, i);
    }
    const rankOf = (key: string): number => {
      if (orderRank.has(key)) {
        return orderRank.get(key) as number;
      }
      const si = sourceIndex.get(key);
      return 900000 + (si !== undefined ? si : 0);
    };
    const pinned: HomeCard[] = cards.filter((c: HomeCard) => pinRank.has(c.key));
    pinned.sort((a: HomeCard, b: HomeCard): number => {
      const ra = rankOf(a.key);
      const rb = rankOf(b.key);
      if (ra !== rb) {
        return ra - rb;
      }
      return (pinRank.get(a.key) as number) - (pinRank.get(b.key) as number);
    });
    const rest: HomeCard[] = cards.filter((c: HomeCard) => !pinRank.has(c.key));
    rest.sort((a: HomeCard, b: HomeCard): number => rankOf(a.key) - rankOf(b.key));
    return pinned.concat(rest);
  }

  private cardOrderWithVisibleCards(): string[] {
    const order: string[] = this.homeCardOrder.slice();
    const cards = this.classicGridCards();
    for (let i = 0; i < cards.length; i++) {
      if (order.indexOf(cards[i].key) < 0) {
        order.push(cards[i].key);
      }
    }
    return order;
  }

  private beginHomeCardDrag(card: HomeCard): void {
    if (this.showHomeSearch) {
      return;
    }
    this.cardSortMode = true;
    this.draggingCardKey = card.key;
    this.homeCardOrder = this.cardOrderWithVisibleCards();
    Haptic.soft();
  }

  private reorderHomeCardBefore(target: HomeCard): void {
    const dragged = this.draggingCardKey;
    if (dragged.length === 0 || dragged === target.key) {
      return;
    }
    const before = this.cardOrderWithVisibleCards();
    const targetIndex = before.indexOf(target.key);
    if (targetIndex < 0) {
      return;
    }
    const order = before.filter((k: string) => k !== dragged);
    order.splice(targetIndex, 0, dragged);
    if (order.join('|') === before.join('|')) {
      return;
    }
    AppSettingsStore.setStringArray('homeCardOrder.v1', order);
    animateTo({ duration: 200, curve: Curve.EaseInOut }, () => {
      this.homeCardOrder = order;
      this.updateFilteredDevices();
    });
    Haptic.soft();
  }

  private finishHomeCardDrag(): void {
    if (this.draggingCardKey.length === 0) {
      return;
    }
    this.draggingCardKey = '';
    AppSettingsStore.setStringArray('homeCardOrder.v1', this.homeCardOrder);
    Haptic.success();
    this.updateFilteredDevices();
  }

  private exitCardSortMode(): void {
    this.draggingCardKey = '';
    this.cardSortMode = false;
    AppSettingsStore.setStringArray('homeCardOrder.v1', this.homeCardOrder);
    this.updateFilteredDevices();
  }

  private resetHomeCardOrder(): void {
    this.homeCardOrder = [];
    this.homePinnedCardKeys = [];
    AppSettingsStore.setStringArray('homeCardOrder.v1', []);
    AppSettingsStore.setStringArray('homePinnedCards.v1', []);
    this.updateFilteredDevices();
    this.getUIContext().getPromptAction().showToast({ message: '已恢复默认顺序' });
  }

  @Builder
  cardSortEntryRow() {
    Row({ space: 10 }) {
      Column({ space: 4 }) {
        Text('调整卡片顺序')
          .fontFamily(this.appFontFamily('调整卡片顺序'))
          .fontWeight(this.appFontWeight())
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
        Text('长按卡片拖动排序，点卡片右上角图钉可置顶')
          .fontFamily(this.appFontFamily('长按卡片拖动排序，点卡片右上角图钉可置顶'))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(MijiaOverviewCardText)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(18)
        .fontColor([MijiaOverviewCardText])
    }
    .width('100%')
    .padding(HwSpace.lg)
    .borderRadius(HwRadius.card)
    .backgroundColor(MijiaOverviewCard)
    .onClick(() => {
      this.showHomeSheet = false;
      this.cardSortMode = true;
      this.draggingCardKey = '';
    })
  }

  @Builder
  cardSortResetRow() {
    Row() {
      Text('恢复默认顺序')
        .fontFamily(this.appFontFamily('恢复默认顺序'))
        .fontWeight(this.appFontWeight())
        .fontSize(15)
        .fontColor(HwColor.danger)
    }
    .width('100%')
    .height(44)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.resetHomeCardOrder();
    })
  }

  @Builder
  homeCardOverlay(card: HomeCard) {
    Row() {
      Row() {
        SymbolGlyph(this.isHomeCardPinned(card.key) ? $r('sys.symbol.pin_fill') : $r('sys.symbol.pin'))
          .fontSize(15)
          .fontColor([this.isHomeCardPinned(card.key) ? Color.White : HwColor.primary])
      }
      .width(30)
      .height(30)
      .justifyContent(FlexAlign.Center)
      .borderRadius(15)
      .backgroundColor(this.isHomeCardPinned(card.key) ? HwColor.primary :
        (this.isDarkMode ? '#F22C3A48' : '#F2FFFFFF'))
      .accessibilityText(this.isHomeCardPinned(card.key) ? '取消置顶' : '置顶卡片')
      .onClick(() => {
        this.toggleHomeCardPin(card);
      })
    }
    .padding({ top: 6, right: 6 })
  }

  @Builder
  cardDragPreview(card: HomeCard) {
    Column({ space: 4 }) {
      Text(this.cardName(card))
        .fontFamily(this.appFontFamily(this.cardName(card)))
        .fontWeight(FontWeight.Medium)
        .fontSize(15)
        .fontColor(HwColor.textPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(this.cardLocation(card))
        .fontSize(12)
        .fontColor(HwColor.textSecondary)
        .maxLines(1)
    }
    .width(160)
    .height(96)
    .padding(14)
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .backgroundColor(this.isDarkMode ? '#FF1C1C1E' : '#FFFFFFFF')
    .shadow({ radius: 16, color: '#33000000', offsetY: 6 })
  }

  @Builder
  infoTabContent() {
    Column({ space: 14 }) {
      Blank().height(this.isWideScreen ? 12 : (this.isWearable ? this.topOffset() : 4))

      if (this.infoLoading) {
        Text('加载中…')
          .fontFamily(this.appFontFamily('加载中…'))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(this.textSecondaryColor())
          .padding({ top: 24, bottom: 24 })
      }
      if (this.infoError.length > 0) {
        Text(this.infoError)
          .fontFamily(this.appFontFamily(this.infoError))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(HwColor.danger)
      }
      if (!this.infoLoading && this.infoError.length === 0 && this.infoDeviceCount === 0) {
        Text('当前家庭暂无可用设备数据')
          .fontFamily(this.appFontFamily('当前家庭暂无可用设备数据'))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(this.textSecondaryColor())
      }

      Column() {
        this.infoMetricCard({
          title: '温度',
          rangeText: this.temperatureRangeText,
          moreText: this.temperatureMoreText
        })
      }
      .width('100%')
      .hoverEffect(HoverEffect.Highlight)
      .onClick(() => {
        this.showTemperatureSheet = true;
      })
      .bindSheet(this.showTemperatureSheet, this.temperatureDeviceSheet(),
        immersiveSheetOptions(SheetSize.FIT_CONTENT, () => { this.showTemperatureSheet = false; }))

      Column() {
        this.infoMetricCard({
          title: '湿度',
          rangeText: this.humidityRangeText,
          moreText: this.humidityMoreText
        })
      }
      .width('100%')
      .hoverEffect(HoverEffect.Highlight)
      .onClick(() => {
        this.showHumiditySheet = true;
      })
      .bindSheet(this.showHumiditySheet, this.humidityDeviceSheet(),
        immersiveSheetOptions(SheetSize.FIT_CONTENT, () => { this.showHumiditySheet = false; }))

      Column() {
        this.infoMetricCard({
          title: 'PM2.5',
          rangeText: this.pm25RangeText,
          moreText: this.pm25MoreText
        })
      }
      .width('100%')
      .hoverEffect(HoverEffect.Highlight)
      .onClick(() => {
        this.showPm25Sheet = true;
      })
      .bindSheet(this.showPm25Sheet, this.pm25DeviceSheet(),
        immersiveSheetOptions(SheetSize.FIT_CONTENT, () => { this.showPm25Sheet = false; }))

      Column() {
        this.infoMetricCard({
          title: '开启中',
          rangeText: `${this.onDeviceCount} 台`,
          moreText: ''
        })
      }
      .width('100%')
      .hoverEffect(HoverEffect.Highlight)
      .onClick(() => {
        this.showOnSheet = true;
      })
      .bindSheet(this.showOnSheet, this.onDeviceSheet(),
        immersiveSheetOptions(SheetSize.FIT_CONTENT, () => { this.showOnSheet = false; }))

      Row({ space: 12 }) {
        SymbolGlyph($r('sys.symbol.eye'))
          .fontSize(18)
          .fontColor([HwColor.primary])
        Text('信息页排除设备')
          .fontFamily(this.appFontFamily('信息页排除设备'))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(HwColor.textPrimary)
        Blank()
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([MijiaOverviewCardText])
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 14 })
      .borderRadius(18)
      .backgroundColor(MijiaOverviewCard)
      .onClick(() => {
        this.showExcludeSheet = true;
      })
      .bindSheet(this.showExcludeSheet, this.excludeDeviceSheet(),
        immersiveSheetOptions(SheetSize.FIT_CONTENT, () => { this.showExcludeSheet = false; }))

      Blank()
        .height(this.isWideScreen ? 24 : BOTTOM_BAR_HEIGHT + BOTTOM_BAR_MARGIN + this.navigationBarHeight + 24)
    }
    .width('100%')
    .constraintSize({
      maxWidth: this.isWideScreen ? MAX_CONTENT_WIDTH : '100%'
    })
    .padding({ left: 20, right: 20 })
  }

  @Builder
  localSceneCard(scene: LocalScene) {
    HomeLocalSceneCard({
      title: scene.name,
      subtitle: this.sceneTimerText(scene),
      titleFontFamily: this.appFontFamily(scene.name),
      subtitleFontFamily: this.appFontFamily(this.sceneTimerText(scene)),
      actionFontFamily: this.appFontFamily('执行'),
      baseFontWeight: this.appFontWeight(),
      isDarkMode: this.isDarkMode,
      glassCardEnabled: this.glassCardEnabled,
      immersiveLightEnabled: this.immersiveLightEnabled,
      leftHandMode: this.homeLeftHandMode,
      onDelete: () => {
        this.confirmDeleteLocalScene(scene);
      },
      onRun: () => {
        this.execLocalScene(scene);
      }
    })
      .bindContextMenu(this.sceneWidgetMenu(scene.sceneId), ResponseType.LongPress)
  }

  @Builder
  sceneCard(scene: XiaomiScene) {
    HomeCloudSceneCard({
      title: scene.name,
      subtitle: this.sceneTypeLabel(scene),
      titleFontFamily: this.appFontFamily(scene.name),
      subtitleFontFamily: this.appFontFamily(this.sceneTypeLabel(scene)),
      actionFontFamily: this.appFontFamily('执行'),
      baseFontWeight: this.appFontWeight(),
      isDarkMode: this.isDarkMode,
      glassCardEnabled: this.glassCardEnabled,
      immersiveLightEnabled: this.immersiveLightEnabled,
      leftHandMode: this.homeLeftHandMode,
      sceneEnabled: scene.isEnabled,
      showEnabledToggle: scene.type === 'auto',
      toggleBusy: this.sceneToggleBusyId === scene.sceneId,
      onRun: () => {
        this.runSceneById(scene);
      },
      onToggleEnabled: (on: boolean) => {
        this.toggleCloudScene(scene, on);
      }
    })
      .bindContextMenu(this.sceneWidgetMenu(scene.sceneId), ResponseType.LongPress)
  }

  @Builder
  messageFilterChip(key: string, label: string) {
    Text(label)
      .fontFamily(this.appFontFamily(label))
      .fontWeight(this.messageFilter === key ? FontWeight.Medium : this.appFontWeight())
      .fontSize(12)
      .fontColor(this.messageFilter === key ? HwColor.accentText : this.textSecondaryColor())
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(14)
      .backgroundColor(this.messageFilter === key
        ? HwColor.accentFill
        : (this.isDarkMode ? '#1FFFFFFF' : '#E6EEF7'))
      .onClick(() => {
        this.messageFilter = key;
      })
  }

  @Builder
  cloudMessageCard(msg: MijiaMessageItem) {
    HomeCloudMessageCard({
      title: msg.title,
      desc: msg.desc,
      timeText: this.formatCloudMessageTime(msg.time),
      unread: this.isMessageUnread(msg.messageId),
      isDarkMode: this.isDarkMode,
      glassCardEnabled: this.glassCardEnabled,
      immersiveLightEnabled: this.immersiveLightEnabled,
      titleFontFamily: this.appFontFamily(msg.title),
      descFontFamily: this.appFontFamily(msg.desc),
      timeFontFamily: this.appFontFamily(this.formatCloudMessageTime(msg.time)),
      baseFontWeight: this.appFontWeight(),
      onTap: () => {
        Haptic.soft();
        this.markMessageRead(msg.messageId);
        const target = this.allVisibleDevices.find((device: XiaomiDevice): boolean => device.did === msg.did);
        if (msg.did.length > 0 && target !== undefined) {
          this.pageInfos.pushPathByName('deviceDetail', new DeviceDetailRouteParam(msg.did));
        }
      }
    })
  }

  @Builder
  alertCard(alert: AlertItem) {
    HomeDeviceAlertCard({
      title: alert.title,
      roomName: alert.roomName,
      detail: alert.detail,
      isWarn: alert.level === 'warn',
      isDarkMode: this.isDarkMode,
      glassCardEnabled: this.glassCardEnabled,
      immersiveLightEnabled: this.immersiveLightEnabled,
      titleFontFamily: this.appFontFamily(alert.title),
      roomFontFamily: this.appFontFamily(alert.roomName),
      detailFontFamily: this.appFontFamily(alert.detail),
      baseFontWeight: this.appFontWeight(),
      onTap: () => {
        if (alert.type !== 'offline') {
          this.openDeviceFromSheet(alert.did);
        }
      }
    })
  }

  @Builder
  categoryChip(key: string, label: string) {
    Row({ space: 5 }) {
      Text(label)
        .fontFamily(this.appFontFamily(label))
        .fontWeight(this.sceneCategory === key ? FontWeight.Medium : FontWeight.Normal)
        .fontSize(14)
        .fontColor(this.sceneCategory === key ? HwColor.accentText : HwColor.textPrimary)
        .maxLines(1)
      Text(String(this.categoryCount(key)))
        .fontFamily(this.appFontFamily(String(this.categoryCount(key))))
        .fontSize(12)
        .fontColor(this.sceneCategory === key ? HwColor.accentText : HwColor.textSecondary)
        .maxLines(1)
    }
    .height(44)
    .padding({ left: 16, right: 16 })
    .borderRadius(22)
    .backgroundColor(this.sceneCategory === key
      ? HwColor.accentFill
      : surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(this.sceneCategory === key
      ? BlurStyle.NONE
      : cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: this.sceneCategory === key ? 0 : cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(safeMaterialModifier(this.sceneCategory === key
      ? undefined
      : buildPillSystemMaterial(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode)))
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.sceneCategory = key;
    })
  }

  private smartTemplates(): SmartTemplate[] {
    return [
      { key: 'home', title: '回家模式', subtitle: '一到家，玄关与客厅灯光自动亮起，空调调到舒适温度', tag: '灯光 · 空调', iconKey: 'house_fill' },
      { key: 'away', title: '离家模式', subtitle: '出门后关灯、关空调，让家电不再空转', tag: '节能 · 安防', iconKey: 'lock' },
      { key: 'sleep', title: '晚安模式', subtitle: '睡前关灯、合上窗帘，空调切到静音', tag: '灯光 · 窗帘', iconKey: 'moon_fill' },
      { key: 'wake', title: '早安模式', subtitle: '清晨打开窗帘、灯光渐亮，音箱播报天气', tag: '窗帘 · 音箱', iconKey: 'alarm_fill' },
      { key: 'hot', title: '高温降温', subtitle: '温度过高时自动打开空调或风扇，保持室内凉爽', tag: '温湿度 · 空调', iconKey: 'thermometer' },
      { key: 'dry', title: '湿度调节', subtitle: '湿度过低打开加湿器，回南天开除湿机', tag: '温湿度 · 加湿器', iconKey: 'drop_fill' },
      { key: 'night', title: '起夜小夜灯', subtitle: '夜间起身时自动亮起柔和的小夜灯', tag: '灯光 · 传感器', iconKey: 'light' },
      { key: 'laundry', title: '洗完提醒', subtitle: '洗衣机结束时通知提醒，并打开晾衣架', tag: '洗衣机 · 通知', iconKey: 'washer' }
    ];
  }

  private smartTemplateIcon(key: string): Resource {
    if (key === 'house_fill') {
      return $r('sys.symbol.house_fill');
    }
    if (key === 'lock') {
      return $r('sys.symbol.lock');
    }
    if (key === 'moon_fill') {
      return $r('sys.symbol.moon_fill');
    }
    if (key === 'alarm_fill') {
      return $r('sys.symbol.alarm_fill');
    }
    if (key === 'thermometer') {
      return $r('sys.symbol.thermometer');
    }
    if (key === 'drop_fill') {
      return $r('sys.symbol.drop_fill');
    }
    if (key === 'light') {
      return $r('sys.symbol.light');
    }
    return $r('sys.symbol.washer');
  }

  @Builder
  smartSegmentChip(key: string, label: string) {
    Row() {
      Text(label)
        .fontFamily(this.appFontFamily(label))
        .fontWeight(this.smartSegment === key ? FontWeight.Medium : FontWeight.Normal)
        .fontSize(15)
        .fontColor(this.smartSegment === key ? HwColor.accentText : HwColor.textPrimary)
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(40)
    .justifyContent(FlexAlign.Center)
    .borderRadius(20)
    .backgroundColor(this.smartSegment === key
      ? HwColor.accentFill
      : surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(this.smartSegment === key
      ? BlurStyle.NONE
      : cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: this.smartSegment === key ? 0 : cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(safeMaterialModifier(this.smartSegment === key
      ? undefined
      : buildPillSystemMaterial(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode)))
    .onClick(() => {
      this.smartSegment = key;
    })
  }

  @Builder
  smartExploreCard(item: SmartTemplate) {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(this.smartTemplateIcon(item.iconKey))
          .fontSize(22)
          .fontColor([HwColor.primary])
      }
      .width(42)
      .height(42)
      .borderRadius(14)
      .backgroundColor(HwColor.accentFill)

      Column({ space: 3 }) {
        Row({ space: 8 }) {
          Text(item.title)
            .fontFamily(this.appFontFamily(item.title))
            .fontWeight(FontWeight.Medium)
            .fontSize(16)
            .fontColor(this.textPrimaryColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(item.tag)
            .fontFamily(this.appFontFamily(item.tag))
            .fontWeight(this.appFontWeight())
            .fontSize(11)
            .fontColor(HwColor.textSecondary)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor(this.isDarkMode ? '#2A2D33' : '#EEF4FB')
            .maxLines(1)
        }
        .alignItems(VerticalAlign.Center)

        Text(item.subtitle)
          .fontFamily(this.appFontFamily(item.subtitle))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(this.textSecondaryColor())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([HwColor.textSecondary])
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
    .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
    .border({
      width: cardGlassBorderWidth(this.glassCardEnabled),
      color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
    })
    .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, true))
    .clip(true)
    .stateStyles({ pressed: this.overviewCardPressedStyle })
    .onClick(() => {
      Haptic.soft();
      this.openSceneCreatePage();
    })
  }

  @Builder
  smartExploreList() {
    Column({ space: 12 }) {
      Text('自动化灵感 · 点击模板开始创建')
        .fontFamily(this.appFontFamily('自动化灵感'))
        .fontWeight(this.appFontWeight())
        .fontSize(13)
        .fontColor(this.textSecondaryColor())
        .width('100%')
        .padding({ left: 4, right: 4 })
      ForEach(this.smartTemplates(), (item: SmartTemplate) => {
        this.smartExploreCard(item)
      }, (item: SmartTemplate) => item.key)
      Text('提示：本地场景由米居本地执行，目前支持定时触发；设备状态触发（如温度过高、门窗打开）与地理围栏条件需在米家官方 App 中创建，创建后会同步到「我的智能」。')
        .fontFamily(this.appFontFamily('提示'))
        .fontWeight(this.appFontWeight())
        .fontSize(12)
        .lineHeight(18)
        .fontColor(this.textSecondaryColor())
        .width('100%')
        .padding({ left: 4, right: 4, top: 4 })
    }
    .width('100%')
  }

  @Builder
  smartTabContent() {
    Column({ space: 12 }) {
      Blank().height(this.isWideScreen ? 12 : (this.isWearable ? this.topOffset() : 4))

      Row({ space: 8 }) {
        this.smartSegmentChip('explore', '探索')
        this.smartSegmentChip('mine', '我的智能')
      }
      .width('100%')
      .padding({ left: 4, right: 4 })

      if (this.smartSegment === 'explore') {
        this.smartExploreList()
      } else {
      Row({ space: 14 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.plus_circle_fill')).fontSize(22).fontColor([HwColor.primary])
        }
        .width(38)
        .height(38)
        .borderRadius(12)
        .backgroundColor(HwColor.accentFill)

        Text('创建智能')
          .fontFamily(this.appFontFamily('创建智能'))
          .fontWeight(FontWeight.Medium)
          .fontSize(16)
          .fontColor(HwColor.textPrimary)
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([HwColor.textSecondary])
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
      .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
      .border({
        width: cardGlassBorderWidth(this.glassCardEnabled),
        color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
      })
      .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, true))
      .clip(true)
      .stateStyles({ pressed: this.overviewCardPressedStyle })
      .onClick(() => {
        this.openSceneCreatePage();
      })

      Row({ space: 14 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.moon_fill')).fontSize(22).fontColor([HwColor.primary])
        }
        .width(38)
        .height(38)
        .borderRadius(12)
        .backgroundColor(HwColor.accentFill)

        Column({ space: 2 }) {
          Text(this.lightsOffing ? '正在关灯…' : '一键关灯')
            .fontFamily(this.appFontFamily(this.lightsOffing ? '正在关灯…' : '一键关灯'))
            .fontWeight(FontWeight.Medium)
            .fontSize(16)
            .fontColor(HwColor.textPrimary)
          Text('关闭当前家庭所有在线灯光设备')
            .fontFamily(this.appFontFamily('关闭当前家庭所有在线灯光设备'))
            .fontWeight(this.appFontWeight())
            .fontSize(12)
            .fontColor(HwColor.textSecondary)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([HwColor.textSecondary])
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
      .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
      .border({
        width: cardGlassBorderWidth(this.glassCardEnabled),
        color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
      })
      .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, true))
      .clip(true)
      .stateStyles({ pressed: this.overviewCardPressedStyle })
      .onClick(() => {
        this.confirmLightsOff();
      })

      Row({ space: 8 }) {
        this.categoryChip('auto', '自动化')
        this.categoryChip('manual', '手动')
        this.categoryChip('local', '本地')
      }
      .width('100%')
      .padding({ left: 4, right: 4 })

      if (this.sceneCategory === 'local') {
        if (this.localScenes.length > 0) {
          Text(`我的智能（${this.localScenes.length}）`)
            .fontFamily(this.appFontFamily(`我的智能（${this.localScenes.length}）`))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .fontColor(MijiaOverviewCardText)
            .width('100%')
            .padding({ left: 4, right: 4 })
          ForEach(this.localScenes, (scene: LocalScene) => {
            this.localSceneCard(scene)
          }, (scene: LocalScene) => scene.sceneId)
        } else {
          Column({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.plus_circle_fill')).fontSize(34).opacity(0.85).fontColor([HwColor.primary])
            Text('还没有本地智能')
              .fontFamily(this.appFontFamily('还没有本地智能'))
              .fontWeight(this.appFontWeight())
              .fontSize(16)
              .fontColor(this.textPrimaryColor())
            Text('点击上方「创建智能」新建定时或批量动作')
              .fontFamily(this.appFontFamily('点击上方「创建智能」新建定时或批量动作'))
              .fontWeight(this.appFontWeight())
              .fontSize(12)
              .fontColor(this.textSecondaryColor())
          }
          .width('100%')
          .padding({ top: 40, bottom: 40 })
        }
      } else {
        // 下拉刷新时 Refresh 头部已展示「正在刷新…」，仅在首次加载（尚无数据）时显示加载胶囊。
        if (this.scenesLoading && this.scenes.length === 0) {
          Row() {
            Row({ space: 6 }) {
              LoadingProgress()
                .width(14)
                .height(14)
                .color(this.textSecondaryColor())
              Text('加载中…')
                .fontFamily(this.appFontFamily('加载中…'))
                .fontWeight(this.appFontWeight())
                .fontSize(12)
                .fontColor(this.textSecondaryColor())
            }
            .alignItems(VerticalAlign.Center)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .borderRadius(16)
            .backgroundColor(this.isDarkMode ? '#33FFFFFF' : '#99FFFFFF')
          }
          .justifyContent(FlexAlign.Center)
          .width('100%')
          .padding({ top: 48 })
          .position({ x: 0, y: 0 })
          .hitTestBehavior(HitTestMode.None)
        }
        if (this.scenesError.length > 0) {
          Text(this.scenesError)
            .fontFamily(this.appFontFamily(this.scenesError))
            .fontWeight(this.appFontWeight())
            .fontSize(14)
            .fontColor(HwColor.danger)
        }
        ForEach(this.scenesForCategory(this.sceneCategory), (scene: XiaomiScene) => {
          this.sceneCard(scene)
        }, (scene: XiaomiScene) => scene.sceneId)
        if (!this.scenesLoading && this.scenesError.length === 0 &&
          this.scenesForCategory(this.sceneCategory).length === 0) {
          Column({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.bolt_fill')).fontSize(34).opacity(0.85).fontColor([HwColor.primary])
            Text(this.sceneCategory === 'auto' ? '暂无自动化' : '暂无手动场景')
              .fontFamily(this.appFontFamily(this.sceneCategory === 'auto' ? '暂无自动化' : '暂无手动场景'))
              .fontWeight(this.appFontWeight())
              .fontSize(16)
              .fontColor(this.textPrimaryColor())
            Text('前往米家App创建后，这里会同步显示')
              .fontFamily(this.appFontFamily('前往米家App创建后，这里会同步显示'))
              .fontWeight(this.appFontWeight())
              .fontSize(12)
              .fontColor(this.textSecondaryColor())
          }
          .width('100%')
          .padding({ top: 40, bottom: 40 })
        }
      }

      }

      Blank()
        .height(this.isWideScreen ? 24 : BOTTOM_BAR_HEIGHT + BOTTOM_BAR_MARGIN + this.navigationBarHeight + 24)
    }
    .width('100%')
    .constraintSize({
      maxWidth: this.isWideScreen ? MAX_CONTENT_WIDTH : '100%'
    })
    .padding({ left: this.contentPadding(), right: this.contentPadding() })
  }

  @Builder
  alertTabContent() {
    Column({ space: 12 }) {
      Blank().height(this.isWideScreen ? 12 : (this.isWearable ? this.topOffset() : 4))

      if (this.cloudMessageError) {
        Row({ space: 8 }) {
          Text(this.cloudMessageError).fontSize(14).fontColor(HwColor.textPrimary).layoutWeight(1)
          Button('重试').buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => { this.refreshCloudMessages(); })
        }
        .width('100%')
        .padding({ left: 16, right: 10, top: 8, bottom: 8 })
        .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
        .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
        .border({
          width: cardGlassBorderWidth(this.glassCardEnabled),
          color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
        })
        .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
        .borderRadius(HwRadius.card)
      }
      if ((this.alertsLoading || this.cloudMessageLoading) && this.alerts.length === 0 && this.cloudMessages.length === 0) {
        Row() {
          Row({ space: 6 }) {
            LoadingProgress()
              .width(14)
              .height(14)
              .color(this.textSecondaryColor())
            Text('加载中…')
              .fontFamily(this.appFontFamily('加载中…'))
              .fontWeight(this.appFontWeight())
              .fontSize(12)
              .fontColor(this.textSecondaryColor())
          }
          .alignItems(VerticalAlign.Center)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .borderRadius(16)
          .backgroundColor(this.isDarkMode ? '#33FFFFFF' : '#99FFFFFF')
        }
        .justifyContent(FlexAlign.Center)
        .width('100%')
        .padding({ top: 48 })
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)
      }
      if (!this.alertsLoading && !this.cloudMessageLoading && !this.cloudMessageError
        && this.alerts.length === 0 && this.cloudMessages.length === 0) {
        Column({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.bell')).fontSize(34).opacity(0.85).fontColor([HwColor.primary])
          Text('暂无提醒')
            .fontFamily(this.appFontFamily('暂无提醒'))
            .fontWeight(this.appFontWeight())
            .fontSize(16)
            .fontColor(this.textPrimaryColor())
          Text('设备通知、耗材不足、低电量、设备离线等消息会显示在这里')
            .fontFamily(this.appFontFamily('设备通知、耗材不足、低电量、设备离线等消息会显示在这里'))
            .fontWeight(this.appFontWeight())
            .fontSize(12)
            .fontColor(this.textSecondaryColor())
        }
        .width('100%')
        .padding({ top: 40, bottom: 40 })
      }

      if (this.cloudMessages.length > 0) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.envelope')).fontSize(18).fontColor([HwColor.primary])
          Text('云端消息')
            .fontFamily(this.appFontFamily('云端消息'))
            .fontWeight(this.appFontWeight())
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textPrimaryColor())
          Blank()
          if (this.unreadMessageIds.length > 0) {
            Text(`${this.unreadMessageIds.length} 条未读`)
              .fontFamily(this.appFontFamily(`${this.unreadMessageIds.length} 条未读`))
              .fontWeight(this.appFontWeight())
              .fontSize(12)
              .fontColor(HwColor.primary)
            Text('全部已读')
              .fontFamily(this.appFontFamily('全部已读'))
              .fontWeight(this.appFontWeight())
              .fontSize(12)
              .fontColor(HwColor.primary)
              .onClick(() => {
                Haptic.soft();
                this.markAllMessagesRead();
              })
          } else {
            Text(`${this.cloudMessages.length} 条`)
              .fontFamily(this.appFontFamily(`${this.cloudMessages.length} 条`))
              .fontWeight(this.appFontWeight())
              .fontSize(12)
              .fontColor(this.textSecondaryColor())
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ top: 4 })

        Row({ space: 8 }) {
          this.messageFilterChip('all', `全部 ${this.cloudMessages.length}`)
          this.messageFilterChip('device', `设备 ${this.deviceMessageCount()}`)
          this.messageFilterChip('system', `系统 ${this.systemMessageCount()}`)
          this.messageFilterChip('unread', `未读 ${this.unreadMessageIds.length}`)
        }
        .width('100%')
        .padding({ top: 2 })

        if (this.filteredCloudMessages().length === 0) {
          Text('当前筛选下没有消息')
            .fontFamily(this.appFontFamily('当前筛选下没有消息'))
            .fontWeight(this.appFontWeight())
            .fontSize(13)
            .fontColor(this.textSecondaryColor())
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 18, bottom: 18 })
        }

        ForEach(this.filteredCloudMessages(), (msg: MijiaMessageItem) => {
          this.cloudMessageCard(msg)
        }, (msg: MijiaMessageItem) => `${msg.messageId}_${msg.time}`)
      }

      if (this.alerts.length > 0) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.bell')).fontSize(18).fontColor([HwColor.primary])
          Text('设备提醒')
            .fontFamily(this.appFontFamily('设备提醒'))
            .fontWeight(this.appFontWeight())
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textPrimaryColor())
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ top: 4 })
      }

      ForEach(this.alerts, (alert: AlertItem) => {
        this.alertCard(alert)
      }, (alert: AlertItem) => `${alert.type}_${alert.did}`)

      Blank()
        .height(this.isWideScreen ? 24 : BOTTOM_BAR_HEIGHT + BOTTOM_BAR_MARGIN + this.navigationBarHeight + 24)
    }
    .width('100%')
    .constraintSize({
      maxWidth: this.isWideScreen ? MAX_CONTENT_WIDTH : '100%'
    })
    .padding({ left: this.contentPadding(), right: this.contentPadding() })
  }

  @Builder
  homeRefreshHeader() {
    Row({ space: 6 }) {
      if (this.homeRefreshing) {
        LoadingProgress()
          .width(20)
          .height(20)
          .color(HwColor.primary)
      }
      Text(this.homeRefreshText)
        .fontSize(14)
        .fontColor(this.textSecondaryColor())
    }
    .width('100%')
    .height(44)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  smartRefreshHeader() {
    Row({ space: 6 }) {
      if (this.smartRefreshing) {
        LoadingProgress()
          .width(20)
          .height(20)
          .color(HwColor.primary)
      }
      Text(this.smartRefreshText)
        .fontSize(14)
        .fontColor(this.textSecondaryColor())
    }
    .width('100%')
    .height(44)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  alertRefreshHeader() {
    Row({ space: 6 }) {
      if (this.alertRefreshing) {
        LoadingProgress()
          .width(20)
          .height(20)
          .color(HwColor.primary)
      }
      Text(this.alertRefreshText)
        .fontSize(14)
        .fontColor(this.textSecondaryColor())
    }
    .width('100%')
    .height(44)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  homePane() {
    Stack({ alignContent: Alignment.Top }) {
      if (this.useOfficialHomeSkin()) {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: [
              ['#D9E8F8', 0.0],
              ['#E3EFFB', 0.45],
              ['#E8F1FB', 1.0]
            ]
          })
      }
      Column() {
        Refresh({ refreshing: $$this.homeRefreshing, builder: this.homeRefreshHeader() }) {
          Scroll(this.homeScroller) {
            Column() {
              if (!this.isWearable && !this.isWideScreen) {
                Blank().height(this.tabHeaderHeight())
              }
              this.homeTabContent()
            }
            .width('100%')
          }
          .width('100%')
          .height('100%')
          .align(this.cardsFromTop ? Alignment.Top : Alignment.Center)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
        .width('100%')
        .layoutWeight(1)
        .refreshOffset(this.isWearable || this.isWideScreen ? 48 : this.tabHeaderHeight() + 48)
        .onRefreshing(() => {
          this.handleHomePullRefresh();
        })
        .onStateChange((state: RefreshStatus) => {
          this.homeRefreshText = this.refreshStateText(state);
        })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .layoutWeight(this.isWearable ? 1 : 0)
  }

  @Builder
  smartPane() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        Refresh({ refreshing: $$this.smartRefreshing, builder: this.smartRefreshHeader() }) {
          Scroll(this.smartScroller) {
            Column() {
              if (!this.isWearable && !this.isWideScreen) {
                Blank().height(this.tabHeaderHeight())
              }
              this.smartTabContent()
            }
            .width('100%')
          }
          .width('100%')
          .height('100%')
          .align(this.cardsFromTop ? Alignment.Top : Alignment.Center)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
        .width('100%')
        .layoutWeight(1)
        .refreshOffset(this.isWearable || this.isWideScreen ? 48 : this.tabHeaderHeight() + 48)
        .onRefreshing(() => {
          this.handleSmartPullRefresh();
        })
        .onStateChange((state: RefreshStatus) => {
          this.smartRefreshText = this.refreshStateText(state);
        })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .layoutWeight(this.isWearable ? 1 : 0)
  }

  @Builder
  alertPane() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        Refresh({ refreshing: $$this.alertRefreshing, builder: this.alertRefreshHeader() }) {
          Scroll(this.alertScroller) {
            Column() {
              if (!this.isWearable && !this.isWideScreen) {
                Blank().height(this.tabHeaderHeight())
              }
              this.alertTabContent()
            }
            .width('100%')
          }
          .width('100%')
          .height('100%')
          .align(this.cardsFromTop ? Alignment.Top : Alignment.Center)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
        .width('100%')
        .layoutWeight(1)
        .refreshOffset(this.isWearable || this.isWideScreen ? 48 : this.tabHeaderHeight() + 48)
        .onRefreshing(() => {
          this.handleAlertPullRefresh();
        })
        .onStateChange((state: RefreshStatus) => {
          this.alertRefreshText = this.refreshStateText(state);
        })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .layoutWeight(this.isWearable ? 1 : 0)
  }

  @Builder
  minePane() {
    Stack({ alignContent: Alignment.Top }) {
      Scroll(this.mineScroller) {
        Column() {
          if (!this.isWearable && !this.isWideScreen) {
            Blank().height(this.tabHeaderHeight())
          }
          this.mineTabContent()
        }
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .align(this.cardsFromTop ? Alignment.Top : Alignment.Center)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .layoutWeight(this.isWearable ? 1 : 0)
  }

  @Builder
  wearableTabButton(index: number) {
    Column({ space: 3 }) {
      this.tabIcon(index)
      Text(this.tabLabel(index))
        .fontFamily(this.appFontFamily(this.tabLabel(index)))
        .fontWeight(this.appFontWeight())
        .fontSize(12)
        .fontColor(this.activeTab === index ? HwColor.primary : this.textSecondaryColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height(52)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.onTabSelected(index);
    })
  }

  @Builder
  wearableContent() {
    Column() {
      if (this.activeTab === 0) {
        this.homePane()
      } else {
        this.minePane()
      }
      Row() {
        this.wearableTabButton(0)
        this.wearableTabButton(1)
      }
      .width('100%')
      .height(56)
      .padding({ left: 8, right: 8, bottom: this.navigationBarHeight })
      .backgroundColor('#CCFFFFFF')
    }
    .width('100%')
    .height('100%')
    .layoutWeight(this.isWearable ? 1 : 0)
  }

  /** 首页刷新：设备列表 + 概览卡（温湿度/PM2.5）一起刷新 */
  private refreshHomeData(silent: boolean = false): void {
    this.loadData(true, silent).then(() => {
      this.loadInfoData(true);
      if (!silent) {
        this.getUIContext().getPromptAction().showToast({ message: '已刷新' });
      }
    }).catch((err: Error) => {
      Logger.error('refresh home data failed, %{public}s', err.message);
      if (!silent) {
        this.getUIContext().getPromptAction().showToast({ message: '刷新失败' });
      }
    });
  }

  private refreshStateText(state: RefreshStatus): string {
    if (state === RefreshStatus.OverDrag) {
      return '释放立即刷新';
    }
    if (state === RefreshStatus.Refresh) {
      return '正在刷新…';
    }
    if (state === RefreshStatus.Done) {
      return '刷新完成';
    }
    return '下拉刷新';
  }

  private handleHomePullRefresh(): void {
    this.homeRefreshing = true;
    this.loadData(true, true)
      .then(() => this.loadInfoData(true))
      .catch(() => {
      })
      .finally(() => {
        this.homeRefreshing = false;
      });
  }

  private handleSmartPullRefresh(): void {
    this.smartRefreshing = true;
    this.loadScenes(true).finally(() => {
      this.smartRefreshing = false;
    });
  }

  private handleAlertPullRefresh(): void {
    this.alertRefreshing = true;
    this.buildAlerts();
    this.refreshCloudMessages().finally(() => {
      this.alertRefreshing = false;
    });
  }

  private onTabSelected(index: number): void {
    FeedbackLogService.recordOperation('UI', `切换标签 ${index}`);
    this.activeTab = index;
    if (this.isWearable) {
      if (index === 1) {
        this.loadData(true, true);
        this.loadAccount();
      }
      return;
    }
    if (index === 0) {
      this.refreshInfoOnEnter();
      this.startInfoRefreshTimer();
      this.startHomeSilentRefreshTimer();
    } else {
      this.stopInfoRefreshTimer();
      this.stopHomeSilentRefreshTimer();
    }
    if (index === 1) {
      this.loadScenes(false);
    } else if (index === 2) {
      this.buildAlerts();
      this.refreshCloudMessages();
    } else if (index === 3) {
      this.loadData(true, true);
      this.loadAccount();
    }
  }

  @Builder
  tabContent() {
    if (this.isWideScreen) {
      HdsTabs({
        controller: this.tabsController,
        index: this.activeTab
      }) {
        TabContent() { this.homePane() }.tabBar(this.tabItem(0))
        TabContent() { this.smartPane() }.tabBar(this.tabItem(1))
        TabContent() { this.alertPane() }.tabBar(this.tabItem(2))
        TabContent() { this.minePane() }.tabBar(this.tabItem(3))
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.tabHeaderHeight() })
      .barPosition(BarPosition.Start)
      .vertical(true)
      .barWidth(this.sideBarWidth)
      .barHeight('100%')
      .barOverlap(false)
      .scrollable(false)
      .animationDuration(this.homeSmoothSwitch ? 300 : 0)
      .onSelected((index: number) => {
        this.onTabSelected(index);
      })

      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(1)
          .height('100%')
          .backgroundColor('#14000000')
      }
      .width(12)
      .height('100%')
      .position({ x: this.sideBarWidth - 6, y: this.tabHeaderHeight() })
      .backgroundColor(this.dragHovered ? '#0A000000' : Color.Transparent)
      .onHover((isHover: boolean) => {
        this.dragHovered = isHover;
      })
      .gesture(
        PanGesture({ fingers: 1, direction: PanDirection.Horizontal })
          .onActionStart(() => {
            this.dragStartWidth = this.sideBarWidth;
          })
          .onActionUpdate((event: GestureEvent) => {
            const maxWidth: number = Math.min(this.screenWidthVp * 0.4, SIDE_BAR_WIDTH_MAX);
            this.sideBarWidth = Math.max(SIDE_BAR_WIDTH_MIN,
              Math.min(this.dragStartWidth + event.offsetX, maxWidth));
          })
      )
      } else if (this.isWearable) {
        this.wearableContent()
      } else if (this.homeLayout !== 'classic') {
      HdsTabs({
        controller: this.tabsController,
        index: this.activeTab
      }) {
        TabContent() { this.homePane() }.tabBar(this.tabItem(0))
        TabContent() { this.smartPane() }.tabBar(this.tabItem(1))
        TabContent() { this.alertPane() }.tabBar(this.tabItem(2))
        TabContent() { this.minePane() }.tabBar(this.tabItem(3))
      }
      .width('100%').height('100%').padding({ bottom: this.navigationBarHeight })
      .barPosition(BarPosition.End).vertical(false).barOverlap(false)
      .barHeight(56).scrollable(false)
      .backgroundColor(this.activeTab === 0 && this.isDarkMode ? '#16171A' : HwColor.surface)
      .barBackgroundColor(this.activeTab === 0 && this.isDarkMode ? '#16171A' : HwColor.surface)
      .animationDuration(this.homeSmoothSwitch ? 300 : 0)
      .onSelected((index: number) => { this.onTabSelected(index); })
    } else {
      HdsTabs({
        controller: this.tabsController,
        index: this.activeTab
      }) {
        TabContent() { this.homePane() }.tabBar(this.tabBarStyle(0))
        TabContent() { this.smartPane() }.tabBar(this.tabBarStyle(1))
        TabContent() { this.alertPane() }.tabBar(this.tabBarStyle(2))
        TabContent() { this.minePane() }.tabBar(this.tabBarStyle(3))
      }
      .width('100%')
      .height('100%')
      .barPosition(BarPosition.End)
      .vertical(false)
      .barOverlap(true)
      .scrollable(false)
      .animationDuration(this.homeSmoothSwitch ? 300 : 0)
      .onSelected((index: number) => {
        this.onTabSelected(index);
      })
      .barFloatingStyle({
        barBottomMargin: 32,
        barSideMargin: 16,
        gradientMask: {
          maskColor: '#00000000',
          maskHeight: 0
        },
        lightColor: Color.White,
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: immersiveLightLevel()
        }
      })
    }
  }

  build() {
    Column() {
      HdsNavigation(this.pageInfos) {
      Stack({ alignContent: Alignment.TopStart }) {
        AppBackground()

        // 切换主题时重建缓存的标签页，刷新非响应式色板和系统材质。
        ForEach([this.isDarkMode], (dark: boolean) => {
          this.tabContent()
        }, (dark: boolean) => String(dark))
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .clip(this.isWearable)
      .borderRadius(this.isWearable ? '50%' : 0)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.isDarkMode ? HwColor.backgroundDark : HwColor.background)
    .systemBarStyle((this.homeLayout !== 'classic' || this.homeWallpapers['classic'] || this.useOfficialHomeSkin()) &&
      this.activeTab === 0 && !this.isWideScreen
      ? { statusBarContentColor: '#FFFFFF' } : undefined,
      (this.homeLayout !== 'classic' || this.homeWallpapers['classic'] || this.useOfficialHomeSkin()) &&
        this.activeTab === 0 && !this.isWideScreen
        ? { statusBarContentColor: '#FFFFFF' } : undefined)
    .mode(this.autoMultiColumn && !this.pcLayoutEnabled && this.screenWidthVp >= 840
      ? NavigationMode.Auto : NavigationMode.Stack)
    .titleBar({
      avoidLayoutSafeArea: true,
      style: gradientBlurStyle(this.isDarkMode, this.useOfficialHomeSkin()),
      content: {
        title: {
          mainTitle: this.cardSortMode ? '编辑卡片' : this.pageTitle(),
          subTitle: !this.cardSortMode && this.activeTab === 1 && this.selectedHomeName.length > 0
            ? this.selectedHomeName
            : undefined
        },
        menu: this.cardSortMode ? {
          value: [
            {
              content: {
                label: '完成',
                icon: $r('sys.symbol.checkmark'),
                isEnabled: true,
                action: () => {
                  this.exitCardSortMode();
                }
              }
            }
          ]
        } : (this.activeTab === 0 ? {
          value: [
            {
              content: {
                label: '选择家庭',
                icon: $r('sys.symbol.house'),
                isEnabled: true,
                action: () => {
                  FeedbackLogService.recordOperation('UI', '打开选择家庭');
                  this.homeSheetKind = 'family'; this.showHomeSheet = true;
                }
              }
            },
            {
              content: {
                label: '搜索设备',
                icon: $r('sys.symbol.magnifyingglass'),
                isEnabled: true,
                action: () => {
                  this.toggleHomeSearch();
                }
              }
            },
            {
              content: {
                label: '设备排序',
                icon: $r('sys.symbol.line_3_horizontal'),
                isEnabled: true,
                action: () => {
                  this.homeSheetKind = 'sort'; this.showHomeSheet = true;
                }
              }
            },
            {
              content: {
                label: '房间与设备管理',
                icon: $r('sys.symbol.square_grid_2x2'),
                isEnabled: true,
                action: () => {
                  FeedbackLogService.recordOperation('UI', '顶部进入房间管理');
                  this.getUIContext().getRouter().pushUrl({ url: 'pages/RoomsPage' });
                }
              }
            },
            {
              content: {
                label: '消息',
                icon: $r('sys.symbol.bell'),
                isEnabled: true,
                action: () => {
                  this.onTabSelected(2);
                }
              }
            },
            {
              content: {
                label: '更多',
                icon: $r('sys.symbol.plus'),
                isEnabled: true,
                action: () => {
                  FeedbackLogService.recordOperation('UI', '首页顶部更多');
                  this.homeSheetKind = 'sort'; this.showHomeSheet = true;
                }
              }
            }
          ]
        } : (this.activeTab === 1 ? {
          value: [
            {
              content: {
                label: '创建智能',
                icon: $r('sys.symbol.plus'),
                isEnabled: true,
                action: () => {
                  FeedbackLogService.recordOperation('UI', '智能页右上角创建智能');
                  this.openSceneCreatePage();
                }
              }
            }
          ]
        } : undefined))
      }
    })
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideTitleBar(this.isWearable)
    .hideBackButton(true)
    .hideToolBar(true, true)
    .bindToScrollable([this.homeScroller, this.smartScroller, this.alertScroller, this.mineScroller])
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .keyboardShortcut('R', [ModifierKey.CTRL], () => {
      FeedbackLogService.recordOperation('KEYBOARD', 'Ctrl+R 刷新当前页');
      this.refreshCurrentTab();
    })
    .keyboardShortcut(FunctionKey.ESC, [], () => {
      if (this.pageInfos.size() > 0) {
        this.pageInfos.pop();
      }
    })
  }
  .width('100%')
  .height('100%')
    .keyboardShortcut('F', [ModifierKey.CTRL], () => {
      if (this.pageInfos.size() > 0 || this.isWearable) return;
      if (this.activeTab !== 0) AppStorage.setOrCreate('pendingHomeTab', 0);
      this.showHomeSearch = true;
      setTimeout(() => {
        this.homeScroller.scrollEdge(Edge.Top);
        this.getUIContext().getFocusController().requestFocus('homeSearch');
      }, 50);
    })
  .bindSheet(this.showHomeSheet, this.homeSheetContent(),
    immersiveSheetOptions(SheetSize.FIT_CONTENT, () => { this.showHomeSheet = false; }))
  }
}
