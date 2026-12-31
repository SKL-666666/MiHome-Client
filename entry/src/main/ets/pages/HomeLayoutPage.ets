// SPDX-License-Identifier: GPL-3.0-or-later
import { wallpaperSource } from '../utils/HomeWallpaper';
import { AppSettingsStore } from '../storage/AppSettingsStore';
import { HwColor } from '../utils/DesignTokens';
import { layoutTitle } from '../utils/HomeLayout';

@Entry
@Component
struct HomeLayoutPage {
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navigationBarHeight') navigationBarHeight: number = 0;
  @StorageProp('isDarkMode') dark: boolean = false;
  @StorageProp('homeHasTank') hasTank: boolean = false;
  @StorageProp('homeWallpapers') homeWallpapers: Record<string, string> = {};
  @StorageLink('homeLayout') current: string = 'classic';
  @StorageLink('tankLargeCard') tank: boolean = false;
  @State private draft: string = 'classic';
  @State private large: boolean = false;

  aboutToAppear(): void {
    this.draft = this.current;
    this.large = this.tank;
  }

  private apply(): void {
    AppSettingsStore.setString('homeLayout', this.draft);
    this.current = this.draft;
    if (this.hasTank) {
      AppSettingsStore.setBoolean('tankLargeCard', this.large);
      this.tank = this.large;
    }
    this.getUIContext().getRouter().back();
  }

  @Builder
  choice(layout: string, icon: Resource) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: 7 }) {
        SymbolGlyph(icon).fontSize(25)
          .fontColor([this.draft === layout ? HwColor.primary : HwColor.textSecondary])
        Text(layoutTitle(layout)).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor(this.draft === layout ? HwColor.accentText : HwColor.textPrimary)
      }.justifyContent(FlexAlign.Center).width('100%').height(86)
      if (this.draft === layout) {
        Stack() {
          SymbolGlyph($r('sys.symbol.checkmark')).fontSize(11).fontColor([Color.White])
        }.width(18).height(18).borderRadius(9).backgroundColor(HwColor.primary).margin(6)
      }
    }
    .layoutWeight(1).borderRadius(15)
    .backgroundColor(this.draft === layout ? HwColor.accentFill : HwColor.surface)
    .border({ width: 1.5, color: this.draft === layout ? HwColor.primary : Color.Transparent })
    .accessibilityText(layoutTitle(layout) + (this.draft === layout ? '，已选' : ''))
    .onClick(() => { this.draft = layout; })
  }

  @Builder
  previewScene(name: string, art: ResourceStr) {
    Stack({ alignContent: Alignment.BottomStart }) {
      if (this.draft === 'scenes') {
        Image(art).width('100%').height('100%').objectFit(ImageFit.Cover)
      }
      Text(name).fontSize(9).fontWeight(FontWeight.Medium).margin(6)
        .fontColor(this.draft !== 'classic' ? Color.White : HwColor.textPrimary)
    }
    .layoutWeight(1).height(this.draft === 'scenes' ? 56 : 24)
    .backgroundColor(this.draft === 'rooms' ? (name.includes('晚') ? (this.dark ? '#193550' : '#3676A9') : (this.dark ? '#563B2E' : '#A46139')) : HwColor.surface)
    .borderRadius(8).clip(true)
  }

  @Builder
  previewDevice(name: string, icon: Resource, on: boolean) {
    Flex({ direction: this.draft === 'classic' ? FlexDirection.Column : FlexDirection.Row,
      alignItems: this.draft === 'classic' ? ItemAlign.Start : ItemAlign.Center }) {
      Image(icon).width(24).height(24).objectFit(ImageFit.Contain)
      Column({ space: 2 }) {
        Text(name).fontSize(8).fontColor(this.dark ? Color.White : HwColor.textPrimary)
        Text(on ? '已开启' : '已关闭').fontSize(7)
          .fontColor(this.dark ? '#BDD0E2' : (on ? HwColor.accentText : HwColor.textSecondary))
      }.alignItems(HorizontalAlign.Start).margin({ left: 5 })
      if (this.draft !== 'classic') {
        Blank().layoutWeight(1)
        if (this.draft === 'scenes') {
          Stack() {
            SymbolGlyph($r('sys.symbol.power')).fontSize(10).fontColor([Color.White])
          }.width(17).height(17).borderRadius(9).backgroundColor(on ? '#00B8F8' : '#405268')
        } else {
          Row() {
            Row().width(11).height(11).borderRadius(6).backgroundColor(Color.White)
          }.width(23).height(14).borderRadius(7).padding(1.5)
          .backgroundColor(on ? HwColor.primary : '#99A7B8').justifyContent(on ? FlexAlign.End : FlexAlign.Start)
        }
      }
    }
    .width(this.draft === 'classic' ? '48%' : '100%').height(this.draft === 'classic' ? 60 : 36)
    .padding(5).borderRadius(this.draft === 'classic' ? 8 : 0)
    .backgroundColor(this.dark ? '#13253A' : HwColor.surface)
    .margin({ bottom: this.draft === 'classic' ? 5 : 0.5 })
  }

  @Builder
  previewTank() {
    Stack({ alignContent: Alignment.Start }) {
      Image(this.dark ? $r('app.media.zhiju_tank') : $r('app.media.zhiju_tank_day')).width('100%').height('100%').objectFit(ImageFit.Cover)
      Column({ space: 4 }) {
        Text('智能鱼缸').fontSize(10).fontWeight(FontWeight.Bold).fontColor(this.dark ? Color.White : '#103E49')
        Text('● 已开启').fontSize(8).fontColor(this.dark ? '#64F9DF' : '#00665E')
        Stack() {
          SymbolGlyph($r('sys.symbol.power')).fontSize(12).fontColor([Color.White])
        }.width(21).height(21).borderRadius(11).backgroundColor(HwColor.primary)
      }.alignItems(HorizontalAlign.Start).margin({ left: 10 })
    }.width('100%').height(76).borderRadius(9).clip(true)
  }

  @Builder
  previewScenes() {
    Row({ space: 5 }) {
      this.previewScene('全屋晚安', wallpaperSource('moon', 'scenes', this.dark))
      this.previewScene('我出门了', wallpaperSource('sunset', 'scenes', this.dark))
    }.width('100%')
  }

  @Builder
  preview() {
    Stack({ alignContent: Alignment.Top }) {
      if (this.draft === 'classic' && this.homeWallpapers['classic']) {
        Image(wallpaperSource(this.homeWallpapers['classic'], 'classic', this.dark))
          .width('100%').height('100%').objectFit(ImageFit.Cover)
        Column().width('100%').height('100%').backgroundColor(this.dark ? '#8505111D' : '#4405111D')
      } else if (this.draft === 'classic') {
        Column().width('100%').height('100%')
          .linearGradient({ angle: 180, colors: [[this.dark ? '#2A2C30' : '#D9E8F8', 0], [this.dark ? '#16171A' : '#E8F1FB', 0.65]] })
      } else {
        Image(wallpaperSource(this.homeWallpapers[this.draft], this.draft, this.dark)).width('100%')
          .height(this.draft === 'rooms' ? 109 : 78).objectFit(ImageFit.Cover)
        if (this.draft === 'rooms') {
          Column().width('100%').height(109).backgroundColor(this.dark ? '#55071420' : '#33071420')
        } else {
          Column().width('100%').height(78)
            .linearGradient({ angle: 180, colors: this.dark ? [['#44020E1C', 0.24], ['#020E1C', 1]] :
              [['#770B253D', 0.3], ['#F8FAFC', 1]] })
        }
      }
      Column({ space: 5 }) {
        Row({ space: 3 }) {
          Text('我的家').fontSize(12).fontWeight(FontWeight.Bold).fontColor(Color.White)
          SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(7).fontColor([Color.White])
          Blank().layoutWeight(1)
          SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(10).fontColor([Color.White])
          SymbolGlyph($r('sys.symbol.more')).fontSize(11).fontColor([Color.White]).rotate({ angle: 90 })
        }.width('100%')
        if (this.draft === 'rooms') {
          Text('全屋').width('100%').fontSize(15).fontWeight(FontWeight.Bold).fontColor(Color.White)
            .margin({ top: 43, bottom: 16 })
        } else if (this.draft === 'scenes') {
          Text('常用场景').width('100%').fontSize(10).fontColor(HwColor.textPrimary).margin({ top: 12 })
          this.previewScenes()
        }
        Row() {
          ForEach(this.draft === 'scenes' ? ['全部设备', '开启中', '离线'] : (this.draft === 'rooms' ? ['全屋', '卧室', '客厅', '餐厅'] : ['全屋', '开启中', '客厅', '卧室']), (room: string) => {
            Text(room).fontSize(8).fontColor(this.draft === 'classic' ? Color.White : HwColor.textPrimary)
          })
          if (this.draft === 'scenes') {
            SymbolGlyph($r('sys.symbol.funnel')).fontSize(9).fontColor([HwColor.textPrimary])
          }
        }.width('100%').justifyContent(FlexAlign.SpaceBetween).margin({ top: 4, bottom: 4 })
        if (this.draft === 'classic') {
          this.previewScenes()
        }
        if (this.large && this.hasTank) {
          this.previewTank()
        }
        if (this.draft === 'rooms') {
          if (this.large && this.hasTank) {
            this.previewScenes()
          } else {
            Text('设备').width('100%').fontSize(10).fontColor(HwColor.textPrimary).fontWeight(FontWeight.Bold)
          }
        }
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
          this.previewDevice('吸顶灯', $r('app.media.ic_dev_light'), false)
          if (this.hasTank && !this.large) {
            this.previewDevice('智能鱼缸', $r('app.media.ic_dev_fishbowl'), true)
          }
          this.previewDevice('客厅灯', $r('app.media.ic_dev_light'), true)
          this.previewDevice('卧室灯', $r('app.media.ic_dev_light'), false)
          this.previewDevice('餐厅灯', $r('app.media.ic_dev_light'), true)
        }.width('100%').flexShrink(0).borderRadius(8).clip(true)
      }.width('100%').height(340).clip(true).padding({ left: 8, right: 8, top: 13 })
      Row() {
        ForEach(['首页', '智能', '信息', '我的'], (tab: string) => {
          Text(tab).fontSize(8).fontColor(tab === '首页' ? HwColor.primary :
            (this.dark ? '#C5D9E8' : HwColor.textSecondary))
        })
      }.width('100%').height(26).justifyContent(FlexAlign.SpaceEvenly)
      .backgroundColor(this.dark ? '#071422' : HwColor.surface)
      .position({ x: 0, y: 340 })
    }
    .width(190).height(366).borderRadius(16).clip(true).backgroundColor(this.dark ? '#020E1C' : '#F8FAFC')
    .shadow({ radius: 16, color: '#26061124', offsetY: 5 })
    .accessibilityLevel('no-hide-descendants').hitTestBehavior(HitTestMode.None)
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.Start }) {
        Text('首页布局').fontSize(20).fontWeight(FontWeight.Bold).fontColor(HwColor.textPrimary)
          .width('100%').textAlign(TextAlign.Center)
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(22).fontColor([HwColor.textPrimary])
        }.width(48).height(48).backgroundColor(Color.Transparent)
        .accessibilityText('返回').onClick(() => this.getUIContext().getRouter().back())
      }.height(52).width('100%')
      Scroll() {
        Column({ space: 16 }) {
          Text('当前使用  ·  ' + layoutTitle(this.current)).fontSize(14).fontColor(HwColor.textSecondary)
          this.preview()
          Row({ space: 10 }) {
            this.choice('classic', $r('sys.symbol.square_grid_2x2'))
            this.choice('rooms', $r('sys.symbol.list_bullet'))
            this.choice('scenes', $r('sys.symbol.rectangle_grid_2x1'))
          }.width('100%')
          if (this.hasTank) {
            Row() {
              Column({ space: 4 }) {
                Text('鱼缸大卡').fontSize(16).fontWeight(FontWeight.Medium).fontColor(HwColor.textPrimary)
                Text('将鱼缸单独放大显示').fontSize(13).fontColor(HwColor.textSecondary)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.large })
                .selectedColor(HwColor.primary).accessibilityText('鱼缸大卡')
                .onChange((on: boolean) => { this.large = on; })
            }.padding(16).width('100%').backgroundColor(HwColor.surface).borderRadius(16)
          }
        }.width('100%').padding({ top: 6, bottom: 16 })
      }.layoutWeight(1).width('100%').align(Alignment.Top).scrollBar(BarState.Off)
      Row({ space: 12 }) {
        Button('取消').layoutWeight(1).height(48).fontColor(HwColor.textPrimary)
          .backgroundColor(this.dark ? '#283849' : '#E4E9F0').onClick(() => this.getUIContext().getRouter().back())
        Button('应用布局').layoutWeight(1).height(48).fontColor(Color.White).backgroundColor('#0075E8')
          .onClick(() => this.apply())
      }.width('100%').padding({ top: 8, bottom: 16 })
    }.width('100%').height('100%').padding({ top: this.statusBarHeight, left: 18, right: 18,
      bottom: this.navigationBarHeight }).backgroundColor(HwColor.background)
  }
}
