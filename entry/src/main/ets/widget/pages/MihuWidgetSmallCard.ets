const mihuSmallWidgetStorage = new LocalStorage();

@Entry(mihuSmallWidgetStorage)
@Component
struct MihuWidgetSmallCard {
  @LocalStorageProp('isConnected') isConnected: boolean = false;
  @LocalStorageProp('modeLabel') modeLabel: string = '规则';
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
      // Top row: icon + mode badge
      Row() {
        Image($r('app.media.app_icon'))
          .width(32)
          .height(32)
          .borderRadius(9)

        Blank()

        Text(this.modeLabel || '规则')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.getInk())
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor(this.getCard2())
          .borderRadius(999)
          .border({ width: 1, color: this.getHair() })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Blank()

      // Middle: connection status + current node
      Column({ space: 3 }) {
        Row({ space: 5 }) {
          Circle({ width: 6, height: 6 })
            .fill(this.isConnected ? '#2C9A5A' : this.getMute())
          Text(this.isConnected ? '已连接' : '未连接')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isConnected ? '#2C9A5A' : this.getMute())
        }

        Text(this.nodeName || '未选择节点')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.getInk())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .onClick(() => {
        postCardAction(this, {
          action: 'router',
          abilityName: 'EntryAbility',
          params: {
            widgetAction: 'openNodes'
          }
        });
      })

      Blank()

      // Bottom: compact toggle button
      Button(this.isConnected ? '断开' : '连接')
        .width('100%')
        .height(34)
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
    .height('100%')
    .padding(12)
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
