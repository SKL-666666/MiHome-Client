import { validTankPeriod } from '../utils/TankDisplay';
import { MijiaApiClient } from './MijiaApiClient';

export enum TankTimerKind {
  Feed = 'feeder-timers',
  Light = 'light-timers',
  Pump = 'zhiju-pump-timers'
}

interface PumpSettings {
  off: number;
  level: number;
}

export interface LightSettings {
  off: number;
  mode: number;
  brightness: number;
}

export interface TankPlan {
  id: number;
  hour: number;
  minute: number;
  days: number;
  amount?: number;
  light?: LightSettings;
  pump?: PumpSettings;
  enabled: boolean;
}

export function clockText(minutes: number): string {
  return String(Math.floor(minutes / 60)).padStart(2, '0') + ':' + String(minutes % 60).padStart(2, '0');
}

export function startMinutes(p: TankPlan): number {
  return p.hour * 60 + p.minute;
}

function kindOf(plan: TankPlan): TankTimerKind {
  if (plan.pump) return TankTimerKind.Pump;
  return plan.light ? TankTimerKind.Light : TankTimerKind.Feed;
}

export function endMinutes(plan: TankPlan): number | undefined {
  return plan.pump?.off ?? plan.light?.off;
}

export function planTime(p: TankPlan): string {
  const start = startMinutes(p);
  const off = endMinutes(p);
  return clockText(start) + (off !== undefined ? (off < start ? '–次日 ' : '–') + clockText(off) : '');
}

function between(n: number, min: number, max: number): boolean {
  return Number.isInteger(n) && n >= min && n <= max;
}

function valid(p: TankPlan): boolean {
  if (!Number.isSafeInteger(p.id) || p.id < 0 || !between(p.hour, 0, 23) || !between(p.minute, 0, 59) ||
    !between(p.days, 1, 127) || typeof p.enabled !== 'boolean') return false;
  if (!p.light && !p.pump) return between(p.amount ?? 0, 1, 3);
  const off = endMinutes(p);
  if (p.amount !== undefined || off === undefined || !between(off, 0, 1439) || off === startMinutes(p)) return false;
  if (p.pump) return !p.light && between(p.pump.level, 0, 2);
  return !!p.light && between(p.light.mode, 0, 8) && between(p.light.brightness, 1, 100);
}

function cron(minutes: number, mask: number): string {
  const days: number[] = [];
  for (let i = 0; i < 7; i++) {
    if (mask & (1 << i)) days.push((i + 1) % 7);
  }
  return minutes % 60 + ' ' + Math.floor(minutes / 60) + ' * * ' + days.join(',');
}

function offDays(days: number, start: number, off: number): number {
  return off < start ? ((days << 1) & 127) | (days >> 6) : days;
}

function prop(did: string, siid: number, piid: number, value: Object): Record<string, Object> {
  return { 'did': did, 'siid': siid, 'piid': piid, 'value': value };
}

export function timerRequest(did: string, plan: TankPlan): Record<string, Object> {
  if (!did || !valid(plan)) throw new Error('invalid plan');
  const start = startMinutes(plan);
  const time = cron(start, plan.days);
  const light = plan.light;
  const pump = plan.pump;
  const off = endMinutes(plan);
  const method = off !== undefined ? 'set_properties' : 'action';
  const empty: Record<string, Object> = {};
  const setting: Record<string, Object> = {
    'enable_timer': plan.enabled ? '1' : '0', 'timer_type': '0',
    'enable_timer_on': '1', 'on_filter': '', 'on_method': method, 'on_time': time,
    'enable_timer_off': off !== undefined ? '1' : '0', 'off_filter': '', 'off_method': method,
    'off_param': pump ? [prop(did, 2, 2, false)] : light ? [prop(did, 15, 1, false)] : empty,
    'off_time': off !== undefined ? cron(off, offDays(plan.days, start, off)) : time
  };
  if (pump) {
    setting['on_param'] = [prop(did, 2, 2, true), prop(did, 2, 3, pump.level)];
  } else if (light) {
    setting['on_param'] = [prop(did, 15, 1, true), prop(did, 15, 2, light.mode), prop(did, 15, 3, light.brightness)];
  } else {
    const input: Record<string, Object> = { 'did': did, 'siid': 2, 'piid': 5, 'value': plan.amount! };
    const action: Record<string, Object> = { 'did': did, 'siid': 2, 'aiid': 1, 'in': [input] };
    setting['on_param'] = action;
  }
  const data: Record<string, Object> = {
    'did': did, 'st_id': 8, 'identify': kindOf(plan), 'authed': [did],
    'name': pump ? '水泵定时' : light ? '灯光定时' : '喂食定时', 'setting': setting
  };
  if (plan.id) data['us_id'] = String(plan.id);
  return data;
}

interface WeeklyTime {
  minutes: number;
  days: number;
}

function parseTime(value: Object): WeeklyTime {
  const match = /^(\d{1,2}) (\d{1,2}) \* \* (\*|[0-6](?:,[0-6])*)$/.exec(String(value));
  if (!match || Number(match[1]) > 59 || Number(match[2]) > 23) throw new Error('unsupported timer');
  let days = 0;
  for (const day of match[3].split(',')) {
    days |= day === '*' ? 127 : 1 << ((Number(day) + 6) % 7);
  }
  return { minutes: Number(match[2]) * 60 + Number(match[1]), days: days };
}

function parseInterval(did: string, s: Record<string, Object>, start: WeeklyTime, plan: TankPlan, pump: boolean): void {
  const siid = pump ? 2 : 15;
  const switchId = pump ? 2 : 1;
  const end = parseTime(s['off_time']);
  const on = s['on_param'] as Record<string, Object>[];
  const off = s['off_param'] as Record<string, Object>[];
  if (s['enable_timer_off'] !== '1' || s['on_method'] !== 'set_properties' || s['off_method'] !== 'set_properties' ||
    end.days !== offDays(start.days, start.minutes, end.minutes) || !Array.isArray(on) || on.length !== (pump ? 2 : 3) ||
    !Array.isArray(off) || off.length !== 1 || off[0]['piid'] !== switchId || off[0]['value'] !== false ||
    !on.concat(off).every((p: Record<string, Object>) => p['did'] === did && p['siid'] === siid) ||
    !on.some((p: Record<string, Object>) => p['piid'] === switchId && p['value'] === true)) {
    throw new Error('unsupported timer');
  }
  const value = on.find((p: Record<string, Object>) => p['piid'] === 3)?.['value'] as number;
  if (pump) {
    plan.pump = { off: end.minutes, level: value };
  } else {
    const mode = on.find((p: Record<string, Object>) => p['piid'] === 2)?.['value'] as number;
    plan.light = { off: end.minutes, mode: mode, brightness: value };
  }
}

export interface TankPlanList {
  plans: TankPlan[];
  readOnly: string[];
}

function parsePlan(did: string, row: Record<string, Object>, kind: TankTimerKind): TankPlan {
  const s = row['setting'] as Record<string, Object>;
  if (row['st_id'] !== 8 || JSON.stringify(row['authed']) !== JSON.stringify([did]) ||
    s['timer_type'] !== '0' || s['on_filter'] || s['off_filter'] ||
    s['enable_timer_on'] !== '1' || (s['enable_timer'] !== '0' && s['enable_timer'] !== '1')) {
    throw new Error('unsupported timer');
  }
  const start = parseTime(s['on_time']);
  const plan: TankPlan = {
    id: row['us_id'] as number, hour: Math.floor(start.minutes / 60), minute: start.minutes % 60,
    days: start.days, enabled: s['enable_timer'] === '1'
  };
  if (kind !== TankTimerKind.Feed) {
    parseInterval(did, s, start, plan, kind === TankTimerKind.Pump);
  } else {
    const action = s['on_param'] as Record<string, Object>;
    const args = action['in'] as Record<string, Object>[];
    if (s['enable_timer_off'] !== '0' || s['on_method'] !== 'action' || action['did'] !== did ||
      action['siid'] !== 2 || action['aiid'] !== 1 || !Array.isArray(args) || args.length !== 1 ||
      args[0]['did'] !== did || args[0]['siid'] !== 2 || args[0]['piid'] !== 5) throw new Error('unsupported timer');
    plan.amount = args[0]['value'] as number;
  }
  if (!valid(plan) || !plan.id) throw new Error('unsupported timer');
  return plan;
}

export function readTankPlans(did: string, rows: Record<string, Object>, kind: TankTimerKind = TankTimerKind.Feed): TankPlanList {
  if (!rows || typeof rows !== 'object') throw new Error('invalid timer response');
  const plans: TankPlan[] = [];
  const readOnly: string[] = [];
  for (const k of Object.keys(rows)) {
    const row = rows[k] as Record<string, Object>;
    if (!row || row['identify'] !== kind) continue;
    try {
      plans.push(parsePlan(did, row, kind));
    } catch {
      const name = typeof row['name'] === 'string' ? String(row['name']).trim() : '';
      readOnly.push(name || '特殊计划');
    }
  }
  plans.sort((a: TankPlan, b: TankPlan) => startMinutes(a) - startMinutes(b));
  return { plans: plans, readOnly: readOnly };
}

export function samePlan(a: TankPlan, b: TankPlan): boolean {
  return a.hour === b.hour && a.minute === b.minute && a.days === b.days && a.amount === b.amount &&
    a.enabled === b.enabled && endMinutes(a) === endMinutes(b) && a.pump?.level === b.pump?.level && a.light?.mode === b.light?.mode &&
    a.light?.brightness === b.light?.brightness;
}

function duration(p: TankPlan): number {
  const off = endMinutes(p);
  return off !== undefined ? (off - startMinutes(p) + 1440) % 1440 : 0;
}

// 同时检查相邻日，包含周日跨到周一，以及两个动作落在同一分钟的情况。
function overlaps(p: TankPlan, days: number, start: number, length: number): boolean {
  for (let day = 0; day < 7; day++) {
    if (!(p.days & (1 << day))) continue;
    for (let offset = -1; offset <= 1; offset++) {
      if (!(days & (1 << ((day + offset + 7) % 7)))) continue;
      const delta = offset * 1440 + start - startMinutes(p);
      if (delta <= duration(p) && delta >= -length) return true;
    }
  }
  return false;
}

export function tankPlanConflict(plans: TankPlan[], next: TankPlan): boolean {
  return plans.some((p: TankPlan) => p.id !== next.id && p.enabled && kindOf(p) === kindOf(next) &&
    overlaps(p, next.days, startMinutes(next), duration(next)));
}

export function pumpWarnings(pumps: TankPlan[], feeds: TankPlan[], values: Record<string, Object>): string[] {
  const warnings: string[] = [];
  const active = pumps.filter((p: TankPlan) => p.enabled && p.pump !== undefined);
  if (!active.length) return warnings;
  const dnd = values['7.1'];
  if (dnd === true || dnd === 1) {
    const period = String(values['7.2']);
    const days = values['8.3'] as number;
    if (validTankPeriod(period) && between(days, 1, 127)) {
      const times = period.split('-').map((t: string) => Number(t.slice(0, 2)) * 60 + Number(t.slice(3, 5)));
      const length = (times[1] - times[0] + 1440) % 1440 || 1440;
      if (active.some((p: TankPlan) => overlaps(p, days, times[0], length))) {
        warnings.push('与勿扰时段 ' + clockText(times[0]) + '–' + clockText(times[1]) + ' 重叠，水泵开关或挡位可能被覆盖。');
      }
    } else {
      warnings.push('未能核对勿扰时段。');
    }
  } else if (dnd !== false && dnd !== 0) {
    warnings.push('未能核对勿扰开关。');
  }
  const pause = values['6.3'];
  const minutes = values['6.11'] as number;
  if (feeds.some((f: TankPlan) => f.enabled) && pause !== false && pause !== 0) {
    if ((pause !== true && pause !== 1) || !between(minutes, 1, 30)) {
      warnings.push('未能核对喂食暂停设置。');
    } else {
      for (const feed of feeds) {
        if (feed.enabled && active.some((p: TankPlan) => overlaps(p, feed.days, startMinutes(feed), minutes))) {
          warnings.push(planTime(feed) + ' 喂食后暂停 ' + minutes + ' 分钟，与水泵定时重叠。');
        }
      }
    }
  }
  return warnings;
}

async function timerRows(client: MijiaApiClient, did: string): Promise<Record<string, Object>> {
  const data: Record<string, Object> = { 'did': did, 'st_id': 8 };
  return client.request('/scene/list', data);
}

export async function listTankPlans(client: MijiaApiClient, did: string, kind: TankTimerKind): Promise<TankPlanList> {
  return readTankPlans(did, await timerRows(client, did), kind);
}

async function checkPlanWarnings(client: MijiaApiClient, did: string, rows: Record<string, Object>,
  next: TankPlan, before: TankPlanList): Promise<string> {
  const warnings: string[] = [];
  if (before.readOnly.length) warnings.push('有只读计划，无法完全排除重复执行。');
  if (next.light) return warnings.join('\n');
  const other = readTankPlans(did, rows, next.pump ? TankTimerKind.Feed : TankTimerKind.Pump);
  if (other.readOnly.length) warnings.push('有特殊计划无法核对水泵联动。');
  const pumps = next.pump ? [next] : other.plans;
  if (!pumps.some((p: TankPlan) => p.enabled)) return warnings.join('\n');
  const values: Record<string, Object> = {};
  const params: Record<string, Object>[] = [];
  for (const key of ['7.1', '7.2', '8.3', '6.3', '6.11']) {
    const ids = key.split('.');
    params.push({ 'did': did, 'siid': Number(ids[0]), 'piid': Number(ids[1]) });
  }
  try {
    for (const item of await client.getProperties(params)) {
      const row = item as Record<string, Object>;
      if (String(row['did']) === did && Number(row['code'] ?? 0) === 0) {
        values[row['siid'] + '.' + row['piid']] = row['value'];
      }
    }
  } catch {
    return '未能核对水泵联动，请检查勿扰和喂食暂停设置。';
  }
  return warnings.concat(pumpWarnings(pumps, next.pump ? other.plans : [next], values)).join('\n');
}

export class TankPlanWarning extends Error {}

export async function changeTankPlan(client: MijiaApiClient, did: string, previous: TankPlan | null,
  next: TankPlan | null, acknowledged: string = ''): Promise<TankPlanList> {
  const plan = previous ?? next;
  if (!plan) throw new Error('missing plan');
  const kind = kindOf(plan);
  const rows = await timerRows(client, did);
  const before = readTankPlans(did, rows, kind);
  const id = previous?.id ?? 0;
  if (previous && !before.plans.some((p: TankPlan) => p.id === id && samePlan(p, previous))) throw new Error('changed');
  if (next) {
    if (next.id !== id || kindOf(next) !== kind || (next.enabled && tankPlanConflict(before.plans, next))) {
      throw new Error('conflict');
    }
    const data = timerRequest(did, next);
    if (next.enabled) {
      const warning = await checkPlanWarnings(client, did, rows, next, before);
      if (warning && warning !== acknowledged) throw new TankPlanWarning(warning);
    }
    await client.requestResult('/scene/edit', data);
  } else {
    if (!id) throw new Error('missing id');
    const data: Record<string, Object> = {
      'did': did, 'us_id': String(id), 'st_id': 8, 'identify': kind
    };
    await client.requestResult('/scene/delete', data);
  }
  const updated = await timerRows(client, did);
  const after = readTankPlans(did, updated, kind);
  if (next) {
    const confirmed = after.plans.some((p: TankPlan) => samePlan(p, next) &&
      (id ? p.id === id : !before.plans.some((old: TankPlan) => old.id === p.id)));
    if (!confirmed) throw new Error('unconfirmed');
  } else if (Object.values(updated).some((row: Object) => Number((row as Record<string, Object>)?.['us_id']) === id)) {
    throw new Error('unconfirmed');
  }
  return after;
}
