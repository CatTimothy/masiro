import { AbilityConstant, Caller, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { fileIo as fs } from '@kit.CoreFileKit';

/// 桌面卡片播放键和快捷菜单「继续播放」的最小 UI 入口。
///
/// 它带一个透明页面，因此能拿到 UIContext 显示系统底部 Toast；实际 TTS
/// 仍然由无窗口的 EntryAbility headless 运行时执行，不创建首页/阅读页。
export default class TtsStartAbility extends UIAbility {
  private started: boolean = false;
  private command: string = 'resume';
  private fromCard: boolean = false;
  private stage: window.WindowStage | null = null;

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    const params = want.parameters as Record<string, Object> | undefined;
    const command = params?.['command'];
    if (typeof command === 'string' && command.length > 0) {
      this.command = command;
    }
    this.fromCard = params?.['fromCard'] === true;
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.stage = windowStage;
    windowStage.loadContent('pages/TtsStartPage', () => {
      try {
        // 必须在 loadContent 生效后设置，否则窗口仍是不透明的空白页。
        windowStage.getMainWindowSync().setWindowBackgroundColor('#00000000');
      } catch (_) {
        // 透明设置失败不阻断启动。
      }
      this.startTts();
    });
  }

  private isTtsActive(): boolean {
    try {
      const text = fs.readTextSync(
        `${this.context.filesDir}/reading_widget_tts.json`);
      const data = JSON.parse(text) as Record<string, Object>;
      return data?.['active'] === true;
    } catch (_) {
      return false;
    }
  }

  private showTtsStartingToast(): void {
    try {
      const mainWindow = this.stage?.getMainWindowSync();
      mainWindow?.getUIContext().getPromptAction().showToast({
        message: '正在启动听书，请稍候…',
        duration: 2000,
        bottom: 80,
      });
    } catch (_) {
      // 提示失败不阻断 TTS。
    }
  }

  private finishSoon(): void {
    setTimeout(() => {
      this.context.terminateSelf().catch(() => {});
    }, 300);
  }

  private async startTts(): Promise<void> {
    if (this.started) return;
    this.started = true;
    const backgroundWant: Want = {
      bundleName: this.context.abilityInfo.bundleName,
      moduleName: 'entry',
      abilityName: 'EntryAbility',
      deviceId: '',
      parameters: {
        method: 'ttsControl',
        command: this.command,
        shortcut: true,
      },
    };
    try {
      const caller: Caller = await this.context.startAbilityByCall(backgroundWant);
      try {
        caller.release();
      } catch (_) {
        // 释放失败不影响已发送的命令。
      }
    } catch (_error) {
      // 不再回退 startAbility；否则会拉起主界面/首页。
    }
    if (!this.fromCard) {
      this.finishSoon();
      return;
    }
    // 与 Android 一致：启动后 600ms 仍未 active 才显示底部提示。
    setTimeout(() => {
      if (!this.isTtsActive()) {
        this.showTtsStartingToast();
      }
      this.finishSoon();
    }, 600);
  }
}
