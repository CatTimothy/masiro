import { BusinessError } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { media } from '@kit.MediaKit';

/// 极简 AVPlayer：用一个本地图片资源驱动画中画媒体会话。
/// 参考 ClashBox 的 PiP 保活做法；画面内容不重要，窗口本身用于保持进程。
export class AVPlayer {
  private avPlayer?: media.AVPlayer;
  surfaceID: string = '';

  setAVPlayerCallback(): void {
    this.avPlayer?.on('seekDone', (seekDoneTime: number) => {
      console.info(`AVPlayer seek done ${seekDoneTime}`);
    });
    this.avPlayer?.on('stateChange', async (state, reason) => {
      if (!this.avPlayer) {
        return;
      }
      switch (state) {
        case 'idle':
          this.avPlayer.release();
          break;
        case 'initialized':
          this.avPlayer.surfaceId = this.surfaceID;
          this.avPlayer.prepare().then(() => {
            console.info('AVPlayer prepared');
          }, (err: BusinessError) => {
            console.error(`AVPlayer prepare failed ${err.code}: ${err.message}`);
          });
          break;
        case 'prepared':
          this.avPlayer.play();
          break;
        case 'stopped':
          this.avPlayer.reset();
          break;
        default:
          break;
      }
    });
  }

  async avPlayerFdSrc(): Promise<void> {
    this.avPlayer = await media.createAVPlayer();
    this.setAVPlayerCallback();
    const context = getContext(this) as common.UIAbilityContext;
    const fd = await context.resourceManager.getRawFd('pip_background.png');
    if (this.avPlayer) {
      this.avPlayer.fdSrc = fd;
    }
  }
}
