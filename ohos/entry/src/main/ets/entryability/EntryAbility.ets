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
import { BusinessError } from '@ohos.base';
import { fileIo, picker, fileUri } from '@kit.CoreFileKit';
import { window } from '@kit.ArkUI';
import systemShare from '@hms.collaboration.systemShare';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import { ReadingWidgetService } from '../widget/ReadingWidgetService';

/**
 * 鸿蒙侧补充的两个通道：
 * - com.qingnovel.masiro/cookies：用 ArkWeb 原生读取 cookie（站点会话是 HttpOnly）。
 * - com.qingnovel.masiro/files：保存日志等文件（系统文件选择器）。
 */
export default class EntryAbility extends FlutterAbility {
  private initialRoute: string = '';
  private mainWindowStage?: window.WindowStage;
  // 通知渠道只确保一次，避免每条通知都重建渠道、覆盖用户的渠道设置。
  private notificationSlotsReady: boolean = false;
  // WebDAV 同步提醒单独占一个通知 id，使用「其他」渠道，不影响社交通讯消息。
  private syncNoticeId: number = 4310;
  // 鸿蒙一个 UIAbility 同一时刻只维护一个 dataTransfer 长时任务/一张卡。
  // 下载与同步共用同一个任务，下载优先；两者都结束时才停止长时任务。
  private backgroundTransferRunning: boolean = false;
  private backgroundTransferNotificationId: number = 0;
  private backgroundTransferTaskId: number = 0;
  private backgroundDownloadActive: boolean = false;
  private backgroundDownloadText: string = '正在后台下载小说';
  private backgroundDownloadProgress: number = 0;
  private backgroundSyncActive: boolean = false;
  private backgroundSyncDirection: string = '';
  private backgroundProgressTimer: number = -1;
  private transferQueue: Promise<void> = Promise.resolve();
  private transferCancellation = (
    info: backgroundTaskManager.ContinuousTaskCancelInfo,
  ): void => {
    if (!this.backgroundTransferRunning ||
      info.id !== this.backgroundTransferTaskId) {
      return;
    }
    this.backgroundTransferRunning = false;
    this.backgroundTransferNotificationId = 0;
    this.backgroundTransferTaskId = 0;
    this.stopBackgroundProgressTimer();
  };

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

  private enqueueTransfer(work: () => Promise<void>): Promise<void> {
    const next = this.transferQueue.then(work);
    this.transferQueue = next.catch(() => {});
    return next;
  }

  private hasActiveTransfer(): boolean {
    return this.backgroundDownloadActive || this.backgroundSyncActive;
  }

  private currentTransferRoute(): string {
    return this.backgroundDownloadActive ? 'downloads' : 'sync-tasks';
  }

  private currentTransferText(): string {
    if (this.backgroundDownloadActive) {
      return `${this.backgroundDownloadText} ` +
        `${Math.round(this.backgroundDownloadProgress)}%`;
    }
    if (this.backgroundSyncDirection === 'upload') {
      return 'WebDAV 同步中：上传';
    }
    if (this.backgroundSyncDirection === 'download') {
      return 'WebDAV 同步中：下载';
    }
    return 'WebDAV 同步中';
  }

  private currentTransferProgress(): number {
    return this.backgroundDownloadActive
      ? Math.max(0, Math.min(100, this.backgroundDownloadProgress))
      : 1;
  }

  private errorText(error: Object): string {
    const e = error as BusinessError;
    return e.code !== undefined ? `${e.code}: ${e.message}` : `${error}`;
  }

  private async createTransferAgent(route: string): Promise<WantAgent> {
    const info: wantAgent.WantAgentInfo = {
      wants: [
        {
          bundleName: this.context.abilityInfo.bundleName,
          abilityName: this.context.abilityInfo.name,
          parameters: {
            masiroRoute: route,
          },
        },
      ],
      actionType: wantAgent.OperationType.START_ABILITY,
      // 不同目标使用不同 requestCode，避免 UPDATE_PRESENT_FLAG 相互覆盖。
      requestCode: route === 'downloads' ? 0 : 1,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG],
    };
    return wantAgent.getWantAgent(info);
  }

  private startBackgroundProgressTimer(): void {
    if (this.backgroundProgressTimer !== -1) {
      return;
    }
    this.backgroundProgressTimer = setInterval(() => {
      if (this.backgroundTransferRunning) {
        this.publishTransferCard().catch((error: Error) => {
          console.error('publish transfer card failed:',
            this.errorText(error));
        });
      }
    }, 60000);
  }

  private stopBackgroundProgressTimer(): void {
    if (this.backgroundProgressTimer !== -1) {
      clearInterval(this.backgroundProgressTimer);
      this.backgroundProgressTimer = -1;
    }
  }

  private async startTransferTask(): Promise<void> {
    try {
      await notificationManager.requestEnableNotification(this.context);
    } catch (_) {
      // 没有通知权限时 startBackgroundRunning 可能会直接失败，由它报错。
    }
    const route = this.currentTransferRoute();
    const agent = await this.createTransferAgent(route);
    const notification = await backgroundTaskManager.startBackgroundRunning(
      this.context,
      ['dataTransfer'],
      agent,
    );
    this.backgroundTransferNotificationId = notification.notificationId;
    this.backgroundTransferTaskId = notification.continuousTaskId ?? 0;
    this.backgroundTransferRunning = true;
    this.startBackgroundProgressTimer();
  }

  private async stopTransferTask(): Promise<void> {
    this.stopBackgroundProgressTimer();
    const notificationId = this.backgroundTransferNotificationId;
    const wasRunning = this.backgroundTransferRunning;
    this.backgroundTransferRunning = false;
    this.backgroundTransferNotificationId = 0;
    this.backgroundTransferTaskId = 0;
    if (notificationId !== 0) {
      notificationManager.cancel(notificationId).catch(() => {
        // 长时任务结束时系统可能已经移除通知。
      });
    }
    if (wasRunning) {
      try {
        await backgroundTaskManager.stopBackgroundRunning(this.context);
      } catch (error) {
        console.error('stop transfer task failed:', this.errorText(error));
      }
    }
  }

  private async reconcileTransfer(): Promise<void> {
    if (!this.hasActiveTransfer()) {
      await this.stopTransferTask();
      return;
    }
    if (!this.backgroundTransferRunning) {
      await this.startTransferTask();
    }
    await this.publishTransferCard();
  }

  private async publishTransferCard(): Promise<void> {
    if (!this.backgroundTransferRunning ||
      this.backgroundTransferNotificationId === 0 ||
      !this.hasActiveTransfer()) {
      return;
    }
    const route = this.currentTransferRoute();
    const text = this.currentTransferText();
    const progress = this.currentTransferProgress();
    const agent = await this.createTransferAgent(route);
    if (!this.backgroundTransferRunning) {
      return;
    }
    const template: notificationManager.NotificationTemplate = {
      name: 'downloadTemplate',
      data: {
        title: '真白萌',
        fileName: text,
        progressValue: progress,
      },
    };
    const request: notificationManager.NotificationRequest = {
      id: this.backgroundTransferNotificationId,
      wantAgent: agent,
      tapDismissed: false,
      isAlertOnce: true,
      content: {
        notificationContentType:
          notificationManager.ContentType.NOTIFICATION_CONTENT_SYSTEM_LIVE_VIEW,
        systemLiveView: {
          typeCode: 8,
          title: '真白萌',
          text: text,
        },
      },
      notificationSlotType: notificationManager.SlotType.LIVE_VIEW,
      template: template,
    };
    try {
      await notificationManager.publish(request);
    } catch (error) {
      // 当前模板不支持 syncTemplate；只允许 downloadTemplate，失败时保留
      // 系统默认长时任务通知，因此必须把具体错误码记下来。
      console.error('publish transfer card failed:',
        this.errorText(error));
    }
  }

  /** Dart 报告下载进度；只更新卡片，不重建长时任务。 */
  private startBackgroundDownload(
    text: string,
    progress: number = 0,
  ): Promise<void> {
    return this.enqueueTransfer(async (): Promise<void> => {
      this.backgroundDownloadActive = true;
      if (text.length > 0) {
        this.backgroundDownloadText = text;
      }
      this.backgroundDownloadProgress =
        Math.max(0, Math.min(100, progress));
      await this.reconcileTransfer();
    });
  }

  private updateBackgroundDownload(
    text: string,
    progress: number,
  ): Promise<void> {
    return this.startBackgroundDownload(text, progress);
  }

  private stopBackgroundDownload(): Promise<void> {
    return this.enqueueTransfer(async (): Promise<void> => {
      this.backgroundDownloadActive = false;
      await this.reconcileTransfer();
    });
  }

  /** WebDAV 同步期间复用同一个 dataTransfer 长时任务/卡片。 */
  private startSyncCard(): Promise<void> {
    return this.enqueueTransfer(async (): Promise<void> => {
      this.backgroundSyncActive = true;
      this.backgroundSyncDirection = '';
      await this.cancelSyncNotice();
      await this.reconcileTransfer();
    });
  }

  private updateSyncCard(direction: string): Promise<void> {
    return this.enqueueTransfer(async (): Promise<void> => {
      if (!this.backgroundSyncActive || direction.length === 0) {
        return;
      }
      this.backgroundSyncDirection = direction;
      await this.reconcileTransfer();
      await this.publishSyncNotice();
    });
  }

  private stopSyncCard(): Promise<void> {
    return this.enqueueTransfer(async (): Promise<void> => {
      this.backgroundSyncActive = false;
      await this.cancelSyncNotice();
      await this.reconcileTransfer();
    });
  }

  /**
   * WebDAV 同步提醒走「其他」渠道；长时任务本身仍是系统要求的 LIVE_VIEW。
   * 只在真正开始上传/下载时出现，启动检查/noop 不打扰。
   */
  private async publishSyncNotice(): Promise<void> {
    const direction = this.backgroundSyncDirection;
    if (!this.backgroundSyncActive ||
      (direction !== 'upload' && direction !== 'download')) {
      return;
    }
    const agent = await this.createTransferAgent('sync-tasks');
    const text = direction === 'upload'
      ? 'WebDAV 同步中：上传'
      : 'WebDAV 同步中：下载';
    try {
      await notificationManager.publish({
        id: this.syncNoticeId,
        wantAgent: agent,
        isAlertOnce: true,
        content: {
          notificationContentType:
            notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: '真白萌',
            text: text,
          },
        },
        notificationSlotType: notificationManager.SlotType.OTHER_TYPES,
      });
    } catch (error) {
      console.error('publish sync notice failed:', this.errorText(error));
    }
  }

  private async cancelSyncNotice(): Promise<void> {
    try {
      await notificationManager.cancel(this.syncNoticeId);
    } catch (_) {
      // 没有该通知时系统可能返回错误，忽略。
    }
  }

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // 桌面长按快捷方式：把目标页面记下来，交给 Flutter 启动后跳转。
    const route = want?.parameters?.['masiroRoute'] ?? want?.uri;
    if (typeof route === 'string') {
      this.initialRoute = route;
    }
    try {
      backgroundTaskManager.on('continuousTaskCancel', this.transferCancellation);
    } catch (_) {
      // 注册失败时仍保留原有卡片逻辑。
    }
    super.onCreate(want, launchParam);
    this.ensureNotificationSlots();
  }

  onDestroy(): void {
    notificationManager.cancel(this.syncNoticeId).catch(() => {
      // Ability 销毁时通知可能已被系统移除。
    });
    this.stopBackgroundProgressTimer();
    if (this.backgroundTransferRunning) {
      this.backgroundTransferRunning = false;
      this.backgroundTransferNotificationId = 0;
      this.backgroundTransferTaskId = 0;
      backgroundTaskManager.stopBackgroundRunning(this.context).catch(() => {
        // Ability 已销毁时系统可能已经回收长时任务，忽略关闭失败。
      });
    }
    try {
      backgroundTaskManager.off('continuousTaskCancel', this.transferCancellation);
    } catch (_) {
      // Ability 销毁时忽略监听移除失败。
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
        if (call.method === 'enableThirdPartyCookies') {
          try {
            webview.WebCookieManager.putAcceptThirdPartyCookieEnabled(true);
            result.success(true);
          } catch (error) {
            const e = error as BusinessError;
            result.error('cookie_third_party_error', `${e.code} ${e.message}`, null);
          }
          return;
        }
        if (call.method === 'setLoginCookies') {
          const targetUrl = (call.argument('url') as string) ?? 'https://masiro.me';
          const cookies = (call.argument('cookies') as Array<string>) ?? [];
          (async () => {
            for (const cookie of cookies) {
              await webview.WebCookieManager.configCookie(targetUrl, cookie);
            }
            result.success(true);
          })().catch((error: BusinessError) => {
            result.error('cookie_set_error', `${error.code} ${error.message}`, null);
          });
          return;
        }
        if (call.method === 'clearLoginCookies') {
          const targetUrl = (call.argument('url') as string) ?? 'https://masiro.me';
          webview.WebCookieManager.fetchCookie(targetUrl)
            .then(async (raw: string) => {
              const entries = (raw ?? '').split(';');
              for (const entry of entries) {
                const eq = entry.indexOf('=');
                if (eq <= 0) {
                  continue;
                }
                const name = entry.substring(0, eq).trim();
                const lower = name.toLowerCase();
                if (!name ||
                    lower === 'cf_clearance' ||
                    lower.startsWith('cf_') ||
                    lower.startsWith('__cf') ||
                    lower.startsWith('_cf')) {
                  continue;
                }
                await webview.WebCookieManager.configCookie(
                  targetUrl,
                  `${name}=; Path=/; Max-Age=0`,
                );
              }
              result.success(true);
            })
            .catch((error: Error) => {
              result.error('cookie_clear_error', `${error}`, null);
            });
          return;
        }
        if (call.method === 'clearCookies') {
          webview.WebCookieManager.clearAllCookies()
            .then(() => result.success(true))
            .catch((error: Error) => {
              result.error('cookie_clear_error', `${error}`, null);
            });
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
              result.error('SYNC_CARD_START_FAILED',
                this.errorText(error), null);
            });
          return;
        }
        if (call.method === 'updateSyncCard') {
          this.updateSyncCard((call.argument('direction') as string) ?? '')
            .then(() => result.success(true))
            .catch((error: Error) => {
              result.error('SYNC_CARD_UPDATE_FAILED',
                this.errorText(error), null);
            });
          return;
        }
        if (call.method === 'stopSyncCard') {
          this.stopSyncCard()
            .then(() => result.success(true))
            .catch((error: Error) => {
              result.error('SYNC_CARD_STOP_FAILED',
                this.errorText(error), null);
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
              result.error('BACKGROUND_START_FAILED',
                this.errorText(error), null);
            });
          return;
        }

        if (call.method === 'updateBackgroundDownload') {
          this.updateBackgroundDownload(
            (call.argument('text') as string) ?? '',
            (call.argument('progress') as number) ?? 0,
          )
            .then(() => result.success(true))
            .catch((error: Error) => {
              result.error('BACKGROUND_UPDATE_FAILED',
                this.errorText(error), null);
            });
          return;
        }

        if (call.method === 'stopBackgroundDownload') {
          this.stopBackgroundDownload()
            .then(() => result.success(true))
            .catch((error: Error) => {
              result.error('BACKGROUND_STOP_FAILED',
                this.errorText(error), null);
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

    // 桌面小组件：Flutter 负责生成三份快照，原生卡片负责展示与点击跳转。
    const widgets = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/widgets',
    );
    widgets.setMethodCallHandler(
      new ReadingWidgetService(this.context.filesDir),
    );

    const notifications = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/notifications',
    );
    notifications.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
        if (call.method === 'areNotificationsEnabled') {
          notificationManager.isNotificationEnabled()
            .then((enabled: boolean) => result.success(enabled))
            .catch((error: BusinessError) => {
              result.error('NOTIFICATION_PERMISSION_QUERY_FAILED',
                `${error.code} ${error.message}`, null);
            });
          return;
        }
        if (call.method === 'requestNotificationPermission') {
          this.requestNotificationPermission()
            .then((enabled: boolean) => result.success(enabled))
            .catch((error: BusinessError) => {
              result.error('NOTIFICATION_PERMISSION_REQUEST_FAILED',
                `${error.code} ${error.message}`, null);
            });
          return;
        }
        if (call.method === 'showNotification') {
          const id = call.argument('id') as number;
          const title = call.argument('title') as string;
          const body = call.argument('body') as string;
          const route = call.argument('route') as string;
          if (typeof id !== 'number' || !Number.isFinite(id) ||
              typeof title !== 'string' || typeof body !== 'string' ||
              typeof route !== 'string') {
            result.error('NOTIFICATION_ARGUMENT_ERROR', 'Invalid notification', null);
            return;
          }
          this.showNotification(id, title, body, route)
            .then((shown: boolean) => result.success(shown))
            .catch((error: BusinessError) => {
              result.error('NOTIFICATION_PUBLISH_FAILED',
                `${error.code} ${error.message}`, null);
            });
          return;
        }
        result.notImplemented();
      },
    });
  }

  /**
   * 小说更新/系统消息/回复按“社交通讯”发布；WebDAV 同步提醒单独使用
   * “其他”渠道。两个渠道都只确保创建一次，不删除“其他”，避免系统设置页
   * 看不到 WebDAV 的同步提醒。
   */
  private async ensureNotificationSlots(): Promise<void> {
    if (this.notificationSlotsReady) {
      return;
    }
    this.notificationSlotsReady = true;
    try {
      await notificationManager.addSlot(
        notificationManager.SlotType.SOCIAL_COMMUNICATION,
      );
    } catch (_) {
      // 渠道已存在或系统暂时不可用时，publish 仍会按 social 类型发布。
    }
    try {
      await notificationManager.addSlot(
        notificationManager.SlotType.OTHER_TYPES,
      );
    } catch (_) {
      // 渠道已存在或系统暂时不可用时，publish 仍会按 other 类型发布。
    }
  }

  private async requestNotificationPermission(): Promise<boolean> {
    if (!await notificationManager.isNotificationEnabled()) {
      await notificationManager.requestEnableNotification(this.context);
    }
    return await notificationManager.isNotificationEnabled();
  }

  private async showNotification(
    id: number,
    title: string,
    body: string,
    route: string,
  ): Promise<boolean> {
    if (!await notificationManager.isNotificationEnabled()) {
      return false;
    }
    await this.ensureNotificationSlots();
    const agent = await wantAgent.getWantAgent({
      wants: [
        {
          bundleName: this.context.abilityInfo.bundleName,
          abilityName: this.context.abilityInfo.name,
          parameters: {
            masiroRoute: route,
          },
        },
      ],
      actionType: wantAgent.OperationType.START_ABILITY,
      // 每条通知独立 requestCode，否则 wantAgent 会覆盖上一张卡片的目标。
      requestCode: Math.abs(id) % 1000000 + 1000,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG],
    });
    await notificationManager.publish({
      id: id,
      wantAgent: agent,
      notificationSlotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
      content: {
        notificationContentType:
          notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: title,
          text: body,
        },
      },
    });
    return true;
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
