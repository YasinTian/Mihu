import { promptAction } from '@kit.ArkUI';
import { AppSettings, ThemePreference } from '../model/Models';
import { PaperPalette } from '../theme/PaperTheme';
import { VpnController } from '../vpn/VpnController';

interface ThemeOption {
  value: string;
  label: string;
}

interface DnsModeOption {
  value: string;
  label: string;
}

@Component
export struct SettingsTab {
  @Prop pal: PaperPalette;
  @Prop settings: AppSettings;
  @Prop isConnected: boolean;
  @Prop activeConnCount: number = 0;
  @Prop customRuleCount: number = 0;
  @Prop enabledProviderCount: number = 0;
  @Prop appSplitSummary: string = '全部代理';

  onUpdateSettings: (next: AppSettings) => void = () => {};
  onOpenMonitor: () => void = () => {};
  onOpenRules: () => void = () => {};
  onOpenAppSplit: () => void = () => {};

  @State testUrlInput: string = '';

  private readonly themeOptions: ThemeOption[] = [
    { value: ThemePreference.SYSTEM, label: '跟随系统' },
    { value: ThemePreference.LIGHT, label: '浅色' },
    { value: ThemePreference.DARK, label: '深色' }
  ];

  private readonly mtuOptions: number[] = [1400, 1500, 4064, 9000];

  private readonly dnsModeOptions: DnsModeOption[] = [
    { value: 'redir-host', label: '真实 IP (推荐)' },
    { value: 'fake-ip', label: 'Fake-IP' }
  ];

  aboutToAppear(): void {
    this.testUrlInput = this.settings.testUrl;
  }

  private cloneSettings(): AppSettings {
    return {
      theme: this.settings.theme,
      ipv6: this.settings.ipv6,
      mtu: this.settings.mtu,
      dnsHijack: this.settings.dnsHijack,
      dnsMode: this.settings.dnsMode || 'redir-host',
      testUrl: this.settings.testUrl,
      activeProfileId: this.settings.activeProfileId
    };
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Text('设置')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.pal.ink)
          .width('100%')
          .padding({ top: 12 })

        // Activity Monitor entry
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text('活动监控')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.ink)
            Text('实时查看连接请求、命中规则与内核日志')
              .fontSize(11)
              .fontColor(this.pal.mute)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (this.isConnected) {
            Text(`${this.activeConnCount} 活跃`)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal.good)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .backgroundColor(this.pal.paper2)
              .borderRadius(8)
          }

          Text('›')
            .fontSize(20)
            .fontColor(this.pal.mute)
        }
        .width('100%')
        .padding(16)
        .backgroundColor(this.pal.card)
        .borderRadius(14)
        .border({ width: 1, color: this.pal.hair })
        .onClick(() => { this.onOpenMonitor(); })

        // Routing Rules entry
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text('分流规则')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.ink)
            Text(`${this.customRuleCount} 条自定义 · ${this.enabledProviderCount} 个开源规则集`)
              .fontSize(11)
              .fontColor(this.pal.mute)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Text('›')
            .fontSize(20)
            .fontColor(this.pal.mute)
        }
        .width('100%')
        .padding(16)
        .backgroundColor(this.pal.card)
        .borderRadius(14)
        .border({ width: 1, color: this.pal.hair })
        .onClick(() => { this.onOpenRules(); })

        // App Split Tunneling entry
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text('应用分流')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.ink)
            Text(this.appSplitSummary)
              .fontSize(11)
              .fontColor(this.pal.mute)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Text('›')
            .fontSize(20)
            .fontColor(this.pal.mute)
        }
        .width('100%')
        .padding(16)
        .backgroundColor(this.pal.card)
        .borderRadius(14)
        .border({ width: 1, color: this.pal.hair })
        .onClick(() => { this.onOpenAppSplit(); })

        // Theme section
        Column({ space: 10 }) {
          Text('外观')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.pal.ink)
          Row({ space: 8 }) {
            ForEach(this.themeOptions, (opt: ThemeOption) => {
              Text(opt.label)
                .layoutWeight(1)
                .height(36)
                .textAlign(TextAlign.Center)
                .fontSize(13)
                .fontColor(this.settings.theme === opt.value ? this.pal.ink : this.pal.mute)
                .fontWeight(this.settings.theme === opt.value ? FontWeight.Medium : FontWeight.Normal)
                .backgroundColor(this.settings.theme === opt.value ? this.pal.paper2 : Color.Transparent)
                .borderRadius(8)
                .border({
                  width: this.settings.theme === opt.value ? 1 : 0,
                  color: this.pal.hair
                })
                .onClick(() => {
                  const next = this.cloneSettings();
                  next.theme = opt.value;
                  this.onUpdateSettings(next);
                })
            }, (opt: ThemeOption) => `${opt.value}_${this.settings.theme === opt.value ? 1 : 0}`)
          }
          .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(16)
        .backgroundColor(this.pal.card)
        .borderRadius(14)
        .border({ width: 1, color: this.pal.hair })

        // Network & TUN
        Column({ space: 12 }) {
          Text('网络与 TUN')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.pal.ink)

          Column({ space: 6 }) {
            Text('DNS 模式')
              .fontSize(14)
              .fontColor(this.pal.ink)
            Row({ space: 8 }) {
              ForEach(this.dnsModeOptions, (opt: DnsModeOption) => {
                Text(opt.label)
                  .layoutWeight(1)
                  .height(34)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontColor((this.settings.dnsMode || 'redir-host') === opt.value ? this.pal.ink : this.pal.mute)
                  .fontWeight((this.settings.dnsMode || 'redir-host') === opt.value ? FontWeight.Medium : FontWeight.Normal)
                  .backgroundColor((this.settings.dnsMode || 'redir-host') === opt.value ? this.pal.paper2 : Color.Transparent)
                  .borderRadius(8)
                  .border({
                    width: 1,
                    color: (this.settings.dnsMode || 'redir-host') === opt.value ? this.pal.ink : this.pal.hair
                  })
                  .onClick(() => {
                    if ((this.settings.dnsMode || 'redir-host') === opt.value) {
                      return;
                    }
                    const next = this.cloneSettings();
                    next.dnsMode = opt.value;
                    this.onUpdateSettings(next);
                  })
              }, (opt: DnsModeOption) => `${opt.value}_${(this.settings.dnsMode || 'redir-host') === opt.value ? 1 : 0}`)
            }
            .width('100%')
            Text('真实 IP 模式可避免游戏、银行、IM 等缓存 IP 的应用连接异常')
              .fontSize(11)
              .fontColor(this.pal.mute)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Divider().color(this.pal.hair2)

          Row() {
            Column({ space: 2 }) {
              Text('启用 IPv6')
                .fontSize(14)
                .fontColor(this.pal.ink)
              Text('需要重新连接 VPN 后生效')
                .fontSize(11)
                .fontColor(this.pal.mute)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: this.settings.ipv6 })
              .selectedColor(this.pal.good)
              .onChange((v: boolean) => {
                const next = this.cloneSettings();
                next.ipv6 = v;
                this.onUpdateSettings(next);
              })
          }
          .width('100%')

          Divider().color(this.pal.hair2)

          Column({ space: 6 }) {
            Text('TUN MTU')
              .fontSize(14)
              .fontColor(this.pal.ink)
            Row({ space: 8 }) {
              ForEach(this.mtuOptions, (m: number) => {
                Text(`${m}`)
                  .layoutWeight(1)
                  .height(32)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontColor(this.settings.mtu === m ? this.pal.ink : this.pal.mute)
                  .backgroundColor(this.settings.mtu === m ? this.pal.paper2 : Color.Transparent)
                  .borderRadius(8)
                  .border({ width: 1, color: this.settings.mtu === m ? this.pal.ink : this.pal.hair })
                  .onClick(() => {
                    const next = this.cloneSettings();
                    next.mtu = m;
                    this.onUpdateSettings(next);
                  })
              }, (m: number) => `${m}_${this.settings.mtu === m ? 1 : 0}`)
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Divider().color(this.pal.hair2)

          Column({ space: 6 }) {
            Text('延迟测试 URL')
              .fontSize(14)
              .fontColor(this.pal.ink)
            Row({ space: 8 }) {
              TextInput({ text: this.testUrlInput })
                .layoutWeight(1)
                .height(36)
                .fontSize(12)
                .fontColor(this.pal.ink)
                .backgroundColor(this.pal.paper2)
                .borderRadius(8)
                .onChange((v: string) => { this.testUrlInput = v; })
              Button('保存')
                .height(36)
                .fontSize(12)
                .fontColor(this.pal.ink)
                .backgroundColor(this.pal.paper2)
                .border({ width: 1, color: this.pal.hair })
                .onClick(() => {
                  const next = this.cloneSettings();
                  next.testUrl = this.testUrlInput.trim() || 'https://www.gstatic.com/generate_204';
                  this.onUpdateSettings(next);
                  promptAction.showToast({ message: '已保存测速地址' });
                })
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(16)
        .backgroundColor(this.pal.card)
        .borderRadius(14)
        .border({ width: 1, color: this.pal.hair })

        // Core & About
        Column({ space: 10 }) {
          Text('内核与许可')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.pal.ink)

          Row() {
            Text('mihomo 内核版本')
              .fontSize(13)
              .fontColor(this.pal.ink2)
            Blank()
            Text(VpnController.getInstance().getLocalCoreVersion())
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal.ink)
          }
          .width('100%')

          Row() {
            Text('运行状态')
              .fontSize(13)
              .fontColor(this.pal.ink2)
            Blank()
            Text(this.isConnected ? '已连接' : '待机')
              .fontSize(13)
              .fontColor(this.isConnected ? this.pal.good : this.pal.mute)
          }
          .width('100%')

          Button('触发内核 GC 回收内存')
            .width('100%')
            .height(38)
            .fontSize(13)
            .fontColor(this.pal.ink)
            .backgroundColor(this.pal.paper2)
            .borderRadius(10)
            .border({ width: 1, color: this.pal.hair })
            .onClick(async () => {
              await VpnController.getInstance().forceGC();
              promptAction.showToast({ message: '已完成内存回收' });
            })

          Text('Mihu · 100% 开源的鸿蒙 NEXT 原生 mihomo (GPL-3.0) 代理客户端，内核由源码自编译。')
            .fontSize(11)
            .fontColor(this.pal.mute)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(16)
        .backgroundColor(this.pal.card)
        .borderRadius(14)
        .border({ width: 1, color: this.pal.hair })
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 20 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
  }
}
