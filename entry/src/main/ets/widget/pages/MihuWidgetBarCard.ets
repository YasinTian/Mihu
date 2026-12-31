const mihuBarWidgetStorage = new LocalStorage();

@Entry(mihuBarWidgetStorage)
@Component
struct MihuWidgetBarCard {
  @LocalStorageProp('isConnected') isConnected: boolean = false;
  @LocalStorageProp('nodeName') nodeName: string = 'Mihu';
  @LocalStorageProp('isDark') isDark: boolean = false;

  private getBg(): string {
    return this.isDark ? '#171615' : '#F6F4EF';
  }

  private getInk(): string {
    return this.isDark ? '#F3F1EC' : '#151413';
  }

  private getMute(): string {
    return this.isDark ? '#8E8A82' : '#8B877E';
  }

  build() {
    Row({ space: 8 }) {
      Image($r('app.media.app_icon'))
        .width(28)
        .height(28)
        .borderRadius(8)

      Column({ space: 2 }) {
        Row({ space: 4 }) {
          Row()
            .width(6)
            .height(6)
            .borderRadius(3)
            .backgroundColor(this.isConnected ? '#2C9A5A' : this.getMute())
          Text(this.isConnected ? '已连接' : '未连接')
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.isConnected ? '#2C9A5A' : this.getInk())
        }

        Text(this.nodeName || 'Mihu')
          .fontSize(10)
          .fontColor(this.getMute())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button(this.isConnected ? '断开' : '连接')
        .height(30)
        .padding({ left: 11, right: 11 })
        .fontSize(11)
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
    .padding({ left: 10, right: 10 })
    .backgroundColor(this.getBg())
    .alignItems(VerticalAlign.Center)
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
