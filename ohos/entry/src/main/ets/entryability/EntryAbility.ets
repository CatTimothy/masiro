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
import {
  Want,
  WantAgent,
  AbilityConstant,
  Configuration,
  ConfigurationConstant,
  wantAgent,
} from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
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
  private backgroundDownloadRunning: boolean = false;
  private backgroundDownloadText: string = '正在后台下载小说';
  private backgroundNotificationId: number = 0;
  private backgroundProgress: number = 1;
  private backgroundProgressTimer: number = -1;
  private backgroundSyncRunning: boolean = false;
  private backgroundSyncNotificationId: number = 0;
  private backgroundSyncDirection: string = '';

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

  /** 用系统长时任务（dataTransfer）让 Flutter 引擎离开前台后仍能跑下载队列。 */
  private async startBackgroundDownload(text: string, progress: number = 0): Promise<void> {
    if (this.backgroundDownloadRunning) {
      this.updateBackgroundDownload(text, progress);
      return;
    }
    if (text.length > 0) {
      this.backgroundDownloadText = text;
    }
    this.backgroundProgress = Math.max(0, Math.min(100, progress));
    // 长时任务通知依附通知授权；用户拒绝时仍尝试申请，让上层拿到错误。
    try {
      await notificationManager.requestEnableNotification(this.context);
    } catch (_) {
      // 没有通知权限时 startBackgroundRunning 可能会直接失败，由它报错。
    }
    const info: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: this.context.abilityInfo.bundleName,
          abilityName: this.context.abilityInfo.name,
          parameters: {
            masiroRoute: 'downloads',
          },
        },
      ],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: 0,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG],
    };
    const agent: WantAgent = await wantAgent.getWantAgent(info);
    const backgroundModes: string[] = ['dataTransfer'];
    const notification = await backgroundTaskManager.startBackgroundRunning(
      this.context,
      backgroundModes,
      agent,
    );
    this.backgroundNotificationId = notification.notificationId;
    this.backgroundDownloadRunning = true;
    this.startBackgroundProgressTimer();
  }

  /** Dart 报告真实下载进度；只重发卡片，不重建长时任务。 */
  private updateBackgroundDownload(text: string, progress: number): void {
    if (text.length > 0) {
      this.backgroundDownloadText = text;
    }
    this.backgroundProgress = Math.max(0, Math.min(100, progress));
    if (this.backgroundDownloadRunning) {
      this.publishBackgroundProgress();
    }
  }

  private startBackgroundProgressTimer(): void {
    this.stopBackgroundProgressTimer();
    this.publishBackgroundProgress();
    this.backgroundProgressTimer = setInterval(() => {
      this.publishBackgroundProgress();
    }, 60000);
  }

  private stopBackgroundProgressTimer(): void {
    if (this.backgroundProgressTimer !== -1) {
      clearInterval(this.backgroundProgressTimer);
      this.backgroundProgressTimer = -1;
    }
  }

  /**
   * dataTransfer 长时任务要求持续更新进度通知（超过 10 分钟不更新会被系统取消）。
   * 下载进度由 Dart 侧驱动，这里用实际数据传输仍在进行的心跳更新，避免任务被回收。
   */
  private publishBackgroundProgress(): void {
    if (!this.backgroundDownloadRunning || this.backgroundNotificationId === 0) {
      return;
    }
    const percent = Math.max(0, Math.min(100, this.backgroundProgress));
    const template: notificationManager.NotificationTemplate = {
      name: 'downloadTemplate',
      data: {
        title: '真白萌',
        fileName: 'offline-download',
        progressValue: percent,
      },
    };
    const request: notificationManager.NotificationRequest = {
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_SYSTEM_LIVE_VIEW,
        systemLiveView: {
          typeCode: 8,
          title: '真白萌',
          text: `${this.backgroundDownloadText} ${Math.round(percent)}%`,
        },
      },
      id: this.backgroundNotificationId,
      notificationSlotType: notificationManager.SlotType.LIVE_VIEW,
      template: template,
    };
    notificationManager.publish(request).catch(() => {
      // 更新失败不影响下载；下一次心跳再试。
    });
  }

  /** WebDAV 同步期间的长时任务 + 系统卡片。 */
  private async startSyncCard(): Promise<void> {
    if (this.backgroundSyncRunning) {
      return;
    }
    try {
      await notificationManager.requestEnableNotification(this.context);
    } catch (_) {
      // 没有通知权限时继续尝试启动长时任务，失败由系统报出。
    }
    const info: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: this.context.abilityInfo.bundleName,
          abilityName: this.context.abilityInfo.name,
          parameters: {
            masiroRoute: 'sync-tasks',
          },
        },
      ],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: 1,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG],
    };
    const agent: WantAgent = await wantAgent.getWantAgent(info);
    const backgroundModes: string[] = ['dataTransfer'];
    const notification = await backgroundTaskManager.startBackgroundRunning(
      this.context,
      backgroundModes,
      agent,
    );
    this.backgroundSyncNotificationId = notification.notificationId;
    this.backgroundSyncRunning = true;
    this.backgroundSyncDirection = '';
    this.publishSyncNotification();
  }

  /** 同步方向确定后更新系统卡片上的文案，不重建长时任务。 */
  private updateSyncCard(direction: string): void {
    if (!this.backgroundSyncRunning || direction.length === 0) {
      return;
    }
    this.backgroundSyncDirection = direction;
    this.publishSyncNotification();
  }

  private publishSyncNotification(): void {
    if (!this.backgroundSyncRunning || this.backgroundSyncNotificationId === 0) {
      return;
    }
    const template: notificationManager.NotificationTemplate = {
      name: 'syncTemplate',
      data: {
        title: '真白萌',
        fileName: 'webdav-sync',
        progressValue: 1,
      },
    };
    const request: notificationManager.NotificationRequest = {
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_SYSTEM_LIVE_VIEW,
        systemLiveView: {
          typeCode: 8,
          title: '真白萌',
          text: this.backgroundSyncDirection === 'upload'
            ? 'WebDAV 同步中：上传'
            : this.backgroundSyncDirection === 'download'
              ? 'WebDAV 同步中：下载'
              : 'WebDAV 同步中',
        },
      },
      id: this.backgroundSyncNotificationId,
      notificationSlotType: notificationManager.SlotType.LIVE_VIEW,
      template: template,
    };
    notificationManager.publish(request).catch(() => {
      // 通知更新失败不影响同步；系统回收长时任务前会再次尝试。
    });
  }

  private async stopSyncCard(): Promise<void> {
    if (!this.backgroundSyncRunning) {
      return;
    }
    const notificationId = this.backgroundSyncNotificationId;
    this.backgroundSyncRunning = false;
    this.backgroundSyncNotificationId = 0;
    // 如果离线下载正在使用同一个长时任务，不能把它的保活一起停掉。
    if (!this.backgroundDownloadRunning) {
      await backgroundTaskManager.stopBackgroundRunning(this.context);
    }
    if (notificationId !== 0) {
      notificationManager.cancel(notificationId).catch(() => {
        // 长时任务结束时系统可能已经移除通知。
      });
    }
  }

  private async stopBackgroundDownload(): Promise<void> {
    if (!this.backgroundDownloadRunning) {
      return;
    }
    this.stopBackgroundProgressTimer();
    this.backgroundDownloadRunning = false;
    const notificationId = this.backgroundNotificationId;
    this.backgroundNotificationId = 0;
    await backgroundTaskManager.stopBackgroundRunning(this.context);
    if (notificationId !== 0) {
      notificationManager.cancel(notificationId).catch(() => {
        // 长时任务结束时系统可能已经移除通知。
      });
    }
  }

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // 桌面长按快捷方式：把目标页面记下来，交给 Flutter 启动后跳转。
    const route = want?.parameters?.['masiroRoute'] ?? want?.uri;
    if (typeof route === 'string') {
      this.initialRoute = route;
    }
    super.onCreate(want, launchParam);
  }

  onDestroy(): void {
    if (this.backgroundDownloadRunning) {
      this.stopBackgroundProgressTimer();
      this.backgroundDownloadRunning = false;
      backgroundTaskManager.stopBackgroundRunning(this.context).catch(() => {
        // Ability 已销毁时系统可能已经回收长时任务，忽略关闭失败。
      });
    }
    if (this.backgroundSyncRunning) {
      this.backgroundSyncRunning = false;
      this.backgroundSyncNotificationId = 0;
      backgroundTaskManager.stopBackgroundRunning(this.context).catch(() => {
        // Ability 已销毁时系统可能已经回收长时任务，忽略关闭失败。
      });
    }
    super.onDestroy();
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const route = want?.parameters?.['masiroRoute'] ?? want?.uri;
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

    const sync = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/sync',
    );
    sync.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
        if (call.method === 'startSyncCard') {
          this.startSyncCard()
            .then(() => result.success(true))
            .catch((error: Error) => {
              result.error('SYNC_CARD_START_FAILED', `${error}`, null);
            });
          return;
        }
        if (call.method === 'updateSyncCard') {
          this.updateSyncCard((call.argument('direction') as string) ?? '');
          result.success(true);
          return;
        }
        if (call.method === 'stopSyncCard') {
          this.stopSyncCard()
            .then(() => result.success(true))
            .catch((error: Error) => {
              result.error('SYNC_CARD_STOP_FAILED', `${error}`, null);
            });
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
        if (call.method === 'startBackgroundDownload') {
          this.startBackgroundDownload(
            (call.argument('text') as string) ?? '',
            (call.argument('progress') as number) ?? 0,
          )
            .then(() => result.success(true))
            .catch((error: Error) => {
              result.error('BACKGROUND_START_FAILED', `${error}`, null);
            });
          return;
        }

        if (call.method === 'updateBackgroundDownload') {
          this.updateBackgroundDownload(
            (call.argument('text') as string) ?? '',
            (call.argument('progress') as number) ?? 0,
          );
          result.success(true);
          return;
        }

        if (call.method === 'stopBackgroundDownload') {
          this.stopBackgroundDownload()
            .then(() => result.success(true))
            .catch((error: Error) => {
              result.error('BACKGROUND_STOP_FAILED', `${error}`, null);
            });
          return;
        }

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
