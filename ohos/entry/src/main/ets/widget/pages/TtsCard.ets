import { ReadingWidgetItem } from '../ReadingWidgetData';

const storage = new LocalStorage();

@Entry(storage)
@Component
struct TtsCard {
  @LocalStorageProp('title') private title: string = '';
  @LocalStorageProp('subtitle') private subtitle: string = '';
  @LocalStorageProp('items') private items: ReadingWidgetItem[] = [];

  private open(uri: string): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { masiroRoute: uri }
    });
  }

  private action(command: string): void {
    this.open(`masiro://tts/control?command=${command}`);
  }

  private rate(): string {
    if (this.items.length > 0 && this.items[0].progress.length > 0) {
      return this.items[0].progress;
    }
    return '';
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Image(
        this.items.length > 0 && this.items[0].image.length > 0
          ? this.items[0].image
          : $r('app.media.widget_placeholder')
      )
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
      Column({ space: 4 }) {
        Text(this.title.length > 0 ? this.title : $r('app.string.tts_widget_name'))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.reading_widget_text'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.subtitle)
          .fontSize(11)
          .fontColor($r('app.color.reading_widget_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Row({ space: 14 }) {
          Text('❚❚')
            .fontSize(17)
            .fontColor($r('app.color.reading_widget_text'))
            .onClick(() => this.action('toggle'))
          Text('−')
            .fontSize(22)
            .fontColor($r('app.color.reading_widget_text'))
            .onClick(() => this.action('speedDown'))
          Text(this.rate())
            .fontSize(12)
            .fontColor($r('app.color.reading_widget_text'))
          Text('+')
            .fontSize(20)
            .fontColor($r('app.color.reading_widget_text'))
            .onClick(() => this.action('speedUp'))
          Text('■')
            .fontSize(15)
            .fontColor($r('app.color.reading_widget_text'))
            .onClick(() => this.action('stop'))
        }
      }
      .width('100%')
      .padding({ left: 14, right: 14, bottom: 10, top: 18 })
      .backgroundColor('#B3000000')
    }
    .width('100%')
    .height('100%')
    .borderRadius(16)
    .clip(true)
    .onClick(() => this.open('masiro://tts/resume'))
  }
}
