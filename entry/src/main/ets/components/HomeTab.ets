import {
  formatBytes,
  formatDuration,
  formatSpeed,
  ProfileItem,
  ProxyModeValue,
  ProxyNodeInfo,
  TrafficSnapshot
} from '../model/Models';
import { PaperPalette } from '../theme/PaperTheme';

interface ModeOption {
  value: string;
  label: string;
}

@Component
export struct HomeTab {
  @Prop pal: PaperPalette;
  @Prop isConnected: boolean;
  @Prop isConnecting: boolean;
  @Prop uptimeSec: number;
  @Prop currentMode: string;
  @Prop traffic: TrafficSnapshot;
  @Prop @Watch('onSpeedHistoryChange') speedHistory: number[];
  @Prop currentProxy: string;
  @Prop nodes: ProxyNodeInfo[];
  @Prop activeProfile: ProfileItem | undefined;

  onToggleVpn: () => void = () => {};
  onSelectMode: (mode: string) => void = () => {};
  onTestCurrentProxy: () => void = () => {};
  onOpenNodes: () => void = () => {};
  onOpenProfiles: () => void = () => {};
  onOpenMonitor: () => void = () => {};

  private canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private readonly modes: ModeOption[] = [
    { value: ProxyModeValue.RULE, label: '规则' },
    { value: ProxyModeValue.GLOBAL, label: '全局' },
    { value: ProxyModeValue.DIRECT, label: '直连' }
  ];

  private getCurrentNodeDelay(): number {
    const found = this.nodes.find((n: ProxyNodeInfo) => n.name === this.currentProxy);
    return found ? found.delay : 0;
  }

  private getDelayText(delay: number): string {
    if (delay === -2) {
      return '测速中';
    }
    if (delay < 0) {
      return '超时';
    }
    if (delay === 0) {
      return '测速';
    }
    return `${delay} ms`;
  }

  private getDelayColor(delay: number): string {
    if (delay === -2) {
      return this.pal.mute;
    }
    if (delay < 0) {
      return this.pal.signal;
    }
    if (delay === 0) {
      return this.pal.ink2;
    }
    if (delay < 150) {
      return this.pal.good;
    }
    if (delay < 400) {
      return this.pal.warn;
    }
    return this.pal.signal;
  }

  private getModeDesc(): string {
    if (this.currentMode === ProxyModeValue.GLOBAL) {
      return '全局模式：全部流量直接走当前节点';
    }
    if (this.currentMode === ProxyModeValue.DIRECT) {
      return '直连模式：全部流量不经过代理节点';
    }
    return '规则模式：已加载 Loyalsoldier 开源分流规则（国内直连 / 海外代理）';
  }

  private onSpeedHistoryChange(): void {
    this.drawSparkline();
  }

  private drawSparkline(): void {
    const w = this.canvasCtx.width;
    const h = this.canvasCtx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    this.canvasCtx.clearRect(0, 0, w, h);

    const data = this.speedHistory;
    if (data.length < 2) {
      return;
    }
    let maxVal = 1024;
    for (let i = 0; i < data.length; i++) {
      if (data[i] > maxVal) {
        maxVal = data[i];
      }
    }

    this.canvasCtx.beginPath();
    this.canvasCtx.strokeStyle = this.isConnected ? this.pal.good : this.pal.faint;
    this.canvasCtx.lineWidth = 2;
    const stepX = w / (data.length - 1);
    for (let i = 0; i < data.length; i++) {
      const x = i * stepX;
      const ratio = data[i] / maxVal;
      const y = h - 4 - ratio * (h - 8);
      if (i === 0) {
        this.canvasCtx.moveTo(x, y);
      } else {
        this.canvasCtx.lineTo(x, y);
      }
    }
    this.canvasCtx.stroke();
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        // Editorial header
        Row() {
          Row({ space: 10 }) {
            Image($r('app.media.app_icon'))
              .width(36)
              .height(36)
              .borderRadius(10)
            Column({ space: 2 }) {
              Text('Mihu')
                .fontSize(24)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.pal.ink)
              Text(this.isConnected ? `已接管 · ${formatDuration(this.uptimeSec)}` : '未连接 · 待命中')
                .fontSize(12)
                .fontColor(this.isConnected ? this.pal.good : this.pal.mute)
            }
            .alignItems(HorizontalAlign.Start)
          }

          Blank()

          Row({ space: 6 }) {
            Circle({ width: 7, height: 7 })
              .fill(this.isConnected ? this.pal.good : this.pal.faint)
            Text(this.isConnected ? 'TUN 运行中' : '空闲')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal.ink2)
          }
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(this.pal.card)
          .borderRadius(999)
          .border({ width: 1, color: this.pal.hair })
        }
        .width('100%')
        .padding({ top: 10 })

        // Hero control card
        Column({ space: 12 }) {
          Row() {
            Column({ space: 4 }) {
              Text('当前配置')
                .fontSize(11)
                .fontColor(this.pal.mute)
              Text(this.activeProfile ? this.activeProfile.name : '未选择配置')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.pal.ink)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .onClick(() => { this.onOpenProfiles(); })

            Button(this.isConnecting ? '处理中...' : (this.isConnected ? '断开连接' : '立即连接'))
              .height(40)
              .padding({ left: 18, right: 18 })
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.isConnected ? this.pal.sheet : this.pal.accentInk)
              .backgroundColor(this.isConnected ? this.pal.signal : this.pal.accent)
              .borderRadius(999)
              .enabled(!this.isConnecting)
              .onClick(() => { this.onToggleVpn(); })
          }
          .width('100%')

          Divider().color(this.pal.hair2)

          // 3-way mode switcher
          Row({ space: 8 }) {
            ForEach(this.modes, (m: ModeOption) => {
              Text(m.label)
                .layoutWeight(1)
                .height(34)
                .textAlign(TextAlign.Center)
                .fontSize(13)
                .fontWeight(this.currentMode === m.value ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.currentMode === m.value ? this.pal.ink : this.pal.mute)
                .backgroundColor(this.currentMode === m.value ? this.pal.paper2 : Color.Transparent)
                .borderRadius(8)
                .border({
                  width: this.currentMode === m.value ? 1 : 0,
                  color: this.pal.hair
                })
                .onClick(() => { this.onSelectMode(m.value); })
            }, (m: ModeOption) => `${m.value}_${this.currentMode === m.value ? 1 : 0}`)
          }
          .width('100%')

          Text(this.getModeDesc())
            .fontSize(11)
            .fontColor(this.pal.mute)
            .width('100%')
        }
        .width('100%')
        .padding(16)
        .backgroundColor(this.pal.card)
        .borderRadius(14)
        .border({ width: 1, color: this.pal.hair })

        // Active Node quick card
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text('当前节点')
              .fontSize(11)
              .fontColor(this.pal.mute)
            Text(this.currentProxy || (this.nodes.length > 0 ? this.nodes[0].name : '暂无节点'))
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pal.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          .onClick(() => { this.onOpenNodes(); })

          if (this.currentProxy) {
            Text(this.getDelayText(this.getCurrentNodeDelay()))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getDelayColor(this.getCurrentNodeDelay()))
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .backgroundColor(this.pal.paper2)
              .borderRadius(8)
              .onClick(() => {
                if (this.getCurrentNodeDelay() !== -2) {
                  this.onTestCurrentProxy();
                }
              })
          }

          Text('切换')
            .fontSize(12)
            .fontColor(this.pal.mute)
            .onClick(() => { this.onOpenNodes(); })
        }
        .width('100%')
        .padding(16)
        .backgroundColor(this.pal.card)
        .borderRadius(14)
        .border({ width: 1, color: this.pal.hair })

        // Telemetry card
        Column({ space: 10 }) {
          Row() {
            Column({ space: 2 }) {
              Text('下行速率')
                .fontSize(11)
                .fontColor(this.pal.mute)
              Text(formatSpeed(this.traffic.down))
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.pal.ink)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Column({ space: 2 }) {
              Text('上行速率')
                .fontSize(11)
                .fontColor(this.pal.mute)
              Text(formatSpeed(this.traffic.up))
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.pal.ink)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Column({ space: 2 }) {
              Text('累计流量')
                .fontSize(11)
                .fontColor(this.pal.mute)
              Text(formatBytes(this.traffic.upTotal + this.traffic.downTotal))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.pal.ink2)
            }
            .alignItems(HorizontalAlign.End)
          }
          .width('100%')

          Canvas(this.canvasCtx)
            .width('100%')
            .height(44)
            .onReady(() => {
              this.drawSparkline();
            })
        }
        .width('100%')
        .padding(16)
        .backgroundColor(this.pal.card)
        .borderRadius(14)
        .border({ width: 1, color: this.pal.hair })
        .onClick(() => { this.onOpenMonitor(); })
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
