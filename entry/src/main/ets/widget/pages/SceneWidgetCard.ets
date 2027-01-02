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

  private isNightScene(name: string): boolean {
    return name.includes('晚安') || name.includes('睡眠') || name.includes('夜');
  }

  // 2x4 / 2x2 网格里的场景按钮：图标 + 名称 + 明显的蓝色「执行」胶囊，整块可点即执行。
  @Builder
  sceneButton(sceneId: string, homeId: string, name: string) {
    Row({ space: 5 }) {
      Text(name)
        .fontSize(10.5)
        .lineHeight(13.5)
        .fontWeight(FontWeight.Medium)
        .fontColor('#181C24')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text('执行')
        .fontSize(10)
        .lineHeight(13)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .maxLines(1)
        .padding({ left: 6, right: 6, top: 3, bottom: 3 })
        .borderRadius(10)
        .backgroundColor('#2E7CF6')
        .flexShrink(0)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 8, right: 6 })
    .borderRadius(14)
    .backgroundColor('#F0FFFFFF')
    .border({ width: 1, color: '#80FFFFFF' })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.triggerScene(sceneId, homeId, name);
    })
  }

  // 单个场景独占卡片时的大按钮块：图标 + 两行名称 + 「▶ 立即执行」。
  @Builder
  bigSceneTile(sceneId: string, homeId: string, name: string) {
    Row({ space: 10 }) {
      Image(this.isNightScene(name) ? $r('app.media.ic_scene_night') : $r('app.media.ic_scene_bolt'))
        .width(28)
        .height(28)
        .objectFit(ImageFit.Contain)
        .flexShrink(0)
      Column({ space: 6 }) {
        Text(name)
          .fontSize(15)
          .lineHeight(19)
          .fontWeight(FontWeight.Medium)
          .fontColor('#181C24')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Row({ space: 4 }) {
          Text('▶')
            .fontSize(9)
            .fontColor('#FFFFFF')
            .maxLines(1)
          Text('立即执行')
            .fontSize(11)
            .lineHeight(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .maxLines(1)
        }
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .borderRadius(12)
        .backgroundColor('#2E7CF6')
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .borderRadius(14)
    .backgroundColor('#F0FFFFFF')
    .border({ width: 1, color: '#80FFFFFF' })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.triggerScene(sceneId, homeId, name);
    })
  }

  // 空槽位：提示去智能页挑场景。
  @Builder
  emptySceneTile(label: string) {
    Row() {
      Text(label)
        .fontSize(12)
        .lineHeight(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#E6FFFFFF')
        .maxLines(1)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(14)
    .backgroundColor('#26FFFFFF')
    .border({ width: 1, color: '#66FFFFFF' })
    .onClick(() => {
      this.openSmartTab();
    })
  }

  // 1x2 细条场景卡：图标 + 场景名 + 白底「执行」胶囊，点击直接执行。
  @Builder
  stripSceneCard() {
    Row({ space: 8 }) {
      Image($r('app.media.ico'))
        .width(20)
        .height(20)
        .borderRadius(5)
        .objectFit(ImageFit.Cover)
        .flexShrink(0)
      Text(this.s1Id.length > 0 ? this.s1Name : this.homeName)
        .fontSize(13)
        .lineHeight(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(this.s1Id.length > 0 ? '执行' : '去添加')
        .fontSize(10)
        .lineHeight(14)
        .fontWeight(FontWeight.Bold)
        .fontColor('#2563EB')
        .maxLines(1)
        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        .borderRadius(10)
        .backgroundColor('#FFFFFF')
        .flexShrink(0)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 10, right: 8 })
    .borderRadius(16)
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

        if (this.isCompact) {
          if (this.s1Id.length === 0) {
            Row() {
              this.emptySceneTile('＋ 添加场景')
            }
            .width('100%')
            .layoutWeight(1)
          } else if (this.s2Id.length === 0) {
            Row() {
              this.bigSceneTile(this.s1Id, this.s1HomeId, this.s1Name)
            }
            .width('100%')
            .layoutWeight(1)
          } else {
            Column({ space: 8 }) {
              Row() {
                this.sceneButton(this.s1Id, this.s1HomeId, this.s1Name)
              }
              .width('100%')
              .layoutWeight(1)

              Row() {
                this.sceneButton(this.s2Id, this.s2HomeId, this.s2Name)
              }
              .width('100%')
              .layoutWeight(1)
            }
            .width('100%')
            .layoutWeight(1)
          }
        } else {
          if (this.s1Id.length === 0) {
            Row() {
              this.emptySceneTile('＋ 添加场景')
            }
            .width('100%')
            .layoutWeight(1)
          } else if (this.s2Id.length === 0) {
            Row() {
              this.bigSceneTile(this.s1Id, this.s1HomeId, this.s1Name)
            }
            .width('100%')
            .layoutWeight(1)
          } else if (this.s3Id.length === 0) {
            Row({ space: 8 }) {
              Row() {
                this.bigSceneTile(this.s1Id, this.s1HomeId, this.s1Name)
              }
              .layoutWeight(1)
              .height('100%')

              Row() {
                this.bigSceneTile(this.s2Id, this.s2HomeId, this.s2Name)
              }
              .layoutWeight(1)
              .height('100%')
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

                Row() {
                  this.sceneButton(this.s2Id, this.s2HomeId, this.s2Name)
                }
                .layoutWeight(1)
                .height('100%')
              }
              .width('100%')
              .layoutWeight(1)

              Row({ space: 8 }) {
                Row() {
                  this.sceneButton(this.s3Id, this.s3HomeId, this.s3Name)
                }
                .layoutWeight(1)
                .height('100%')

                if (this.s4Id.length > 0) {
                  Row() {
                    this.sceneButton(this.s4Id, this.s4HomeId, this.s4Name)
                  }
                  .layoutWeight(1)
                  .height('100%')
                } else {
                  Row() {
                    this.emptySceneTile('＋ 添加场景')
                  }
                  .layoutWeight(1)
                  .height('100%')
                }
              }
              .width('100%')
              .layoutWeight(1)
            }
            .width('100%')
            .layoutWeight(1)
          }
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
