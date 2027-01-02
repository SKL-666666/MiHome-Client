/*
 * 米居（MiJu）摄像头实时画面播放页。
 * XComponent surface + CameraStreamEngine（CS2 中继 + MISS + MPEG-TS → AVPlayer dataSrc）。
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { common } from '@kit.AbilityKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { HwColor, HwRadius, HwSpace } from '../utils/DesignTokens';
import { AppBackground } from '../components/AppBackground';
import { CameraStreamEngine, CameraStreamState } from '../p2p/CameraStreamEngine';
import { xiaomiDataService } from '../services/XiaomiDataService';
import { XiaomiDevice } from '../models/XiaomiHomeModels';
import { resolveAppFontFamily } from '../utils/CustomFonts';
import { VideoPlayerRouteParam } from '../models/NavRouteParams';

@Builder
export function VideoPlayerBuilder(name: string, param: Object) {
  VideoPlayerPage({
    did: (param as VideoPlayerRouteParam).did
  })
}

@Component
struct VideoPlayerPage {
  @Prop did: string = '';
  @Consume('pageInfos') pageInfos: NavPathStack;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageLink('fontMode') fontMode: string = 'system';
  @StorageLink('fontFamilyEn') fontFamilyEn: string = 'system';
  @StorageLink('fontFamilyZh') fontFamilyZh: string = 'system';
  @State phase: string = 'idle';
  @State message: string = '摄像头实时画面走米家云端配对 + CS2 中继 P2P，首次连接约需 10–60 秒。';
  @State deviceName: string = '';
  @State busy: boolean = false;
  @State quality: number = 2;
  @State surfaceId: string = '';
  private engine: CameraStreamEngine = new CameraStreamEngine();

  private appFontFamily(content: string): string {
    return resolveAppFontFamily(content, this.fontMode, this.fontFamilyZh, this.fontFamilyEn);
  }

  aboutToAppear(): void {
    this.engine.setListener((state: CameraStreamState) => {
      this.phase = state.phase;
      this.message = state.message;
    });
    this.loadDeviceName();
  }

  onPageHide(): void {
    this.stopPlayback();
  }

  private async loadDeviceName(): Promise<void> {
    try {
      await xiaomiDataService.ensureReady();
      const devices = await xiaomiDataService.getDevices();
      const device = devices[this.did];
      if (device !== undefined) {
        this.deviceName = device.name;
      }
    } catch (_err) {
      // 名称加载失败不影响播放
    }
  }

  private async resolveDevice(): Promise<XiaomiDevice> {
    const devices = await xiaomiDataService.getDevices();
    const device = devices[this.did];
    if (device === undefined) {
      throw new Error('设备不存在或已移除');
    }
    return device;
  }

  private async startPlayback(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.message = '准备连接…';
    try {
      await xiaomiDataService.ensureReady();
      const device = await this.resolveDevice();
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.engine.setSurfaceId(this.surfaceId);
      await this.engine.start(context, device, this.quality);
    } catch (err) {
      const error = err as Error;
      this.phase = 'error';
      this.message = error.message;
    } finally {
      this.busy = false;
    }
  }

  private stopPlayback(): void {
    this.engine.stop();
  }

  private title(): string {
    return this.deviceName.length > 0 ? this.deviceName : '实时画面';
  }

  private phaseColor(): string {
    if (this.phase === 'error') {
      return '#E5484D';
    }
    if (this.phase === 'media' || this.phase === 'player') {
      return HwColor.accentText;
    }
    return HwColor.textSecondary;
  }

  @Builder
  statusCard() {
    Column({ space: 6 }) {
      Text(this.phase === 'idle' ? '未连接' : this.phase)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.phaseColor())
      Text(this.message)
        .fontSize(13)
        .lineHeight(19)
        .fontColor(HwColor.textSecondary)
      if (this.phase === 'media' || this.phase === 'player') {
        Text(this.engine.diagnostics())
          .fontSize(11)
          .lineHeight(15)
          .fontColor(HwColor.textSecondary)
          .maxLines(2)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(HwRadius.large)
    .backgroundColor(this.isDarkMode ? '#1C1C1E' : '#FFFFFF')
  }

  @Builder
  qualityRow() {
    Row({ space: 8 }) {
      Text('画质')
        .fontSize(13)
        .fontColor(HwColor.textSecondary)
      ForEach([0, 1, 2, 3], (value: number) => {
        Text(value === 0 ? '自动' : (value === 1 ? '流畅' : (value === 2 ? '标清' : '高清')))
          .fontSize(12)
          .fontColor(this.quality === value ? '#FFFFFF' : HwColor.textPrimary)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .borderRadius(14)
          .backgroundColor(this.quality === value ? HwColor.primary : (this.isDarkMode ? '#2A2A2C' : '#F0F2F5'))
          .onClick(() => {
            if (!this.busy) {
              this.quality = value;
            }
          })
      }, (value: number) => 'q' + value)
    }
    .width('100%')
  }

  build() {
    HdsNavDestination() {
      Stack() {
        AppBackground()
      Column() {
        Blank(this.statusBarHeight)
        XComponent({
          id: 'cameraSurface',
          type: XComponentType.SURFACE,
          libraryname: ''
        })
          .width('100%')
          .layoutWeight(1)
          .backgroundColor('#000000')
          .onLoad((controller?: XComponentController) => {
            if (controller !== undefined) {
              this.surfaceId = controller.getXComponentSurfaceId();
              this.engine.setSurfaceId(this.surfaceId);
            }
          })

        Column({ space: 10 }) {
          this.statusCard()
          this.qualityRow()
          Row({ space: 10 }) {
            Button(this.busy ? '连接中…' : (this.phase === 'idle' || this.phase === 'error' ? '开始观看' : '重新连接'))
              .fontSize(14)
              .backgroundColor(HwColor.primary)
              .fontColor('#FFFFFF')
              .layoutWeight(1)
              .enabled(!this.busy)
              .onClick(() => {
                this.startPlayback();
              })
            Button('停止')
              .fontSize(14)
              .backgroundColor(this.isDarkMode ? '#2A2A2C' : '#F0F2F5')
              .fontColor(HwColor.textPrimary)
              .onClick(() => {
                this.stopPlayback();
              })
          }
          .width('100%')
          Text('提示：仅支持 CS2 中继机型；观看前请在米家 App 关闭该摄像头的其他直播页面，否则会话冲突。')
            .fontSize(11)
            .lineHeight(16)
            .fontColor(HwColor.textSecondary)
        }
          .padding({ left: HwSpace.lg, right: HwSpace.lg, bottom: 16, top: 10 })
      }
      .width('100%')
      .height('100%')
    }
    }
  }
}
