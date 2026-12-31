import { promptAction } from '@kit.ArkUI';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import {
  formatBytes,
  ProfileItem,
  ProxyModeValue,
  ProxyNodeInfo
} from '../model/Models';
import { ProfileStore } from '../service/ProfileStore';
import { PaperPalette } from '../theme/PaperTheme';

interface ModeOption {
  value: string;
  label: string;
}

@Component
struct ActiveNodesPanel {
  @Prop pal: PaperPalette;
  @Prop isConnected: boolean;
  @Prop activeGroup: string;
  @Prop currentProxy: string;
  @Prop nodes: ProxyNodeInfo[];
  @Prop isTestingAll: boolean = false;

  onSelectProxy: (groupName: string, proxyName: string) => void = () => {};
  onTestDelay: (proxyName: string) => void = () => {};
  onTestAll: () => void = () => {};
  onRefresh: () => void = () => {};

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
    if (delay === -2 || delay === 0) {
      return this.pal.mute;
    }
    if (delay < 0) {
      return this.pal.signal;
    }
    if (delay < 150) {
      return this.pal.good;
    }
    if (delay < 400) {
      return this.pal.warn;
    }
    return this.pal.signal;
  }

  build() {
    Column({ space: 8 }) {
      Divider().color(this.pal.hair2)

      Row({ space: 8 }) {
        Text(`当前: ${this.currentProxy || '未选择'}`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pal.ink2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(`${this.nodes.length} 节点`)
          .fontSize(11)
          .fontColor(this.pal.mute)
        if (this.nodes.length > 0) {
          Button(this.isTestingAll ? '测速中...' : '全部测速')
            .height(28)
            .fontSize(11)
            .fontColor(this.pal.ink)
            .backgroundColor(this.pal.paper2)
            .borderRadius(999)
            .border({ width: 1, color: this.pal.hair })
            .enabled(!this.isTestingAll)
            .onClick(() => { this.onTestAll(); })
        }
      }
      .width('100%')

      if (!this.isConnected && this.nodes.length > 0) {
        Text('未启动 VPN · 可直接测速并预选节点')
          .fontSize(11)
          .fontColor(this.pal.mute)
          .width('100%')
      }

      if (this.nodes.length === 0) {
        Row({ space: 10 }) {
          Text('暂无可用节点')
            .fontSize(12)
            .fontColor(this.pal.mute)
            .layoutWeight(1)
          Button('刷新')
            .height(28)
            .fontSize(11)
            .fontColor(this.pal.ink)
            .backgroundColor(this.pal.paper2)
            .borderRadius(999)
            .border({ width: 1, color: this.pal.hair })
            .onClick(() => { this.onRefresh(); })
        }
        .width('100%')
        .padding({ top: 4, bottom: 4 })
      } else {
        Column({ space: 6 }) {
          ForEach(this.nodes, (node: ProxyNodeInfo) => {
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Row({ space: 6 }) {
                  if (this.currentProxy === node.name) {
                    Circle({ width: 7, height: 7 }).fill(this.pal.good)
                  }
                  Text(node.name)
                    .fontSize(13)
                    .fontWeight(this.currentProxy === node.name ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.pal.ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                Text(node.type || 'Proxy')
                  .fontSize(10)
                  .fontColor(this.pal.mute)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              .onClick(() => {
                this.onSelectProxy(this.activeGroup, node.name);
              })

              Text(this.getDelayText(node.delay))
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getDelayColor(node.delay))
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .backgroundColor(this.pal.paper2)
                .borderRadius(7)
                .onClick(() => {
                  if (node.delay !== -2) {
                    this.onTestDelay(node.name);
                  }
                })
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .backgroundColor(this.pal.paper)
            .borderRadius(10)
            .border({
              width: this.currentProxy === node.name ? 1.5 : 1,
              color: this.currentProxy === node.name ? this.pal.ink : this.pal.hair2
            })
          }, (node: ProxyNodeInfo) => `${node.name}_${node.delay}_${this.currentProxy === node.name ? 1 : 0}`)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ top: 4 })
  }
}

@Component
export struct HomeTab {
  @Prop pal: PaperPalette;
  @Prop isConnected: boolean;
  @Prop isConnecting: boolean;
  @Prop currentMode: string;
  @Prop profiles: ProfileItem[];
  @Prop activeProfileId: string;
  @Prop activeGroup: string;
  @Prop currentProxy: string;
  @Prop nodes: ProxyNodeInfo[];
  @Prop isTestingAll: boolean = false;
  @Prop activeProfile: ProfileItem | undefined;

  onToggleVpn: () => void = () => {};
  onSelectMode: (mode: string) => void = () => {};
  onReloadProfiles: () => void = () => {};
  onActivateProfile: (id: string) => void = () => {};
  onMetaChanged: () => void = () => {};
  onSelectProxy: (groupName: string, proxyName: string) => void = () => {};
  onTestDelay: (proxyName: string) => void = () => {};
  onTestAll: () => void = () => {};
  onRefreshNodes: () => void = () => {};

  @State isExpanded: boolean = true;
  @State showAddModal: boolean = false;
  @State addMode: number = 0;
  @State inputName: string = '';
  @State inputLinks: string = '';
  @State inputUrl: string = '';
  @State inputYaml: string = '';
  @State isBusy: boolean = false;

  @State editingId: string = '';
  @State editName: string = '';
  @State editYaml: string = '';
  @State showEditModal: boolean = false;

  @State showRenameModal: boolean = false;
  @State renamingId: string = '';
  @State renameInput: string = '';

  private readonly modes: ModeOption[] = [
    { value: ProxyModeValue.RULE, label: '规则' },
    { value: ProxyModeValue.GLOBAL, label: '全局' },
    { value: ProxyModeValue.DIRECT, label: '直连' }
  ];

  private getModeDesc(): string {
    if (this.currentMode === ProxyModeValue.GLOBAL) {
      return '全局模式：全部流量直接走当前节点';
    }
    if (this.currentMode === ProxyModeValue.DIRECT) {
      return '直连模式：全部流量不经过代理节点';
    }
    return '规则模式：已加载 Loyalsoldier 开源分流规则（国内直连 / 海外代理）';
  }

  private formatDate(ts: number): string {
    if (!ts) {
      return '';
    }
    const d = new Date(ts);
    const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    return `${d.getMonth() + 1}/${d.getDate()} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
  }

  private async handleAddSubmit(): Promise<void> {
    if (this.isBusy) {
      return;
    }
    this.isBusy = true;
    try {
      const store = ProfileStore.getInstance();
      if (this.addMode === 0) {
        if (!this.inputLinks.trim()) {
          promptAction.showToast({ message: '请粘贴 vless:// 等节点链接' });
          return;
        }
        store.addShareLinksProfile(this.inputName, this.inputLinks);
        promptAction.showToast({ message: '节点导入成功' });
      } else if (this.addMode === 1) {
        const trimmedUrl = this.inputUrl.trim();
        if (!trimmedUrl) {
          promptAction.showToast({ message: '请输入订阅链接' });
          return;
        }
        if (store.isShareLinkText(trimmedUrl)) {
          store.addShareLinksProfile(this.inputName, trimmedUrl);
          promptAction.showToast({ message: '节点导入成功' });
        } else {
          await store.addSubscriptionProfile(this.inputName, trimmedUrl);
          promptAction.showToast({ message: '订阅导入成功' });
        }
      } else {
        if (!this.inputYaml.trim()) {
          promptAction.showToast({ message: '请粘贴 YAML 配置' });
          return;
        }
        store.addLocalProfile(this.inputName, this.inputYaml);
        promptAction.showToast({ message: '配置导入成功' });
      }
      this.showAddModal = false;
      this.inputName = '';
      this.inputLinks = '';
      this.inputUrl = '';
      this.inputYaml = '';
      this.isExpanded = true;
      this.onReloadProfiles();
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: err.message });
    } finally {
      this.isBusy = false;
    }
  }

  private async handlePickLocalFile(): Promise<void> {
    try {
      const docPicker = new picker.DocumentViewPicker();
      const uris = await docPicker.select({ maxSelectNumber: 1 });
      if (!uris || uris.length === 0) {
        return;
      }
      const uri = uris[0];
      const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      const stat = fileIo.statSync(file.fd);
      const buf = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      const decoder = new util.TextDecoder('utf-8');
      const yamlText = decoder.decodeToString(new Uint8Array(buf));
      const parts = uri.split('/');
      const rawName = parts[parts.length - 1] || '导入配置';
      ProfileStore.getInstance().addLocalProfile(decodeURIComponent(rawName), yamlText);
      this.isExpanded = true;
      this.onReloadProfiles();
      promptAction.showToast({ message: '文件导入成功' });
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `导入失败: ${err.message}` });
    }
  }

  private async handleRefreshSub(id: string): Promise<void> {
    try {
      await ProfileStore.getInstance().refreshSubscription(id);
      this.onReloadProfiles();
      promptAction.showToast({ message: '订阅已更新' });
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `更新失败: ${err.message}` });
    }
  }

  private openRename(p: ProfileItem): void {
    this.renamingId = p.id;
    this.renameInput = p.name;
    this.showRenameModal = true;
  }

  private saveRename(): void {
    try {
      ProfileStore.getInstance().renameProfile(this.renamingId, this.renameInput);
      this.showRenameModal = false;
      this.onMetaChanged();
      promptAction.showToast({ message: '已重命名' });
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: err.message });
    }
  }

  private openEditor(p: ProfileItem): void {
    this.editingId = p.id;
    this.editName = p.name;
    this.editYaml = ProfileStore.getInstance().readProfileYaml(p.id);
    this.showEditModal = true;
  }

  private saveEditor(): void {
    try {
      ProfileStore.getInstance().updateProfileYaml(this.editingId, this.editName, this.editYaml);
      this.showEditModal = false;
      this.onReloadProfiles();
      promptAction.showToast({ message: '配置已保存' });
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: err.message });
    }
  }

  build() {
    Stack() {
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
                Text(this.isConnected ? '已接管 · 代理运行中' : '未连接 · 待命中')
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
            Row({ space: 10 }) {
              Column({ space: 3 }) {
                Text('当前配置')
                  .fontSize(11)
                  .fontColor(this.pal.mute)
                Text(this.activeProfile ? this.activeProfile.name : '未选择配置')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.pal.ink)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(`节点: ${this.currentProxy || (this.nodes.length > 0 ? this.nodes[0].name : '暂无节点')}`)
                  .fontSize(11)
                  .fontColor(this.pal.ink2)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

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

          // Nodes & Subscriptions section header
          Row({ space: 8 }) {
            Text('节点与订阅')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.ink)
            Blank()
            Button('文件')
              .height(30)
              .fontSize(12)
              .fontColor(this.pal.ink)
              .backgroundColor(this.pal.paper2)
              .borderRadius(999)
              .border({ width: 1, color: this.pal.hair })
              .onClick(() => { this.handlePickLocalFile(); })

            Button('+ 添加')
              .height(30)
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.accentInk)
              .backgroundColor(this.pal.accent)
              .borderRadius(999)
              .onClick(() => { this.showAddModal = true; })
          }
          .width('100%')
          .padding({ top: 4 })

          // Accordion Profile Cards
          Column({ space: 10 }) {
            ForEach(this.profiles, (p: ProfileItem) => {
              Column({ space: 8 }) {
                Row({ space: 8 }) {
                  Column({ space: 2 }) {
                    Row({ space: 6 }) {
                      if (p.id === this.activeProfileId) {
                        Circle({ width: 7, height: 7 }).fill(this.pal.good)
                      }
                      Text(p.name)
                        .fontSize(15)
                        .fontWeight(p.id === this.activeProfileId ? FontWeight.Bold : FontWeight.Medium)
                        .fontColor(this.pal.ink)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    Text(`${p.isSubscription ? '订阅链接' : '本地配置'} · 更新于 ${this.formatDate(p.updatedAt)}`)
                      .fontSize(11)
                      .fontColor(this.pal.mute)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  if (p.id === this.activeProfileId) {
                    Text('使用中')
                      .fontSize(11)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.pal.good)
                      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .backgroundColor(this.pal.paper2)
                      .borderRadius(6)
                  }

                  Text(p.id === this.activeProfileId && this.isExpanded ? '▾' : '▸')
                    .fontSize(15)
                    .fontColor(this.pal.mute)
                    .padding({ left: 4 })
                }
                .width('100%')
                .onClick(() => {
                  if (p.id === this.activeProfileId) {
                    this.isExpanded = !this.isExpanded;
                  } else {
                    this.isExpanded = true;
                    this.onActivateProfile(p.id);
                  }
                })

                if (p.totalBytes > 0) {
                  Column({ space: 4 }) {
                    Progress({
                      value: Math.min(p.uploadBytes + p.downloadBytes, p.totalBytes),
                      total: p.totalBytes,
                      type: ProgressType.Linear
                    })
                      .color(this.pal.routeDefault)
                      .backgroundColor(this.pal.paper2)
                      .height(4)
                    Text(`已用 ${formatBytes(p.uploadBytes + p.downloadBytes)} / ${formatBytes(p.totalBytes)}`)
                      .fontSize(11)
                      .fontColor(this.pal.mute)
                  }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                }

                Row({ space: 14 }) {
                  if (p.isSubscription) {
                    Text('刷新')
                      .fontSize(12)
                      .fontColor(this.pal.routeDefault)
                      .onClick(() => { this.handleRefreshSub(p.id); })
                  }
                  Text('重命名')
                    .fontSize(12)
                    .fontColor(this.pal.ink2)
                    .onClick(() => { this.openRename(p); })
                  Text('编辑 YAML')
                    .fontSize(12)
                    .fontColor(this.pal.ink2)
                    .onClick(() => { this.openEditor(p); })
                  Blank()
                  if (this.profiles.length > 1) {
                    Text('删除')
                      .fontSize(12)
                      .fontColor(this.pal.signal)
                      .onClick(() => {
                        ProfileStore.getInstance().deleteProfile(p.id);
                        this.onReloadProfiles();
                      })
                  }
                }
                .width('100%')

                if (p.id === this.activeProfileId && this.isExpanded) {
                  ActiveNodesPanel({
                    pal: this.pal,
                    isConnected: this.isConnected,
                    activeGroup: this.activeGroup,
                    currentProxy: this.currentProxy,
                    nodes: this.nodes,
                    isTestingAll: this.isTestingAll,
                    onSelectProxy: (g: string, n: string) => { this.onSelectProxy(g, n); },
                    onTestDelay: (n: string) => { this.onTestDelay(n); },
                    onTestAll: () => { this.onTestAll(); },
                    onRefresh: () => { this.onRefreshNodes(); }
                  })
                }
              }
              .width('100%')
              .padding(14)
              .backgroundColor(this.pal.card)
              .borderRadius(14)
              .border({
                width: p.id === this.activeProfileId ? 1.5 : 1,
                color: p.id === this.activeProfileId ? this.pal.ink : this.pal.hair
              })
            }, (p: ProfileItem) =>
              `${p.id}_${p.id === this.activeProfileId ? 1 : 0}_${p.id === this.activeProfileId && this.isExpanded ? 1 : 0}_${p.updatedAt}_${p.name}`
            )
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 20 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)

      // Add profile modal
      if (this.showAddModal) {
        Column() {
          Column({ space: 12 }) {
            Row() {
              Text('添加配置')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.pal.ink)
              Blank()
              Text('关闭')
                .fontSize(13)
                .fontColor(this.pal.mute)
                .onClick(() => { this.showAddModal = false; })
            }
            .width('100%')

            Row({ space: 6 }) {
              Text('节点链接')
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .fontSize(12)
                .padding({ top: 7, bottom: 7 })
                .fontColor(this.addMode === 0 ? this.pal.ink : this.pal.mute)
                .backgroundColor(this.addMode === 0 ? this.pal.card : Color.Transparent)
                .borderRadius(8)
                .onClick(() => { this.addMode = 0; })

              Text('订阅链接')
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .fontSize(12)
                .padding({ top: 7, bottom: 7 })
                .fontColor(this.addMode === 1 ? this.pal.ink : this.pal.mute)
                .backgroundColor(this.addMode === 1 ? this.pal.card : Color.Transparent)
                .borderRadius(8)
                .onClick(() => { this.addMode = 1; })

              Text('粘贴 YAML')
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .fontSize(12)
                .padding({ top: 7, bottom: 7 })
                .fontColor(this.addMode === 2 ? this.pal.ink : this.pal.mute)
                .backgroundColor(this.addMode === 2 ? this.pal.card : Color.Transparent)
                .borderRadius(8)
                .onClick(() => { this.addMode = 2; })
            }
            .padding(3)
            .backgroundColor(this.pal.paper2)
            .borderRadius(10)

            TextInput({ placeholder: '配置名称（可选）', text: this.inputName })
              .height(40)
              .fontSize(13)
              .fontColor(this.pal.ink)
              .placeholderColor(this.pal.mute)
              .backgroundColor(this.pal.paper2)
              .borderRadius(10)
              .onChange((v: string) => { this.inputName = v; })

            if (this.addMode === 0) {
              TextArea({
                placeholder: '支持 vless://、vmess://、trojan://、ss://、hy2://、tuic://（可多行）',
                text: this.inputLinks
              })
                .height(140)
                .fontSize(12)
                .fontColor(this.pal.ink)
                .placeholderColor(this.pal.mute)
                .backgroundColor(this.pal.paper2)
                .borderRadius(10)
                .onChange((v: string) => { this.inputLinks = v; })
            } else if (this.addMode === 1) {
              TextInput({ placeholder: 'https://...（支持 Clash 或 V2Ray 订阅）', text: this.inputUrl })
                .height(42)
                .fontSize(13)
                .fontColor(this.pal.ink)
                .placeholderColor(this.pal.mute)
                .backgroundColor(this.pal.paper2)
                .borderRadius(10)
                .onChange((v: string) => { this.inputUrl = v; })
            } else {
              TextArea({ placeholder: '粘贴 Clash / mihomo YAML 配置...', text: this.inputYaml })
                .height(180)
                .fontSize(12)
                .fontColor(this.pal.ink)
                .placeholderColor(this.pal.mute)
                .backgroundColor(this.pal.paper2)
                .borderRadius(10)
                .onChange((v: string) => { this.inputYaml = v; })
            }

            Button(this.isBusy ? '校验导入中...' : '校验并导入')
              .width('100%')
              .height(42)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.accentInk)
              .backgroundColor(this.pal.accent)
              .borderRadius(10)
              .enabled(!this.isBusy)
              .onClick(() => { this.handleAddSubmit(); })
          }
          .width('92%')
          .padding(18)
          .backgroundColor(this.pal.sheet)
          .borderRadius(16)
          .border({ width: 1, color: this.pal.hair })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#80000000')
        .justifyContent(FlexAlign.Center)
      }

      // Rename modal
      if (this.showRenameModal) {
        Column() {
          Column({ space: 12 }) {
            Row() {
              Text('重命名配置')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.pal.ink)
              Blank()
              Text('取消')
                .fontSize(13)
                .fontColor(this.pal.mute)
                .onClick(() => { this.showRenameModal = false; })
            }
            .width('100%')

            TextInput({ placeholder: '输入新名称', text: this.renameInput })
              .height(40)
              .fontSize(13)
              .fontColor(this.pal.ink)
              .placeholderColor(this.pal.mute)
              .backgroundColor(this.pal.paper2)
              .borderRadius(8)
              .onChange((v: string) => { this.renameInput = v; })

            Button('保存')
              .width('100%')
              .height(40)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.accentInk)
              .backgroundColor(this.pal.accent)
              .borderRadius(10)
              .onClick(() => { this.saveRename(); })
          }
          .width('90%')
          .padding(18)
          .backgroundColor(this.pal.sheet)
          .borderRadius(16)
          .border({ width: 1, color: this.pal.hair })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#80000000')
        .justifyContent(FlexAlign.Center)
      }

      // Edit YAML modal
      if (this.showEditModal) {
        Column() {
          Column({ space: 12 }) {
            Row() {
              Text('编辑配置')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.pal.ink)
              Blank()
              Text('取消')
                .fontSize(13)
                .fontColor(this.pal.mute)
                .onClick(() => { this.showEditModal = false; })
            }
            .width('100%')

            TextInput({ placeholder: '名称', text: this.editName })
              .height(38)
              .fontSize(13)
              .fontColor(this.pal.ink)
              .backgroundColor(this.pal.paper2)
              .borderRadius(8)
              .onChange((v: string) => { this.editName = v; })

            TextArea({ text: this.editYaml })
              .height(260)
              .fontSize(12)
              .fontColor(this.pal.ink)
              .backgroundColor(this.pal.paper2)
              .borderRadius(8)
              .onChange((v: string) => { this.editYaml = v; })

            Button('校验并保存')
              .width('100%')
              .height(40)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.accentInk)
              .backgroundColor(this.pal.accent)
              .borderRadius(10)
              .onClick(() => { this.saveEditor(); })
          }
          .width('94%')
          .padding(18)
          .backgroundColor(this.pal.sheet)
          .borderRadius(16)
          .border({ width: 1, color: this.pal.hair })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#80000000')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
  }
}
