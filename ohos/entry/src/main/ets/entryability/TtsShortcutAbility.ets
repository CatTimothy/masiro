import { AbilityConstant, Caller, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';

/// 桌面快捷方式「继续播放」的短生命周期入口。
///
/// 自己只做一次后台 Call 启动，不加载任何页面；EntryAbility 会以 headless
/// Dart 入口接收 TTS 命令，不创建首页或阅读页。
export default class TtsShortcutAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const backgroundWant: Want = {
      bundleName: this.context.abilityInfo.bundleName,
      moduleName: 'entry',
      abilityName: 'EntryAbility',
      parameters: {
        method: 'ttsControl',
        command: 'resume',
        shortcut: true,
      },
    };
    this.context.startAbilityByCall(backgroundWant).then((caller: Caller) => {
      try {
        caller.release();
      } catch (_) {
        // 释放失败不影响已发出的启动请求。
      }
      this.context.terminateSelf().catch(() => {});
    }).catch((_error: BusinessError) => {
      this.context.terminateSelf().catch(() => {});
    });
  }

  onWindowStageCreate(_windowStage: window.WindowStage): void {
    // 不加载任何页面；startAbilityByCall 完成后会结束本 Ability。
  }
}
