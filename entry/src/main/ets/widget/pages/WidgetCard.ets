/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

const widgetStorage = new LocalStorage();

@Entry(widgetStorage)
@Component
struct WidgetCard {
  @LocalStorageProp('homeName') homeName: string = '我的家庭';
  @LocalStorageProp('onlineCount') onlineCount: number = 0;
  @LocalStorageProp('totalCount') totalCount: number = 0;
  @LocalStorageProp('isCompact') isCompact: boolean = false;
  @LocalStorageProp('dev1Did') dev1Did: string = '';
  @LocalStorageProp('dev1Name') dev1Name: string = '打开 米居';
  @LocalStorageProp('dev1Sub') dev1Sub: string = '点击查看设备';
  @LocalStorageProp('dev1CanToggle') dev1CanToggle: boolean = false;
  @LocalStorageProp('dev1Known') dev1Known: boolean = false;
  @LocalStorageProp('dev1IsOn') dev1IsOn: boolean = false;
  @LocalStorageProp('dev1HasSensor') dev1HasSensor: boolean = false;
  @LocalStorageProp('sensorTemp') sensorTemp: string = '';
  @LocalStorageProp('sensorHum') sensorHum: string = '';
  @LocalStorageProp('sensorTime') sensorTime: string = '';
  @LocalStorageProp('dev2Did') dev2Did: string = '';
  @LocalStorageProp('dev2Name') dev2Name: string = '';
  @LocalStorageProp('dev2Sub') dev2Sub: string = '';
  @LocalStorageProp('dev2CanToggle') dev2CanToggle: boolean = false;
  @LocalStorageProp('dev2Known') dev2Known: boolean = false;
  @LocalStorageProp('dev2IsOn') dev2IsOn: boolean = false;
  @LocalStorageProp('dev2HasSensor') dev2HasSensor: boolean = false;

  private openApp(deviceDid: string): void {
    if (deviceDid.length > 0) {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: {
          message: 'open_device',
          deviceDid: deviceDid
        }
      });
    } else {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: {
          message: 'open_home'
        }
      });
    }
  }

  private requestRefresh(): void {
    postCardAction(this, {
      action: 'message',
      params: {
        action: 'refresh'
      }
    });
  }

  private toggleDevice(deviceDid: string): void {
    if (deviceDid.length === 0) {
      return;
    }
    postCardAction(this, {
      action: 'message',
      params: {
        action: 'toggle',
        deviceDid: deviceDid
      }
    });
  }

  private subDotColor(isOn: boolean, canToggle: boolean, hasSensor: boolean): string {
    if (isOn) {
      return '#10B981';
    }
    if (!canToggle && hasSensor) {
      return '#0EA5E9';
    }
    return '#94A3B8';
  }

  private subTextColor(isOn: boolean, canToggle: boolean, hasSensor: boolean): string {
    if (isOn) {
      return '#059669';
    }
    if (!canToggle && hasSensor) {
      return '#0369A1';
    }
    return '#7A8494';
  }

  private subFontWeight(isOn: boolean, canToggle: boolean, hasSensor: boolean): FontWeight {
    return (isOn || (!canToggle && hasSensor)) ? FontWeight.Medium : FontWeight.Normal;
  }

  @Builder
  powerToggleButton(deviceDid: string, isOn: boolean, known: boolean) {
    Row() {
      Text(known ? (isOn ? '开' : '关') : '—')
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(isOn ? '#FFFFFF' : '#556070')
    }
    .width(28)
    .height(28)
    .responseRegion({ x: -8, y: -8, width: 44, height: 44 })
    .accessibilityText('切换电源')
    .borderRadius(14)
    .backgroundColor(isOn ? '#0A59F7' : '#1A000000')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.toggleDevice(deviceDid);
    })
  }

  @Builder
  sensorTile(did: string, name: string, reading: string) {
    Column({ space: 4 }) {
      Text(name)
        .fontSize(12).fontColor('#405770').maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(reading)
        .maxFontSize(22).minFontSize(12).maxLines(2)
        .fontWeight(FontWeight.Bold).fontColor('#10385B').layoutWeight(1)
    }
    .alignItems(HorizontalAlign.Start)
    .height('100%').layoutWeight(1).padding(10).borderRadius(14)
    .backgroundColor('#F0FFFFFF')
    .onClick(() => { this.openApp(did); })
  }

  build() {
    Column({ space: this.isCompact ? 8 : 10 }) {
      Row({ space: 6 }) {
        Image($r('app.media.ico'))
          .width(18)
          .height(18)
          .borderRadius(5)
          .objectFit(ImageFit.Cover)

        Text(this.homeName)
          .fontSize(this.isCompact ? 13 : 15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Text(this.isCompact ? `${this.onlineCount}/${this.totalCount}` : `${this.onlineCount}/${this.totalCount} 在线`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .borderRadius(10)
          .backgroundColor('#33FFFFFF')
          .accessibilityText('刷新卡片')
          .responseRegion({ x: -6, y: -6, width: '125%', height: 32 })
          .onClick(() => {
            this.requestRefresh();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (!this.isCompact && this.dev1HasSensor && this.dev2HasSensor && !this.dev1CanToggle && !this.dev2CanToggle) {
        Row({ space: 8 }) {
          this.sensorTile(this.dev1Did, this.dev1Name, this.dev1Sub)
          this.sensorTile(this.dev2Did, this.dev2Name, this.dev2Sub)
        }.width('100%').layoutWeight(1)
      } else if (this.isCompact && !this.dev1CanToggle && this.dev1HasSensor) {
        Column({ space: 2 }) {
          Text(this.dev1Name)
            .fontSize(12)
            .fontColor('#405770')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.sensorTemp || this.sensorHum)
            .fontWeight(FontWeight.Bold)
            .fontColor('#10385B')
            .maxFontSize(28)
            .minFontSize(14)
            .maxLines(1)
            .layoutWeight(1)
          if (this.sensorHum && this.sensorTemp) {
            Text('湿度  ' + this.sensorHum)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#03698A')
          }
          Text(this.sensorTime + ' 更新')
            .maxLines(1)
            .fontSize(10)
            .fontColor('#526C80')
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 10, right: 8, top: 7, bottom: 7 })
        .borderRadius(14)
        .backgroundColor('#F4FAFFFF')
        .alignItems(HorizontalAlign.Start)
        .onClick(() => { this.openApp(this.dev1Did); })
      } else if (this.isCompact) {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Text(this.dev1Name)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#181C24')
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (this.dev1CanToggle) {
              this.powerToggleButton(this.dev1Did, this.dev1IsOn, this.dev1Known)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: 4 }) {
            Circle()
              .width(6)
              .height(6)
              .fill(this.subDotColor(this.dev1IsOn, this.dev1CanToggle, this.dev1HasSensor))
            Text(this.dev1Sub)
              .fontSize(12)
              .fontWeight(this.subFontWeight(this.dev1IsOn, this.dev1CanToggle, this.dev1HasSensor))
              .fontColor(this.subTextColor(this.dev1IsOn, this.dev1CanToggle, this.dev1HasSensor))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .padding(10)
        .borderRadius(14)
        .backgroundColor('#F0FFFFFF')
        .border({ width: 1, color: '#80FFFFFF' })
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.SpaceBetween)
        .onClick(() => {
          this.openApp(this.dev1Did);
        })
      } else {
        Row({ space: 8 }) {
          Column({ space: 4 }) {
            Row({ space: 6 }) {
              Text(this.dev1Name)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#181C24')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (this.dev1CanToggle) {
                this.powerToggleButton(this.dev1Did, this.dev1IsOn, this.dev1Known)
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Row({ space: 4 }) {
              Circle()
                .width(6)
                .height(6)
                .fill(this.subDotColor(this.dev1IsOn, this.dev1CanToggle, this.dev1HasSensor))
              Text(this.dev1Sub)
                .fontSize(12)
                .fontWeight(this.subFontWeight(this.dev1IsOn, this.dev1CanToggle, this.dev1HasSensor))
                .fontColor(this.subTextColor(this.dev1IsOn, this.dev1CanToggle, this.dev1HasSensor))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .layoutWeight(1)
          .height('100%')
          .padding(10)
          .borderRadius(14)
          .backgroundColor('#F0FFFFFF')
          .border({ width: 1, color: '#80FFFFFF' })
          .alignItems(HorizontalAlign.Start)
          .justifyContent(FlexAlign.SpaceBetween)
          .onClick(() => {
            this.openApp(this.dev1Did);
          })

          if (this.dev2Name.length > 0) {
            Column({ space: 4 }) {
              Row({ space: 6 }) {
                Text(this.dev2Name)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#181C24')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                if (this.dev2CanToggle) {
                  this.powerToggleButton(this.dev2Did, this.dev2IsOn, this.dev2Known)
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Row({ space: 4 }) {
                Circle()
                  .width(6)
                  .height(6)
                  .fill(this.subDotColor(this.dev2IsOn, this.dev2CanToggle, this.dev2HasSensor))
                Text(this.dev2Sub)
                  .fontSize(12)
                  .fontWeight(this.subFontWeight(this.dev2IsOn, this.dev2CanToggle, this.dev2HasSensor))
                  .fontColor(this.subTextColor(this.dev2IsOn, this.dev2CanToggle, this.dev2HasSensor))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
            .layoutWeight(1)
            .height('100%')
            .padding(10)
            .borderRadius(14)
            .backgroundColor('#F0FFFFFF')
            .border({ width: 1, color: '#80FFFFFF' })
            .alignItems(HorizontalAlign.Start)
            .justifyContent(FlexAlign.SpaceBetween)
            .onClick(() => {
              this.openApp(this.dev2Did);
            })
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .padding(this.isCompact ? 12 : 14)
    .linearGradient({
      angle: 145,
      colors: [['#4585C2', 0.0], ['#6BA8D9', 0.65], ['#8AC2E8', 1.0]]
    })
    .onClick(() => {
      this.openApp('');
    })
  }
}
