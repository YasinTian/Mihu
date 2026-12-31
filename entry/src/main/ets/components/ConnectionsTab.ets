import { promptAction } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { ConnectionItem, formatBytes, formatSpeed, LogEntry, TrafficSnapshot } from '../model/Models';
import { DiagLogger, DiagLogItem } from '../service/DiagLogger';
import { PaperPalette } from '../theme/PaperTheme';

@Component
export struct ConnectionsTab {
  @Prop pal: PaperPalette;
  @Prop isConnected: boolean;
  @Prop connections: ConnectionItem[];
  @Prop logs: LogEntry[];
  @Prop traffic: TrafficSnapshot;
  @Prop bottomAvoidVp: number = 0;
  @Prop filesDir: string = '';

  onCloseConnection: (id: string) => void = () => {};
  onCloseAll: () => void = () => {};
  onRefresh: () => void = () => {};
  onBack: () => void = () => {};
  onQuickAddRule: (target: string, isIp: boolean, policy: string) => void = () => {};

  @State subTab: number = 0; // 0: connections, 1: logs, 2: diag
  @State searchText: string = '';
  @State logLevelFilter: string = 'all';
  @State diagItems: DiagLogItem[] = [];
  @State diagSizeBytes: number = 0;
  @State showActionModal: boolean = false;
  @State actionConnId: string = '';
  @State actionTarget: string = '';
  @State actionIsIp: boolean = false;
  @State actionRuleSummary: string = '';
  @State actionCurrentTag: string = '';

  private getRouteTag(conn: ConnectionItem): string {
    const chains = conn.chains ?? [];
    for (let i = 0; i < chains.length; i++) {
      const upper = chains[i].toUpperCase();
      if (upper === 'DIRECT') {
        return '直连';
      }
      if (upper === 'REJECT' || upper === 'REJECT-DROP') {
        return '拦截';
      }
    }
    return '代理';
  }

  private getRouteColor(tag: string): string {
    if (tag === '直连') {
      return this.pal.good;
    }
    if (tag === '拦截') {
      return this.pal.signal;
    }
    return this.pal.routeDefault;
  }

  private openConnAction(conn: ConnectionItem): void {
    const target = conn.metadata.host || conn.metadata.destinationIP || '';
    if (!target) {
      return;
    }
    this.actionConnId = conn.id;
    this.actionTarget = target;
    this.actionIsIp = !conn.metadata.host;
    this.actionRuleSummary = `${conn.rule}${conn.rulePayload ? ':' + conn.rulePayload : ''}`;
    this.actionCurrentTag = this.getRouteTag(conn);
    this.showActionModal = true;
  }

  private filteredConnections(): ConnectionItem[] {
    const q = this.searchText.trim().toLowerCase();
    const list = !q
      ? this.connections.slice()
      : this.connections.filter((c: ConnectionItem) => {
          const host = (c.metadata.host || c.metadata.destinationIP || '').toLowerCase();
          const rule = (c.rule || '').toLowerCase();
          return host.includes(q) || rule.includes(q);
        });
    list.sort((a: ConnectionItem, b: ConnectionItem) => (b.start || '').localeCompare(a.start || ''));
    return list;
  }

  private filteredLogs(): LogEntry[] {
    if (this.logLevelFilter === 'all') {
      return this.logs;
    }
    return this.logs.filter((l: LogEntry) => l.level.toLowerCase() === this.logLevelFilter);
  }

  private getLogColor(level: string): string {
    const lower = level.toLowerCase();
    if (lower === 'error') {
      return this.pal.signal;
    }
    if (lower === 'warning' || lower === 'warn') {
      return this.pal.warn;
    }
    return this.pal.ink2;
  }

  aboutToAppear(): void {
    this.refreshDiagLogs();
  }

  private refreshDiagLogs(): void {
    if (!this.filesDir) {
      this.diagItems = [];
      this.diagSizeBytes = 0;
      return;
    }
    this.diagItems = DiagLogger.readRecentLines(this.filesDir, 250);
    this.diagSizeBytes = DiagLogger.getLogFileSize(this.filesDir);
  }

  private copyDiagLogs(): void {
    const text = DiagLogger.readRawText(this.filesDir, 300);
    if (!text) {
      promptAction.showToast({ message: '暂无可复制的诊断日志' });
      return;
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setDataSync(data);
      promptAction.showToast({ message: '已复制诊断日志' });
    } catch {
      promptAction.showToast({ message: '复制失败' });
    }
  }

  private clearDiagLogs(): void {
    DiagLogger.clearLogs(this.filesDir);
    this.refreshDiagLogs();
    promptAction.showToast({ message: '已清空诊断日志' });
  }

  build() {
    Stack() {
      Column({ space: 12 }) {
      // Header + segmented switcher
      Row() {
        Row({ space: 10 }) {
          Text('←')
            .width(34)
            .height(34)
            .textAlign(TextAlign.Center)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal.ink)
            .backgroundColor(this.pal.card)
            .borderRadius(10)
            .border({ width: 1, color: this.pal.hair })
            .onClick(() => { this.onBack(); })
          Text('活动监控')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.pal.ink)
        }
        Blank()
        Row({ space: 4 }) {
          Text('连接')
            .fontSize(12)
            .fontWeight(this.subTab === 0 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.subTab === 0 ? this.pal.ink : this.pal.mute)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(this.subTab === 0 ? this.pal.card : Color.Transparent)
            .borderRadius(8)
            .onClick(() => {
              this.subTab = 0;
              this.onRefresh();
            })

          Text('日志')
            .fontSize(12)
            .fontWeight(this.subTab === 1 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.subTab === 1 ? this.pal.ink : this.pal.mute)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor(this.subTab === 1 ? this.pal.card : Color.Transparent)
            .borderRadius(8)
            .onClick(() => {
              this.subTab = 1;
              this.onRefresh();
            })

          Text('诊断')
            .fontSize(12)
            .fontWeight(this.subTab === 2 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.subTab === 2 ? this.pal.ink : this.pal.mute)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor(this.subTab === 2 ? this.pal.card : Color.Transparent)
            .borderRadius(8)
            .onClick(() => {
              this.subTab = 2;
              this.refreshDiagLogs();
            })
        }
        .padding(3)
        .backgroundColor(this.pal.paper2)
        .borderRadius(10)
        .border({ width: 1, color: this.pal.hair })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12 })

      if (this.subTab === 2) {
        // Persistent Diagnostic Logs view (available even when VPN is disconnected)
        Row({ space: 8 }) {
          Text(`共 ${this.diagItems.length} 条 · ${formatBytes(this.diagSizeBytes)}`)
            .fontSize(12)
            .fontColor(this.pal.ink2)
            .layoutWeight(1)

          Text('刷新')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal.ink)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(this.pal.card)
            .borderRadius(8)
            .border({ width: 1, color: this.pal.hair })
            .onClick(() => { this.refreshDiagLogs(); })

          Text('复制')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal.ink)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(this.pal.card)
            .borderRadius(8)
            .border({ width: 1, color: this.pal.hair })
            .onClick(() => { this.copyDiagLogs(); })

          Text('清空')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal.signal)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(this.pal.card)
            .borderRadius(8)
            .border({ width: 1, color: this.pal.hair })
            .onClick(() => { this.clearDiagLogs(); })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        if (this.diagItems.length === 0) {
          Column({ space: 8 }) {
            Text('暂无持久化诊断记录')
              .fontSize(14)
              .fontColor(this.pal.mute)
            Text('VPN 启动、异常断连、内存心跳与核心报错会自动落盘记录在此，便于断开后回溯排查。')
              .fontSize(12)
              .fontColor(this.pal.mute)
              .textAlign(TextAlign.Center)
          }
          .layoutWeight(1)
          .width('100%')
          .padding(32)
          .justifyContent(FlexAlign.Center)
        } else {
          List({ space: 6 }) {
            ForEach(this.diagItems.slice().reverse(), (item: DiagLogItem) => {
              ListItem() {
                Text(item.raw)
                  .fontSize(11)
                  .fontColor(this.getLogColor(item.level))
                  .width('100%')
                  .padding(10)
                  .backgroundColor(this.pal.card)
                  .borderRadius(10)
                  .border({ width: 1, color: this.pal.hair })
              }
            }, (item: DiagLogItem) => `${item.id}_${item.raw.length}`)
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 12 + this.bottomAvoidVp })
        }
      } else if (!this.isConnected) {
        Column({ space: 12 }) {
          Text('未连接')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal.ink)
          Text('启动连接后可实时查看每个请求的目标域名、命中规则与内核日志。')
            .fontSize(13)
            .fontColor(this.pal.mute)
            .textAlign(TextAlign.Center)
          Button('查看诊断记录')
            .height(36)
            .fontSize(13)
            .fontColor(this.pal.ink)
            .backgroundColor(this.pal.card)
            .borderRadius(10)
            .border({ width: 1, color: this.pal.hair })
            .onClick(() => {
              this.subTab = 2;
              this.refreshDiagLogs();
            })
        }
        .layoutWeight(1)
        .width('100%')
        .padding(32)
        .justifyContent(FlexAlign.Center)
      } else if (this.subTab === 0) {
        Row() {
          Text(`活跃 ${this.connections.length} 条 · 长按可设规则`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal.ink2)
          Blank()
          Text(`↑${formatSpeed(this.traffic.up)}  ↓${formatSpeed(this.traffic.down)}`)
            .fontSize(12)
            .fontColor(this.pal.good)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        // Search & close all
        Row({ space: 8 }) {
          TextInput({ placeholder: '搜索域名或规则...', text: this.searchText })
            .layoutWeight(1)
            .height(36)
            .fontSize(13)
            .fontColor(this.pal.ink)
            .placeholderColor(this.pal.mute)
            .backgroundColor(this.pal.card)
            .borderRadius(10)
            .border({ width: 1, color: this.pal.hair })
            .onChange((v: string) => { this.searchText = v; })

          Button('全部断开')
            .height(36)
            .fontSize(12)
            .fontColor(this.pal.signal)
            .backgroundColor(this.pal.card)
            .borderRadius(10)
            .border({ width: 1, color: this.pal.hair })
            .onClick(() => { this.onCloseAll(); })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        if (this.filteredConnections().length === 0) {
          Column({ space: 6 }) {
            Text('暂无活跃连接')
              .fontSize(14)
              .fontColor(this.pal.mute)
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          List({ space: 8 }) {
            ForEach(this.filteredConnections(), (conn: ConnectionItem) => {
              ListItem() {
                Column({ space: 6 }) {
                  Row({ space: 6 }) {
                    Text(this.getRouteTag(conn))
                      .fontSize(10)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.getRouteColor(this.getRouteTag(conn)))
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      .backgroundColor(this.pal.paper2)
                      .borderRadius(5)
                    Text(`${conn.metadata.host || conn.metadata.destinationIP}:${conn.metadata.destinationPort}`)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.pal.ink)
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text('断开')
                      .fontSize(11)
                      .fontColor(this.pal.signal)
                      .onClick(() => { this.onCloseConnection(conn.id); })
                  }
                  .width('100%')

                  Row({ space: 8 }) {
                    Text(`${conn.metadata.network.toUpperCase()} · ${conn.rule}${conn.rulePayload ? ':' + conn.rulePayload : ''}`)
                      .fontSize(11)
                      .fontColor(this.pal.mute)
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(`↑${formatBytes(conn.upload)} ↓${formatBytes(conn.download)}`)
                      .fontSize(11)
                      .fontColor(this.pal.ink2)
                  }
                  .width('100%')

                  if (conn.chains && conn.chains.length > 0) {
                    Text(conn.chains.join(' → '))
                      .fontSize(11)
                      .fontColor(this.pal.routeDefault)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
                .padding(12)
                .backgroundColor(this.pal.card)
                .borderRadius(12)
                .border({ width: 1, color: this.pal.hair })
                .gesture(
                  LongPressGesture({ repeat: false })
                    .onAction(() => {
                      this.openConnAction(conn);
                    })
                )
              }
            }, (conn: ConnectionItem) =>
              `${conn.id}_${conn.upload}_${conn.download}_${this.getRouteTag(conn)}`
            )
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 12 + this.bottomAvoidVp })
        }
      } else {
        // Logs view
        Row({ space: 6 }) {
          ForEach(['all', 'info', 'warning', 'error'], (lvl: string) => {
            Text(lvl.toUpperCase())
              .fontSize(11)
              .fontWeight(this.logLevelFilter === lvl ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this.logLevelFilter === lvl ? this.pal.ink : this.pal.mute)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor(this.logLevelFilter === lvl ? this.pal.card : this.pal.paper2)
              .borderRadius(8)
              .border({ width: 1, color: this.pal.hair })
              .onClick(() => { this.logLevelFilter = lvl; })
          }, (lvl: string) => `${lvl}_${this.logLevelFilter === lvl ? 1 : 0}`)
          Blank()
          Text('刷新')
            .fontSize(12)
            .fontColor(this.pal.ink2)
            .onClick(() => { this.onRefresh(); })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        List({ space: 6 }) {
          ForEach(this.filteredLogs().slice().reverse(), (entry: LogEntry, idx: number) => {
            ListItem() {
              Column({ space: 2 }) {
                Row({ space: 6 }) {
                  Text(entry.time)
                    .fontSize(10)
                    .fontColor(this.pal.mute)
                  Text(entry.level.toUpperCase())
                    .fontSize(10)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.getLogColor(entry.level))
                }
                Text(entry.payload)
                  .fontSize(12)
                  .fontColor(this.pal.ink)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(10)
              .backgroundColor(this.pal.card)
              .borderRadius(10)
              .border({ width: 1, color: this.pal.hair })
            }
          }, (entry: LogEntry, idx: number) => `${entry.id ?? idx}_${entry.time}`)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 12 + this.bottomAvoidVp })
      }
    }
    .width('100%')
    .height('100%')

    if (this.showActionModal) {
      Column() {
        Column({ space: 12 }) {
          Row() {
            Text('快捷分流规则')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.ink)
            Blank()
            Text('取消')
              .fontSize(13)
              .fontColor(this.pal.mute)
              .onClick(() => { this.showActionModal = false; })
          }
          .width('100%')

          Column({ space: 4 }) {
            Row({ space: 6 }) {
              Text(this.actionCurrentTag)
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.getRouteColor(this.actionCurrentTag))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor(this.pal.card)
                .borderRadius(5)
              Text(this.actionTarget)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.pal.ink)
                .layoutWeight(1)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')

            Text(`当前命中: ${this.actionRuleSummary || '未知'} · ${this.actionIsIp ? 'IP 地址' : '域名'}`)
              .fontSize(11)
              .fontColor(this.pal.mute)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(10)
          .backgroundColor(this.pal.paper2)
          .borderRadius(10)

          Button('加入直连规则 (DIRECT)')
            .width('100%')
            .height(42)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal.good)
            .backgroundColor(this.pal.card)
            .borderRadius(10)
            .border({ width: 1, color: this.pal.hair })
            .onClick(() => {
              this.showActionModal = false;
              this.onQuickAddRule(this.actionTarget, this.actionIsIp, 'DIRECT');
            })

          Button('加入代理规则 (PROXY)')
            .width('100%')
            .height(42)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal.routeDefault)
            .backgroundColor(this.pal.card)
            .borderRadius(10)
            .border({ width: 1, color: this.pal.hair })
            .onClick(() => {
              this.showActionModal = false;
              this.onQuickAddRule(this.actionTarget, this.actionIsIp, 'PROXY');
            })

          Button('加入拦截规则 (REJECT)')
            .width('100%')
            .height(42)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.pal.signal)
            .backgroundColor(this.pal.card)
            .borderRadius(10)
            .border({ width: 1, color: this.pal.hair })
            .onClick(() => {
              this.showActionModal = false;
              this.onQuickAddRule(this.actionTarget, this.actionIsIp, 'REJECT');
            })

          Divider().color(this.pal.hair2)

          Button('仅断开此连接')
            .width('100%')
            .height(38)
            .fontSize(13)
            .fontColor(this.pal.mute)
            .backgroundColor(this.pal.paper2)
            .borderRadius(10)
            .onClick(() => {
              this.showActionModal = false;
              this.onCloseConnection(this.actionConnId);
            })
        }
        .width('88%')
        .padding(18)
        .backgroundColor(this.pal.sheet)
        .borderRadius(16)
        .border({ width: 1, color: this.pal.hair })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#80000000')
      .justifyContent(FlexAlign.Center)
      .onClick(() => { this.showActionModal = false; })
    }
    }
    .width('100%')
    .height('100%')
  }
}
