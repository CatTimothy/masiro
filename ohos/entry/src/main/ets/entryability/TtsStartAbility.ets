import { AbilityConstant, Caller, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

/// 快速开始 TTS / 显示启动 Toast 的轻量入口。
/// 不再加载任何页面，窗口背景直接透明；Toast 使用窗口 UIContext 的官方接口。
export default class TtsStartAbility extends UIAbility {
  private started: boolean = false;
  private command: string = 'resume';
  private toastOnly: boolean = false;
  private toastShown: boolean = false;
  private stage: window.WindowStage | null = null;

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    const params = want.parameters as Record<string, Object> | undefined;
    const command = params?.['command'];
    if (typeof command === 'string' && command.length > 0) {
      this.command = command;
    }
    this.toastOnly = params?.['toastOnly'] === true;
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.stage = windowStage;
    try {
      windowStage.getMainWindowSync().setWindowBackgroundColor('#00000000');
    } catch (_) {
      // 背景透明失败不影响启动或提示。
    }
    this.showToast();
    if (this.toastOnly) {
      this.finishSoon();
      return;
    }
    this.startTts();
  }

  private showToast(): void {
    if (this.toastShown) return;
    this.toastShown = true;
    try {
      const mainWindow = this.stage?.getMainWindowSync();
      mainWindow?.getUIContext().getPromptAction().showToast({
        message: '正在启动听书，请稍候…',
        duration: 2000,
        bottom: 80,
      });
    } catch (_) {
      // 提示失败不影响 TTS。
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
      // 不回退 startAbility，避免进入主界面或首页。
    }
    this.finishSoon();
  }
}
