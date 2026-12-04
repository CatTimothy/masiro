import {
  FlutterAbility,
  FlutterEngine,
  MethodChannel,
  MethodCall,
  MethodResult,
} from '@ohos/flutter_ohos';
import { webview } from '@kit.ArkWeb';
import { fileIo, picker } from '@kit.CoreFileKit';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';

/**
 * 鸿蒙侧补充的两个通道：
 * - com.qingnovel.masiro/cookies：用 ArkWeb 原生读取 cookie（站点会话是 HttpOnly）。
 * - com.qingnovel.masiro/files：保存日志等文件（系统文件选择器）。
 * - com.qingnovel.masiro/back：把系统返回键转发给 Flutter，实现「连按两次退出」。
 */
export default class EntryAbility extends FlutterAbility {
  private backChannel: MethodChannel | null = null;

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

    const files = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/files',
    );
    files.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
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

    this.backChannel = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/back',
    );
  }

  // 系统返回键：交给 Flutter 处理（首页连按两次退出、子页面返回上一页）。
  onBackPressed(): void {
    const channel = this.backChannel;
    if (channel === null) {
      this.context.terminateSelf();
      return;
    }
    channel.invokeMethod('onBack', null)
      .then((exit: boolean) => {
        if (exit === true) {
          this.context.terminateSelf();
        }
      });
  }
}
