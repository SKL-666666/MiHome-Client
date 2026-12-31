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

import { HdsNavigation, HdsNavigationTitleMode, IconStyleMode } from '@kit.UIDesignKit';
import { gradientBlurStyle } from '../utils/NavTitleBar';
import { uiAppearance } from '@kit.ArkUI';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { text } from '@kit.ArkGraphics2D';
import { HwColor, HwRadius, HwSpace, MijiaOverviewCardText, MijiaOverviewCardValue } from '../utils/DesignTokens';
import { loadCustomFonts, resolveAppFontFamily } from '../utils/CustomFonts';
import { IconCircleButton } from '../components/IconCircleButton';
import { AppBackground, WALLPAPER_PRESETS, WallpaperPresetOption } from '../components/AppBackground';
import { AppSettingsStore } from '../storage/AppSettingsStore';
import { FeedbackLogService } from '../services/FeedbackLogService';
import { Haptic } from '../utils/Haptic';
import {
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  describeSystemMaterialStatus,
  surfaceCardBackground
} from '../utils/SystemMaterial';

@Entry
@Component
struct AppearanceSettingsPage {
  private scroller: Scroller = new Scroller();
  private appFontFamily(content: string): string {
    return resolveAppFontFamily(content, this.fontMode, this.fontFamilyZh, this.fontFamilyEn);
  }
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageLink('backgroundImage') wallpaperImage: string = '';
  @StorageLink('wallpaperPreset') wallpaperPreset: string = '';
  @StorageLink('wallpaperBlur') wallpaperBlur: number = 24;
  @StorageLink('wallpaperDim') wallpaperDim: number = 38;
  @StorageLink('autoMultiColumn') autoMultiColumn: boolean = false;
  @StorageLink('fontMode') fontMode: string = 'system';
  @StorageLink('fontFamilyEn') fontFamilyEn: string = 'system';
  @StorageLink('fontFamilyZh') fontFamilyZh: string = 'system';
  @StorageLink('fontSizeMode') fontSizeMode: string = 'system';
  @StorageLink('fontSizeValue') fontSizeValue: number = 16;
  @StorageLink('fontWeightMode') fontWeightMode: string = 'system';
  @StorageLink('fontWeightValue') fontWeightValue: number = 400;
  @StorageLink('cardsFromTop') cardsFromTop: boolean = true;
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;
  @StorageLink('customFonts') customFonts: string[] = [];
  @State themeMode: number = AppSettingsStore.getNumber('themeMode', ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
  @State backgroundMessage: string = '';
  @State fontMessage: string = '';
  @State availableFonts: string[] = [];

  aboutToAppear(): void {
    FeedbackLogService.setCurrentPage('外观设置页');
    this.loadCustomFonts();
    this.refreshAvailableFonts();
    this.applyFontSizeScale();
  }

  onPageShow(): void {
    this.refreshAvailableFonts();
  }

  private changeTheme(mode: ConfigurationConstant.ColorMode): void {
    if (mode === this.themeMode) return;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      AppSettingsStore.setNumber('themeMode', mode);
      context.getApplicationContext().setColorMode(mode);
      this.themeMode = mode;
    } catch (_err) {
      AppSettingsStore.setNumber('themeMode', this.themeMode);
      this.getUIContext().getPromptAction().showToast({ message: '深色模式切换失败' });
    }
  }

  @Builder
  themeOption(label: string, mode: ConfigurationConstant.ColorMode) {
    Text(label).layoutWeight(1).height(40).fontSize(14).textAlign(TextAlign.Center)
      .fontColor(this.themeMode === mode ? HwColor.accentText : HwColor.textSecondary)
      .borderRadius(10).backgroundColor(this.themeMode === mode ? HwColor.accentFill : Color.Transparent)
      .accessibilityText(label + (this.themeMode === mode ? '，已选' : ''))
      .onClick(() => this.changeTheme(mode))
  }

  private fontDir(): string {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    return `${context.filesDir}/custom_fonts`;
  }

  loadCustomFonts(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    loadCustomFonts(context.filesDir, this.customFonts);
  }

  async refreshAvailableFonts(): Promise<void> {
    const names: string[] = [];
    for (let i = 0; i < this.customFonts.length; i++) {
      const fileName = this.customFonts[i];
      const alias = fileName.substring(0, fileName.length - 4);
      if (names.indexOf(alias) < 0) {
        names.push(alias);
      }
    }
    try {
      const systemFonts = await text.getSystemFontFullNamesByType(text.SystemFontType.ALL);
      for (let i = 0; i < systemFonts.length; i++) {
        const family = systemFonts[i];
        if (names.indexOf(family) < 0) {
          names.push(family);
        }
      }
    } catch (err) {
    }
    this.availableFonts = names;
  }

  async pickBackgroundImage(layout: string = ''): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const imagePicker = new photoAccessHelper.PhotoViewPicker();
      const result = await imagePicker.select({
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
        maxSelectNumber: 1
      });
      if (result.photoUris.length === 0) {
        return;
      }
      const sourceUri = result.photoUris[0];
      const tempPath = `${context.cacheDir}/background_source`;
      let cropUri = sourceUri;
      try {
        try {
          fs.unlinkSync(tempPath);
        } catch (ignored) {
        }
        await fs.copyFile(sourceUri, tempPath);
        cropUri = `file://${tempPath}`;
      } catch (copyErr) {
        // Keep the picker URI when the sandbox copy is unavailable.
      }
      this.getUIContext().getRouter().pushUrl({
        url: 'pages/BackgroundCropPage',
        params: { sourceUri: cropUri, layout: layout }
      });
    } catch (err) {
      this.backgroundMessage = '选择图片失败';
    }
  }

  clearBackground(): void {
    this.wallpaperImage = '';
    this.wallpaperPreset = '';
    AppSettingsStore.delete('backgroundImage');
    AppSettingsStore.delete('wallpaperPreset');
    this.backgroundMessage = '已恢复默认纯净背景';
  }

  private selectWallpaperPreset(presetId: string): void {
    Haptic.soft();
    this.wallpaperPreset = presetId;
    AppSettingsStore.setString('wallpaperPreset', presetId);
    if (presetId.length === 0 && this.wallpaperImage.length > 0) {
      // 用户选择「纯净」时同时清空自定义照片，回到纯净默认背景
      this.wallpaperImage = '';
      AppSettingsStore.delete('backgroundImage');
    }
    this.backgroundMessage = '';
  }

  private updateWallpaperBlur(value: number): void {
    const rounded = Math.round(value);
    this.wallpaperBlur = rounded;
    AppSettingsStore.setNumber('wallpaperBlur', rounded);
  }

  private updateWallpaperDim(value: number): void {
    const rounded = Math.round(value);
    this.wallpaperDim = rounded;
    AppSettingsStore.setNumber('wallpaperDim', rounded);
  }

  private hasCustomBackground(): boolean {
    return this.wallpaperPreset.length > 0 || this.wallpaperImage.length > 0;
  }

  private presetSelected(presetId: string): boolean {
    if (presetId.length === 0) {
      return this.wallpaperPreset.length === 0 && this.wallpaperImage.length === 0;
    }
    return this.wallpaperPreset === presetId;
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontFamily(this.appFontFamily(title))
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(HwColor.textSecondary)
      .width('100%')
      .padding({ left: 6, top: 6 })
  }

  @Builder
  backgroundStudioCard() {
    Column({ space: 16 }) {
      Row({ space: 8 }) {
        Text('氛围背景')
          .fontFamily(this.appFontFamily('氛围背景'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
          .layoutWeight(1)
        Text(this.wallpaperPreset.length > 0
          ? '内置氛围'
          : (this.wallpaperImage.length > 0 ? '自定义照片' : '纯净默认'))
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
      }
      .width('100%')

      Row({ space: 8 }) {
        ForEach(WALLPAPER_PRESETS, (preset: WallpaperPresetOption) => {
          Column({ space: 6 }) {
            Stack({ alignContent: Alignment.Center }) {
              Column()
                .width('100%')
                .height(48)
                .borderRadius(12)
                .linearGradient({
                  angle: 160,
                  colors: this.isDarkMode ? preset.darkColors : preset.lightColors
                })
                .border({
                  width: this.presetSelected(preset.id) ? 2 : 1,
                  color: this.presetSelected(preset.id)
                    ? HwColor.primary
                    : (this.isDarkMode ? '#33FFFFFF' : '#1F000000')
                })
              if (this.presetSelected(preset.id)) {
                Stack({ alignContent: Alignment.Center }) {
                  SymbolGlyph($r('sys.symbol.checkmark'))
                    .fontSize(12)
                    .fontColor([Color.White])
                }
                .width(18)
                .height(18)
                .borderRadius(9)
                .backgroundColor(HwColor.primary)
              }
            }
            .width('100%')
            Text(preset.label)
              .fontSize(12)
              .fontWeight(this.presetSelected(preset.id) ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.presetSelected(preset.id) ? HwColor.primary : HwColor.textSecondary)
              .maxLines(1)
          }
          .layoutWeight(1)
          .onClick(() => {
            this.selectWallpaperPreset(preset.id);
          })
        }, (preset: WallpaperPresetOption) => preset.id || 'pure')
      }
      .width('100%')

      Row({ space: 10 }) {
        Button() {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.picture')).fontSize(16).fontColor([HwColor.primary])
            Text(this.wallpaperImage.length > 0 ? '更换照片' : '从相册选图')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(HwColor.accentText)
          }
        }
        .layoutWeight(1)
        .height(40)
        .borderRadius(12)
        .backgroundColor(HwColor.accentFill)
        .enabled(!this.autoMultiColumn)
        .onClick(() => {
          this.pickBackgroundImage();
        })

        if (this.hasCustomBackground()) {
          Button('恢复纯净')
            .height(40)
            .padding({ left: 16, right: 16 })
            .borderRadius(12)
            .fontSize(14)
            .fontColor(HwColor.textSecondary)
            .backgroundColor(this.isDarkMode ? '#26FFFFFF' : '#14000000')
            .enabled(!this.autoMultiColumn)
            .onClick(() => {
              this.showClearBackgroundDialog();
            })
        }
      }
      .width('100%')

      if (this.wallpaperImage.length > 0 && this.wallpaperPreset.length === 0) {
        Column({ space: 12 }) {
          Divider().color(this.isDarkMode ? '#22FFFFFF' : '#14000000')

          Column({ space: 4 }) {
            Row() {
              Text('背景虚化')
                .fontSize(14)
                .fontColor(HwColor.textPrimary)
                .layoutWeight(1)
              Text(`${Math.round(this.wallpaperBlur)}`)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(HwColor.primary)
            }
            .width('100%')
            Slider({
              value: this.wallpaperBlur,
              min: 0,
              max: 60,
              step: 2,
              style: SliderStyle.InSet
            })
              .width('100%')
              .selectedColor(HwColor.primary)
              .onChange((val: number) => {
                this.updateWallpaperBlur(val);
              })
          }
          .width('100%')

          Column({ space: 4 }) {
            Row() {
              Text('柔雾蒙版')
                .fontSize(14)
                .fontColor(HwColor.textPrimary)
                .layoutWeight(1)
              Text(`${Math.round(this.wallpaperDim)}%`)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(HwColor.primary)
            }
            .width('100%')
            Slider({
              value: this.wallpaperDim,
              min: 0,
              max: 80,
              step: 2,
              style: SliderStyle.InSet
            })
              .width('100%')
              .selectedColor(HwColor.primary)
              .onChange((val: number) => {
                this.updateWallpaperDim(val);
              })
          }
          .width('100%')
        }
        .width('100%')
      }

      if (this.autoMultiColumn) {
        Text('自动多栏开启时暂不支持自定义背景')
          .fontSize(12)
          .fontColor(HwColor.textSecondary)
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
    .opacity(this.autoMultiColumn ? 0.55 : 1)
    .clip(true)
  }

  showClearBackgroundDialog(): void {
    this.getUIContext().showAlertDialog({
      title: '清空背景',
      message: '确定要清空当前自定义背景吗？清空后无法恢复。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '清空',
        fontColor: HwColor.danger,
        action: () => {
          this.clearBackground();
        }
      }
    });
  }

  async uploadFont(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const documentPicker = new picker.DocumentViewPicker(context);
      const result = await documentPicker.select({
        maxSelectNumber: 1,
        fileSuffixFilters: ['.ttf', '.otf']
      });
      if (result.length === 0) {
        return;
      }
      const sourceUri = result[0];
      let srcFile: fs.File | undefined = undefined;
      let fileName = '';
      try {
        srcFile = fs.openSync(sourceUri, fs.OpenMode.READ_ONLY);
        fileName = srcFile.name;
      } catch (openErr) {
        this.fontMessage = '无法读取所选字体文件';
        return;
      }
      if (fileName.length === 0) {
        try {
          const rawName = sourceUri.split('/').pop() ?? '';
          fileName = decodeURIComponent(rawName);
        } catch (nameErr) {
          this.fontMessage = '无法识别字体文件名';
          return;
        }
      }
      if (srcFile === undefined) {
        this.fontMessage = '无法读取所选字体文件';
        return;
      }
      const lowerName = fileName.toLowerCase();
      if (!lowerName.endsWith('.ttf') && !lowerName.endsWith('.otf')) {
        fs.closeSync(srcFile);
        this.fontMessage = '仅支持 ttf / otf 字体文件';
        return;
      }
      const dir = this.fontDir();
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir);
      }
      const ext = lowerName.endsWith('.ttf') ? '.ttf' : '.otf';
      const base = fileName.substring(0, fileName.length - 4);
      let targetName = fileName;
      let index = 1;
      while (fs.accessSync(`${dir}/${targetName}`)) {
        targetName = `${base}_${index}${ext}`;
        index++;
      }
      const targetPath = `${dir}/${targetName}`;
      const dstFile = fs.openSync(targetPath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        const buffer = new ArrayBuffer(1024 * 1024);
        while (true) {
          const readLen = fs.readSync(srcFile.fd, buffer);
          if (readLen <= 0) {
            break;
          }
          fs.writeSync(dstFile.fd, buffer, { length: readLen });
        }
      } finally {
        fs.closeSync(dstFile);
        fs.closeSync(srcFile);
      }
      const alias = targetName.substring(0, targetName.length - 4);
      try {
        text.FontCollection.getGlobalInstance().loadFontSyncWithCheck(alias, `file://${targetPath}`);
      } catch (verifyErr) {
        try {
          fs.unlinkSync(targetPath);
        } catch (ignored) {
        }
        this.fontMessage = '字体文件无效，请上传有效的 ttf / otf 文件';
        return;
      }
      const nextFonts: string[] = this.customFonts.slice();
      nextFonts.push(targetName);
      this.customFonts = nextFonts;
      AppSettingsStore.setStringArray('customFonts', nextFonts);
      this.refreshAvailableFonts();
      this.fontMessage = '字体上传成功';
    } catch (err) {
      this.fontMessage = '上传字体失败';
    }
  }

  setFontMode(mode: string): void {
    this.fontMode = mode;
    AppSettingsStore.setString('fontMode', mode);
  }

  setFontFamily(isEnglish: boolean, family: string): void {
    if (isEnglish) {
      this.fontFamilyEn = family;
      AppSettingsStore.setString('fontFamilyEn', family);
    } else {
      this.fontFamilyZh = family;
      AppSettingsStore.setString('fontFamilyZh', family);
    }
  }

  setFontSizeMode(mode: string): void {
    this.fontSizeMode = mode;
    AppSettingsStore.setString('fontSizeMode', mode);
    this.applyFontSizeScale();
  }

  setFontWeightMode(mode: string): void {
    this.fontWeightMode = mode;
    AppSettingsStore.setString('fontWeightMode', mode);
  }

  onFontSizeChange(value: number): void {
    const rounded = Math.round(value);
    this.fontSizeValue = rounded;
    AppSettingsStore.setNumber('fontSizeValue', rounded);
    this.applyFontSizeScale();
  }

  onFontWeightChange(value: number): void {
    const weight = Math.round(value / 100) * 100;
    this.fontWeightValue = weight;
    AppSettingsStore.setNumber('fontWeightValue', weight);
  }

  private applyFontSizeScale(): void {
    try {
      const appContext = (this.getUIContext().getHostContext() as common.UIAbilityContext).getApplicationContext();
      let scale: number = 1;
      if (this.fontSizeMode === 'custom') {
        scale = this.fontSizeValue / 16;
      } else {
        scale = uiAppearance.getFontScale();
      }
      appContext.setFontSizeScale(scale);
    } catch (err) {
    }
  }

  private appFontWeight(): number {
    return this.fontWeightMode === 'custom' ? this.fontWeightValue : 400;
  }

  fontModeMenu(): MenuElement[] {
    return [
      {
        value: '跟随系统',
        action: () => {
          this.setFontMode('system');
        }
      },
      {
        value: '自定义字体',
        action: () => {
          this.setFontMode('custom');
        }
      }
    ];
  }

  fontFamilyMenu(isEnglish: boolean): MenuElement[] {
    const items: MenuElement[] = [
      {
        value: '跟随系统',
        action: () => {
          this.setFontFamily(isEnglish, 'system');
        }
      }
    ];
    for (let i = 0; i < this.availableFonts.length; i++) {
      const family = this.availableFonts[i];
      items.push({
        value: family,
        action: () => {
          this.setFontFamily(isEnglish, family);
        }
      });
    }
    return items;
  }

  fontSizeModeMenu(): MenuElement[] {
    return [
      {
        value: '跟随系统',
        action: () => {
          this.setFontSizeMode('system');
        }
      },
      {
        value: '自定义',
        action: () => {
          this.setFontSizeMode('custom');
        }
      }
    ];
  }

  fontWeightModeMenu(): MenuElement[] {
    return [
      {
        value: '跟随系统',
        action: () => {
          this.setFontWeightMode('system');
        }
      },
      {
        value: '自定义',
        action: () => {
          this.setFontWeightMode('custom');
        }
      }
    ];
  }

  build() {
    HdsNavigation() {
    Stack({ alignContent: Alignment.TopStart }) {
      AppBackground()
      Column() {
        Scroll(this.scroller) {
          Column({ space: 0 }) {
            Blank().height(56 + this.statusBarHeight)
            Column({ space: 12 }) {
              if (this.backgroundMessage.length > 0) {
                Text(this.backgroundMessage)
                  .fontFamily(this.appFontFamily(this.backgroundMessage))
                  .fontWeight(this.appFontWeight())
                  .fontSize(14)
                  .fontColor(HwColor.primary)
                  .width('100%')
                  .padding({ left: 4, right: 4 })
              }
              if (this.fontMessage.length > 0) {
                Text(this.fontMessage)
                  .fontFamily(this.appFontFamily(this.fontMessage))
                  .fontWeight(this.appFontWeight())
                  .fontSize(14)
                  .fontColor(HwColor.primary)
                  .width('100%')
                  .padding({ left: 4, right: 4 })
              }

            this.sectionTitle('深色模式')
            Row({ space: 3 }) {
              this.themeOption('跟随系统', ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET)
              this.themeOption('始终浅色', ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT)
              this.themeOption('始终深色', ConfigurationConstant.ColorMode.COLOR_MODE_DARK)
            }.width('100%').padding(4).borderRadius(HwRadius.card)
            .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))

            this.sectionTitle('应用背景')
            this.backgroundStudioCard()

            this.sectionTitle('材质与布局')

            Row({ space: 12 }) {
              Column({ space: 4 }) {
                Text('鸿蒙沉浸玻璃材质')
                  .fontFamily(this.appFontFamily('鸿蒙沉浸玻璃材质'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(16)
                  .fontColor(HwColor.textPrimary)
                Text(describeSystemMaterialStatus())
                  .fontFamily(this.appFontFamily(describeSystemMaterialStatus()))
                  .fontWeight(this.appFontWeight())
                  .fontSize(12)
                  .fontColor(MijiaOverviewCardText)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.glassCardEnabled })
                .selectedColor(HwColor.primary)
                .onChange((isOn: boolean) => {
                  this.glassCardEnabled = isOn;
                  AppSettingsStore.setBoolean('glassCardEnabled', isOn);
                  FeedbackLogService.recordOperation('SETTING', isOn ? '开启玻璃质感卡片' : '关闭玻璃质感卡片');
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
              Column({ space: 4 }) {
                Text('沉浸光感交互反馈')
                  .fontFamily(this.appFontFamily('沉浸光感交互反馈'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(16)
                  .fontColor(HwColor.textPrimary)
                Text('触摸卡片与控件时触发 HarmonyOS 7 原生光随指动、形变与边缘点光源')
                  .fontFamily(this.appFontFamily('触摸卡片与控件时触发 HarmonyOS 7 原生光随指动、形变与边缘点光源'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(12)
                  .fontColor(MijiaOverviewCardText)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.immersiveLightEnabled })
                .selectedColor(HwColor.primary)
                .onChange((isOn: boolean) => {
                  this.immersiveLightEnabled = isOn;
                  AppSettingsStore.setBoolean('immersiveLightEnabled', isOn);
                  FeedbackLogService.recordOperation('SETTING', isOn ? '开启沉浸光感交互' : '关闭沉浸光感交互');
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
              Column({ space: 4 }) {
                Text('所有页面卡片从顶部开始排列')
                  .fontFamily(this.appFontFamily('所有页面卡片从顶部开始排列'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(16)
                  .fontColor(HwColor.textPrimary)
                Text('开启后首页、设备详情、信息、我的、房间等页面内容从顶部开始排列')
                  .fontFamily(this.appFontFamily('开启后首页、设备详情、信息、我的、房间等页面内容从顶部开始排列'))
                  .fontWeight(this.appFontWeight())
                  .fontSize(12)
                  .fontColor(MijiaOverviewCardText)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.cardsFromTop })
                .selectedColor(HwColor.primary)
                .onChange((isOn: boolean) => {
                  this.cardsFromTop = isOn;
                  AppSettingsStore.setBoolean('cardsFromTop', isOn);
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

            this.sectionTitle('字体')

            Row({ space: 12 }) {
              Column({ space: 4 }) {
                Text('更换字体')
                    .fontFamily(this.appFontFamily('更换字体'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text(this.fontMode === 'custom' ? '自定义字体' : '跟随系统')
                    .fontFamily(this.appFontFamily(this.fontMode === 'custom' ? '自定义字体' : '跟随系统'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(16)
                  .fontColor([MijiaOverviewCardText])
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
              .bindMenu(this.fontModeMenu())

              if (this.fontMode === 'custom') {
                Row({ space: 12 }) {
                  Column({ space: 4 }) {
                    Text('英文/数字字体')
                      .fontFamily(this.appFontFamily('英文/数字字体'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(16)
                      .fontColor(HwColor.textPrimary)
                    Text(this.fontFamilyEn === 'system' ? '跟随系统' : this.fontFamilyEn)
                      .fontFamily(this.appFontFamily(this.fontFamilyEn === 'system' ? '跟随系统' : this.fontFamilyEn))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(MijiaOverviewCardText)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(16)
                    .fontColor([MijiaOverviewCardText])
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
                .bindMenu(this.fontFamilyMenu(true))

                Row({ space: 12 }) {
                  Column({ space: 4 }) {
                    Text('中文字体')
                      .fontFamily(this.appFontFamily('中文字体'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(16)
                      .fontColor(HwColor.textPrimary)
                    Text(this.fontFamilyZh === 'system' ? '跟随系统' : this.fontFamilyZh)
                      .fontFamily(this.appFontFamily(this.fontFamilyZh === 'system' ? '跟随系统' : this.fontFamilyZh))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(MijiaOverviewCardText)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(16)
                    .fontColor([MijiaOverviewCardText])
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
                .bindMenu(this.fontFamilyMenu(false))

                Row({ space: 12 }) {
                  Column({ space: 4 }) {
                    Text('上传字体')
                      .fontFamily(this.appFontFamily('上传字体'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(16)
                      .fontColor(HwColor.textPrimary)
                    Text(`支持 ttf / otf，已上传 ${this.customFonts.length} 个`)
                      .fontFamily(this.appFontFamily(`支持 ttf / otf，已上传 ${this.customFonts.length} 个`))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(MijiaOverviewCardText)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.plus'))
                    .fontSize(18)
                    .fontColor([MijiaOverviewCardValue])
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
                  this.uploadFont();
                })
              }

              if (this.customFonts.length > 0) {
                Row({ space: 12 }) {
                  Column({ space: 4 }) {
                    Text('管理字体')
                      .fontFamily(this.appFontFamily('管理字体'))
                      .fontWeight(this.appFontWeight())
                      .fontSize(16)
                      .fontColor(HwColor.textPrimary)
                    Text(`改名、删除已上传的 ${this.customFonts.length} 个字体`)
                      .fontFamily(this.appFontFamily(`改名、删除已上传的 ${this.customFonts.length} 个字体`))
                      .fontWeight(this.appFontWeight())
                      .fontSize(12)
                      .fontColor(MijiaOverviewCardText)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(16)
                    .fontColor([MijiaOverviewCardText])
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
                  this.getUIContext().getRouter().pushUrl({ url: 'pages/FontManagePage' });
                })
              }

              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('字体大小')
                    .fontFamily(this.appFontFamily('字体大小'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text(this.fontSizeMode === 'custom' ? `自定义(${this.fontSizeValue})` : '跟随系统')
                    .fontFamily(this.appFontFamily(this.fontSizeMode === 'custom' ? `自定义(${this.fontSizeValue})` : '跟随系统'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(16)
                  .fontColor([MijiaOverviewCardText])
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
              .bindMenu(this.fontSizeModeMenu())

              if (this.fontSizeMode === 'custom') {
                Row({ space: 12 }) {
                  Text('字体大小')
                    .fontFamily(this.appFontFamily('字体大小'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Slider({
                    value: this.fontSizeValue,
                    min: 12,
                    max: 28,
                    step: 1,
                    style: SliderStyle.OutSet
                  })
                    .layoutWeight(1)
                    .showSteps(true)
                    .onChange((value: number) => {
                      this.onFontSizeChange(value);
                    })
                  Text(`${this.fontSizeValue}`)
                    .fontFamily(this.appFontFamily(`${this.fontSizeValue}`))
                    .fontWeight(this.appFontWeight())
                    .fontSize(14)
                    .fontColor(MijiaOverviewCardText)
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

              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text('字体粗细')
                    .fontFamily(this.appFontFamily('字体粗细'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Text(this.fontWeightMode === 'custom' ? `自定义(${this.fontWeightValue})` : '跟随系统')
                    .fontFamily(this.appFontFamily(this.fontWeightMode === 'custom' ? `自定义(${this.fontWeightValue})` : '跟随系统'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(12)
                    .fontColor(MijiaOverviewCardText)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(16)
                  .fontColor([MijiaOverviewCardText])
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
              .bindMenu(this.fontWeightModeMenu())

              if (this.fontWeightMode === 'custom') {
                Row({ space: 12 }) {
                  Text('字体粗细')
                    .fontFamily(this.appFontFamily('字体粗细'))
                    .fontWeight(this.appFontWeight())
                    .fontSize(16)
                    .fontColor(HwColor.textPrimary)
                  Slider({
                    value: this.fontWeightValue,
                    min: 100,
                    max: 900,
                    step: 100,
                    style: SliderStyle.OutSet
                  })
                    .layoutWeight(1)
                    .showSteps(true)
                    .onChange((value: number) => {
                      this.onFontWeightChange(value);
                    })
                  Text(`${this.fontWeightValue}`)
                    .fontFamily(this.appFontFamily(`${this.fontWeightValue}`))
                    .fontWeight(this.appFontWeight())
                    .fontSize(14)
                    .fontColor(MijiaOverviewCardText)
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

            }
            .width('100%')
            .padding({ left: HwSpace.lg, right: HwSpace.lg, top: HwSpace.md, bottom: HwSpace.xl + 24 })
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)

    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.isDarkMode ? HwColor.backgroundDark : HwColor.background)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .keyboardShortcut(FunctionKey.ESC, [], () => {
      this.getUIContext().getRouter().back();
    })
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      style: gradientBlurStyle(this.isDarkMode),
      content: {
        title: { mainTitle: '外观设置' },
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
