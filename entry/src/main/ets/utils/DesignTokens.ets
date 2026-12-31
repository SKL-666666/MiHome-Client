/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/**
 * 米家官方浅蓝白主题色板
 * - 页面背景：浅蓝
 * - 卡片：白色 / 深灰概览卡
 * - 顶栏：深蓝渐变
 */

export interface HwColorPalette {
  primary: string;
  solid: string;
  accentText: string;
  accentFill: string;
  background: string;
  backgroundDark: string;
  surface: string;
  textPrimary: string;
  textSecondary: string;
  danger: string;
  online: string;
}

export const HwSurfaceLight: string = '#FFFFFF';
export const HwSurfaceDark: string = '#22334F';
export const HwHomeCardLight: string = '#DEFFFFFF';
export const HwHomeCardDark: string = '#CC22334F';

export const HwColor: HwColorPalette = {
  primary: '#3379B7',         // 米居主题蓝（旧版米家浅蓝白方案）
  solid: '#3379B7',
  accentText: '#3379B7',
  accentFill: '#E1EDF9',
  background: '#DCEAF8',
  backgroundDark: '#1A2D44',
  surface: HwSurfaceLight,
  textPrimary: '#1A1A1A',
  textSecondary: '#7A8089',
  danger: '#D94838',
  online: '#1AAB6A'
};

/** 首页顶栏与天空渐变 */
export const MijiaHeaderGradient: string[] = ['#2F658C', '#3B7094', '#46789C'];
export const MijiaHeaderGradientDark: string[] = ['#0E1E30', '#13273D', '#111923'];

/** 通用内容卡（随浅/深色主题切换：白卡 / 深灰卡） */
export let MijiaOverviewCard: string = '#FFFFFF';
export let MijiaOverviewCardPressed: string = '#EEF2F6';
export let MijiaOverviewCardText: string = '#1A1A1A';
export let MijiaOverviewCardValue: string = '#3379B7';

/** 辅助副文颜色 */
export let MijiaDarkSubText: string = '#7A8089';

/** 弹窗背景：浅灰白 / 深蓝灰 */
export let MijiaSheetBackground: string = '#E3EAF4';

/**
 * 应用主题：把暗/浅色值写入 DesignTokens 的可变 token。
 * 页面已普遍 @StorageProp('isDarkMode')，翻转该键会触发整页重建，
 * 重建时读取到的是这里写入的最新值。
 */
export function applyAppTheme(isDark: boolean): void {
  HwColor.accentText = isDark ? '#8FB4FF' : '#3379B7';
  HwColor.accentFill = isDark ? '#1E3552' : '#E1EDF9';
  HwColor.primary = '#3379B7';
  HwColor.background = isDark ? '#1A2D44' : '#DCEAF8';
  HwColor.surface = isDark ? HwSurfaceDark : HwSurfaceLight;
  HwColor.textPrimary = isDark ? '#EDF1F7' : '#1A1A1A';
  HwColor.textSecondary = isDark ? '#9BA8BC' : '#7A8089';
  MijiaOverviewCard = isDark ? '#22334F' : '#FFFFFF';
  MijiaOverviewCardPressed = isDark ? '#2A3C5A' : '#EEF2F6';
  MijiaOverviewCardText = isDark ? '#EDF1F7' : '#1A1A1A';
  MijiaOverviewCardValue = isDark ? '#A9D4FF' : '#3379B7';
  MijiaDarkSubText = isDark ? '#A9B4C4' : '#7A8089';
  MijiaSheetBackground = isDark ? '#2A3B58' : '#E3EAF4';
  HwGlassCardColor.surface = isDark ? '#26364F' : '#E8F0F8';
}

/** 兼容旧引用（深色主题已回退，保留符号避免遗留编译失败） */
export const MijiaSkyGradient: string[] = MijiaHeaderGradient;
export const MijiaDarkCard: string = MijiaOverviewCard;
export const MijiaDarkCardPressed: string = MijiaOverviewCardPressed;
export const MijiaDarkCardText: string = MijiaOverviewCardText;
export const MijiaDarkCardSub: string = '#A0AAB8';
export const MijiaDarkCardIcon: string = MijiaOverviewCardValue;
export const MijiaWhiteCard: string = '#FFFFFF';
export const MijiaWhiteCardText: string = '#1A1A1A';
export const MijiaWhiteCardSub: string = '#7A8089';
export const MijiaOnButton: string = HwColor.online;
export const MijiaOffButton: string = '#4A5666';
export const MijiaTabBar: string = '#1A2D44';
export const MijiaTabBarActive: string = '#FFFFFF';
export const MijiaTabBarInactive: string = '#7A8493';
export const MijiaRoomPill: string = '#FFFFFF';
export const MijiaRoomPillActive: string = '#FFFFFF';
export const MijiaRoomPillText: string = '#FFFFFF';
export const MijiaRoomPillTextActive: string = '#2A4A6E';

export interface HwRadiusScale {
  card: number;
  control: number;
  pill: number;
  small: number;
  large: number;
}

export const HwRadius: HwRadiusScale = {
  card: 14,
  control: 12,
  pill: 999,
  small: 8,
  large: 18
};

export interface HwSpaceScale {
  xs: number;
  sm: number;
  md: number;
  lg: number;
  xl: number;
}

export const HwSpace: HwSpaceScale = {
  xs: 4,
  sm: 8,
  md: 12,
  lg: 16,
  xl: 24
};

export interface HwGlassCardPalette {
  surface: string;
  border: string;
}

export const HwGlassCardColor: HwGlassCardPalette = {
  surface: '#E8F0F8',
  border: '#1A3379B7'
};
