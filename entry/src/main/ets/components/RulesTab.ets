import { promptAction } from '@kit.ArkUI';
import { CustomRuleItem, RuleProviderItem, RulesConfig } from '../model/Models';
import { createPresetRuleProviders } from '../service/ProfileStore';
import { PaperPalette } from '../theme/PaperTheme';

interface OptionDef {
  value: string;
  label: string;
}

@Component
export struct RulesTab {
  @Prop pal: PaperPalette;
  @Prop rulesConfig: RulesConfig;
  @Prop bottomAvoidVp: number = 0;

  onSaveRules: (next: RulesConfig) => void = () => {};
  onBack: () => void = () => {};

  @State subTab: number = 0; // 0: custom rules, 1: rule providers

  @State showAddRuleModal: boolean = false;
  @State newRuleType: string = 'DOMAIN-SUFFIX';
  @State newRuleValue: string = '';
  @State newRulePolicy: string = 'PROXY';

  @State showProviderModal: boolean = false;
  @State editingProviderId: string = '';
  @State providerNameInput: string = '';
  @State providerUrlInput: string = '';
  @State providerBehaviorInput: string = 'domain';
  @State providerPolicyInput: string = 'DIRECT';

  private readonly ruleTypes: OptionDef[] = [
    { value: 'DOMAIN-SUFFIX', label: '域名后缀' },
    { value: 'DOMAIN', label: '完整域名' },
    { value: 'DOMAIN-KEYWORD', label: '关键词' },
    { value: 'IP-CIDR', label: 'IP 段' }
  ];

  private readonly rulePolicies: OptionDef[] = [
    { value: 'PROXY', label: '走代理' },
    { value: 'DIRECT', label: '直连' },
    { value: 'REJECT', label: '拦截' }
  ];

  private readonly providerBehaviors: OptionDef[] = [
    { value: 'domain', label: 'domain' },
    { value: 'ipcidr', label: 'ipcidr' },
    { value: 'classical', label: 'classical' }
  ];

  private readonly presets: OptionDef[] = [
    { value: 'loyalsoldier_cdn', label: 'Loyalsoldier 镜像' },
    { value: 'loyalsoldier_github', label: 'Loyalsoldier 直连' },
    { value: 'metacubex_cdn', label: 'MetaCubeX 开源' }
  ];

  private cloneCustomRules(): CustomRuleItem[] {
    const out: CustomRuleItem[] = [];
    for (let i = 0; i < this.rulesConfig.customRules.length; i++) {
      const r = this.rulesConfig.customRules[i];
      out.push({
        id: r.id,
        enabled: r.enabled,
        ruleType: r.ruleType,
        value: r.value,
        policy: r.policy
      });
    }
    return out;
  }

  private cloneProviders(): RuleProviderItem[] {
    const out: RuleProviderItem[] = [];
    for (let i = 0; i < this.rulesConfig.ruleProviders.length; i++) {
      const rp = this.rulesConfig.ruleProviders[i];
      out.push({
        id: rp.id,
        name: rp.name,
        behavior: rp.behavior,
        url: rp.url,
        policy: rp.policy,
        enabled: rp.enabled
      });
    }
    return out;
  }

  private emitConfig(customRules: CustomRuleItem[], ruleProviders: RuleProviderItem[], finalPolicy: string): void {
    this.onSaveRules({
      customRules: customRules,
      ruleProviders: ruleProviders,
      finalPolicy: finalPolicy
    });
  }

  private getPolicyColor(policy: string): string {
    if (policy === 'DIRECT') {
      return this.pal.good;
    }
    if (policy === 'REJECT') {
      return this.pal.signal;
    }
    return this.pal.routeDefault;
  }

  private getPolicyLabel(policy: string): string {
    if (policy === 'DIRECT') {
      return '直连';
    }
    if (policy === 'REJECT') {
      return '拦截';
    }
    return '代理';
  }

  private getEnabledProviderCount(): number {
    let count = 0;
    for (let i = 0; i < this.rulesConfig.ruleProviders.length; i++) {
      if (this.rulesConfig.ruleProviders[i].enabled) {
        count++;
      }
    }
    return count;
  }

  private handleSaveNewRule(): void {
    const val = this.newRuleValue.trim();
    if (!val) {
      promptAction.showToast({ message: '请输入匹配的域名或 IP 段' });
      return;
    }
    const nextRules = this.cloneCustomRules();
    const item: CustomRuleItem = {
      id: `cr_${Date.now()}`,
      enabled: true,
      ruleType: this.newRuleType,
      value: val,
      policy: this.newRulePolicy
    };
    nextRules.unshift(item);
    this.showAddRuleModal = false;
    this.newRuleValue = '';
    this.emitConfig(nextRules, this.cloneProviders(), this.rulesConfig.finalPolicy);
  }

  private openAddProvider(): void {
    this.editingProviderId = '';
    this.providerNameInput = '';
    this.providerUrlInput = '';
    this.providerBehaviorInput = 'domain';
    this.providerPolicyInput = 'DIRECT';
    this.showProviderModal = true;
  }

  private openEditProvider(rp: RuleProviderItem): void {
    this.editingProviderId = rp.id;
    this.providerNameInput = rp.name;
    this.providerUrlInput = rp.url;
    this.providerBehaviorInput = rp.behavior;
    this.providerPolicyInput = rp.policy;
    this.showProviderModal = true;
  }

  private handleSaveProvider(): void {
    const name = this.providerNameInput.trim();
    const url = this.providerUrlInput.trim();
    if (!name) {
      promptAction.showToast({ message: '请输入规则集名称' });
      return;
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      promptAction.showToast({ message: '请输入有效的 http(s):// 规则地址' });
      return;
    }
    const nextProviders = this.cloneProviders();
    if (this.editingProviderId) {
      for (let i = 0; i < nextProviders.length; i++) {
        if (nextProviders[i].id === this.editingProviderId) {
          nextProviders[i].name = name;
          nextProviders[i].url = url;
          nextProviders[i].behavior = this.providerBehaviorInput;
          nextProviders[i].policy = this.providerPolicyInput;
          break;
        }
      }
    } else {
      const item: RuleProviderItem = {
        id: `rp_${Date.now()}`,
        name: name,
        behavior: this.providerBehaviorInput,
        url: url,
        policy: this.providerPolicyInput,
        enabled: true
      };
      nextProviders.push(item);
    }
    this.showProviderModal = false;
    this.emitConfig(this.cloneCustomRules(), nextProviders, this.rulesConfig.finalPolicy);
  }

  build() {
    Stack() {
      Column({ space: 12 }) {
        // Header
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
            Text('分流规则')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.ink)
          }
          Blank()
          Row({ space: 4 }) {
            Text('自定义')
              .fontSize(12)
              .fontWeight(this.subTab === 0 ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.subTab === 0 ? this.pal.ink : this.pal.mute)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(this.subTab === 0 ? this.pal.card : Color.Transparent)
              .borderRadius(8)
              .onClick(() => { this.subTab = 0; })

            Text('规则集')
              .fontSize(12)
              .fontWeight(this.subTab === 1 ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.subTab === 1 ? this.pal.ink : this.pal.mute)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(this.subTab === 1 ? this.pal.card : Color.Transparent)
              .borderRadius(8)
              .onClick(() => { this.subTab = 1; })
          }
          .padding(3)
          .backgroundColor(this.pal.paper2)
          .borderRadius(10)
          .border({ width: 1, color: this.pal.hair })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12 })

        if (this.subTab === 0) {
          Scroll() {
            Column({ space: 12 }) {
              // Final MATCH policy card
              Column({ space: 8 }) {
                Text('未命中兜底策略 (MATCH)')
                  .fontSize(13)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.pal.ink)
                Row({ space: 8 }) {
                  ForEach([
                    { value: 'PROXY', label: '走代理 (PROXY)' } as OptionDef,
                    { value: 'DIRECT', label: '走直连 (DIRECT)' } as OptionDef
                  ], (opt: OptionDef) => {
                    Text(opt.label)
                      .layoutWeight(1)
                      .height(34)
                      .textAlign(TextAlign.Center)
                      .fontSize(12)
                      .fontWeight(this.rulesConfig.finalPolicy === opt.value ? FontWeight.Medium : FontWeight.Normal)
                      .fontColor(this.rulesConfig.finalPolicy === opt.value ? this.pal.ink : this.pal.mute)
                      .backgroundColor(this.rulesConfig.finalPolicy === opt.value ? this.pal.paper2 : Color.Transparent)
                      .borderRadius(8)
                      .border({
                        width: this.rulesConfig.finalPolicy === opt.value ? 1 : 0,
                        color: this.pal.hair
                      })
                      .onClick(() => {
                        this.emitConfig(this.cloneCustomRules(), this.cloneProviders(), opt.value);
                      })
                  }, (opt: OptionDef) => `${opt.value}_${this.rulesConfig.finalPolicy === opt.value ? 1 : 0}`)
                }
                .width('100%')
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(14)
              .backgroundColor(this.pal.card)
              .borderRadius(14)
              .border({ width: 1, color: this.pal.hair })

              Row() {
                Text(`自定义规则（优先于规则集 · ${this.rulesConfig.customRules.length} 条）`)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.pal.ink2)
                Blank()
                Button('+ 添加规则')
                  .height(30)
                  .fontSize(12)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.pal.accentInk)
                  .backgroundColor(this.pal.accent)
                  .borderRadius(999)
                  .onClick(() => { this.showAddRuleModal = true; })
              }
              .width('100%')

              if (this.rulesConfig.customRules.length === 0) {
                Column({ space: 6 }) {
                  Text('暂无自定义规则')
                    .fontSize(14)
                    .fontColor(this.pal.mute)
                  Text('可在这里添加指定域名或 IP 走代理/直连/拦截，或在「活动监控」中一键加入。')
                    .fontSize(11)
                    .fontColor(this.pal.mute)
                    .textAlign(TextAlign.Center)
                }
                .width('100%')
                .padding(24)
                .backgroundColor(this.pal.card)
                .borderRadius(14)
                .border({ width: 1, color: this.pal.hair })
              } else {
                Column({ space: 8 }) {
                  ForEach(this.rulesConfig.customRules, (r: CustomRuleItem) => {
                    Row({ space: 10 }) {
                      Column({ space: 4 }) {
                        Row({ space: 6 }) {
                          Text(r.ruleType)
                            .fontSize(10)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(this.pal.ink2)
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .backgroundColor(this.pal.paper2)
                            .borderRadius(5)
                          Text(this.getPolicyLabel(r.policy))
                            .fontSize(10)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(this.getPolicyColor(r.policy))
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .backgroundColor(this.pal.paper2)
                            .borderRadius(5)
                        }
                        Text(r.value)
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(r.enabled ? this.pal.ink : this.pal.mute)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)

                      Text('删除')
                        .fontSize(11)
                        .fontColor(this.pal.signal)
                        .onClick(() => {
                          const next = this.cloneCustomRules().filter((item: CustomRuleItem) => item.id !== r.id);
                          this.emitConfig(next, this.cloneProviders(), this.rulesConfig.finalPolicy);
                        })

                      Toggle({ type: ToggleType.Switch, isOn: r.enabled })
                        .selectedColor(this.pal.good)
                        .onChange((v: boolean) => {
                          const next = this.cloneCustomRules();
                          for (let i = 0; i < next.length; i++) {
                            if (next[i].id === r.id) {
                              next[i].enabled = v;
                              break;
                            }
                          }
                          this.emitConfig(next, this.cloneProviders(), this.rulesConfig.finalPolicy);
                        })
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.pal.card)
                    .borderRadius(12)
                    .border({ width: 1, color: this.pal.hair })
                  }, (r: CustomRuleItem) => `${r.id}_${r.enabled ? 1 : 0}_${r.policy}_${r.value}`)
                }
                .width('100%')
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 16 + this.bottomAvoidVp })
          }
          .layoutWeight(1)
          .width('100%')
          .align(Alignment.Top)
          .scrollBar(BarState.Off)
        } else {
          Scroll() {
            Column({ space: 12 }) {
              // Presets card
              Column({ space: 8 }) {
                Text('一键替换开源规则源')
                  .fontSize(13)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.pal.ink)
                Text('点击下方预设可整体替换当前远程规则集，也可单独编辑任意一条的 URL。')
                  .fontSize(11)
                  .fontColor(this.pal.mute)
                Row({ space: 6 }) {
                  ForEach(this.presets, (preset: OptionDef) => {
                    Text(preset.label)
                      .layoutWeight(1)
                      .height(34)
                      .textAlign(TextAlign.Center)
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.pal.ink)
                      .backgroundColor(this.pal.paper2)
                      .borderRadius(8)
                      .border({ width: 1, color: this.pal.hair })
                      .onClick(() => {
                        const replaced = createPresetRuleProviders(preset.value);
                        this.emitConfig(this.cloneCustomRules(), replaced, this.rulesConfig.finalPolicy);
                        promptAction.showToast({ message: `已切换为 ${preset.label}` });
                      })
                  }, (preset: OptionDef) => preset.value)
                }
                .width('100%')
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(14)
              .backgroundColor(this.pal.card)
              .borderRadius(14)
              .border({ width: 1, color: this.pal.hair })

              Row() {
                Text(`远程规则集 (${this.getEnabledProviderCount()}/${this.rulesConfig.ruleProviders.length} 启用)`)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.pal.ink2)
                Blank()
                Button('+ 添加规则集')
                  .height(30)
                  .fontSize(12)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.pal.accentInk)
                  .backgroundColor(this.pal.accent)
                  .borderRadius(999)
                  .onClick(() => { this.openAddProvider(); })
              }
              .width('100%')

              if (this.rulesConfig.ruleProviders.length === 0) {
                Column({ space: 6 }) {
                  Text('暂无远程规则集')
                    .fontSize(14)
                    .fontColor(this.pal.mute)
                  Text('可点击上方开源预设恢复，或手动添加自己的 Clash rule-provider 地址。')
                    .fontSize(11)
                    .fontColor(this.pal.mute)
                    .textAlign(TextAlign.Center)
                }
                .width('100%')
                .padding(24)
                .backgroundColor(this.pal.card)
                .borderRadius(14)
                .border({ width: 1, color: this.pal.hair })
              } else {
                Column({ space: 8 }) {
                  ForEach(this.rulesConfig.ruleProviders, (rp: RuleProviderItem) => {
                    Column({ space: 8 }) {
                      Row({ space: 8 }) {
                        Column({ space: 3 }) {
                          Row({ space: 6 }) {
                            Text(rp.name)
                              .fontSize(14)
                              .fontWeight(FontWeight.Bold)
                              .fontColor(rp.enabled ? this.pal.ink : this.pal.mute)
                            Text(rp.behavior)
                              .fontSize(10)
                              .fontColor(this.pal.ink2)
                              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                              .backgroundColor(this.pal.paper2)
                              .borderRadius(5)
                            Text(this.getPolicyLabel(rp.policy))
                              .fontSize(10)
                              .fontWeight(FontWeight.Bold)
                              .fontColor(this.getPolicyColor(rp.policy))
                              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                              .backgroundColor(this.pal.paper2)
                              .borderRadius(5)
                          }
                          Text(rp.url)
                            .fontSize(11)
                            .fontColor(this.pal.mute)
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                        }
                        .alignItems(HorizontalAlign.Start)
                        .layoutWeight(1)

                        Toggle({ type: ToggleType.Switch, isOn: rp.enabled })
                          .selectedColor(this.pal.good)
                          .onChange((v: boolean) => {
                            const next = this.cloneProviders();
                            for (let i = 0; i < next.length; i++) {
                              if (next[i].id === rp.id) {
                                next[i].enabled = v;
                                break;
                              }
                            }
                            this.emitConfig(this.cloneCustomRules(), next, this.rulesConfig.finalPolicy);
                          })
                      }
                      .width('100%')

                      Divider().color(this.pal.hair2)

                      Row({ space: 14 }) {
                        Text('编辑地址')
                          .fontSize(12)
                          .fontColor(this.pal.routeDefault)
                          .onClick(() => { this.openEditProvider(rp); })
                        Blank()
                        Text('删除')
                          .fontSize(12)
                          .fontColor(this.pal.signal)
                          .onClick(() => {
                            const next = this.cloneProviders().filter((item: RuleProviderItem) => item.id !== rp.id);
                            this.emitConfig(this.cloneCustomRules(), next, this.rulesConfig.finalPolicy);
                          })
                      }
                      .width('100%')
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.pal.card)
                    .borderRadius(12)
                    .border({ width: 1, color: this.pal.hair })
                  }, (rp: RuleProviderItem) =>
                    `${rp.id}_${rp.enabled ? 1 : 0}_${rp.url}_${rp.policy}_${rp.behavior}_${rp.name}`
                  )
                }
                .width('100%')
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 16 + this.bottomAvoidVp })
          }
          .layoutWeight(1)
          .width('100%')
          .align(Alignment.Top)
          .scrollBar(BarState.Off)
        }
      }
      .width('100%')
      .height('100%')

      // Add custom rule modal
      if (this.showAddRuleModal) {
        Column() {
          Column({ space: 12 }) {
            Row() {
              Text('添加自定义规则')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.pal.ink)
              Blank()
              Text('取消')
                .fontSize(13)
                .fontColor(this.pal.mute)
                .onClick(() => { this.showAddRuleModal = false; })
            }
            .width('100%')

            Row({ space: 6 }) {
              ForEach(this.ruleTypes, (rt: OptionDef) => {
                Text(rt.label)
                  .layoutWeight(1)
                  .textAlign(TextAlign.Center)
                  .fontSize(11)
                  .padding({ top: 7, bottom: 7 })
                  .fontColor(this.newRuleType === rt.value ? this.pal.ink : this.pal.mute)
                  .backgroundColor(this.newRuleType === rt.value ? this.pal.card : Color.Transparent)
                  .borderRadius(8)
                  .onClick(() => { this.newRuleType = rt.value; })
              }, (rt: OptionDef) => `${rt.value}_${this.newRuleType === rt.value ? 1 : 0}`)
            }
            .padding(3)
            .backgroundColor(this.pal.paper2)
            .borderRadius(10)

            TextInput({
              placeholder: this.newRuleType === 'IP-CIDR' ? '例如 1.1.1.1/32 或 10.0.0.0/8' : '例如 openai.com 或 google.com',
              text: this.newRuleValue
            })
              .height(40)
              .fontSize(13)
              .fontColor(this.pal.ink)
              .placeholderColor(this.pal.mute)
              .backgroundColor(this.pal.paper2)
              .borderRadius(8)
              .onChange((v: string) => { this.newRuleValue = v; })

            Row({ space: 6 }) {
              ForEach(this.rulePolicies, (pol: OptionDef) => {
                Text(pol.label)
                  .layoutWeight(1)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .padding({ top: 7, bottom: 7 })
                  .fontColor(this.newRulePolicy === pol.value ? this.pal.ink : this.pal.mute)
                  .backgroundColor(this.newRulePolicy === pol.value ? this.pal.card : Color.Transparent)
                  .borderRadius(8)
                  .onClick(() => { this.newRulePolicy = pol.value; })
              }, (pol: OptionDef) => `${pol.value}_${this.newRulePolicy === pol.value ? 1 : 0}`)
            }
            .padding(3)
            .backgroundColor(this.pal.paper2)
            .borderRadius(10)

            Button('保存规则')
              .width('100%')
              .height(40)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.accentInk)
              .backgroundColor(this.pal.accent)
              .borderRadius(10)
              .onClick(() => { this.handleSaveNewRule(); })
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

      // Add / Edit provider modal
      if (this.showProviderModal) {
        Column() {
          Column({ space: 12 }) {
            Row() {
              Text(this.editingProviderId ? '编辑规则集' : '添加规则集')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.pal.ink)
              Blank()
              Text('取消')
                .fontSize(13)
                .fontColor(this.pal.mute)
                .onClick(() => { this.showProviderModal = false; })
            }
            .width('100%')

            TextInput({ placeholder: '规则集名称（英文/数字/下划线）', text: this.providerNameInput })
              .height(40)
              .fontSize(13)
              .fontColor(this.pal.ink)
              .placeholderColor(this.pal.mute)
              .backgroundColor(this.pal.paper2)
              .borderRadius(8)
              .onChange((v: string) => { this.providerNameInput = v; })

            TextInput({ placeholder: 'https://... 开源规则地址', text: this.providerUrlInput })
              .height(40)
              .fontSize(12)
              .fontColor(this.pal.ink)
              .placeholderColor(this.pal.mute)
              .backgroundColor(this.pal.paper2)
              .borderRadius(8)
              .onChange((v: string) => { this.providerUrlInput = v; })

            Row({ space: 6 }) {
              ForEach(this.providerBehaviors, (b: OptionDef) => {
                Text(b.label)
                  .layoutWeight(1)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .padding({ top: 7, bottom: 7 })
                  .fontColor(this.providerBehaviorInput === b.value ? this.pal.ink : this.pal.mute)
                  .backgroundColor(this.providerBehaviorInput === b.value ? this.pal.card : Color.Transparent)
                  .borderRadius(8)
                  .onClick(() => { this.providerBehaviorInput = b.value; })
              }, (b: OptionDef) => `${b.value}_${this.providerBehaviorInput === b.value ? 1 : 0}`)
            }
            .padding(3)
            .backgroundColor(this.pal.paper2)
            .borderRadius(10)

            Row({ space: 6 }) {
              ForEach(this.rulePolicies, (pol: OptionDef) => {
                Text(pol.label)
                  .layoutWeight(1)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .padding({ top: 7, bottom: 7 })
                  .fontColor(this.providerPolicyInput === pol.value ? this.pal.ink : this.pal.mute)
                  .backgroundColor(this.providerPolicyInput === pol.value ? this.pal.card : Color.Transparent)
                  .borderRadius(8)
                  .onClick(() => { this.providerPolicyInput = pol.value; })
              }, (pol: OptionDef) => `${pol.value}_${this.providerPolicyInput === pol.value ? 1 : 0}`)
            }
            .padding(3)
            .backgroundColor(this.pal.paper2)
            .borderRadius(10)

            Button('保存规则集')
              .width('100%')
              .height(40)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.accentInk)
              .backgroundColor(this.pal.accent)
              .borderRadius(10)
              .onClick(() => { this.handleSaveProvider(); })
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
    }
    .width('100%')
    .height('100%')
  }
}
