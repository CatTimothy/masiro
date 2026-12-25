import { common, Want } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { productViewManager } from '@kit.AppGalleryKit';

/**
 * HarmonyOS 添加到桌面快捷方式。
 *
 * 第三方应用不能直接使用需要系统权限的 shortcutManager，这里统一走
 * AppGallery Kit 的 Pin Shortcut：校验后由系统弹出确认框。
 */
export class ShortcutService {
  private readonly context: common.UIAbilityContext;
  private iconReady: boolean = false;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  private ensureIcon(): string {
    const iconPath = `${this.context.filesDir}/shortcut_icon.png`;
    if (this.iconReady && fileIo.accessSync(iconPath)) {
      return iconPath;
    }
    const bytes = this.context.resourceManager.getMediaContentSync(
      $r('app.media.icon_default').id,
    );
    const file = fileIo.openSync(
      iconPath,
      fileIo.OpenMode.CREATE |
        fileIo.OpenMode.WRITE_ONLY |
        fileIo.OpenMode.TRUNC,
    );
    try {
      fileIo.writeSync(file.fd, bytes.buffer as ArrayBuffer);
    } finally {
      fileIo.closeSync(file);
    }
    this.iconReady = true;
    return iconPath;
  }

  async pin(shortcutId: string, label: string, route: string): Promise<boolean> {
    if (!canIUse('SystemCapability.AppGalleryService.Distribution.Recommendations')) {
      return false;
    }
    if (shortcutId.length === 0 || label.length === 0 || route.length === 0) {
      return false;
    }
    try {
      const iconPath = this.ensureIcon();
      const want: Want = {
        bundleName: this.context.abilityInfo.bundleName,
        abilityName: this.context.abilityInfo.name,
        parameters: {
          masiroRoute: route,
        },
      };
      const result = await productViewManager.checkPinShortcutPermitted(
        this.context,
        shortcutId,
        want,
        label.length > 120 ? label.substring(0, 120) : label,
        iconPath,
        '',
      );
      await productViewManager.requestNewPinShortcut(this.context, result.tid);
      return true;
    } catch (_) {
      return false;
    }
  }
}
