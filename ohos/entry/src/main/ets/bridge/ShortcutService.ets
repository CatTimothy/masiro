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
    if (this.iconReady) {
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

  private preferredIcon(shortcutId: string, iconPath: string): string {
    if (iconPath.length > 0) {
      try {
        const stat = fileIo.statSync(iconPath);
        if (stat.size > 0 && stat.size <= 100 * 1024) {
          const safeId = shortcutId.replace(/[^a-zA-Z0-9_-]/g, '_');
          const target = `${this.context.filesDir}/shortcut_${safeId}.png`;
          if (iconPath !== target) {
            fileIo.copyFileSync(iconPath, target);
          }
          return target;
        }
      } catch (_) {
        // 封面不可用或复制失败时回退应用图标。
      }
    }
    return this.ensureIcon();
  }

  private async requestPin(
    shortcutId: string,
    label: string,
    want: Want,
    iconPath: string,
  ): Promise<void> {
    const result = await productViewManager.checkPinShortcutPermitted(
      this.context,
      shortcutId,
      want,
      label.length > 120 ? label.substring(0, 120) : label,
      iconPath,
      '',
    );
    await productViewManager.requestNewPinShortcut(this.context, result.tid);
  }

  async pin(
    shortcutId: string,
    label: string,
    route: string,
    iconPath: string = '',
  ): Promise<boolean> {
    if (!canIUse('SystemCapability.AppGalleryService.Distribution.Recommendations')) {
      return false;
    }
    if (shortcutId.length === 0 || label.length === 0 || route.length === 0) {
      return false;
    }
    try {
      const fallbackIcon = this.ensureIcon();
      const want: Want = {
        bundleName: this.context.abilityInfo.bundleName,
        moduleName: this.context.abilityInfo.moduleName,
        abilityName: this.context.abilityInfo.name,
        parameters: {
          masiroRoute: route,
        },
      };
      let selectedIcon = this.preferredIcon(shortcutId, iconPath);
      try {
        await this.requestPin(shortcutId, label, want, selectedIcon);
        return true;
      } catch (firstError) {
        if (selectedIcon === fallbackIcon) {
          console.error(`MasiroShortcut preferred icon failed: ${firstError}`);
          return false;
        }
        selectedIcon = fallbackIcon;
      }
      try {
        await this.requestPin(shortcutId, label, want, selectedIcon);
        return true;
      } catch (fallbackError) {
        console.error(`MasiroShortcut pin failed: ${fallbackError}`);
        return false;
      }
    } catch (_) {
      return false;
    }
  }
}
