// SPDX-License-Identifier: GPL-3.0-or-later
import { fileIo as fs } from '@kit.CoreFileKit';
import { HOME_WALLPAPERS } from '../utils/HomeWallpaper';
import { AppSettingsStore } from './AppSettingsStore';

export const HOME_LAYOUTS: string[] = ['classic', 'rooms', 'scenes'];

export function wallpaperKey(layout: string): string {
  return 'homeWallpaper.' + layout;
}

export function homePhotoName(layout: string): string {
  return 'homewall_' + layout + '_' + Date.now() + '.jpg';
}

// 备份只记录应用内的文件名，不接收外部路径。
export function isHomePhoto(layout: string, name: string): boolean {
  return HOME_LAYOUTS.includes(layout) && name.startsWith('homewall_' + layout + '_') &&
    /^homewall_[a-z]+_[0-9]+\.jpg$/.test(name);
}

export function homePhotoScale(layout: string, width: number, height: number): number {
  return Math.min(1, (layout === 'classic' ? 2160 : 1280) / Math.max(width, height));
}

export function loadHomeWallpapers(dir: string): void {
  const values: Record<string, string> = {};
  for (const layout of HOME_LAYOUTS) {
    const value = AppSettingsStore.getString(wallpaperKey(layout), '');
    if (isHomePhoto(layout, value)) {
      const path = dir + '/' + value;
      try {
        values[layout] = fs.accessSync(path) ? 'file://' + path : '';
      } catch (_err) {
        values[layout] = '';
      }
    } else {
      values[layout] = HOME_WALLPAPERS.some(item => item.id === value) ? value : '';
    }
  }
  AppStorage.setOrCreate('homeWallpapers', values);
}

export function saveHomeWallpaper(dir: string, layout: string, value: string): void {
  if (!HOME_LAYOUTS.includes(layout)) return;
  const key = wallpaperKey(layout);
  const previous = AppSettingsStore.getString(key, '');
  if (value) {
    AppSettingsStore.setString(key, value);
  } else {
    AppSettingsStore.delete(key);
  }
  loadHomeWallpapers(dir);
  if (previous !== value && isHomePhoto(layout, previous)) {
    try {
      fs.unlinkSync(dir + '/' + previous);
    } catch (_err) {}
  }
}
