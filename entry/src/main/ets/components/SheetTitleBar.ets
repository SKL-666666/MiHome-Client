/*
 * 鸿米家（miha）— HarmonyOS NEXT native Xiaomi Home / MIoT control client.
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { HwColor } from '../utils/DesignTokens';
import { IconCircleButton } from './IconCircleButton';

/** 半模态统一标题栏：系统设置式大标题 + 玻璃关闭按钮。 */
@Component
export struct SheetTitleBar {
  @Prop title: string = '';
  onClose: () => void = (): void => {
  };

  build() {
    Row({ space: 12 }) {
      Text(this.title)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(HwColor.textPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

      IconCircleButton({
        glass: true,
        symbol: $r('sys.symbol.xmark'),
        buttonSize: 44,
        iconSize: 20,
        onAction: () => {
          this.onClose();
        }
      })
    }
    .width('100%')
    .padding({ left: 20, right: 16, top: 14, bottom: 10 })
    .alignItems(VerticalAlign.Center)
  }
}
