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

import { hdsEffect } from '@kit.UIDesignKit';
import { HwColor } from '../utils/DesignTokens';

@Component
export struct PressableButton {
  @Prop label: string = '';
  @Prop emphasized: boolean = true;
  @Prop loading: boolean = false;
  @Prop fullWidth: boolean = true;
  @Prop buttonHeight: number = 48;
  @Prop role: ButtonRole = ButtonRole.NORMAL;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  onAction: () => void = (): void => {
  };
  @State private pressShadow: hdsEffect.PressShadowType = hdsEffect.PressShadowType.NONE;

  private buttonBg(): ResourceColor {
    if (this.role === ButtonRole.ERROR) {
      return this.emphasized ? HwColor.danger : (this.isDarkMode ? '#332022' : '#FDECEC');
    }
    return this.emphasized ? HwColor.primary : (this.isDarkMode ? '#252E38' : '#EBF0F5');
  }

  private buttonFg(): ResourceColor {
    if (this.role === ButtonRole.ERROR) {
      return this.emphasized ? '#FFFFFF' : HwColor.danger;
    }
    return this.emphasized ? '#FFFFFF' : HwColor.textPrimary;
  }

  build() {
    Button(this.label, {
      type: ButtonType.Capsule,
      stateEffect: true,
      role: this.role
    })
      .width(this.fullWidth ? '100%' : 'auto')
      .height(this.buttonHeight)
      .backgroundColor(this.buttonBg())
      .fontColor(this.buttonFg())
      .fontSize(16)
      .fontWeight(FontWeight.Medium)
      .enabled(!this.loading)
      .visualEffect(new hdsEffect.HdsEffectBuilder().pressShadow(this.pressShadow).buildEffect())
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressShadow = hdsEffect.PressShadowType.BLEND_GRADIENT;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressShadow = hdsEffect.PressShadowType.NONE;
        }
      })
      .onClick(() => {
        this.onAction();
      })
  }
}
