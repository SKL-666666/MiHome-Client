// SPDX-License-Identifier: GPL-3.0-or-later

// 不同系统版本可能直接传参，也可能把卡片参数包装在 params 中。
export function widgetParams(params: Record<string, Object>): Record<string, Object> {
  const nested = params['params'];
  if (params['deviceDid'] || params['openTab'] !== undefined || !nested) return params;
  const value = typeof nested === 'string' ? JSON.parse(nested) as Object : nested;
  return value && typeof value === 'object' ? value as Record<string, Object> : params;
}

export function widgetTab(params: Record<string, Object>): number {
  if (params['message'] === 'open_home') return 0;
  if (params['message'] === 'open_smart') return 1;
  const tab = params['openTab'];
  return typeof tab === 'number' && Number.isInteger(tab) && tab >= 0 && tab <= 3 ? tab : -1;
}
