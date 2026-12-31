const mihuWidgetStorage = new LocalStorage();

@Entry(mihuWidgetStorage)
@Component
struct MihuWidgetCard {
  @LocalStorageProp('isConnected') isConnected: boolean = false;
  @LocalStorageProp('modeLabel') modeLabel: string = '规则';
  @LocalStorageProp('profileName') profileName: string = 'Mihu';
  @LocalStorageProp('nodeName') nodeName: string = '点击选择节点';
  @LocalStorageProp('isDark') isDark: boolean = false;

  private getBg(): string {
    return this.isDark ? '#171615' : '#F6F4EF';
  }

  private getCard2(): string {
    return this.isDark ? '#242321' : '#EFECE5';
  }

  private getInk(): string {
    return this.isDark ? '#F3F1EC' : '#151413';
  }

  private getMute(): string {
    return this.isDark ? '#8E8A82' : '#8B877E';
  }

  private getHair(): string {
    return this.isDark ? '#1CF4F3EE' : '#1C151413';
  }

  build() {
    Column() {
      // Top row: icon + status + mode badge
      Row({ space: 10 }) {
        Image($r('app.media.app_icon'))
          .width(36)
          .height(36)
          .borderRadius(10)

        Column({ space: 2 }) {
          Text('Mihu')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getInk())
          Row({ space: 5 }) {
            Circle({ width: 6, height: 6 })
              .fill(this.isConnected ? '#2C9A5A' : this.getMute())
            Text(this.isConnected ? '已连接' : '未连接')
              .fontSize(11)
              .fontColor(this.isConnected ? '#2C9A5A' : this.getMute())
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text(this.modeLabel || '规则')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.getInk())
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .backgroundColor(this.getCard2())
          .borderRadius(999)
          .border({ width: 1, color: this.getHair() })
      }
      .width('100%')

      Blank()

      // Bottom row: node/profile info + toggle button
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text(this.nodeName || '未选择节点')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.getInk())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.profileName || '默认配置')
            .fontSize(11)
            .fontColor(this.getMute())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .onClick(() => {
          postCardAction(this, {
            action: 'router',
            abilityName: 'EntryAbility',
            params: {
              widgetAction: 'openNodes'
            }
          });
        })

        Button(this.isConnected ? '断开' : '连接')
          .height(36)
          .padding({ left: 16, right: 16 })
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isConnected ? '#FFFFFF' : '#151413')
          .backgroundColor(this.isConnected ? '#E2462B' : '#DDFB4C')
          .borderRadius(999)
          .onClick(() => {
            postCardAction(this, {
              action: 'router',
              abilityName: 'EntryAbility',
              params: {
                widgetAction: 'toggleVpn'
              }
            });
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .backgroundColor(this.getBg())
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: {
          widgetAction: 'openHome'
        }
      });
    })
  }
}
