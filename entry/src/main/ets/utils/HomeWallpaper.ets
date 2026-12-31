// SPDX-License-Identifier: GPL-3.0-or-later
export interface HomeWallpaperOption {
  id: string;
  title: string;
  image?: Resource;
  night?: Resource;
}

export const HOME_WALLPAPERS: HomeWallpaperOption[] = [
  { id: '', title: '默认' },
  { id: 'room', title: '暖阳', image: $r('app.media.zhiju_room'), night: $r('app.media.zhiju_room_night') },
  { id: 'dusk', title: '暮灯', image: $r('app.media.zhiju_dusk_day'), night: $r('app.media.zhiju_dusk') },
  { id: 'mist', title: '云山', image: $r('app.media.zhiju_mist'), night: $r('app.media.zhiju_mist_night') },
  { id: 'garden', title: '青庭', image: $r('app.media.zhiju_garden'), night: $r('app.media.zhiju_garden_night') },
  { id: 'coast', title: '晴湾', image: $r('app.media.zhiju_coast'), night: $r('app.media.zhiju_coast_night') },
  { id: 'sunset', title: '落霞', image: $r('app.media.zhiju_sunset_day'), night: $r('app.media.zhiju_sunset') },
  { id: 'moon', title: '月夜', image: $r('app.media.zhiju_moon_day'), night: $r('app.media.zhiju_moon') },
  { id: 'aurora', title: '极光', image: $r('app.media.zhiju_aurora_day'), night: $r('app.media.zhiju_aurora') }
];

export function wallpaperSource(choice: string, layout: string, dark: boolean): ResourceStr {
  if (choice && choice.startsWith('file://')) return choice;
  const preset = HOME_WALLPAPERS.find(item => item.id === choice);
  if (preset?.image) return dark && preset.night ? preset.night : preset.image;
  if (layout === 'rooms') return dark ? $r('app.media.zhiju_dusk') : $r('app.media.zhiju_room');
  if (layout === 'scenes') return dark ? $r('app.media.zhiju_moon') : $r('app.media.zhiju_moon_day');
  return '';
}
