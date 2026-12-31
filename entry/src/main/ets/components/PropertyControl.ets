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

import {
  CapabilityControlType,
  numericInput,
  switchState,
  PropertyControlDescriptor
} from './CapabilityRenderer';
import { HwColor, HwRadius, HwSpace, MijiaOverviewCard, MijiaOverviewCardPressed, MijiaOverviewCardText, MijiaOverviewCardValue } from '../utils/DesignTokens';
import { isCelsiusUnit, celsiusToFahrenheit, fahrenheitToCelsius } from '../utils/TemperatureDisplay';
import { IconCircleButton } from './IconCircleButton';
import { Haptic } from '../utils/Haptic';
import { SymbolGlyphModifier } from '@kit.ArkUI';
import {
  buildCardSystemMaterial,
  cardBlurStyle,
  cardGlassBorderColor,
  cardGlassBorderWidth,
  cardMaterialModifier,
  safeMaterialModifier,
  surfaceCardBackground
} from '../utils/SystemMaterial';

@Component
export struct PropertyControl {
  @StorageLink('fontMode') fontMode: string = 'system';
  @StorageLink('fontFamilyEn') fontFamilyEn: string = 'system';
  @StorageLink('fontFamilyZh') fontFamilyZh: string = 'system';

  private appFontFamily(content: string): string {
    if (this.fontMode !== 'custom') {
      return '';
    }
    const family = this.hasCjk(content) ? this.fontFamilyZh : this.fontFamilyEn;
    return family === 'system' || family.length === 0 ? '' : family;
  }

  private hasCjk(content: string): boolean {
    for (let i = 0; i < content.length; i++) {
      const code = content.charCodeAt(i);
      if (code >= 0x4E00 && code <= 0x9FFF) {
        return true;
      }
    }
    return false;
  }
  @StorageLink('fontWeightMode') fontWeightMode: string = 'system';
  @StorageLink('fontWeightValue') fontWeightValue: number = 400;

  private appFontWeight(): number {
    return this.fontWeightMode === 'custom' ? this.fontWeightValue : 400;
  }
  @Prop control: PropertyControlDescriptor;
  @Prop @Watch('onValuePropChanged') value: Object | undefined;
  // 1×1 紧凑卡片模式（设备详情页网格），否则为整行卡片（场景动作选择页）
  @Prop compact: boolean = false;
  @Prop busy: boolean = false;
  @Prop sceneSelected: boolean | undefined = undefined;
  onSelectionChanged: (selected: boolean) => void = (): void => {};
  @Prop nativeSurface: boolean = false;
  // 设备详情页可显式指定卡片圆角，其他页面保持各自默认值。
  @Prop cardRadius: number = 0;
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @StorageLink('glassCardEnabled') glassCardEnabled: boolean = true;
  @StorageLink('immersiveLightEnabled') immersiveLightEnabled: boolean = true;
  @StorageProp('temperatureFahrenheit') temperatureFahrenheit: boolean = false;
  @StorageProp('temperatureShowUnit') temperatureShowUnit: boolean = false;
  onChanged: (value: Object) => void = (): void => {
  };
  @State private lastValue: Object | undefined = undefined;
  @State private draft: string = '';
  @State private sliderPreview: number | undefined = undefined;

  aboutToAppear(): void {
    this.lastValue = this.value;
    this.draft = this.stringOf(this.value);
  }

  onValuePropChanged(): void {
    this.lastValue = this.value;
    this.draft = this.stringOf(this.value);
  }

  private numberOf(input: Object | undefined): number {
    const num = Number(input);
    return Number.isNaN(num) ? 0 : num;
  }

  private stringOf(input: Object | undefined): string {
    return String(input ?? '');
  }

  private readoutText(): string {
    const value = this.value;
    if (value === undefined || value === null) {
      return '--';
    }
    if (this.control.options.length > 0) {
      const idx = this.control.optionValues.indexOf(value);
      if (idx >= 0) {
        return this.control.options[idx];
      }
    }
    if (this.isTemperatureReadout()) {
      if (typeof value === 'boolean' || !String(value).trim() || !Number.isFinite(Number(value))) return '--';
      const number = this.numberOf(value);
      return `${this.formatNumber(this.fahrenheitMode() ? celsiusToFahrenheit(number) : number)}${this.valueUnitText()}`;
    }
    if (this.control.format === 'bool') {
      const state = switchState(value);
      return state === undefined ? '--' : (state ? '开启' : '关闭');
    }
    return String(value) + this.control.unit;
  }

  private commitText(): void {
    if (this.draft === this.stringOf(this.lastValue)) {
      return;
    }
    if (this.control.format === 'int' || this.control.format === 'float') {
      const value = numericInput(this.draft, this.control.format);
      if (value === undefined) {
        this.getUIContext().getPromptAction().showToast({
          message: this.control.format === 'int' ? '请输入整数' : '请输入有效数值'
        });
        return;
      }
      this.onChanged(value);
    } else {
      this.onChanged(this.draft);
    }
  }

  private hasValue(): boolean {
    return this.value !== undefined && this.value !== null;
  }

  private steppedText(): string {
    if (this.sliderPreview === undefined && !this.hasValue()) {
      return this.nativeSurface ? '暂未读取' : '--';
    }
    return `${this.formatNumber(this.sliderPreview ?? this.displayValue())}${this.valueUnitText()}`;
  }

  private sliderText(): string {
    if (this.sliderPreview === undefined && !this.hasValue()) {
      return this.nativeSurface ? '暂未读取' : '--';
    }
    return `${this.formatNumber(this.sliderPreview ?? this.numberOf(this.value))}${this.control.unit}`;
  }

  private changeSlider(value: number, mode: SliderChangeMode): void {
    if (mode !== SliderChangeMode.End && mode !== SliderChangeMode.Click) {
      this.sliderPreview = value;
      return;
    }
    this.sliderPreview = undefined;
    const stepped = this.isSteppedControl();
    const previous = stepped ? this.lastDisplayValue() : this.numberOf(this.lastValue);
    if (!this.hasValue() || value !== previous) {
      this.onChanged(stepped ? this.commitDisplayValue(value) : this.roundStepValue(value));
    }
  }

  private stepSteppedValue(direction: number): void {
    if (!this.control.writable || !this.hasValue()) {
      return;
    }
    const step = this.controlStep() > 0 ? this.controlStep() : 1;
    const next = this.clampTemperature(
      this.roundStepValue(this.displayValue() + direction * step)
    );
    this.onChanged(this.commitDisplayValue(next));
  }

  private clampTemperature(value: number): number {
    return Math.max(this.controlMin(), Math.min(this.controlMax(), value));
  }

  private roundStepValue(value: number): number {
    return Math.round(value * 1000) / 1000;
  }

  private fahrenheitMode(): boolean {
    return this.temperatureFahrenheit && isCelsiusUnit(this.control.unit);
  }

  private unitText(): string {
    return this.fahrenheitMode() ? '°F' : this.control.unit;
  }

  private valueUnitText(): string {
    if (this.isSteppedControl()) {
      return this.unitText();
    }
    return this.temperatureShowUnit ? this.unitText() : '';
  }

  private displayValue(): number {
    const number = this.numberOf(this.value);
    return this.fahrenheitMode() ? celsiusToFahrenheit(number) : number;
  }

  private lastDisplayValue(): number {
    const number = this.numberOf(this.lastValue);
    return this.fahrenheitMode() ? celsiusToFahrenheit(number) : number;
  }

  private commitDisplayValue(value: number): Object {
    return this.fahrenheitMode() ? this.roundStepValue(fahrenheitToCelsius(value)) : value;
  }

  private controlMin(): number {
    return this.fahrenheitMode() ? celsiusToFahrenheit(this.control.min) : this.control.min;
  }

  private controlMax(): number {
    return this.fahrenheitMode() ? celsiusToFahrenheit(this.control.max) : this.control.max;
  }

  private controlStep(): number {
    return this.fahrenheitMode() ? this.control.step * 9 / 5 : this.control.step;
  }

  private formatNumber(value: number): string {
    return String(this.roundStepValue(value));
  }

  private isTemperatureReadout(): boolean {
    const unit = this.control.unit.trim().toLowerCase();
    return isCelsiusUnit(this.control.unit) || unit === '°f';
  }

  private isSteppedControl(): boolean {
    return this.control.type === CapabilityControlType.TEMPERATURE ||
      this.control.type === CapabilityControlType.VOLUME;
  }

  private wideTextColor(): ResourceColor {
    return HwColor.textPrimary;
  }

  private wideValueColor(): ResourceColor {
    return HwColor.primary;
  }

  private cardCornerRadius(fallback: number): number {
    return this.cardRadius > 0 ? this.cardRadius : fallback;
  }

  @Styles
  cardPressedStyle() {
    .backgroundColor(MijiaOverviewCardPressed)
  }

  build() {
    if (this.compact) {
      // 1×1 紧凑卡片：minHeight 保证常规情况下网格内卡片大小一致，
      // 内容过多时自动增高避免文字被裁剪
      Column({ space: 8 }) {
        this.compactContent()
      }
      .width('100%')
      .constraintSize({ minHeight: 104 })
      .justifyContent(FlexAlign.SpaceBetween)
      .padding(HwSpace.md)
      .borderRadius(this.cardCornerRadius(HwRadius.card))
      .backgroundColor(surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
      .backgroundBlurStyle(cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
      .border({
        width: cardGlassBorderWidth(this.glassCardEnabled),
        color: cardGlassBorderColor(this.glassCardEnabled, this.isDarkMode)
      })
      .attributeModifier(cardMaterialModifier(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false))
      .clip(true)
      .enabled(!this.busy)
      .stateStyles({ pressed: this.cardPressedStyle })
    } else {
      Column({ space: 8 }) {
        this.wideContent()
      }
      .width('100%')
      .padding(this.nativeSurface ? { top: 10, bottom: 10 } : HwSpace.lg)
      .border({ width: this.sceneSelected ? 1.5 : 0, color: HwColor.primary })
      .borderRadius(this.nativeSurface ? 0 : this.cardCornerRadius(HwRadius.control))
      .backgroundColor(this.nativeSurface ? Color.Transparent : surfaceCardBackground(this.glassCardEnabled, this.isDarkMode))
      .backgroundBlurStyle(this.nativeSurface ? BlurStyle.NONE : cardBlurStyle(this.glassCardEnabled, this.isDarkMode))
      .attributeModifier(safeMaterialModifier(this.nativeSurface
        ? undefined
        : buildCardSystemMaterial(this.glassCardEnabled, this.immersiveLightEnabled, this.isDarkMode, false, false)))
      .clip(true)
      .enabled(!this.busy)
    }
  }

  // 1×1 紧凑卡片：标签在上 + 对应控件
  @Builder
  compactContent() {
    Text(this.control.label)
      .fontFamily(this.appFontFamily(this.control.label))
      .fontWeight(this.appFontWeight())
      .fontSize(14)
      .fontWeight(FontWeight.Medium)
      .fontColor(MijiaOverviewCardText)
      .maxLines(2)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .width('100%')

    if (this.control.type === CapabilityControlType.TOGGLE) {
      this.deviceSwitch()
    } else if (this.control.type === CapabilityControlType.SLIDER) {
      this.compactSlider()
    } else if (this.isSteppedControl()) {
      this.compactStepped()
    } else if (this.control.type === CapabilityControlType.SELECT) {
      this.compactSelect()
    } else if (this.control.type === CapabilityControlType.TEXT) {
      this.textEditor()
    } else if (this.control.type === CapabilityControlType.READOUT) {
      this.compactReadout()
    }
  }

  @Builder
  deviceSwitch() {
    Toggle({ type: ToggleType.Switch, isOn: switchState(this.value) === true })
      .width(52)
      .height(30)
      .responseRegion({ x: -6, y: -8, width: 64, height: 46 })
      .selectedColor(HwColor.primary)
      .enabled(this.control.writable && !this.busy)
      .accessibilityText(this.control.label)
      .onChange((on: boolean) => {
        if (switchState(this.value) !== on) {
          this.onChanged(on);
        }
      })
  }

  @Builder
  switchChoices() {
    Row({ space: 3 }) {
      ForEach([false, true], (on: boolean) => {
        Text(on ? '开' : '关')
          .layoutWeight(1)
          .height(38)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .textAlign(TextAlign.Center)
          .fontColor(switchState(this.value) === on
            ? (on ? HwColor.accentText : HwColor.textPrimary) : HwColor.textSecondary)
          .backgroundColor(switchState(this.value) === on
            ? (on ? HwColor.accentFill : MijiaOverviewCard) : Color.Transparent)
          .borderRadius(11)
          .accessibilityText(this.control.label + (on ? '开启' : '关闭') +
            (switchState(this.value) === on ? '，已选择' : ''))
          .onClick(() => {
            if (this.sceneSelected !== undefined || !this.control.readable || switchState(this.value) !== on) {
              this.onChanged(on);
            }
          })
      }, (on: boolean) => String(on))
    }
    .width('100%')
    .padding(3)
    .borderRadius(14)
    .backgroundColor(this.isDarkMode ? '#2C3744' : '#EDF2F6')
    .enabled(this.control.writable)
  }

  private isColorTempSlider(): boolean {
    const label = this.control.label.toLowerCase();
    const unit = this.control.unit.trim().toLowerCase();
    return unit === 'k' || label.includes('色温') || label.includes('color-temp') || label.includes('color temperature');
  }

  private toHex2(value: number): string {
    const v = Math.max(0, Math.min(255, Math.round(value)));
    return v < 16 ? '0' + v.toString(16) : v.toString(16);
  }

  private mixHexColor(from: string, to: string, t: number): string {
    const ratio = Math.max(0, Math.min(1, t));
    const a = parseInt(from.substring(1), 16);
    const b = parseInt(to.substring(1), 16);
    const r = ((a >> 16) & 255) + ((((b >> 16) & 255) - ((a >> 16) & 255)) * ratio);
    const g = ((a >> 8) & 255) + ((((b >> 8) & 255) - ((a >> 8) & 255)) * ratio);
    const bl = (a & 255) + (((b & 255) - (a & 255)) * ratio);
    return '#' + this.toHex2(r) + this.toHex2(g) + this.toHex2(bl);
  }

  private colorTempRatio(): number {
    const min = this.control.min;
    const max = this.control.max;
    if (max <= min) return 0.5;
    const raw = this.sliderPreview !== undefined ? this.sliderPreview :
      (this.hasValue() ? this.numberOf(this.value) : (min + max) / 2);
    return Math.max(0, Math.min(1, (raw - min) / (max - min)));
  }

  private colorTempColorAt(ratio: number): string {
    const t = Math.max(0, Math.min(1, ratio));
    if (t <= 0.5) {
      return this.mixHexColor('#FFC46B', '#FFF4E0', t * 2);
    }
    return this.mixHexColor('#FFF4E0', '#B8DCFF', (t - 0.5) * 2);
  }

  private sliderTrackColor(): ResourceColor | LinearGradient {
    if (this.isColorTempSlider()) {
      return new LinearGradient([
        { color: '#FFC46B', offset: 0.0 },
        { color: '#FFF4E0', offset: 0.5 },
        { color: '#B8DCFF', offset: 1.0 }
      ]);
    }
    return this.isDarkMode ? '#293545' : '#E5EDF5';
  }

  private sliderSelectedColor(): ResourceColor | LinearGradient {
    if (this.isColorTempSlider()) {
      const ratio = this.colorTempRatio();
      return new LinearGradient([
        { color: '#FFC46B', offset: 0.0 },
        { color: this.colorTempColorAt(ratio * 0.5), offset: 0.5 },
        { color: this.colorTempColorAt(ratio), offset: 1.0 }
      ]);
    }
    return HwColor.primary;
  }

  // 滑块：数值 + 沉浸光感粒子滑块
  @Builder
  compactSlider() {
    Column({ space: 8 }) {
      Text(this.sliderText())
        .fontFamily(this.appFontFamily(this.sliderText()))
        .fontWeight(this.appFontWeight())
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(MijiaOverviewCardValue)
      Slider({
        value: this.sliderPreview ?? (this.hasValue() ? this.numberOf(this.value) : this.control.min),
        min: this.control.min,
        max: this.control.max,
        step: this.control.step > 0 ? this.control.step : 1,
        style: SliderStyle.InSet
      })
        .width('100%')
        .height(36)
        .trackThickness(24)
        .trackBorderRadius(12)
        .selectedBorderRadius(12)
        .trackColor(this.sliderTrackColor())
        .selectedColor(this.sliderSelectedColor())
        .blockColor('#FFFFFF')
        .blockSize({ width: 32, height: 32 })
        .blockBorderColor('#1F0A59F7')
        .blockBorderWidth(1)
        .sliderInteractionMode(SliderInteraction.SLIDE_AND_CLICK)
        .enabled(this.control.writable)
        .opacity(this.control.writable ? 1 : 0.45)
        .onChange((value: number, mode: SliderChangeMode) => {
          this.changeSlider(value, mode);
        })
    }
    .width('100%')
  }

  // 温度/音量：数值 + 沉浸光感粒子滑块
  @Builder
  compactStepped() {
    Column({ space: 8 }) {
      Text(this.steppedText())
        .fontFamily(this.appFontFamily(this.steppedText()))
        .fontWeight(this.appFontWeight())
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(MijiaOverviewCardValue)
      Slider({
        value: this.sliderPreview ?? (this.hasValue() ? this.displayValue() : this.controlMin()),
        min: this.controlMin(),
        max: this.controlMax(),
        step: this.controlStep(),
        style: SliderStyle.InSet
      })
        .width('100%')
        .height(36)
        .trackThickness(24)
        .trackBorderRadius(12)
        .selectedBorderRadius(12)
        .trackColor(this.sliderTrackColor())
        .selectedColor(this.sliderSelectedColor())
        .blockColor('#FFFFFF')
        .blockSize({ width: 32, height: 32 })
        .blockBorderColor('#1F0A59F7')
        .blockBorderWidth(1)
        .sliderInteractionMode(SliderInteraction.SLIDE_AND_CLICK)
        .enabled(this.control.writable)
        .opacity(this.control.writable ? 1 : 0.45)
        .onChange((value: number, mode: SliderChangeMode) => {
          this.changeSlider(value, mode);
        })
    }
    .width('100%')
  }

  private isSegmentedEligible(): boolean {
    const count = this.control.options.length;
    if (count < 2 || count > 4) {
      return false;
    }
    const maxLen = count <= 3 ? 6 : 4;
    for (let i = 0; i < count; i++) {
      if (this.control.options[i].trim().length > maxLen) {
        return false;
      }
    }
    return true;
  }

  private isLevelOptionSet(): boolean {
    const label = this.control.label;
    if (label.includes('挡') || label.includes('档') || label.includes('风速') || label.includes('流速') ||
      label.includes('力度') || label.includes('等级')) {
      return true;
    }
    for (let i = 0; i < this.control.options.length; i++) {
      const opt = this.control.options[i];
      if (opt.includes('挡') || opt.includes('档') || opt === '低' || opt === '中' || opt === '高') {
        return true;
      }
    }
    return false;
  }

  private optionAccentColor(option: string): string {
    const s = option.toLowerCase();
    if (s.includes('日光') || s.includes('暖') || s.includes('制热') || s.includes('强')) {
      return '#F59E0B';
    }
    if (s.includes('月光') || s.includes('夜') || s.includes('睡眠') || s.includes('静音')) {
      return '#6366F1';
    }
    if (s.includes('制冷') || s.includes('冷') || s.includes('自然')) {
      return '#0EA5E9';
    }
    if (s.includes('自动') || s.includes('智能') || s.includes('生态')) {
      return '#10B981';
    }
    return '#0A59F7';
  }

  private readoutBadgeTone(text: string): 'active' | 'warn' | 'off' | 'none' {
    const s = text.trim().toLowerCase();
    if (s.length === 0 || s === '--' || s === '暂未读取') {
      return 'none';
    }
    if (s.includes('异常') || s.includes('故障') || s.includes('报警') || s.includes('缺水') ||
      s.includes('过期') || s.includes('低电') || s.includes('不足') || s.includes('污染') || s.includes('较差')) {
      return 'warn';
    }
    if (s === '开启' || s === '已开启' || s === '开' || s === '运行中' || s === '工作中' ||
      s === '正常' || s === '在线' || s === '优' || s === '良好' || s === '充电中' || s === '满电') {
      return 'active';
    }
    if (s === '关闭' || s === '已关闭' || s === '关' || s === '待机' || s === '停止' ||
      s === '已停止' || s === '离线' || s === '空闲' || s === '休眠') {
      return 'off';
    }
    return 'none';
  }

  private readoutPercentValue(): number | undefined {
    if (!this.hasValue()) {
      return undefined;
    }
    const unit = this.control.unit.trim();
    if (unit !== '%') {
      return undefined;
    }
    const num = this.numberOf(this.value);
    if (num < 0 || num > 100) {
      return undefined;
    }
    return num;
  }

  private percentProgressColor(pct: number): ResourceColor {
    if (pct < 15) {
      return '#EF4444';
    }
    if (pct < 30) {
      return '#F59E0B';
    }
    return '#10B981';
  }

  private badgeDotColor(tone: 'active' | 'warn' | 'off'): ResourceColor {
    if (tone === 'active') {
      return '#10B981';
    }
    if (tone === 'warn') {
      return '#F59E0B';
    }
    return this.isDarkMode ? '#64748B' : '#94A3B8';
  }

  private badgeTextColor(tone: 'active' | 'warn' | 'off'): ResourceColor {
    if (tone === 'active') {
      return this.isDarkMode ? '#34D399' : '#059669';
    }
    if (tone === 'warn') {
      return this.isDarkMode ? '#FBBF24' : '#D97706';
    }
    return HwColor.textSecondary;
  }

  private badgeBackgroundColor(tone: 'active' | 'warn' | 'off'): ResourceColor {
    if (tone === 'active') {
      return this.isDarkMode ? '#2610B981' : '#1610B981';
    }
    if (tone === 'warn') {
      return this.isDarkMode ? '#2BF59E0B' : '#1CF59E0B';
    }
    return this.isDarkMode ? '#24303E' : '#EEF2F6';
  }

  @Builder
  levelBars(level: number, total: number, selected: boolean) {
    Row({ space: 2 }) {
      ForEach(Array.from<number, number>({ length: Math.min(4, Math.max(1, total)) }, (_: number, i: number) => i),
        (barIdx: number) => {
          Row()
            .width(3)
            .height(5 + barIdx * 3)
            .borderRadius(1.5)
            .backgroundColor(barIdx <= level
              ? (selected ? HwColor.primary : (this.isDarkMode ? '#8DA2B8' : '#7A8CA0'))
              : (this.isDarkMode ? '#2C3745' : '#D4DDE7'))
        }, (barIdx: number) => `lb_${barIdx}`)
    }
    .alignItems(VerticalAlign.Bottom)
    .height(14)
  }

  // 枚举选择：2~4 项短标签渲染为鸿蒙分段胶囊控制器（带档位指示条/模式色点），多项渲染为整齐圆角选项网格
  private isMotorControl(): boolean {
    return this.control.label.includes('电机');
  }

  private selectOptionItems(): SelectOption[] {
    const items: SelectOption[] = [];
    for (let i = 0; i < this.control.options.length; i++) {
      items.push({ value: this.control.options[i] });
    }
    return items;
  }

  private isOptionSelected(index: number): boolean {
    const target = this.control.optionValues[index];
    if (this.value === target) return true;
    if (this.value === undefined || this.value === null || target === undefined || target === null) return false;
    return String(this.value) === String(target);
  }

  private selectedOptionIndex(): number {
    for (let i = 0; i < this.control.optionValues.length; i++) {
      if (this.isOptionSelected(i)) return i;
    }
    return 0;
  }

  private selectedOptionLabel(): string {
    const idx = this.selectedOptionIndex();
    if (idx >= 0 && idx < this.control.options.length) return this.control.options[idx];
    return this.control.options.length > 0 ? this.control.options[0] : '';
  }

  @Builder
  compactSelect() {
    if (this.isMotorControl()) {
      this.compactSelectButtons()
    } else {
      Row({ space: 4 }) {
        Text(this.selectedOptionLabel())
          .fontSize(15)
          .fontColor(HwColor.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(14)
          .fontColor([HwColor.textSecondary])
      }
      .height(36)
      .padding({ left: 4, right: 4 })
      .alignItems(VerticalAlign.Center)
      .constraintSize({ maxWidth: '62%' })
      .enabled(this.control.writable)
      .opacity(this.control.writable ? 1 : 0.45)
      .bindMenu(this.selectMenu)
    }
  }

  @Builder
  selectMenu() {
    Menu() {
      ForEach(this.control.options, (option: string, index?: number) => {
        MenuItem({
          content: option,
          labelInfo: this.isOptionSelected(index ?? 0) ? '✓' : ''
        })
          .selected(this.isOptionSelected(index ?? 0))
          .contentFontColor(this.isOptionSelected(index ?? 0) ? HwColor.primary : HwColor.textPrimary)
          .onClick(() => {
            const next = this.control.optionValues[index ?? 0];
            if (next !== undefined && this.value !== next) {
              Haptic.soft();
              this.onChanged(next);
            }
          })
      }, (option: string, index?: number) => `${index ?? 0}_${option}`)
    }
  }

  @Builder
  compactSelectButtons() {
    if (this.isSegmentedEligible()) {
      Row({ space: 4 }) {
        ForEach(this.control.options, (option: string, index?: number) => {
          Row({ space: 5 }) {
            if (this.isLevelOptionSet()) {
              this.levelBars(index ?? 0, this.control.options.length,
                this.isOptionSelected(index ?? 0))
            } else {
              Circle()
                .width(6)
                .height(6)
                .fill(this.isOptionSelected(index ?? 0)
                  ? this.optionAccentColor(option)
                  : (this.isDarkMode ? '#4A5A6D' : '#C2CEDB'))
            }
            Text(option)
              .fontFamily(this.appFontFamily(option))
              .fontWeight(this.isOptionSelected(index ?? 0)
                ? FontWeight.Medium : this.appFontWeight())
              .fontSize(14)
              .fontColor(this.isOptionSelected(index ?? 0)
                ? HwColor.primary : HwColor.textSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .height(40)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .padding({ left: 6, right: 6 })
          .borderRadius(12)
          .backgroundColor(this.isOptionSelected(index ?? 0)
            ? (this.isDarkMode ? '#2A3848' : '#FFFFFF')
            : Color.Transparent)
          .shadow(this.isOptionSelected(index ?? 0)
            ? { radius: 8, color: this.isDarkMode ? '#38000000' : '#14000000', offsetX: 0, offsetY: 2 }
            : { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 })
          .animation({ duration: 180, curve: Curve.EaseOut })
          .enabled(this.control.writable)
          .accessibilityText(option + (this.isOptionSelected(index ?? 0) ? '，已选择' : ''))
          .onClick(() => {
            if (this.value !== this.control.optionValues[index ?? 0]) {
              Haptic.soft();
              this.onChanged(this.control.optionValues[index ?? 0]);
            }
          })
        }, (option: string, index?: number) => `${index ?? 0}_${option}`)
      }
      .width('100%')
      .padding(4)
      .borderRadius(16)
      .backgroundColor(this.isDarkMode ? '#1C2530' : '#EEF3F8')
    } else {
      Flex({
        wrap: FlexWrap.Wrap,
        justifyContent: FlexAlign.Start,
        alignItems: ItemAlign.Start
      }) {
        ForEach(this.control.options, (option: string, index?: number) => {
          Row({ space: 6 }) {
            if (this.isOptionSelected(index ?? 0)) {
              Circle()
                .width(6)
                .height(6)
                .fill(HwColor.primary)
            }
            Text(option)
              .fontFamily(this.appFontFamily(option))
              .fontWeight(this.isOptionSelected(index ?? 0)
                ? FontWeight.Medium : this.appFontWeight())
              .fontSize(14)
              .fontColor(this.isOptionSelected(index ?? 0)
                ? HwColor.primary : HwColor.textPrimary)
              .wordBreak(WordBreak.BREAK_ALL)
              .textAlign(TextAlign.Center)
          }
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .constraintSize({ maxWidth: '100%', minWidth: 72, minHeight: 38 })
          .padding({ left: 14, right: 14, top: 7, bottom: 7 })
          .borderRadius(13)
          .backgroundColor(this.isOptionSelected(index ?? 0)
            ? HwColor.accentFill : (this.isDarkMode ? '#222C37' : '#F0F4F8'))
          .border({
            width: 1,
            color: this.isOptionSelected(index ?? 0)
              ? (this.isDarkMode ? '#5538BDF8' : '#400A59F7')
              : Color.Transparent
          })
          .margin({ right: 8, bottom: 8 })
          .animation({ duration: 160, curve: Curve.EaseOut })
          .enabled(this.control.writable)
          .accessibilityText(option + (this.isOptionSelected(index ?? 0) ? '，已选择' : ''))
          .onClick(() => {
            if (this.value !== this.control.optionValues[index ?? 0]) {
              Haptic.soft();
              this.onChanged(this.control.optionValues[index ?? 0]);
            }
          })
        }, (option: string, index?: number) => `${index ?? 0}_${option}`)
      }
      .width('100%')
    }
  }

  // 文本输入
  @Builder
  textEditor() {
    Row({ space: 6 }) {
      TextInput({ text: this.draft, placeholder: this.control.format === 'string' ? '输入内容' : '输入数值' })
        .layoutWeight(1)
        .fontSize(16)
        .maxLength(200)
        .enterKeyType(EnterKeyType.Done)
        .onChange((value: string) => {
          this.draft = value;
          if (this.sceneSelected) {
            this.onSelectionChanged(false);
          }
        })
        .onSubmit(() => { this.commitText(); })
      Button(this.sceneSelected === undefined ? '设置' : '选用')
        .height(44)
        .enabled(this.draft !== this.stringOf(this.lastValue))
        .onClick(() => { this.commitText(); })
    }
    .width('100%')
    .enabled(this.control.writable)
  }

  // 只读读数：语义状态胶囊 / 进度条 / 大数值
  @Builder
  compactReadout() {
    if (this.readoutBadgeTone(this.readoutText()) !== 'none') {
      Row({ space: 6 }) {
        Circle()
          .width(7)
          .height(7)
          .fill(this.badgeDotColor(this.readoutBadgeTone(this.readoutText()) as 'active' | 'warn' | 'off'))
        Text(this.readoutText())
          .fontFamily(this.appFontFamily(this.readoutText()))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.badgeTextColor(this.readoutBadgeTone(this.readoutText()) as 'active' | 'warn' | 'off'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .padding({ left: 11, right: 12, top: 6, bottom: 6 })
      .borderRadius(14)
      .backgroundColor(this.badgeBackgroundColor(this.readoutBadgeTone(this.readoutText()) as 'active' | 'warn' | 'off'))
      .alignItems(VerticalAlign.Center)
    } else if (this.readoutPercentValue() !== undefined) {
      Column({ space: 6 }) {
        Text(this.readoutText())
          .fontFamily(this.appFontFamily(this.readoutText()))
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(MijiaOverviewCardValue)
          .maxLines(1)
        Progress({ value: this.readoutPercentValue() as number, total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(6)
          .color(this.percentProgressColor(this.readoutPercentValue() as number))
          .backgroundColor(this.isDarkMode ? '#293545' : '#E5EDF5')
          .style({ strokeWidth: 6 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    } else {
      Text(this.readoutText())
        .fontFamily(this.appFontFamily(this.readoutText()))
        .fontWeight(this.appFontWeight())
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(MijiaOverviewCardValue)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
  }

  // 整行卡片（场景动作选择页使用）
  @Builder
  wideContent() {
    Row({ space: 8 }) {
      if (this.sceneSelected !== undefined) {
        Checkbox()
          .select(this.sceneSelected === true)
          .enabled(this.hasValue() && (this.control.type !== CapabilityControlType.TEXT ||
            this.draft === this.stringOf(this.lastValue)))
          .selectedColor(HwColor.primary)
          .accessibilityText('选择动作，' + this.control.label)
          .onChange((selected: boolean) => { this.onSelectionChanged(selected); })
      }
      Text(this.control.label)
        .fontFamily(this.appFontFamily(this.control.label))
        .fontWeight(this.appFontWeight())
        .fontSize(16)
        .fontColor(this.wideTextColor())
        .layoutWeight(1)
      if (this.control.type === CapabilityControlType.SLIDER || this.isSteppedControl()) {
        Text(this.isSteppedControl() ? this.steppedText() : this.sliderText())
          .fontSize(this.hasValue() || this.sliderPreview !== undefined ? 16 : 13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.hasValue() || this.sliderPreview !== undefined ? this.wideValueColor() : HwColor.textSecondary)
      } else if (this.control.type === CapabilityControlType.SELECT) {
        this.compactSelect()
      } else if (this.nativeSurface && this.control.type === CapabilityControlType.TOGGLE) {
        this.deviceSwitch()
      } else if (this.nativeSurface && this.control.type === CapabilityControlType.READOUT) {
        this.wideReadout()
      } else if (this.unitText().length > 0 && this.control.type !== CapabilityControlType.READOUT) {
        Text(this.unitText())
          .fontFamily(this.appFontFamily(this.unitText()))
          .fontWeight(this.appFontWeight())
          .fontSize(12)
          .fontColor(this.wideTextColor())
      }
    }
    .width('100%')

    if (!this.nativeSurface && this.control.type === CapabilityControlType.TOGGLE) {
      this.deviceSwitch()
    }

    if (this.control.type === CapabilityControlType.SLIDER) {
      Slider({
        value: this.sliderPreview ?? (this.hasValue() ? this.numberOf(this.value) : this.control.min),
        min: this.control.min,
        max: this.control.max,
        step: this.control.step > 0 ? this.control.step : 1,
        style: SliderStyle.InSet
      })
        .width('100%')
        .height(36)
        .trackThickness(24)
        .trackBorderRadius(12)
        .selectedBorderRadius(12)
        .trackColor(this.sliderTrackColor())
        .selectedColor(this.sliderSelectedColor())
        .blockColor('#FFFFFF')
        .blockSize({ width: 32, height: 32 })
        .blockBorderColor('#1F0A59F7')
        .blockBorderWidth(1)
        .sliderInteractionMode(SliderInteraction.SLIDE_AND_CLICK)
        .enabled(this.control.writable)
        .opacity(this.control.writable ? 1 : 0.45)
        .onChange((value: number, mode: SliderChangeMode) => {
          this.changeSlider(value, mode);
        })
    }

    if (this.control.type === CapabilityControlType.SLIDER && this.control.unit === 'K') {
      Row() {
        Text('暖光').fontSize(12).fontColor(HwColor.textSecondary)
        Blank()
        Text('冷光').fontSize(12).fontColor(HwColor.textSecondary)
      }
      .width('100%')
    }

    if (this.isSteppedControl()) {
      Row({ space: 8 }) {
        IconCircleButton({
          symbol: $r('sys.symbol.minus'),
          buttonSize: 44,
          iconSize: 18,
          buttonEnabled: this.control.writable && this.hasValue() &&
            this.displayValue() > this.controlMin(),
          onAction: () => {
            this.stepSteppedValue(-1);
          }
        })
        Row() {
          Slider({
            value: this.sliderPreview ?? (this.hasValue() ? this.displayValue() : this.controlMin()),
            min: this.controlMin(),
            max: this.controlMax(),
            step: this.controlStep(),
            style: SliderStyle.InSet
          })
            .width('100%')
            .height(36)
            .trackThickness(24)
            .trackBorderRadius(12)
            .selectedBorderRadius(12)
            .trackColor(this.sliderTrackColor())
            .selectedColor(this.sliderSelectedColor())
            .blockColor('#FFFFFF')
            .blockSize({ width: 32, height: 32 })
            .blockBorderColor('#1F0A59F7')
            .blockBorderWidth(1)
            .sliderInteractionMode(SliderInteraction.SLIDE_AND_CLICK)
            .enabled(this.control.writable)
            .opacity(this.control.writable ? 1 : 0.45)
            .onChange((value: number, mode: SliderChangeMode) => {
              this.changeSlider(value, mode);
            })
        }
        .layoutWeight(1)
        IconCircleButton({
          symbol: $r('sys.symbol.plus'),
          buttonSize: 44,
          iconSize: 18,
          buttonEnabled: this.control.writable && this.hasValue() &&
            this.displayValue() < this.controlMax(),
          onAction: () => {
            this.stepSteppedValue(1);
          }
        })
      }
      .width('100%')
    }

    if (this.control.type === CapabilityControlType.TEXT) {
      this.textEditor()
    }

    if (!this.nativeSurface && this.control.type === CapabilityControlType.READOUT) {
      this.wideReadout()
    }
  }

  @Builder
  wideReadout() {
    if (this.readoutBadgeTone(this.readoutText()) !== 'none') {
      Row({ space: 6 }) {
        Circle()
          .width(7)
          .height(7)
          .fill(this.badgeDotColor(this.readoutBadgeTone(this.readoutText()) as 'active' | 'warn' | 'off'))
        Text(this.readoutText())
          .fontFamily(this.appFontFamily(this.readoutText()))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.badgeTextColor(this.readoutBadgeTone(this.readoutText()) as 'active' | 'warn' | 'off'))
          .maxLines(1)
      }
      .padding({ left: 10, right: 11, top: 5, bottom: 5 })
      .borderRadius(14)
      .backgroundColor(this.badgeBackgroundColor(this.readoutBadgeTone(this.readoutText()) as 'active' | 'warn' | 'off'))
      .alignItems(VerticalAlign.Center)
    } else if (this.readoutPercentValue() !== undefined) {
      Row({ space: 8 }) {
        Progress({ value: this.readoutPercentValue() as number, total: 100, type: ProgressType.Linear })
          .width(64)
          .height(6)
          .color(this.percentProgressColor(this.readoutPercentValue() as number))
          .backgroundColor(this.isDarkMode ? '#293545' : '#E5EDF5')
          .style({ strokeWidth: 6 })
        Text(this.readoutText())
          .fontFamily(this.appFontFamily(this.readoutText()))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(HwColor.textPrimary)
      }
      .alignItems(VerticalAlign.Center)
    } else {
      Text(this.readoutText())
        .fontFamily(this.appFontFamily(this.readoutText()))
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.nativeSurface ? HwColor.textSecondary : this.wideTextColor())
        .constraintSize({ maxWidth: '52%' })
        .textAlign(TextAlign.End)
        .wordBreak(WordBreak.BREAK_ALL)
    }
  }
}
