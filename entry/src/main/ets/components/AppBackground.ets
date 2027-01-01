/*
 * 米家（MiHome Harmony）— HarmonyOS 7 / NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 VitoCoooper & upstream contributors
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HwColor } from '../utils/DesignTokens';

export interface WallpaperPresetOption {
  id: string;
  label: string;
  lightColors: Array<[ResourceColor, number]>;
  darkColors: Array<[ResourceColor, number]>;
}

export const WALLPAPER_PRESETS: WallpaperPresetOption[] = [
  {
    id: '',
    label: '纯净',
    lightColors: [['#F5F7FA', 0.0], ['#EEF2F7', 1.0]],
    darkColors: [['#121214', 0.0], ['#0D0D0F', 1.0]]
  },
  {
    id: 'aurora',
    label: '晴空',
    lightColors: [['#DDF0FF', 0.0], ['#EDF5FC', 0.48], ['#F7F9FC', 1.0]],
    darkColors: [['#0F2336', 0.0], ['#101B28', 0.5], ['#0C1117', 1.0]]
  },
  {
    id: 'warm',
    label: '暖沙',
    lightColors: [['#F9EFE3', 0.0], ['#F7F3ED', 0.52], ['#F5F6F8', 1.0]],
    darkColors: [['#261E18', 0.0], ['#191614', 0.52], ['#101215', 1.0]]
  },
  {
    id: 'sage',
    label: '林苔',
    lightColors: [['#E2F0E8', 0.0], ['#EEF4F1', 0.52], ['#F5F7F8', 1.0]],
    darkColors: [['#13231D', 0.0], ['#111A18', 0.52], ['#0D1114', 1.0]]
  },
  {
    id: 'dusk',
    label: '暮岚',
    lightColors: [['#E6E7F8', 0.0], ['#EFF1F8', 0.5], ['#F6F7FA', 1.0]],
    darkColors: [['#1A1B30', 0.0], ['#141624', 0.52], ['#0E1016', 1.0]]
  },
  {
    id: 'obsidian',
    label: '曜石',
    lightColors: [['#DDE3EB', 0.0], ['#ECEFF4', 0.5], ['#F5F7FA', 1.0]],
    darkColors: [['#181F28', 0.0], ['#10141B', 0.52], ['#090C10', 1.0]]
  }
];

function findPreset(id: string): WallpaperPresetOption | undefined {
  for (let i = 0; i < WALLPAPER_PRESETS.length; i++) {
    if (WALLPAPER_PRESETS[i].id === id) {
      return WALLPAPER_PRESETS[i];
    }
  }
  return undefined;
}

/**
 * 全局页面底图：
 * 1. 选择内置氛围渐变预设时，呈现低饱和柔光渐变（自动适配浅色/深色模式）。
 * 2. 设置自定义图片背景时，叠加可调高斯虚化 + 自适应柔雾蒙版 + 顶部/底部边缘过渡，
 *    避免原图直出抢视线或被顶栏/底栏硬切。
 * 注意：背景 Image 上不添加边框/圆角/裁剪等修饰，避免触发渲染服务异常。
 */
@Component
export struct AppBackground {
  @StorageLink('backgroundImage') wallpaperImage: string = '';
  @StorageLink('wallpaperPreset') wallpaperPreset: string = '';
  @StorageLink('wallpaperBlur') wallpaperBlur: number = 24;
  @StorageLink('wallpaperDim') wallpaperDim: number = 38;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;

  private scrimColor(): string {
    const pct = Math.max(0, Math.min(85, Math.round(this.wallpaperDim)));
    const alpha = Math.round((pct / 100) * 255).toString(16).padStart(2, '0').toUpperCase();
    return this.isDarkMode ? `#${alpha}0E1319` : `#${alpha}F5F8FC`;
  }

  private topFadeColors(): Array<[ResourceColor, number]> {
    return this.isDarkMode
      ? [['#4D0C1117', 0.0], ['#000C1117', 1.0]]
      : [['#33F4F7FB', 0.0], ['#00F4F7FB', 1.0]];
  }

  private bottomFadeColors(): Array<[ResourceColor, number]> {
    return this.isDarkMode
      ? [['#000C1117', 0.0], ['#4D0C1117', 1.0]]
      : [['#00F4F7FB', 0.0], ['#33F4F7FB', 1.0]];
  }

  private ambientOrbColor(): ResourceColor {
    if (this.wallpaperPreset === 'aurora') {
      return this.isDarkMode ? '#331D70B8' : '#4084C5F7';
    }
    if (this.wallpaperPreset === 'warm') {
      return this.isDarkMode ? '#2ED48B4B' : '#3CEBC99E';
    }
    if (this.wallpaperPreset === 'sage') {
      return this.isDarkMode ? '#2E2F8F6B' : '#3C9CD4B6';
    }
    if (this.wallpaperPreset === 'dusk') {
      return this.isDarkMode ? '#336D6AD6' : '#38B8BCEE';
    }
    return this.isDarkMode ? '#225E738B' : '#26A9BCD1';
  }

  private activePreset(): WallpaperPresetOption | undefined {
    if (this.wallpaperPreset.length === 0) {
      return undefined;
    }
    return findPreset(this.wallpaperPreset);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.isDarkMode) {
        // 深色模式统一使用纯黑底，避免与深色卡片混在一起分不清层次
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#000000')
      } else if (this.activePreset() !== undefined) {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 165,
            colors: this.isDarkMode
              ? (this.activePreset() as WallpaperPresetOption).darkColors
              : (this.activePreset() as WallpaperPresetOption).lightColors
          })
        // 顶部柔和光晕，增强空间纵深感但不抢前景
        Column()
          .width('100%')
          .height(340)
          .radialGradient({
            center: ['78%', '12%'],
            radius: 260,
            colors: [[this.ambientOrbColor(), 0.0], ['#00000000', 1.0]]
          })
      } else if (this.wallpaperImage.length > 0) {
        Image(this.wallpaperImage)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .blur(Math.max(0, Math.min(60, this.wallpaperBlur)))
        // 柔雾蒙版：提升浅色/深色模式下前景文字与玻璃卡片的层次和可读性
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.scrimColor())
        // 仅在「纯净」模式下保留微弱过渡；有壁纸/预设时由系统顶栏完全透出
        Column()
          .width('100%')
          .height(100)
          .linearGradient({
            angle: 180,
            colors: this.topFadeColors()
          })
        Column()
          .width('100%')
          .height(120)
          .position({ x: 0, y: '100%' })
          .markAnchor({ x: 0, y: '100%' })
          .linearGradient({
            angle: 180,
            colors: this.bottomFadeColors()
          })
      } else {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: this.isDarkMode
              ? [['#1F2023', 0.0], ['#18191C', 0.5], ['#121214', 1.0]]
              : [['#D9E8F8', 0.0], ['#E3EFFB', 0.5], ['#E8F1FB', 1.0]]
          })
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }
}
