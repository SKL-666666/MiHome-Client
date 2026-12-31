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

import { userMessage } from '../models/XiaomiErrors';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { display } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { HwColor } from '../utils/DesignTokens';
import { IconCircleButton } from '../components/IconCircleButton';
import { HOME_LAYOUTS, homePhotoName, homePhotoScale, saveHomeWallpaper } from '../storage/HomeWallpaperStore';
import { AppSettingsStore } from '../storage/AppSettingsStore';
import { FeedbackLogService } from '../services/FeedbackLogService';

const MIN_CROP_WIDTH: number = 80;

@Entry
@Component
struct BackgroundCropPage {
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
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('screenWidthVp') screenWidthVp: number = 0;
  private layout: string = '';
  @State sourceUri: string = '';
  @State errorMessage: string = '';
  @State saving: boolean = false;
  @State imageWidth: number = 0;
  @State imageHeight: number = 0;
  @State areaWidth: number = 0;
  @State areaHeight: number = 0;
  @State cropX: number = 0;
  @State cropY: number = 0;
  @State cropWidth: number = 0;
  private cropAspectRatio: number = 1;
  private displayScale: number = 1;
  private displayX: number = 0;
  private displayY: number = 0;
  private displayWidth: number = 0;
  private displayHeight: number = 0;
  private workingUri: string = '';
  private uriSourceValid: boolean = false;
  private resolvedFd: number = -1;
  private gestureStartX: number = 0;
  private gestureStartY: number = 0;
  private gestureStartWidth: number = 0;

  aboutToAppear(): void {
    FeedbackLogService.setCurrentPage('背景裁剪页');
    const params = this.getUIContext().getRouter().getParams() as Record<string, Object> | undefined;
    const target = String(params?.['layout'] ?? '');
    this.layout = HOME_LAYOUTS.includes(target) ? target : '';
    this.sourceUri = params !== undefined ? String(params['sourceUri'] ?? '') : '';
    try {
      const screen = display.getDefaultDisplaySync();
      if (screen.width > 0 && screen.height > 0) {
        this.cropAspectRatio = screen.width / screen.height;
      }
    } catch (_err) {
    }
    if (this.layout === 'rooms') {
      this.cropAspectRatio = this.screenWidthVp > 0 ? this.screenWidthVp / (this.statusBarHeight + 230) : 1.5;
    } else if (this.layout === 'scenes') {
      this.cropAspectRatio = this.screenWidthVp > 0 ? this.screenWidthVp / (this.statusBarHeight + 150) : 2;
    }
    this.resolveImageInfo();
  }

  aboutToDisappear(): void {
    this.closeResolvedSource();
    const temp = this.getUIContext().getHostContext()?.cacheDir + '/background_source';
    if (this.sourceUri === 'file://' + temp) {
      try {
        fs.unlinkSync(temp);
      } catch (_err) {}
    }
  }

  onBackPress(): boolean {
    return this.saving;
  }

  private async resolveImageInfo(): Promise<void> {
    const candidates: string[] = [];
    if (this.sourceUri.startsWith('file://')) {
      candidates.push(this.sourceUri, this.sourceUri.slice('file://'.length));
    } else {
      candidates.push(this.sourceUri);
    }
    for (let i = 0; i < candidates.length; i++) {
      try {
        const source = image.createImageSource(candidates[i]);
        if (source === undefined) {
          continue;
        }
        const info = await source.getImageInfo();
        this.imageWidth = info.size.width;
        this.imageHeight = info.size.height;
        this.workingUri = candidates[i];
        this.uriSourceValid = true;
        source.release();
        this.onImageInfoReady();
        return;
      } catch (err) {
      }
    }
    try {
      const file = await fs.open(this.sourceUri, fs.OpenMode.READ_ONLY);
      const source = image.createImageSource(file.fd);
      if (source === undefined) {
        await fs.close(file.fd);
      } else {
        const info = await source.getImageInfo();
        this.imageWidth = info.size.width;
        this.imageHeight = info.size.height;
        this.resolvedFd = file.fd;
        this.uriSourceValid = false;
        source.release();
        this.onImageInfoReady();
        return;
      }
    } catch (err) {
    }
    this.errorMessage = '无法读取图片，请重新选择';
  }

  private openCropSource(): image.ImageSource {
    if (this.uriSourceValid && this.workingUri.length > 0) {
      const source = image.createImageSource(this.workingUri);
      if (source !== undefined) {
        return source;
      }
    }
    return image.createImageSource(this.resolvedFd);
  }

  private async closeResolvedSource(): Promise<void> {
    if (this.resolvedFd >= 0) {
      try {
        await fs.close(this.resolvedFd);
      } catch (err) {
      }
      this.resolvedFd = -1;
    }
  }

  private async cleanupOldBackgrounds(context: common.UIAbilityContext, keepPath: string): Promise<void> {
    try {
      const names = await fs.listFile(context.filesDir);
      for (let i = 0; i < names.length; i++) {
        const name = names[i];
        if (!name.startsWith('background_image')) {
          continue;
        }
        const fullPath = `${context.filesDir}/${name}`;
        if (fullPath === keepPath) {
          continue;
        }
        try {
          await fs.unlink(fullPath);
        } catch (err) {
        }
      }
    } catch (err) {
    }
  }

  private cropHeight(): number {
    return this.cropWidth / this.cropAspectRatio;
  }

  private resetCrop(): void {
    if (this.imageWidth <= 0 || this.imageHeight <= 0 ||
      this.areaWidth <= 0 || this.areaHeight <= 0) {
      return;
    }
    this.displayScale = Math.min(this.areaWidth / this.imageWidth,
      this.areaHeight / this.imageHeight);
    this.displayWidth = this.imageWidth * this.displayScale;
    this.displayHeight = this.imageHeight * this.displayScale;
    this.displayX = (this.areaWidth - this.displayWidth) / 2;
    this.displayY = (this.areaHeight - this.displayHeight) / 2;
    const maxWidth = Math.min(this.displayWidth, this.displayHeight * this.cropAspectRatio);
    this.cropWidth = maxWidth;
    this.cropX = this.displayX + (this.displayWidth - this.cropWidth) / 2;
    this.cropY = this.displayY +
      (this.displayHeight - this.cropWidth / this.cropAspectRatio) / 2;
  }

  private maxCropWidth(): number {
    return Math.min(this.displayWidth, this.displayHeight * this.cropAspectRatio);
  }

  private onImageInfoReady(): void {
    if (this.areaWidth > 0 && this.areaHeight > 0) {
      this.resetCrop();
    }
  }

  onPreviewAreaChange(oldValue: Area, newValue: Area): void {
    const rawWidth = newValue.width;
    const rawHeight = newValue.height;
    const width = typeof rawWidth === 'number' ? rawWidth : parseFloat(String(rawWidth));
    const height = typeof rawHeight === 'number' ? rawHeight : parseFloat(String(rawHeight));
    if (Number.isNaN(width) || Number.isNaN(height) || width <= 0 || height <= 0) {
      return;
    }
    this.areaWidth = width;
    this.areaHeight = height;
    this.resetCrop();
  }

  onCropBoxGestureStart(event: GestureEvent): void {
    this.gestureStartX = this.cropX;
    this.gestureStartY = this.cropY;
  }

  onCropBoxGestureUpdate(event: GestureEvent): void {
    const maxX = this.displayX + this.displayWidth - this.cropWidth;
    const maxY = this.displayY + this.displayHeight - this.cropHeight();
    this.cropX = Math.min(Math.max(this.gestureStartX + event.offsetX, this.displayX),
      Math.max(maxX, this.displayX));
    this.cropY = Math.min(Math.max(this.gestureStartY + event.offsetY, this.displayY),
      Math.max(maxY, this.displayY));
  }

  onHandleGestureStart(event: GestureEvent): void {
    this.gestureStartWidth = this.cropWidth;
  }

  onHandleGestureUpdate(event: GestureEvent): void {
    const maxWidth = this.maxCropWidth();
    const minWidth = Math.min(MIN_CROP_WIDTH, maxWidth);
    this.cropWidth = Math.min(Math.max(this.gestureStartWidth + event.offsetX, minWidth),
      maxWidth);
    const cropHeight = this.cropHeight();
    if (this.cropX + this.cropWidth > this.displayX + this.displayWidth) {
      this.cropX = this.displayX + this.displayWidth - this.cropWidth;
    }
    if (this.cropY + cropHeight > this.displayY + this.displayHeight) {
      this.cropY = this.displayY + this.displayHeight - cropHeight;
    }
  }

  private async encodeCrop(region: image.Region): Promise<ArrayBuffer> {
    const source = this.openCropSource();
    if (!source) throw new Error('无法读取图片');
    let pixelMap: image.PixelMap | undefined;
    const packer = image.createImagePacker();
    try {
      pixelMap = await source.createPixelMap({ desiredRegion: region, editable: true });
      if (this.layout) {
        const scale = homePhotoScale(this.layout, region.size.width, region.size.height);
        if (scale < 1) await pixelMap.scale(scale, scale);
      }
      return await packer.packToData(pixelMap, { format: 'image/jpeg', quality: this.layout ? 84 : 95 });
    } finally {
      await pixelMap?.release();
      await packer.release();
      await source.release();
    }
  }

  private async confirmCrop(): Promise<void> {
    if (this.saving || this.cropWidth <= 0) {
      return;
    }
    this.saving = true;
    this.errorMessage = '';
    try {
      const scale = this.displayScale;
      const ix = Math.max(0, Math.round((this.cropX - this.displayX) / scale));
      const iy = Math.max(0, Math.round((this.cropY - this.displayY) / scale));
      const iw = Math.max(1, Math.min(Math.round(this.cropWidth / scale),
        this.imageWidth - ix));
      const ih = Math.max(1, Math.min(Math.round(this.cropHeight() / scale),
        this.imageHeight - iy));
      const data = await this.encodeCrop({ size: { width: iw, height: ih }, x: ix, y: iy });
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const name = this.layout ? homePhotoName(this.layout) : 'background_image_' + Date.now();
      const destPath = context.filesDir + '/' + name;
      const file = await fs.open(destPath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        if (await fs.write(file.fd, data) !== data.byteLength) throw new Error('图片写入不完整');
      } finally {
        await fs.close(file.fd);
      }
      if (this.layout) {
        saveHomeWallpaper(context.filesDir, this.layout, name);
      } else {
        const uri = 'file://' + destPath;
        AppSettingsStore.setString('backgroundImage', uri);
        AppSettingsStore.setString('wallpaperPreset', '');
        AppStorage.setOrCreate('backgroundImage', uri);
        AppStorage.setOrCreate('wallpaperPreset', '');
        await this.cleanupOldBackgrounds(context, destPath);
      }
      await this.closeResolvedSource();
      this.getUIContext().getRouter().back();
    } catch (err) {
      this.errorMessage = userMessage(err as Error, '裁剪保存失败');
    } finally {
      this.saving = false;
    }
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        IconCircleButton({
          symbol: $r('sys.symbol.chevron_left'),
          tint: '#FFFFFF',
          onAction: () => {
            if (!this.saving) this.getUIContext().getRouter().back();
          }
        })
        Text('裁剪背景')
          .fontFamily(this.appFontFamily('裁剪背景'))
          .fontWeight(this.appFontWeight())
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .layoutWeight(1)
        Text(this.saving ? '保存中...' : '完成')
          .fontFamily(this.appFontFamily(this.saving ? '保存中...' : '完成'))
          .fontWeight(this.appFontWeight())
          .fontSize(16)
          .fontColor(this.saving ? '#B3FFFFFF' : Color.White)
          .padding({ left: 10, right: 10 })
          .onClick(() => {
            this.confirmCrop();
          })
      }
      .width('100%')
      .height(56 + this.statusBarHeight)
      .padding({ left: 16, right: 16, top: this.statusBarHeight })
      .backgroundColor('#CC0E1319')

      if (this.errorMessage.length > 0) {
        Text(this.errorMessage)
          .fontFamily(this.appFontFamily(this.errorMessage))
          .fontWeight(this.appFontWeight())
          .fontSize(14)
          .fontColor(HwColor.danger)
          .padding(8)
      }

      Stack({ alignContent: Alignment.TopStart }) {
        Image(this.sourceUri)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)

        Column()
          .width('100%')
          .height(this.cropY)
          .backgroundColor('#66000000')

        Column()
          .width('100%')
          .height(Math.max(0, this.areaHeight - this.cropY - this.cropHeight()))
          .position({ x: 0, y: this.cropY + this.cropHeight() })
          .backgroundColor('#66000000')

        Column()
          .width(this.cropX)
          .height(this.cropHeight())
          .position({ x: 0, y: this.cropY })
          .backgroundColor('#66000000')

        Column()
          .width(Math.max(0, this.areaWidth - this.cropX - this.cropWidth))
          .height(this.cropHeight())
          .position({ x: this.cropX + this.cropWidth, y: this.cropY })
          .backgroundColor('#66000000')

        Column()
          .width(this.cropWidth)
          .height(this.cropHeight())
          .position({ x: this.cropX, y: this.cropY })
          .border({ width: 2, color: Color.White })
          .gesture(
            PanGesture({ fingers: 1, distance: 1 })
              .onActionStart((event: GestureEvent) => {
                this.onCropBoxGestureStart(event);
              })
              .onActionUpdate((event: GestureEvent) => {
                this.onCropBoxGestureUpdate(event);
              })
          )

        Column()
          .width(32)
          .height(32)
          .borderRadius(16)
          .backgroundColor(Color.White)
          .border({ width: 3, color: HwColor.primary })
          .position({
            x: this.cropX + this.cropWidth - 16,
            y: this.cropY + this.cropHeight() - 16
          })
          .gesture(
            PanGesture({ fingers: 1, distance: 1 })
              .onActionStart((event: GestureEvent) => {
                this.onHandleGestureStart(event);
              })
              .onActionUpdate((event: GestureEvent) => {
                this.onHandleGestureUpdate(event);
              })
          )
      }
      .width('100%')
      .layoutWeight(1)
      .clip(true)
      .onAreaChange((oldValue: Area, newValue: Area) => {
        this.onPreviewAreaChange(oldValue, newValue);
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HwColor.background)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
    .keyboardShortcut(FunctionKey.ESC, [], () => {
      if (!this.saving) this.getUIContext().getRouter().back();
    })
  }
}
