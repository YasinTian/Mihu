import { promptAction } from '@kit.ArkUI';
import { AppSplitConfig, PresetHarmonyApp } from '../model/Models';
import { PRESET_HARMONY_APPS } from '../service/ProfileStore';
import { PaperPalette } from '../theme/PaperTheme';

interface SplitModeOption {
  value: string;
  label: string;
}

@Component
export struct AppSplitTab {
  @Prop pal: PaperPalette;
  @Prop appSplitConfig: AppSplitConfig;
  @Prop bottomAvoidVp: number = 0;

  onSaveAppSplit: (next: AppSplitConfig) => void = () => {};
  onBack: () => void = () => {};

  @State customBundleInput: string = '';

  private readonly modes: SplitModeOption[] = [
    { value: 'all', label: '全部代理' },
    { value: 'bypass', label: '绕过已选' },
    { value: 'only', label: '仅代理已选' }
  ];

  private cloneApps(): string[] {
    const out: string[] = [];
    for (let i = 0; i < this.appSplitConfig.apps.length; i++) {
      out.push(this.appSplitConfig.apps[i]);
    }
    return out;
  }

  private getModeDesc(): string {
    if (this.appSplitConfig.mode === 'bypass') {
      return '绕过模式：已选应用直连不走 VPN，其余所有应用均走 VPN（修改后需重连生效）。';
    }
    if (this.appSplitConfig.mode === 'only') {
      return '仅代理模式：仅已选应用走 VPN，其余所有应用直连（若列表为空则回退全部代理）。';
    }
    return '全部代理：除 Mihu 自身外，设备所有应用均通过 VPN 分流规则转发。';
  }

  private isAppSelected(bundleName: string): boolean {
    for (let i = 0; i < this.appSplitConfig.apps.length; i++) {
      if (this.appSplitConfig.apps[i] === bundleName) {
        return true;
      }
    }
    return false;
  }

  private toggleApp(bundleName: string, enabled: boolean): void {
    const nextApps = this.cloneApps().filter((b: string) => b !== bundleName);
    if (enabled) {
      if (nextApps.length >= 256) {
        promptAction.showToast({ message: '最多支持配置 256 个应用' });
        return;
      }
      nextApps.push(bundleName);
    }
    this.onSaveAppSplit({
      mode: this.appSplitConfig.mode,
      apps: nextApps
    });
  }

  private addCustomBundle(): void {
    const pkg = this.customBundleInput.trim();
    if (!pkg) {
      promptAction.showToast({ message: '请输入应用包名' });
      return;
    }
    if (this.isAppSelected(pkg)) {
      promptAction.showToast({ message: '该应用已在列表中' });
      return;
    }
    if (this.appSplitConfig.apps.length >= 256) {
      promptAction.showToast({ message: '最多支持配置 256 个应用' });
      return;
    }
    const nextApps = this.cloneApps();
    nextApps.unshift(pkg);
    this.customBundleInput = '';
    this.onSaveAppSplit({
      mode: this.appSplitConfig.mode,
      apps: nextApps
    });
  }

  private getPresetName(bundleName: string): string {
    for (let i = 0; i < PRESET_HARMONY_APPS.length; i++) {
      if (PRESET_HARMONY_APPS[i].bundleName === bundleName) {
        return PRESET_HARMONY_APPS[i].name;
      }
    }
    return '自定义应用';
  }

  build() {
    Column({ space: 12 }) {
      // Header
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
        Text('应用分流')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.pal.ink)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12 })

      Scroll() {
        Column({ space: 12 }) {
          // Mode selector
          Column({ space: 10 }) {
            Text('分流模式')
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal.ink)

            Row({ space: 6 }) {
              ForEach(this.modes, (m: SplitModeOption) => {
                Text(m.label)
                  .layoutWeight(1)
                  .height(34)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontWeight(this.appSplitConfig.mode === m.value ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.appSplitConfig.mode === m.value ? this.pal.ink : this.pal.mute)
                  .backgroundColor(this.appSplitConfig.mode === m.value ? this.pal.paper2 : Color.Transparent)
                  .borderRadius(8)
                  .border({
                    width: this.appSplitConfig.mode === m.value ? 1 : 0,
                    color: this.pal.hair
                  })
                  .onClick(() => {
                    this.onSaveAppSplit({
                      mode: m.value,
                      apps: this.cloneApps()
                    });
                  })
              }, (m: SplitModeOption) => `${m.value}_${this.appSplitConfig.mode === m.value ? 1 : 0}`)
            }
            .width('100%')

            Text(this.getModeDesc())
              .fontSize(11)
              .fontColor(this.pal.mute)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(14)
          .backgroundColor(this.pal.card)
          .borderRadius(14)
          .border({ width: 1, color: this.pal.hair })

          if (this.appSplitConfig.mode !== 'all') {
            // Manual bundleName input
            Column({ space: 8 }) {
              Text('手动添加包名')
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.pal.ink)
              Row({ space: 8 }) {
                TextInput({ placeholder: '输入应用包名，如 com.tencent.wechat', text: this.customBundleInput })
                  .layoutWeight(1)
                  .height(38)
                  .fontSize(12)
                  .fontColor(this.pal.ink)
                  .placeholderColor(this.pal.mute)
                  .backgroundColor(this.pal.paper2)
                  .borderRadius(8)
                  .onChange((v: string) => { this.customBundleInput = v; })
                Button('添加')
                  .height(38)
                  .fontSize(12)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.pal.accentInk)
                  .backgroundColor(this.pal.accent)
                  .borderRadius(8)
                  .onClick(() => { this.addCustomBundle(); })
              }
              .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(14)
            .backgroundColor(this.pal.card)
            .borderRadius(14)
            .border({ width: 1, color: this.pal.hair })

            // Selected apps summary
            if (this.appSplitConfig.apps.length > 0) {
              Column({ space: 8 }) {
                Row() {
                  Text(`已选应用 (${this.appSplitConfig.apps.length}/256)`)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.pal.ink2)
                  Blank()
                  Text('清空')
                    .fontSize(12)
                    .fontColor(this.pal.signal)
                    .onClick(() => {
                      this.onSaveAppSplit({
                        mode: this.appSplitConfig.mode,
                        apps: []
                      });
                    })
                }
                .width('100%')

                Column({ space: 6 }) {
                  ForEach(this.appSplitConfig.apps, (pkg: string) => {
                    Row({ space: 8 }) {
                      Column({ space: 2 }) {
                        Text(this.getPresetName(pkg))
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.pal.ink)
                        Text(pkg)
                          .fontSize(11)
                          .fontColor(this.pal.mute)
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)

                      Text('移除')
                        .fontSize(11)
                        .fontColor(this.pal.signal)
                        .onClick(() => { this.toggleApp(pkg, false); })
                    }
                    .width('100%')
                    .padding(10)
                    .backgroundColor(this.pal.card)
                    .borderRadius(10)
                    .border({ width: 1, color: this.pal.hair })
                  }, (pkg: string) => pkg)
                }
                .width('100%')
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }

            // Preset HarmonyOS NEXT apps
            Column({ space: 8 }) {
              Text('常用鸿蒙应用快捷勾选（受系统隐私限制，无法自动扫描全部已装应用）')
                .fontSize(11)
                .fontColor(this.pal.mute)

              Column({ space: 6 }) {
                ForEach(PRESET_HARMONY_APPS, (app: PresetHarmonyApp) => {
                  Row({ space: 10 }) {
                    Column({ space: 2 }) {
                      Text(app.name)
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.pal.ink)
                      Text(app.bundleName)
                        .fontSize(11)
                        .fontColor(this.pal.mute)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    Toggle({ type: ToggleType.Switch, isOn: this.isAppSelected(app.bundleName) })
                      .selectedColor(this.pal.good)
                      .onChange((v: boolean) => { this.toggleApp(app.bundleName, v); })
                  }
                  .width('100%')
                  .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                  .backgroundColor(this.pal.card)
                  .borderRadius(12)
                  .border({ width: 1, color: this.pal.hair })
                }, (app: PresetHarmonyApp) => `${app.bundleName}_${this.isAppSelected(app.bundleName) ? 1 : 0}`)
              }
              .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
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
    .width('100%')
    .height('100%')
  }
}
