import {
  EventChannel,
  EventSink,
  FlutterAbility,
  FlutterEngine,
  MethodChannel,
  MethodCall,
  MethodResult,
  StreamHandler,
} from '@ohos/flutter_ohos';
import inputConsumer from '@ohos.multimodalInput.inputConsumer';
import { KeyCode } from '@ohos.multimodalInput.keyCode';
import { KeyEvent } from '@ohos.multimodalInput.keyEvent';
import { webview } from '@kit.ArkWeb';
import { Want, AbilityConstant, Configuration, ConfigurationConstant } from '@kit.AbilityKit';
import { fileIo, picker, fileUri } from '@kit.CoreFileKit';
import { window } from '@kit.ArkUI';
import systemShare from '@hms.collaboration.systemShare';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';

/**
 * 鸿蒙侧补充的两个通道：
 * - com.qingnovel.masiro/cookies：用 ArkWeb 原生读取 cookie（站点会话是 HttpOnly）。
 * - com.qingnovel.masiro/files：保存日志等文件（系统文件选择器）。
 */
export default class EntryAbility extends FlutterAbility {
  private initialRoute: string = '';
  private mainWindowStage?: window.WindowStage;

  /** 当前系统是否深色模式。 */
  private isDarkMode(): boolean {
    return this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }

  /**
   * 把窗口底色设成与开屏一致的深浅色。
   * Flutter 引擎首帧绘制前，窗口是空白的；不设置就会在夜间模式下闪一下白。
   */
  private applyWindowBackground(windowStage: window.WindowStage): void {
    this.mainWindowStage = windowStage;
    windowStage.getMainWindow().then((mainWindow: window.Window) => {
      mainWindow.setWindowBackgroundColor(this.isDarkMode() ? '#121212' : '#FFFFFF');
    }).catch(() => {
      // 拿不到主窗口时忽略：不影响功能。
    });
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.applyWindowBackground(windowStage);
    super.onWindowStageCreate(windowStage);
    // 页面加载完成后再设一次，覆盖引擎初始化期间可能的重置。
    this.applyWindowBackground(windowStage);
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    super.onConfigurationUpdate(newConfig);
    // 深色/浅色切换时同步窗口底色，避免下次进入仍是旧颜色。
    if (this.mainWindowStage !== undefined) {
      this.applyWindowBackground(this.mainWindowStage);
    }
  }

  private shortcutChannel: MethodChannel | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // 桌面长按快捷方式：把目标页面记下来，交给 Flutter 启动后跳转。
    const route = want?.parameters?.['masiroRoute'];
    if (typeof route === 'string') {
      this.initialRoute = route;
    }
    super.onCreate(want, launchParam);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const route = want?.parameters?.['masiroRoute'];
    if (typeof route === 'string') {
      // 应用已在运行时，直接把目标页面推给 Flutter，避免只把应用切到前台。
      this.shortcutChannel?.invokeMethod('onShortcut', route);
    }
    super.onNewWant(want, launchParam);
  }

  configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    GeneratedPluginRegistrant.registerWith(flutterEngine)

    const cookies = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/cookies',
    );
    cookies.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
        if (call.method === 'getCookies') {
          const url = (call.argument('url') as string) ?? '';
          webview.WebCookieManager.fetchCookie(url)
            .then((cookie: string) => result.success(cookie ?? ''))
            .catch((error: Error) => result.error('cookie_error', `${error}`, null));
          return;
        }
        result.notImplemented();
      },
    });

    const shortcut = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/shortcut',
    );
    this.shortcutChannel = shortcut;
    shortcut.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
        if (call.method === 'getInitialRoute') {
          result.success(this.initialRoute);
          return;
        }
        result.notImplemented();
      },
    });

    // 音量键翻页：与 Android 的 com.qingnovel.masiro/volume 通道对齐。
    // 参考 VeneraX：用系统 inputConsumer 监听音量键，订阅即开启、退订即恢复系统音量。
    new EventChannel(flutterEngine.dartExecutor, 'com.qingnovel.masiro/volume')
      .setStreamHandler(new VolumeKeyStreamHandler());

    const files = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/files',
    );
    files.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
        if (call.method === 'shareText') {
          const text = (call.argument('text') as string) ?? '';
          if (text.length === 0) {
            result.success(false);
            return;
          }
          try {
            const data = new systemShare.SharedData({
              utd: 'general.plain-text',
              content: text,
            });
            const controller = new systemShare.ShareController(data);
            controller.show(this.context, {
              previewMode: systemShare.SharePreviewMode.DEFAULT,
              selectionMode: systemShare.SelectionMode.SINGLE,
            }).then(() => {
              result.success(true);
            }).catch((error: Error) => {
              result.error('share_error', `${error}`, null);
            });
          } catch (error) {
            result.error('share_error', `${error}`, null);
          }
          return;
        }

        if (call.method === 'shareFile') {
          const path = (call.argument('path') as string) ?? '';
          if (path.length === 0) {
            result.success(false);
            return;
          }
          try {
            // 日志等文件可能超过 SharedData 的 IPC 上限（约 200KB），
            // 不能把内容塞进 content，改为传应用沙箱文件 URI。
            const uri = fileUri.getUriFromPath(path);
            const data = new systemShare.SharedData({
              utd: 'general.file',
              uri: uri,
            });
            const controller = new systemShare.ShareController(data);
            controller.show(this.context, {
              previewMode: systemShare.SharePreviewMode.DEFAULT,
              selectionMode: systemShare.SelectionMode.SINGLE,
            }).then(() => {
              result.success(true);
            }).catch((error: Error) => {
              result.error('share_file_error', `${error}`, null);
            });
          } catch (error) {
            result.error('share_file_error', `${error}`, null);
          }
          return;
        }

        if (call.method === 'pickFile') {
          const options = new picker.DocumentSelectOptions();
          options.maxSelectNumber = 1;
          const documentPicker = new picker.DocumentViewPicker(this.context);
          documentPicker.select(options)
            .then((uris: string[]) => {
              if (!uris || uris.length === 0) {
                result.success(null);
                return;
              }
              try {
                const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
                try {
                  const stat = fileIo.statSync(file.fd);
                  const buffer = new ArrayBuffer(stat.size);
                  fileIo.readSync(file.fd, buffer);
                  const targetPath =
                    `${this.context.cacheDir}/masiro-pick-${Date.now()}.tmp`;
                  const target = fileIo.openSync(
                    targetPath,
                    fileIo.OpenMode.CREATE |
                      fileIo.OpenMode.READ_WRITE |
                      fileIo.OpenMode.TRUNC,
                  );
                  try {
                    fileIo.writeSync(target.fd, buffer);
                  } finally {
                    fileIo.closeSync(target);
                  }
                  result.success(targetPath);
                } finally {
                  fileIo.closeSync(file);
                }
              } catch (error) {
                result.error('pick_error', `${error}`, null);
              }
            })
            .catch((error: Error) => result.error('pick_error', `${error}`, null));
          return;
        }

        if (call.method === 'openUrl') {
          const url = (call.argument('url') as string) ?? '';
          if (url.length === 0) {
            result.success(false);
            return;
          }
          // 用系统浏览器打开链接（鸿蒙原生 startAbility）
          this.context.startAbility({
            action: 'ohos.want.action.viewData',
            entities: ['entity.system.browsable'],
            uri: url,
          }).then(() => {
            result.success(true);
          }).catch((error: Error) => {
            result.error('open_url_error', `${error}`, null);
          });
          return;
        }

        if (call.method === 'saveWithPicker') {
          const name = (call.argument('name') as string) ?? 'masiro.log';
          const bytes = (call.argument('bytes') as number[]) ?? [];
          const options = new picker.DocumentSaveOptions();
          options.newFileNames = [name];
          const documentPicker = new picker.DocumentViewPicker(this.context);
          documentPicker.save(options)
            .then((uris: string[]) => {
              if (!uris || uris.length === 0) {
                result.success(null);
                return;
              }
              const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_WRITE);
              fileIo.writeSync(file.fd, new Uint8Array(bytes).buffer);
              fileIo.closeSync(file);
              result.success(uris[0]);
            })
            .catch((error: Error) => result.error('save_error', `${error}`, null));
          return;
        }
        result.notImplemented();
      },
    });
  }
}

/**
 * 音量键事件：1 = 音量上，2 = 音量下。
 * 只有 Dart 侧（阅读页）订阅时才会拦截按键。
 */
class VolumeKeyStreamHandler implements StreamHandler {
  private events?: EventSink;
  private up?: (event: KeyEvent) => void;
  private down?: (event: KeyEvent) => void;

  onListen(_args: Object | null, events: EventSink): void {
    this.dispose();
    this.events = events;
    const up = (_event: KeyEvent): void => {
      this.events?.success(1);
    };
    const down = (_event: KeyEvent): void => {
      this.events?.success(2);
    };
    try {
      inputConsumer.on(
        'keyPressed',
        { key: KeyCode.KEYCODE_VOLUME_UP, action: 1, isRepeat: false },
        up,
      );
      this.up = up;
      inputConsumer.on(
        'keyPressed',
        { key: KeyCode.KEYCODE_VOLUME_DOWN, action: 1, isRepeat: false },
        down,
      );
      this.down = down;
    } catch (error) {
      this.dispose();
      events.error('VOLUME_UNAVAILABLE', `${error}`, null);
    }
  }

  onCancel(_args: Object | null): void {
    this.dispose();
  }

  dispose(): void {
    const callbacks = [this.up, this.down];
    this.events = undefined;
    this.up = undefined;
    this.down = undefined;
    for (const callback of callbacks) {
      if (callback === undefined) {
        continue;
      }
      try {
        inputConsumer.off('keyPressed', callback);
      } catch (_) {
        // 释放失败不影响后续订阅。
      }
    }
  }
}
