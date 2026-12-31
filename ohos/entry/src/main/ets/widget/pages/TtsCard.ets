import { ReadingWidgetItem } from '../ReadingWidgetData';

const storage = new LocalStorage();

@Entry(storage)
@Component
struct TtsCard {
  @LocalStorageProp('title') private title: string = '';
  @LocalStorageProp('subtitle') private subtitle: string = '';
  @LocalStorageProp('playing') private playing: boolean = false;
  @LocalStorageProp('active') private active: boolean = false;
  @LocalStorageProp('style') private cardStyle: string = 'mask';
  @LocalStorageProp('items') private items: ReadingWidgetItem[] = [];

  private open(uri: string): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { masiroRoute: uri }
    });
  }

  private action(command: string): void {
    const playRequest = command === 'play' || command === 'resume' ||
      (command === 'toggle' && !this.playing);
    if (playRequest) {
      postCardAction(this, {
        action: 'router',
        abilityName: 'TtsStartAbility',
        params: { method: 'ttsControl', command: command, fromCard: true }
      });
      return;
    }
    postCardAction(this, {
      action: 'call',
      abilityName: 'EntryAbility',
      params: {
        method: 'ttsControl',
        command: command
      }
    });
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
        .onClick(() => this.open('masiro://tts/resume'))
      if (this.cardStyle === 'gradient') {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: [['#00000000', 0.0], ['#00000000', 0.35], ['#B3000000', 1.0]]
          })
      }
      Column({ space: 2 }) {
        Text(this.title.length > 0 ? this.title : $r('app.string.tts_widget_name'))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .onClick(() => this.open('masiro://tts/resume'))
        Text(this.subtitle)
          .fontSize(11)
          .fontColor(Color.White)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .onClick(() => this.open('masiro://tts/resume'))
        Row({ space: 8 }) {
          Image(this.playing
            ? $r('app.media.tts_pause_white')
            : $r('app.media.tts_play_white'))
            .width(28)
            .height(28)
            .padding(5)
            .objectFit(ImageFit.Contain)
            .borderRadius(14)
            .stateStyles({
              normal: { .backgroundColor('#00000000') },
              pressed: { .backgroundColor('#66FFFFFF') }
            })
            .onClick(() => this.action('toggle'))
          Text('−')
            .width(28)
            .height(28)
            .fontSize(19)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
            .borderRadius(14)
            .stateStyles({
              normal: { .backgroundColor('#00000000') },
              pressed: { .backgroundColor('#66FFFFFF') }
            })
            .onClick(() => this.action('speedDown'))
          Text(this.rate())
            .fontSize(12)
            .fontColor(Color.White)
            .onClick(() => this.open('masiro://tts/resume'))
          Text('+')
            .width(28)
            .height(28)
            .fontSize(17)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
            .borderRadius(14)
            .stateStyles({
              normal: { .backgroundColor('#00000000') },
              pressed: { .backgroundColor('#66FFFFFF') }
            })
            .onClick(() => this.action('speedUp'))
          Image($r('app.media.tts_stop_white'))
            .width(28)
            .height(28)
            .padding(6)
            .objectFit(ImageFit.Contain)
            .borderRadius(14)
            .stateStyles({
              normal: { .backgroundColor('#00000000') },
              pressed: { .backgroundColor('#66FFFFFF') }
            })
            .onClick(() => this.action('stop'))
        }
      }
      .width('100%')
      .padding({ left: 14, right: 14, bottom: 6, top: 4 })
      .backgroundColor(this.cardStyle === 'gradient' ? '#00000000' : '#B3000000')
    }
    .width('100%')
    .height('100%')
    .borderRadius(16)
    .clip(true)
  }
}
