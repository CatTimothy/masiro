import {
  FlutterAbility,
  FlutterEngine,
  MethodChannel,
  MethodCall,
  MethodResult,
} from '@ohos/flutter_ohos';
import { webview } from '@kit.ArkWeb';
import { Want, AbilityConstant } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { window } from '@kit.ArkUI';
import { systemShare } from '@ohos.arkui.systemShare';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';

/**
 * 鸿蒙侧补充的两个通道：
 * - com.qingnovel.masiro/cookies：用 ArkWeb 原生读取 cookie（站点会话是 HttpOnly）。
 * - com.qingnovel.masiro/files：保存日志等文件（系统文件选择器）。
 */
export default class EntryAbility extends FlutterAbility {
  private initialRoute: string = '';
  private shortcutChannel: MethodChannel | null = null;

  onWindowStageCreate(windowStage: window.WindowStage): void {
    super.onWindowStageCreate(windowStage);
    try {
      // 让内容延伸到状态栏/手势条区域，底部不再出现一条纯色块。
      const mainWindow = windowStage.getMainWindowSync();
      mainWindow.setWindowLayoutFullScreen(true);
      mainWindow.setWindowBackgroundColor('#00000000');
      // 系统栏（状态栏 / 手势条）设为全透明，内容才能真正延伸到手势条区域。
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        navigationBarContentColor: '#FF000000',
      });
    } catch (error) {
      // 老版本窗口 API 不支持时忽略。
    }
  }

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
              utd: utd.UniformDataType.PLAIN_TEXT,
              content: text,
            });
            const controller = new systemShare.ShareController(data);
            controller.show(this.context, {
              selectionMode: systemShare.SelectionMode.SINGLE,
              previewMode: systemShare.SharePreviewMode.DEFAULT,
            });
            result.success(true);
          } catch (error) {
            result.error('share_error', `${error}`, null);
          }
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
