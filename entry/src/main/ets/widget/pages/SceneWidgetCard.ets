/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * Copyright (C) 2026 鸿米家（miha）项目开发者
 *
 * 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

const sceneWidgetStorage = new LocalStorage();

@Entry(sceneWidgetStorage)
@Component
struct SceneWidgetCard {
  @LocalStorageProp('homeName') homeName: string = '快捷场景';
  @LocalStorageProp('isCompact') isCompact: boolean = false;
  @LocalStorageProp('isStrip') isStrip: boolean = false;
  @LocalStorageProp('statusText') statusText: string = '';
  @LocalStorageProp('s1Id') s1Id: string = '';
  @LocalStorageProp('s1HomeId') s1HomeId: string = '';
  @LocalStorageProp('s1Name') s1Name: string = '打开 米居 加载场景';
  @LocalStorageProp('s2Id') s2Id: string = '';
  @LocalStorageProp('s2HomeId') s2HomeId: string = '';
  @LocalStorageProp('s2Name') s2Name: string = '';
  @LocalStorageProp('s3Id') s3Id: string = '';
  @LocalStorageProp('s3HomeId') s3HomeId: string = '';
  @LocalStorageProp('s3Name') s3Name: string = '';
  @LocalStorageProp('s4Id') s4Id: string = '';
  @LocalStorageProp('s4HomeId') s4HomeId: string = '';
  @LocalStorageProp('s4Name') s4Name: string = '';

  private openSmartTab(): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: {
        message: 'open_smart',
        openTab: 1
      }
    });
  }

  private triggerScene(sceneId: string, homeId: string, sceneName: string): void {
    if (sceneId.length === 0) {
      this.openSmartTab();
      return;
    }
    postCardAction(this, {
      action: 'message',
      params: {
        action: 'run_scene',
        sceneId: sceneId,
        homeId: homeId,
        sceneName: sceneName
      }
    });
  }

  @Builder
  sceneButton(sceneId: string, homeId: string, name: string) {
    Row({ space: 6 }) {
      Image((name.includes('晚安') || name.includes('睡眠') || name.includes('夜'))
        ? $r('app.media.ic_scene_night') : $r('app.media.ic_scene_bolt'))
        .width(15)
        .height(15)
        .objectFit(ImageFit.Contain)
      Text(name)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor('#181C24')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 10, right: 10 })
    .borderRadius(14)
    .backgroundColor('#F0FFFFFF')
    .border({ width: 1, color: '#80FFFFFF' })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.triggerScene(sceneId, homeId, name);
    })
  }

  // 1x2 细条场景卡：单个场景一行展示，点击直接执行。
  @Builder
  stripSceneCard() {
    Row({ space: 8 }) {
      Image($r('app.media.ico'))
        .width(22)
        .height(22)
        .borderRadius(6)
        .objectFit(ImageFit.Cover)
      Text(this.s1Id.length > 0 ? this.s1Name : this.homeName)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Image((this.s1Name.includes('晚安') || this.s1Name.includes('睡眠') || this.s1Name.includes('夜'))
        ? $r('app.media.ic_scene_night') : $r('app.media.ic_scene_bolt'))
        .width(16)
        .height(16)
        .objectFit(ImageFit.Contain)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 12, right: 12 })
    .borderRadius(18)
    .linearGradient({
      angle: 145,
      colors: [['#3B6FD4', 0.0], ['#5F95E6', 0.65], ['#7CB4F0', 1.0]]
    })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.triggerScene(this.s1Id, this.s1HomeId, this.s1Name);
    })
  }

  build() {
    if (this.isStrip) {
      this.stripSceneCard()
    } else {
      Column({ space: 8 }) {
      Row({ space: 6 }) {
        Image($r('app.media.ico'))
          .width(18)
          .height(18)
          .borderRadius(5)
          .objectFit(ImageFit.Cover)

        Text(this.homeName)
          .fontSize(this.isCompact ? 13 : 14)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if (this.statusText.length > 0) {
          Text(this.statusText)
            .fontSize(10)
            .fontColor('#FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(9)
            .backgroundColor('#33FFFFFF')
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.openSmartTab();
      })

      if (this.isCompact && this.s1Id.length > 0 && !this.s2Id.length) {
        Column({ space: 6 }) {
          Image(this.s1Name.includes('晚安') || this.s1Name.includes('睡眠')
            ? $r('app.media.ic_scene_night') : $r('app.media.ic_scene_bolt'))
            .width(26).height(26).objectFit(ImageFit.Contain)
          Text(this.s1Name).fontSize(16).fontWeight(FontWeight.Medium)
            .fontColor('#181C24').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .justifyContent(FlexAlign.Center).width('100%').layoutWeight(1)
        .backgroundColor('#F0FFFFFF').borderRadius(14).padding(8)
        .onClick(() => { this.triggerScene(this.s1Id, this.s1HomeId, this.s1Name); })
      } else if (this.isCompact) {
        Column({ space: 8 }) {
          Row() {
            this.sceneButton(this.s1Id, this.s1HomeId, this.s1Name)
          }
          .width('100%')
          .layoutWeight(1)

          if (this.s2Name.length > 0) {
            Row() {
              this.sceneButton(this.s2Id, this.s2HomeId, this.s2Name)
            }
            .width('100%')
            .layoutWeight(1)
          }
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Row() {
              this.sceneButton(this.s1Id, this.s1HomeId, this.s1Name)
            }
            .layoutWeight(1)
            .height('100%')

            if (this.s2Name.length > 0) {
              Row() {
                this.sceneButton(this.s2Id, this.s2HomeId, this.s2Name)
              }
              .layoutWeight(1)
              .height('100%')
            }
          }
          .width('100%')
          .layoutWeight(1)

          if (this.s3Name.length > 0) {
            Row({ space: 8 }) {
              Row() {
                this.sceneButton(this.s3Id, this.s3HomeId, this.s3Name)
              }
              .layoutWeight(1)
              .height('100%')

              if (this.s4Name.length > 0) {
                Row() {
                  this.sceneButton(this.s4Id, this.s4HomeId, this.s4Name)
                }
                .layoutWeight(1)
                .height('100%')
              }
            }
            .width('100%')
            .layoutWeight(1)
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
      colors: [['#3B6FD4', 0.0], ['#5F95E6', 0.65], ['#7CB4F0', 1.0]]
    })
    .onClick(() => {
      this.openSmartTab();
    })
    }
  }
}
