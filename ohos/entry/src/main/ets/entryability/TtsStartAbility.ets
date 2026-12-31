import { AbilityConstant, Caller, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';

/// 桌面卡片播放键和快捷菜单「继续播放」的最小 UI 入口。
///
/// 它带一个透明页面，因此能拿到 UIContext 显示系统底部 Toast；实际 TTS
/// 仍然由无窗口的 EntryAbility headless 运行时执行，不创建首页/阅读页。
export default class TtsStartAbility extends UIAbility {
  private started: boolean = false;
  private command: string = 'resume';

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    const params = want.parameters as Record<string, Object> | undefined;
    const command = params?.['command'];
    if (typeof command === 'string' && command.length > 0) {
      this.command = command;
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/TtsStartPage');
    try {
      const mainWindow = windowStage.getMainWindowSync();
      mainWindow.setWindowBackgroundColor('#00000000');
      mainWindow.getUIContext().getPromptAction().showToast({
        message: '正在启动听书，请稍候…',
        duration: 2000,
        bottom: 80,
      });
    } catch (_) {
      // 提示失败不阻断 TTS 启动。
    }
    this.startTts();
  }

  private async startTts(): Promise<void> {
    if (this.started) return;
    this.started = true;
    const backgroundWant: Want = {
      bundleName: this.context.abilityInfo.bundleName,
      moduleName: 'entry',
      abilityName: 'EntryAbility',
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
    } catch (_error: BusinessError) {
      // 某些 ROM 会拦截后台 Call，退回普通 startAbility 启动 headless 入口。
      try {
        await this.context.startAbility(backgroundWant);
      } catch (_) {
        // 启动失败由后续 TTS 状态和日志反映。
      }
    }
    setTimeout(() => {
      this.context.terminateSelf().catch(() => {});
    }, 300);
  }
}
