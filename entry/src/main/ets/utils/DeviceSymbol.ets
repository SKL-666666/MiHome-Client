// 代码上游：https://github.com/VitoCoooper/Zhiju-Harmony
// SPDX-License-Identifier: GPL-3.0-or-later
export function deviceSymbol(model: string, name: string): Resource {
  const text = `${model} ${name}`.toLowerCase();
  if (text.includes('fishbowl') || text.includes('fish-tank') || text.includes('鱼缸')) {
    return $r('app.media.ic_dev_fishbowl');
  }
  if (text.includes('aircondition') || text.includes('acpartner') || text.includes('kt') || text.includes('空调')) {
    return $r('app.media.ic_dev_ac');
  }
  if (text.includes('light') || text.includes('bulb') || text.includes('lamp') || text.includes('灯')) {
    return $r('app.media.ic_dev_light');
  }
  if (text.includes('humid') || text.includes('dehumid') || text.includes('airfresh') || text.includes('fresh') ||
    text.includes('purifier') || text.includes('净化') || text.includes('加湿')) {
    return $r('app.media.ic_dev_purifier');
  }
  if (text.includes('camera') || text.includes('doorbell') || text.includes('ipc') || text.includes('摄像')) {
    return $r('app.media.ic_dev_camera');
  }
  if (text.includes('lock') || text.includes('门锁')) {
    return $r('app.media.ic_dev_lock');
  }
  if (text.includes('speaker') || text.includes('sound') || text.includes('音箱')) {
    return $r('app.media.ic_dev_speaker');
  }
  if (text.includes('router') || text.includes('wifi') || text.includes('.ap.') || text.includes('路由')) {
    return $r('app.media.ic_dev_router');
  }
  if (text.includes('plug') || text.includes('socket') || text.includes('switch') || text.includes('插座')) {
    return $r('app.media.ic_dev_plug');
  }
  if (text.includes('curtain') || text.includes('motor') || text.includes('窗帘')) {
    return $r('app.media.ic_dev_curtain');
  }
  if (text.includes('sensor') || text.includes('gateway') || text.includes('传感')) {
    return $r('app.media.ic_dev_sensor');
  }
  return $r('app.media.ic_dev_generic');
}
