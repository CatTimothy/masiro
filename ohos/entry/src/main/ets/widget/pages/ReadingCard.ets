import { ReadingWidgetItem } from '../ReadingWidgetData';

const storage = new LocalStorage();

@Entry(storage)
@Component
struct ReadingCard {
  @LocalStorageProp('kind') private kind: string = 'favorites';
  @LocalStorageProp('uri') private uri: string = 'masiro://favorites';
  @LocalStorageProp('title') private title: string = '';
  @LocalStorageProp('subtitle') private subtitle: string = '';
  @LocalStorageProp('emptyText') private emptyText: string = '';
  @LocalStorageProp('items') private items: ReadingWidgetItem[] = [];
  @LocalStorageProp('dimension') private dimension: number = 2;

  private open(uri: string): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { masiroRoute: uri }
    });
  }

  private titleResource(): Resource {
    switch (this.kind) {
      case 'updates':
        return $r('app.string.reading_widget_updates');
      case 'reading':
        return $r('app.string.reading_widget_reading');
      case 'forumFavorites':
        return $r('app.string.reading_widget_forum_favorites');
      case 'postFavorites':
        return $r('app.string.reading_widget_post_favorites');
      default:
        return $r('app.string.reading_widget_favorites');
    }
  }

  private emptyTextResource(): Resource {
    switch (this.kind) {
      case 'updates':
        return $r('app.string.reading_widget_empty_updates');
      case 'reading':
        return $r('app.string.reading_widget_empty_reading');
      case 'forumFavorites':
        return $r('app.string.reading_widget_empty_forum_favorites');
      case 'postFavorites':
        return $r('app.string.reading_widget_empty_post_favorites');
      default:
        return $r('app.string.reading_widget_empty_favorites');
    }
  }

  private iconResource(): Resource {
    switch (this.kind) {
      case 'updates':
        return $r('app.media.widget_updates');
      case 'reading':
        return $r('app.media.widget_reading');
      case 'forumFavorites':
        return $r('app.media.widget_forum');
      case 'postFavorites':
        return $r('app.media.widget_post');
      default:
        return $r('app.media.widget_favorites');
    }
  }

  private rowKey(item: ReadingWidgetItem): string {
    return `${this.dimension}:${JSON.stringify(item)}`;
  }

  @Builder
  private progress(item: ReadingWidgetItem, compact: boolean = false) {
    // 升级前已经注册在系统里的 form 可能没有 compactProgress；不能直接访问
    // .length，否则 2×2/2×4 分支会抛异常，整张卡片和动态预览都变白。
    Text(compact && item.compactProgress ? item.compactProgress : item.progress)
      .fontSize(11).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .fontColor($r('app.color.reading_widget_secondary')).width('100%')
    if (item.pageProgress >= 0) {
      Progress({ value: item.pageProgress, total: 100, type: ProgressType.Linear })
        .color($r('app.color.reading_widget_accent'))
        .backgroundColor($r('app.color.reading_widget_placeholder'))
        .style({ strokeWidth: 3 }).width('100%').height(3)
    }
  }

  @Builder
  private bookTitle(item: ReadingWidgetItem, compact: boolean) {
    Column({ space: 4 }) {
      Text(item.title).fontSize(compact ? 13 : 14).fontWeight(FontWeight.Medium)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontColor($r('app.color.reading_widget_text')).width('100%')
      if (item.badge.length > 0) {
        Text(item.badge).fontSize(10).fontWeight(FontWeight.Medium).maxLines(1)
          .fontColor($r('app.color.reading_widget_badge'))
      } else if (item.sourceName.length > 0) {
        Text(item.sourceName).fontSize(10).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor($r('app.color.reading_widget_secondary')).width('100%')
      }
    }.layoutWeight(1).alignItems(HorizontalAlign.Start)
  }

  @Builder
  private cover(item: ReadingWidgetItem, width: number, height: number) {
    Image(item.image.length > 0 ? item.image : $r('app.media.widget_placeholder'))
      .width(width).height(height).objectFit(ImageFit.Cover).borderRadius(8)
      .backgroundColor($r('app.color.reading_widget_placeholder'))
      .accessibilityText(item.title)
  }

  /**
   * 2*4 卡片固定三个槽位：不足三本时保留空槽，封面按 0.72 的宽高比
   * 居中显示，不再随条目数量把封面拉长铺满整行。
   */
  @Builder
  private coverSlot(index: number) {
    if (index < this.items.length) {
      Column({ space: 5 }) {
        Row() {
          Image(this.items[index].image.length > 0 ?
            this.items[index].image : $r('app.media.widget_placeholder'))
            .height('100%').aspectRatio(0.72).objectFit(ImageFit.Cover).borderRadius(8)
            .backgroundColor($r('app.color.reading_widget_placeholder'))
            .accessibilityText(this.items[index].title)
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
        Text(this.items[index].title).fontSize(12).fontWeight(FontWeight.Medium).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor($r('app.color.reading_widget_text')).width('100%')
        this.progress(this.items[index], true)
      }.layoutWeight(1).height('100%').alignItems(HorizontalAlign.Start)
      .onClick(() => this.open(this.items[index].uri))
      .accessibilityText(`${this.items[index].title}, ${this.items[index].progress}`)
    } else {
      Blank().layoutWeight(1)
    }
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Image(this.iconResource()).width(16).height(16)
          .fillColor($r('app.color.reading_widget_accent')).accessibilityLevel('no')
        Text(this.title.length > 0 ? this.title : this.titleResource())
          .fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.reading_widget_text'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Text('›').fontSize(20).fontColor($r('app.color.reading_widget_secondary'))
      }.height(24).width('100%').onClick(() => this.open(this.uri))
      if (this.items.length === 0) {
        Column({ space: 10 }) {
          Image(this.iconResource()).width(32).height(32)
            .fillColor($r('app.color.reading_widget_accent')).accessibilityLevel('no')
          Text(this.emptyText.length > 0 ? this.emptyText : this.emptyTextResource())
            .fontSize(12).fontColor($r('app.color.reading_widget_secondary'))
            .textAlign(TextAlign.Center).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.justifyContent(FlexAlign.Center).width('100%').layoutWeight(1)
        .onClick(() => this.open(this.uri))
      } else if (this.dimension === 2) {
        // The 2*2 card shows a single novel.
        ForEach(this.items.slice(0, 1), (item: ReadingWidgetItem) => {
          Column({ space: 6 }) {
            Row({ space: 10 }) {
              this.cover(item, 52, 76)
              this.bookTitle(item, true)
            }.width('100%').layoutWeight(1)
            this.progress(item, true)
          }.width('100%').layoutWeight(1).onClick(() => this.open(item.uri))
          .accessibilityText(`${item.title}, ${item.progress}, ${item.sourceName}`)
        }, (item: ReadingWidgetItem) => this.rowKey(item))
      } else if (this.dimension === 3) {
        // The 2*4 card always reserves three equal slots, even with fewer items.
        Row({ space: 12 }) {
          this.coverSlot(0)
          this.coverSlot(1)
          this.coverSlot(2)
        }.width('100%').layoutWeight(1)
      } else {
        // The 4*4 card shows up to five novels with their reading progress.
        Column({ space: 6 }) {
          ForEach(this.items.slice(0, 5), (item: ReadingWidgetItem) => {
            // 只有塞满 5 条时才按权重铺满高度；条目少时保持自然高度并从顶部
            // 依次排列，避免第 2 条被均匀拉伸到卡片中间。
            Row({ space: 10 }) {
              this.cover(item, 36, 50)
              Column({ space: 4 }) {
                Text(item.title).fontSize(13).fontWeight(FontWeight.Medium).maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .fontColor($r('app.color.reading_widget_text')).width('100%')
                this.progress(item)
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            }.width('100%').alignItems(VerticalAlign.Top)
            .layoutWeight(this.items.length >= 5 ? 1 : 0)
            .onClick(() => this.open(item.uri))
            .accessibilityText(`${item.title}, ${item.progress}, ${item.sourceName}`)
          }, (item: ReadingWidgetItem) => this.rowKey(item))
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Start)
      }
      if (this.subtitle.length > 0 && (this.dimension === 4 || this.items.length === 0)) {
        Text(this.subtitle).fontSize(10).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor($r('app.color.reading_widget_secondary')).width('100%')
      }
    }.padding(12).width('100%').height('100%')
    .backgroundColor($r('app.color.reading_widget_background')).borderRadius(16)
  }
}
