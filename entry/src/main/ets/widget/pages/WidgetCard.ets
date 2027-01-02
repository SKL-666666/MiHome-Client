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
  @LocalStorageProp('isCompact') isCompact: boolean = false;
  @LocalStorageProp('isStrip') isStrip: boolean = false;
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

  // 状态圆点：开启为绿色，纯传感器为强调蓝，其余使用次要文字色。
  private subDotColor(isOn: boolean, canToggle: boolean, hasSensor: boolean): ResourceColor {
    if (isOn) {
      return $r('app.color.widget_success');
    }
    if (!canToggle && hasSensor) {
      return $r('app.color.widget_accent_text');
    }
    return $r('app.color.widget_text_secondary');
  }

  // 状态文字与圆点保持一致的主题语义色。
  private subTextColor(isOn: boolean, canToggle: boolean, hasSensor: boolean): ResourceColor {
    if (isOn) {
      return $r('app.color.widget_success');
    }
    if (!canToggle && hasSensor) {
      return $r('app.color.widget_accent_text');
    }
    return $r('app.color.widget_text_secondary');
  }

  private subFontWeight(isOn: boolean, canToggle: boolean, hasSensor: boolean): FontWeight {
    return (isOn || (!canToggle && hasSensor)) ? FontWeight.Medium : FontWeight.Normal;
  }

  @Builder
  statusRow(subFontSize: number) {
    Row({ space: 6 }) {
      Circle()
        .width(8)
        .height(8)
        .fill(this.subDotColor(this.dev1IsOn, this.dev1CanToggle, this.dev1HasSensor))
      Text(this.dev1Sub)
        .fontSize(subFontSize)
        .lineHeight(subFontSize + 4)
        .fontWeight(this.subFontWeight(this.dev1IsOn, this.dev1CanToggle, this.dev1HasSensor))
        .fontColor(this.subTextColor(this.dev1IsOn, this.dev1CanToggle, this.dev1HasSensor))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  // 与首页设备卡片一致的圆角图标块；卡片内使用纯白/纯黑变量形成层次。
  @Builder
  deviceIconBlock(size: number, iconSize: number, radius: number) {
    Row() {
      Image($r('app.media.ic_dev_generic'))
        .width(iconSize)
        .height(iconSize)
        .objectFit(ImageFit.Contain)
    }
    .width(size)
    .height(size)
    .borderRadius(radius)
    .backgroundColor($r('app.color.widget_tile'))
    .border({ width: 1, color: $r('app.color.widget_stroke') })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  powerToggleButton(deviceDid: string, isOn: boolean, known: boolean) {
    Row() {
      Text(known ? (isOn ? '开' : '关') : '—')
        .fontSize(this.isCompact ? 14 : (this.isStrip ? 13 : 15))
        .fontWeight(FontWeight.Bold)
        .fontColor(isOn && known ? '#FFFFFF' : $r('app.color.widget_text_primary'))
    }
    .width(this.isCompact ? 34 : (this.isStrip ? 30 : 42))
    .height(this.isCompact ? 34 : (this.isStrip ? 30 : 42))
    .responseRegion({
      x: this.isCompact ? -5 : (this.isStrip ? -6 : -3),
      y: this.isCompact ? -5 : (this.isStrip ? -6 : -3),
      width: this.isCompact ? 44 : (this.isStrip ? 42 : 48),
      height: this.isCompact ? 44 : (this.isStrip ? 42 : 48)
    })
    .accessibilityText('切换电源')
    .borderRadius(this.isCompact ? 17 : (this.isStrip ? 15 : 21))
    .backgroundColor(isOn && known ? $r('app.color.widget_selected') : $r('app.color.widget_control'))
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.toggleDevice(deviceDid);
    })
  }

  // 2x2 纯传感器卡片：沿用大号读数布局，补充图标并适配深色模式。
  @Builder
  compactSensorCard() {
    Column({ space: 4 }) {
      Row({ space: 8 }) {
        this.deviceIconBlock(30, 20, 10)
        Text(this.dev1Name)
          .fontSize(14)
          .lineHeight(20)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.widget_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.sensorTemp || this.sensorHum)
        .maxFontSize(30)
        .minFontSize(18)
        .lineHeight(36)
        .maxLines(1)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.widget_text_primary'))
        .layoutWeight(1)

      Row({ space: 6 }) {
        if (this.sensorHum && this.sensorTemp) {
          Text('湿度  ' + this.sensorHum)
            .fontSize(12)
            .lineHeight(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.widget_accent_text'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        if (this.sensorTime.length > 0) {
          Text(this.sensorTime + ' 更新')
            .fontSize(12)
            .lineHeight(16)
            .fontColor($r('app.color.widget_text_secondary'))
            .maxLines(1)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
    .padding(12)
    .borderRadius(20)
    .backgroundColor($r('app.color.widget_surface'))
    .border({ width: 1, color: $r('app.color.widget_stroke') })
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.SpaceBetween)
    .onClick(() => {
      this.openApp(this.dev1Did);
    })
  }

  // 2x2 设备卡片：上方名称与状态，下方图标块与圆形电源键。
  @Builder
  compactDeviceCard() {
    Column({ space: 6 }) {
      Column({ space: 4 }) {
        Text(this.dev1Name)
          .fontSize(16)
          .lineHeight(22)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.widget_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        this.statusRow(12)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Row() {
        this.deviceIconBlock(34, 23, 12)
        if (this.dev1CanToggle) {
          this.powerToggleButton(this.dev1Did, this.dev1IsOn, this.dev1Known)
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
    .padding(14)
    .borderRadius(20)
    .backgroundColor($r('app.color.widget_surface'))
    .border({ width: 1, color: $r('app.color.widget_stroke') })
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.SpaceBetween)
    .onClick(() => {
      this.openApp(this.dev1Did);
    })
  }

  // 2x4 大卡片中的温度读数胶囊（直接读取状态变量，保证读数刷新）。
  @Builder
  sensorTempChip() {
    Row({ space: 5 }) {
      Text('温度')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.widget_text_secondary'))
        .maxLines(1)
      Text(this.sensorTemp)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.widget_text_primary'))
        .maxLines(1)
    }
    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
    .borderRadius(11)
    .backgroundColor($r('app.color.widget_tile'))
    .border({ width: 1, color: $r('app.color.widget_stroke') })
    .alignItems(VerticalAlign.Center)
  }

  // 2x4 大卡片中的湿度读数胶囊。
  @Builder
  sensorHumChip() {
    Row({ space: 5 }) {
      Text('湿度')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.widget_text_secondary'))
        .maxLines(1)
      Text(this.sensorHum)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.widget_text_primary'))
        .maxLines(1)
    }
    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
    .borderRadius(11)
    .backgroundColor($r('app.color.widget_tile'))
    .border({ width: 1, color: $r('app.color.widget_stroke') })
    .alignItems(VerticalAlign.Center)
  }

  // 2x4 只展示一张大设备卡片：图标、名称/状态、圆形电源键与传感器读数。
  @Builder
  wideDeviceCard() {
    Column({ space: 8 }) {
      Row({ space: 12 }) {
        this.deviceIconBlock(44, 28, 14)
        Column({ space: 4 }) {
          Text(this.dev1Name)
            .fontSize(18)
            .lineHeight(26)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.widget_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          this.statusRow(14)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (this.dev1CanToggle) {
          this.powerToggleButton(this.dev1Did, this.dev1IsOn, this.dev1Known)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.dev1HasSensor) {
        Row() {
          Row({ space: 6 }) {
            if (this.sensorTemp.length > 0) {
              this.sensorTempChip()
            }
            if (this.sensorHum.length > 0) {
              this.sensorHumChip()
            }
          }
          if (this.sensorTime.length > 0) {
            Text(this.sensorTime + ' 更新')
              .fontSize(12)
              .fontColor($r('app.color.widget_text_secondary'))
              .maxLines(1)
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .padding(16)
    .borderRadius(20)
    .backgroundColor($r('app.color.widget_surface'))
    .border({ width: 1, color: $r('app.color.widget_stroke') })
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.SpaceBetween)
    .onClick(() => {
      this.openApp(this.dev1Did);
    })
  }

  // 1x2 细条卡片：单台设备的紧凑单行布局（图标 + 名称/状态 + 电源键）。
  @Builder
  stripDeviceCard() {
    Row({ space: 10 }) {
      this.deviceIconBlock(32, 22, 10)
      Column({ space: 1 }) {
        Text(this.dev1Name)
          .fontSize(14)
          .lineHeight(19)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.widget_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        this.statusRow(11)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (this.dev1CanToggle) {
        this.powerToggleButton(this.dev1Did, this.dev1IsOn, this.dev1Known)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .borderRadius(18)
    .backgroundColor($r('app.color.widget_surface'))
    .border({ width: 1, color: $r('app.color.widget_stroke') })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.openApp(this.dev1Did);
    })
  }

  build() {
    Column() {
      if (this.isStrip) {
        this.stripDeviceCard()
      } else if (this.isCompact) {
        if (!this.dev1CanToggle && this.dev1HasSensor) {
          this.compactSensorCard()
        } else {
          this.compactDeviceCard()
        }
      } else {
        this.wideDeviceCard()
      }
    }
    .width('100%')
    .height('100%')
  }
}
