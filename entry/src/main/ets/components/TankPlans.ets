import { TankMode } from './CapabilityRenderer';
import { TankPlanWarning, TankTimerKind, endMinutes, TankPlan, clockText, startMinutes, tankPlanConflict, planTime, samePlan } from '../cloud/TankTimer';
import { xiaomiDataService } from '../services/XiaomiDataService';
import { HwColor } from '../utils/DesignTokens';
import { tankDays } from '../utils/TankDisplay';

@Component
export struct TankPlans {
  @Prop did: string;
  @Prop kind: TankTimerKind = TankTimerKind.Feed;
  @Prop modes: TankMode[] = [];
  @State plans: TankPlan[] = [];
  @State readOnly: string[] = [];
  @State busy: boolean = false;
  @State error: string = '';
  @State editing: boolean = false;
  @State draft: TankPlan = { id: 0, hour: 8, minute: 0, days: 0, amount: 1, enabled: true };
  private original: TankPlan | null = null;
  onPlansChanged?: (plans: TankPlan[]) => void;

  aboutToAppear(): void {
    this.refresh();
  }

  private async refresh(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      const result = await xiaomiDataService.getTankPlans(this.did, this.kind);
      this.plans = result.plans;
      this.readOnly = result.readOnly;
      this.onPlansChanged?.(result.plans);
      this.error = '';
    } catch (e) {
      this.error = '未能读取米家计划，请刷新重试';
    } finally {
      this.busy = false;
    }
  }

  private edit(plan: TankPlan | null): void {
    this.original = plan;
    if (plan) {
      this.draft = { id: plan.id, hour: plan.hour, minute: plan.minute, days: plan.days,
        pump: plan.pump, light: plan.light, amount: plan.amount, enabled: plan.enabled };
    } else if (this.kind === TankTimerKind.Pump) {
      this.draft = { id: 0, hour: 8, minute: 0, days: 0, enabled: false, pump: { off: 1200, level: 0 } };
    } else if (this.kind === TankTimerKind.Light) {
      this.draft = { id: 0, hour: 8, minute: 0, days: 0, enabled: true,
        light: { off: 1200, mode: this.modes[0]?.id ?? 3, brightness: 60 } };
    } else {
      this.draft = { id: 0, hour: 8, minute: 0, days: 0, amount: 1, enabled: true };
    }
    this.editing = true;
  }

  private titleText(): string {
    if (this.kind === TankTimerKind.Pump) return '水泵定时';
    return this.kind === TankTimerKind.Light ? '灯光定时' : '定时喂食';
  }

  private details(plan: TankPlan): string {
    if (plan.pump) return ['一挡', '二挡', '三挡'][plan.pump.level];
    if (!plan.light) return plan.amount + ' 份';
    const name = this.modes.find((m: TankMode) => m.id === plan.light?.mode)?.name ?? '模式 ' + plan.light.mode;
    return name + ' · ' + plan.light.brightness + '%';
  }

  private pickTime(off: boolean = false): void {
    const date = new Date();
    const minutes = off ? endMinutes(this.draft)! : startMinutes(this.draft);
    date.setHours(Math.floor(minutes / 60), minutes % 60, 0);
    this.getUIContext().showTimePickerDialog({
      selected: date, useMilitaryTime: true,
      onAccept: (result: TimePickerResult) => {
        if (result.hour !== undefined && result.minute !== undefined) {
          if (off && this.draft.pump) {
            this.draft.pump = { off: result.hour * 60 + result.minute, level: this.draft.pump.level };
            return;
          }
          if (off && this.draft.light) {
            const light = this.draft.light;
            this.draft.light = { off: result.hour * 60 + result.minute, mode: light.mode, brightness: light.brightness };
            return;
          }
          this.draft.hour = result.hour;
          this.draft.minute = result.minute;
        }
      }
    });
  }

  private async save(old: TankPlan | null, next: TankPlan | null, acknowledged: string = ''): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      const result = await xiaomiDataService.updateTankPlan(this.did, old, next, acknowledged);
      this.plans = result.plans;
      this.readOnly = result.readOnly;
      this.onPlansChanged?.(result.plans);
      this.editing = false;
      this.getUIContext().getPromptAction().showToast({ message: next ? '已同步到米家' : '已从米家删除' });
    } catch (e) {
      if (e instanceof TankPlanWarning) {
        const warning = e.message;
        this.getUIContext().showAlertDialog({
          title: '请核对定时冲突',
          message: warning,
          primaryButton: { value: '取消', action: () => {} },
          secondaryButton: { value: '仍然保存', action: () => { this.save(old, next, warning); } }
        });
        return;
      }
      this.editing = false;
      const reason = (e as Error).message;
      this.error = reason === 'changed' || reason === 'conflict' ? '计划已变化或时间冲突，请刷新核对' :
        '未能确认结果，请先刷新米家计划，避免重复操作';
    } finally {
      this.busy = false;
    }
  }

  private confirm(old: TankPlan | null, next: TankPlan | null): void {
    if (next?.enabled && tankPlanConflict(this.plans, next)) {
      this.getUIContext().getPromptAction().showToast({ message: this.kind !== TankTimerKind.Feed ? '与已有计划的时段重叠，请调整时间' : '所选日期已有同一时间的计划，请换个时间或修改原计划' });
      return;
    }
    const plan = (next ?? old) as TankPlan;
    const action = !next ? '删除' : !old ? '添加' : next.enabled !== old.enabled ? (next.enabled ? '启用' : '停用') : '保存';
    let note = '计划将保存在米家，停用期间不会执行。';
    if (!next) note = '米家云端的这条计划也会删除。';
    else if (next.enabled && next.pump) note = '到结束时间会关闭水泵，过滤将停止。请确认下次开泵时间。';
    else if (next.enabled) note = next.light ? '米家将按此计划开关灯。' : '米家将按此计划自动喂食。';
    if (old?.pump && old.enabled && !next?.enabled) note += '当前水泵状态不会改变。';
    this.getUIContext().showAlertDialog({
      title: action + this.titleText() + '？',
      message: tankDays(plan.days) + ' ' + planTime(plan) + ' · ' + this.details(plan) + '\n' + note,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: action, action: () => { this.save(old, next); } }
    });
  }

  @Builder
  planRow(plan: TankPlan) {
    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Text(planTime(plan))
          .fontSize(this.kind === TankTimerKind.Feed ? 21 : 16).fontWeight(FontWeight.Medium)
          .fontColor(plan.enabled ? HwColor.textPrimary : HwColor.textSecondary)
        Text(tankDays(plan.days) + ' · ' + this.details(plan))
          .fontSize(14).fontColor(HwColor.textSecondary)
      }
      .alignItems(HorizontalAlign.Start).layoutWeight(1)
      Button('编辑').fontSize(14).height(40).backgroundColor(Color.Transparent).fontColor(HwColor.accentText)
        .onClick(() => { this.edit(plan); })
      Button(plan.enabled ? '已启用' : '已停用')
        .height(40).fontSize(14).backgroundColor(plan.enabled ? HwColor.accentFill : '#14808080')
        .fontColor(plan.enabled ? HwColor.accentText : HwColor.textSecondary)
        .accessibilityText((plan.enabled ? '停用' : '启用') + planTime(plan) + this.titleText())
        .onClick(() => {
          this.confirm(plan, { id: plan.id, hour: plan.hour, minute: plan.minute, days: plan.days,
            amount: plan.amount, pump: plan.pump, light: plan.light, enabled: !plan.enabled });
        })
    }
    .width('100%').padding({ top: 4, bottom: 4 })
  }

  @Builder
  editor() {
    Column({ space: 12 }) {
      Row() {
        Text(this.kind === TankTimerKind.Pump ? '开泵时间' : this.kind === TankTimerKind.Light ? '开灯时间' : '喂食时间').fontSize(14).fontColor(HwColor.textPrimary)
        Blank()
        Button(clockText(startMinutes(this.draft))).fontSize(18).height(40).backgroundColor(HwColor.accentFill)
          .fontColor(HwColor.accentText).onClick(() => { this.pickTime(); })
      }.width('100%')
      if (this.draft.light || this.draft.pump) {
        Row() {
          Text(this.draft.pump ? '停泵时间' : '关灯时间').fontSize(14).fontColor(HwColor.textPrimary)
          Blank()
          Button((endMinutes(this.draft)! < startMinutes(this.draft) ? '次日 ' : '') + clockText(endMinutes(this.draft)!))
            .fontSize(18).height(40).backgroundColor(HwColor.accentFill)
            .fontColor(HwColor.accentText).onClick(() => { this.pickTime(true); })
        }.width('100%')
        if (endMinutes(this.draft)! === startMinutes(this.draft)) {
          Text('开始和结束时间不能相同').fontSize(14).fontColor(HwColor.textSecondary)
        }
      }
      Row() {
        Text('重复 · ' + tankDays(this.draft.days)).fontSize(14).fontColor(HwColor.textPrimary)
        Blank()
        Button('每天').fontSize(14).height(40).fontColor(HwColor.accentText).backgroundColor(Color.Transparent)
          .onClick(() => { this.draft.days = 127; })
      }.width('100%')
      Row({ space: 3 }) {
        ForEach(['一', '二', '三', '四', '五', '六', '日'], (day: string, i: number) => {
          Button(day).layoutWeight(1).height(40).fontSize(14).padding(0)
            .backgroundColor((this.draft.days & (1 << i)) ? HwColor.solid : '#14808080')
            .fontColor((this.draft.days & (1 << i)) ? Color.White : HwColor.textPrimary)
            .accessibilityText('星期' + day + ((this.draft.days & (1 << i)) ? '已选' : '未选'))
            .onClick(() => { this.draft.days ^= 1 << i; })
        }, (day: string) => day)
      }.width('100%')
      if (this.draft.pump) {
        Row({ space: 8 }) {
          Text('开泵挡位').fontSize(14).fontColor(HwColor.textPrimary)
          ForEach(['一挡', '二挡', '三挡'], (label: string, i: number) => {
            Button(label).height(40).layoutWeight(1).fontSize(14).padding(0)
              .backgroundColor(this.draft.pump?.level === i ? HwColor.solid : '#14808080')
              .fontColor(this.draft.pump?.level === i ? Color.White : HwColor.textPrimary)
              .onClick(() => { this.draft.pump = { off: this.draft.pump!.off, level: i }; })
          }, (label: string) => label)
        }.width('100%')
        Text('到点会关泵，过滤随之停止。请检查下次开泵时间，避免与勿扰或喂食暂停冲突。')
          .fontSize(14).fontColor(HwColor.textSecondary).width('100%')
      } else if (this.draft.light) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.modes, (mode: TankMode) => {
            Button(mode.name).height(40).fontSize(14).margin({ right: 5, bottom: 6 })
              .backgroundColor(this.draft.light?.mode === mode.id ? HwColor.solid : '#14808080')
              .fontColor(this.draft.light?.mode === mode.id ? Color.White : HwColor.textPrimary)
              .onClick(() => {
                const light = this.draft.light!;
                this.draft.light = { off: light.off, mode: mode.id, brightness: light.brightness };
              })
          }, (m: TankMode) => m.id + '_' + m.name)
        }.width('100%')
        Row() {
          Text('亮度 ' + this.draft.light.brightness + '%').fontSize(14).fontColor(HwColor.textPrimary)
          Slider({ value: this.draft.light.brightness, min: 1, max: 100, step: 1 })
            .layoutWeight(1).selectedColor(HwColor.primary).accessibilityText('定时开灯亮度')
            .onChange((v: number) => {
              const light = this.draft.light!;
              this.draft.light = { off: light.off, mode: light.mode, brightness: Math.round(v) };
            })
        }.width('100%')
      } else {
        Row({ space: 8 }) {
          Text('每次').fontSize(14).fontColor(HwColor.textPrimary)
          ForEach([1, 2, 3], (n: number) => {
            Button(n + ' 份').height(40).layoutWeight(1).fontSize(14).padding(0)
              .backgroundColor(this.draft.amount === n ? HwColor.solid : '#14808080')
              .fontColor(this.draft.amount === n ? Color.White : HwColor.textPrimary)
              .onClick(() => { this.draft.amount = n; })
          }, (n: number) => String(n))
        }.width('100%')
      }
      Row() {
        Text('启用计划').fontSize(14).fontColor(HwColor.textPrimary).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.draft.enabled })
          .selectedColor(HwColor.primary).onChange((on: boolean) => { this.draft.enabled = on; })
      }.width('100%')
      Row({ space: 8 }) {
        if (this.draft.id) {
          Button('删除').height(42).fontSize(14).fontColor('#D94848').backgroundColor(Color.Transparent)
            .onClick(() => { this.confirm(this.original, null); })
        }
        Button('取消').height(42).layoutWeight(1).fontSize(14).fontColor(HwColor.textPrimary).backgroundColor('#14808080')
          .onClick(() => { this.editing = false; })
        Button(this.draft.id ? '保存' : (this.draft.enabled ? '添加并启用' : '添加')).height(42).layoutWeight(1.5).fontSize(14)
          .backgroundColor(HwColor.solid).fontColor(Color.White)
          .enabled(this.draft.days > 0 && endMinutes(this.draft) !== startMinutes(this.draft) && (!this.original || !samePlan(this.original, this.draft)))
          .onClick(() => { this.confirm(this.original, this.draft); })
      }.width('100%')
    }.width('100%')
  }

  build() {
    Column({ space: 8 }) {
      Divider().color('#20808080')
      Row() {
        Text((this.editing ? (this.draft.id ? '编辑' : '添加') : '') + this.titleText())
          .fontSize(16).fontWeight(FontWeight.Medium).fontColor(HwColor.textPrimary).layoutWeight(1)
        if (!this.editing && !this.busy) {
          Button('刷新').fontSize(14).height(40).fontColor(HwColor.textSecondary).backgroundColor(Color.Transparent)
            .onClick(() => { this.refresh(); })
          if (!this.error) {
            Button('＋ 添加').fontSize(14).height(40).fontColor(HwColor.accentText).backgroundColor(HwColor.accentFill)
              .onClick(() => { this.edit(null); })
          }
        }
      }.width('100%')
      if (this.busy || this.error) {
        Text(this.busy ? '正在同步米家计划…' : this.error).fontSize(14).fontColor(HwColor.textSecondary)
      } else if (this.editing) {
        this.editor()
      } else if (!this.plans.length && !this.readOnly.length) {
        Text(this.kind === TankTimerKind.Pump ? '暂无水泵定时。添加后可设置开泵挡位和停泵时间。' : '暂无' + this.titleText() + '计划').fontSize(14).fontColor(HwColor.textSecondary)
      } else {
        ForEach(this.plans, (plan: TankPlan) => {
          this.planRow(plan)
        }, (plan: TankPlan) => JSON.stringify(plan))
        if (this.readOnly.length) {
          Text('仅查看 · ' + this.readOnly.join('、') + '（共 ' + this.readOnly.length + ' 条）请在米家中管理')
            .fontSize(14).fontColor(HwColor.textSecondary).width('100%')
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
