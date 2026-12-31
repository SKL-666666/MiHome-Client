// SPDX-License-Identifier: GPL-3.0-or-later
import { common } from '@kit.AbilityKit';
import { routerAddress, XiaomiDevice } from '../models/XiaomiHomeModels';
import { HwColor, HwRadius } from '../utils/DesignTokens';
import { RouterStatus } from '../utils/RouterStatus';
import { MiWifiClient } from '../lan/MiWifiClient';
import { MiWifiData, MiWifiDevice, MiWifiRadio } from '../lan/MiWifiData';

@Component
export struct RouterPanel {
  @Require @Prop device: XiaomiDevice;
  @Prop cloudLoading: boolean = false;
  @Prop status: RouterStatus = {};
  @Prop @Watch('refreshLocal') refreshId: number = 0;
  onRefresh: () => void = () => {};
  @State private host: string = '';
  @State private password: string = '';
  @State private busy: boolean = false;
  @State private message: string = '';
  @State private local: MiWifiData | null = null;
  private client: MiWifiClient | null = null;

  aboutToAppear(): void {
    this.host = routerAddress(this.device.localIp) || '192.168.31.1';
  }

  aboutToDisappear(): void {
    this.disconnect();
  }

  private disconnect(): void {
    this.password = '';
    this.local = null;
    this.client?.logout();
    this.client = null;
    this.message = '';
    this.busy = false;
  }

  private async openRouterSettings(): Promise<void> {
    const host = routerAddress(this.host.trim());
    if (!host) return;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await context.startAbility({
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: 'http://' + host + '/'
      });
    } catch {
      this.getUIContext().getPromptAction().showToast({ message: '请在浏览器打开 http://' + host });
    }
  }

  private async connect(): Promise<void> {
    const address = routerAddress(this.host.trim());
    if (this.busy || !address || !this.password) return;
    const client = new MiWifiClient(address);
    this.client = client;
    this.busy = true;
    this.message = '';
    try {
      const login = client.login(this.password);
      this.password = '';
      await login;
      if (this.client !== client) {
        await client.logout();
        return;
      }
      const data = await client.snapshot();
      if (this.client === client) this.local = data;
    } catch {
      if (this.client !== client) return;
      this.disconnect();
      this.message = '连接失败，请检查 Wi-Fi、管理地址和密码。部分固件仅支持浏览器管理。';
    } finally {
      if (this.client === client) this.busy = false;
    }
  }

  private refreshLocal(): void {
    if (this.local && !this.busy) this.update();
  }

  private async update(write?: (client: MiWifiClient) => Promise<void>,
    matches?: (data: MiWifiData) => boolean): Promise<void> {
    const client = this.client;
    if (!client || !this.local || this.busy) return;
    this.busy = true;
    this.message = '';
    try {
      if (write) {
        await write(client);
        if (this.client !== client) return;
        if (!matches) {
          this.disconnect();
          this.message = '已发送重启指令，网络恢复后请重新连接。';
          return;
        }
      }
      const data = await client.snapshot();
      if (this.client !== client) return;
      this.local = data;
      if (matches) this.message = matches(data) ? '设置已生效' : '暂未确认，请刷新后核对';
    } catch {
      if (this.client !== client) return;
      this.message = write ? '操作未确认，请先刷新核对，避免重复执行。' : '刷新失败，显示上次结果，请检查连接或重新登录。';
    } finally {
      if (this.client === client) this.busy = false;
    }
  }

  private confirm(title: string, message: string, action: () => void): void {
    const current = this.client;
    if (this.busy || !current) return;
    this.getUIContext().showAlertDialog({
      title: title, message: message,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '确认', action: () => { if (current === this.client) action(); } }
    });
  }

  private changeRadio(radio: MiWifiRadio): void {
    const on = !radio.on;
    const warning = on && radio.open ? '该网络可能无需密码即可加入。' : '';
    this.confirm((on ? '开启' : '关闭') + radio.name + '？', warning + '更改无线网络可能使当前手机和其他设备断开连接。', () => {
      this.update(client => client.setRadio(radio, on), data => data.radios.find(r => r.id === radio.id)?.on === on);
    });
  }

  private changeAccess(device: MiWifiDevice): void {
    const allow = !device.allowed;
    this.confirm((allow ? '恢复联网' : '禁止联网') + '？', device.name + '\n' + device.mac +
      (allow ? ' 将恢复互联网访问。' : ' 将无法访问互联网。'), () => {
      this.update(client => client.setAccess(device, allow),
        data => data.clients?.find(d => d.mac === device.mac)?.allowed === allow);
    });
  }

  @Builder
  heading(label: string) {
    Text(label).fontSize(17).fontWeight(FontWeight.Medium).fontColor(HwColor.textPrimary)
  }

  @Builder
  note(label: string) {
    Text(label).fontSize(13).lineHeight(19).fontColor(HwColor.textSecondary)
  }

  @Builder
  actionButton(label: string, action: () => void) {
    Button(label).height(38).fontSize(14).fontColor(HwColor.accentText).backgroundColor(HwColor.accentFill)
      .enabled(!this.busy).onClick(action)
  }

  @Builder
  metric(title: string, value: string) {
    Column({ space: 5 }) {
      Text(value).fontWeight(FontWeight.Medium).fontColor(HwColor.textPrimary)
        .maxLines(1).minFontSize(11).maxFontSize(19)
      this.note(title)
    }.layoutWeight(1)
  }

  @Builder
  overview(reading: RouterStatus) {
    Column({ space: 14 }) {
      Row() {
        this.heading(this.local ? '局域网状态' : '路由器状态')
        Blank()
        this.actionButton(this.busy || (this.cloudLoading && !this.local) ? '刷新中…' : '刷新', () => { this.onRefresh(); })
      }.width('100%')
      Row({ space: 6 }) {
        this.metric('下载', reading.down ?? '—')
        this.metric('上传', reading.up ?? '—')
        this.metric('联网设备', reading.count === undefined ? '—' : reading.count + ' 台')
      }.width('100%')
      if (this.local?.traffic) {
        this.note('累计流量  ' + this.local.traffic)
      }
      if (reading.rawSpeed) {
        this.note('设备未标注网速单位，显示原始值。')
      } else if (!this.cloudLoading && !this.local && !reading.down && !reading.up && reading.count === undefined) {
        this.note(this.device.online ? '暂无云端读数，可连接局域网查看。' : '云端离线，仍可尝试局域网管理。')
      }
}.width('100%').alignItems(HorizontalAlign.Start).padding(18).borderRadius(HwRadius.large).backgroundColor(HwColor.surface)
  }

  @Builder
  loginForm() {
    this.note('请连接可信的路由器 Wi-Fi，核对管理地址。局域网使用 HTTP，管理密码仅用于本次登录。')
    TextInput({ text: this.host, placeholder: '默认 192.168.31.1' })
      .fontSize(15).height(44).accessibilityText('路由器管理地址').enabled(!this.busy)
      .onChange((value: string) => { this.host = value; })
    if (!routerAddress(this.host.trim())) {
      Text('请输入有效的内网 IPv4 地址').fontSize(13).fontColor(HwColor.danger)
    }
    if (this.device.model.startsWith('xiaomi.router.') || this.device.did.startsWith('miwifi.')) {
      TextInput({ text: this.password, placeholder: '路由器管理密码' })
        .type(InputType.Password).enableAutoFill(false).height(44).fontSize(15).enabled(!this.busy)
        .onChange((value: string) => { this.password = value; })
      Button(this.busy ? '连接中…' : '连接路由器')
        .enabled(!this.busy && !!routerAddress(this.host.trim()) && this.password.length > 0)
        .width('100%').height(44).fontSize(15).backgroundColor(HwColor.solid)
        .onClick(() => { this.connect(); })
    }
  }

  @Builder
  settings(data: MiWifiData) {
    this.note(this.host + (this.busy ? ' · 同步中…' : ' · 已连接'))
    ForEach(data.radios, (radio: MiWifiRadio) => {
      Row({ space: 8 }) {
        Text(radio.name).fontSize(15).fontColor(HwColor.textPrimary).layoutWeight(1)
        this.actionButton(radio.on ? '关闭' : '开启', () => { this.changeRadio(radio); })
      }.width('100%')
    })
    if (!data.radios.length) {
      this.note('未读取到无线网络设置')
    } else if (!data.radios.some(r => r.guest)) {
      this.note('未读取到访客网络设置')
    }
    if (data.led !== undefined) {
      Row() {
        Text('指示灯').fontSize(15).fontColor(HwColor.textPrimary).layoutWeight(1)
        this.actionButton(data.led ? '关闭' : '开启', () => {
          const on = !data.led;
          this.update(client => client.setLed(on), reading => reading.led === on);
        })
      }.width('100%')
    }
    Row() {
      this.actionButton('断开管理', () => { this.disconnect(); })
      Blank()
      Button('重启路由器').fontSize(14).height(38).backgroundColor(HwColor.background).fontColor(HwColor.danger)
        .enabled(!this.busy).onClick(() => {
          this.confirm('重启路由器？', '所有连接设备将暂时断网。', () => {
            this.update(client => client.reboot());
          });
        })
    }.width('100%')
  }

  @Builder
  network(data: MiWifiData) {
    Column({ space: 12 }) {
      this.heading('联网设备')
      if (data.clients === undefined) {
        this.note('未读取到设备列表')
      } else if (!data.clients.length) {
        this.note('暂无联网设备')
      } else {
        ForEach(data.clients, (item: MiWifiDevice) => {
          Row({ space: 6 }) {
            Column({ space: 3 }) {
              Text(item.name).fontSize(15).fontColor(HwColor.textPrimary)
              this.note([item.online ? item.ip : '离线', item.mac].filter(s => !!s).join(' · '))
              if (item.speed) { this.note(item.speed) }
              if (item.traffic) { this.note('累计 ' + item.traffic) }
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            if (item.allowed !== undefined) {
              this.actionButton(item.allowed ? '禁网' : '恢复联网', () => { this.changeAccess(item); })
            }
          }.width('100%')
        })
      }
      this.heading('Mesh 拓扑')
      if (data.mesh) {
        ForEach(data.mesh, (node: string) => { this.note(node) })
      } else {
        this.note('未读取到 Mesh 信息')
      }
}.width('100%').alignItems(HorizontalAlign.Start).padding(18).borderRadius(HwRadius.large).backgroundColor(HwColor.surface)
  }

  build() {
    Column({ space: 14 }) {
      this.overview(this.local?.status ?? this.status)
      Column({ space: 12 }) {
        this.heading('路由器管理')
        if (this.local) {
          this.settings(this.local)
        } else {
          this.loginForm()
        }
        if (this.message) { this.note(this.message) }
        Button('在浏览器打开管理后台')
          .enabled(!!routerAddress(this.host.trim())).width('100%').height(44)
          .fontSize(14).fontColor(HwColor.accentText).backgroundColor(HwColor.accentFill)
          .onClick(() => { this.openRouterSettings(); })
}.width('100%').alignItems(HorizontalAlign.Start).padding(18).borderRadius(HwRadius.large).backgroundColor(HwColor.surface)
      if (this.local) { this.network(this.local) }
    }.width('100%')
  }
}
