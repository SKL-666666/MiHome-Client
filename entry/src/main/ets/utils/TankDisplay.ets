// hfjh.fishbowl.m100 的 12.1 和 12.3 采用相同的低位优先告警表。
export const tankWarnings: string[] = [
  '水草灯使用时间过长', '水泵故障', '水位过低', '水泵堵转', '水泵未连接',
  '今日喂食过多', '水温异常', '物理滤材已过期', '生化滤材已过期', '水泵过滤棉需要清洗'
];

export function tankMask(value: Object | undefined, max: number): number {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0 && value <= max ? value : 0;
}

export function tankWarningBits(status: Object | undefined, muted: Object | undefined): number[] {
  const active = tankMask(status, 0xffffffff) & ~tankMask(muted, 0x7fffffff);
  return tankWarnings.map((name: string, i: number) => i).filter((i: number) => (active & (1 << i)) !== 0);
}

export function tankHours(hours: number): string {
  const days = Math.floor(hours / 24);
  return (days ? days + '天' : '') + (hours % 24 || !days ? hours % 24 + '小时' : '');
}

export function tankFilterText(life: Object | undefined, hours: Object | undefined, expired: boolean): string {
  if (expired) return '已过期';
  const parts: string[] = [];
  if (typeof life === 'number' && life >= 0 && life <= 100) parts.push(life + '%');
  if (typeof hours === 'number' && hours >= 0 && hours < 65535) parts.push(tankHours(hours));
  return parts.length ? '剩余 ' + parts.join(' · ') : '暂未读取';
}

export function tankReading(key: string, value: Object | undefined): string {
  if (key === '5.3' && typeof value === 'string') {
    const match = /pumpCurrent:\s*(\d+(?:\.\d+)?)\s*(?:,|$)/.exec(value);
    return match ? match[1] : '暂未读取';
  }
  if (typeof value !== 'number') return '暂未读取';
  if (key === '5.4') return tankHours(value);
  if (key === '4.4') return value < 60 ? value + '分钟' : Math.floor(value / 60) + '小时' +
    (value % 60 ? value % 60 + '分钟' : '');
  if (key === '17.1' && value > 0 && value < 0xffffffff) {
    const date = new Date(value * 1000);
    return date.getFullYear() + '/' + (date.getMonth() + 1) + '/' + date.getDate() + ' ' +
      String(date.getHours()).padStart(2, '0') + ':' + String(date.getMinutes()).padStart(2, '0');
  }
  return '暂未读取';
}

export function validTankPeriod(value: string): boolean {
  return /^([01]\d|2[0-3]):[0-5]\d:[0-5]\d-([01]\d|2[0-3]):[0-5]\d:[0-5]\d$/.test(value);
}

export const tankSectionNames: Record<string, string> = {
  '2': '水泵', '4': '灯光设置', '5': '水泵运行信息', '6': '喂食与保护', '7': '勿扰时间',
  '8': '勿扰期间的设备设置', '15': '流光设置', '9': '水温提醒', '13': '声音', '16': '童锁', '17': '设备信息'
};

export const tankLabels: Record<string, string> = {
  '4.2': '灯光编辑模式', '4.4': '今日水草灯时长', '4.5': '预览颜色', '4.6': '预览亮度', '4.7': '开盖熄灯',
  '5.3': '水泵电流读数', '5.4': '本周期运行时长', '6.2': '今日已喂食', '6.3': '喂食时暂停水泵',
  '6.10': '水泵暂停状态', '6.11': '暂停时长', '7.1': '勿扰模式', '7.2': '勿扰时段', '8.3': '重复日期',
  '8.4': '勿扰期间开启灯光', '8.5': '灯光模式', '8.6': '亮度', '8.7': '流光速度', '8.8': '勿扰期间开启水泵', '8.9': '水泵挡位',
  '8.10': '当前勿扰状态', '9.3': '水温异常提醒', '9.4': '温度下限', '9.5': '温度上限',
  '14.1': '机身指示灯', '14.2': '指示灯亮度', '16.1': '童锁', '17.1': '配网时间'
};

export function tankColorChannel(rgb: number, channel: number, value: number): number {
  const shift = (2 - channel) * 8;
  return (rgb & ~(255 << shift)) | (value << shift);
}

export function tankDays(value: Object | undefined): string {
  if (value !== tankMask(value, 127)) return '暂未读取';
  if (value === 127) return '每天';
  if (value === 0) return '未选择日期';
  const days = ['一', '二', '三', '四', '五', '六', '日'];
  return '周' + days.filter((day: string, i: number) => (Number(value) & (1 << i)) !== 0).join('、');
}

export function tankRangeValid(key: string, next: number, other: Object | undefined): boolean {
  return typeof other === 'number' && next >= 0 && next <= 40 && Number.isInteger(next) &&
    (key === '9.4' ? next < other : next > other);
}

/**
 * 计算水温提醒上下限的安全写入顺序，避免将 [20, 26] 移至 [27, 30] 或 [15, 19] 时
 * 因单项先写导致设备端短暂出现 下限 >= 上限 而拒绝。
 */
export function tankTempSaveOrder(
  nextMin: number,
  nextMax: number,
  curMin: Object | undefined,
  curMax: Object | undefined
): string[] {
  if (!Number.isInteger(nextMin) || !Number.isInteger(nextMax) ||
    nextMin < 0 || nextMax > 40 || nextMin >= nextMax) {
    return [];
  }
  const minChanged = curMin !== nextMin;
  const maxChanged = curMax !== nextMax;
  if (!minChanged && !maxChanged) {
    return [];
  }
  if (minChanged && !maxChanged) {
    return ['9.4'];
  }
  if (!minChanged && maxChanged) {
    return ['9.5'];
  }
  // 整体上移时先抬高上限；其余情况先压低下限
  if (typeof curMax === 'number' && nextMin >= curMax) {
    return ['9.5', '9.4'];
  }
  return ['9.4', '9.5'];
}
