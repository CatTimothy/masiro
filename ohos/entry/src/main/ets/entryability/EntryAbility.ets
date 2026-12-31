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
  abilityAccessCtrl,
  Permissions,
} from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { BusinessError } from '@ohos.base';
import { rpc } from '@kit.IPCKit';
import { fileIo, picker, fileUri } from '@kit.CoreFileKit';
import { promptAction, window } from '@kit.ArkUI';
import { geoLocationManager } from '@kit.LocationKit';
import { vibrator } from '@kit.SensorServiceKit';
import { PipManager } from './PipManager';
import systemShare from '@hms.collaboration.systemShare';
import { systemShare as systemShareKit } from '@kit.ShareKit';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import { ReadingWidgetService } from '../widget/ReadingWidgetService';
import { ReadingWidgetStore } from '../widget/ReadingWidgetStore';
import { ScanService } from '../bridge/ScanService';
import { ShortcutService } from '../bridge/ShortcutService';

class TtsControlResult implements rpc.Parcelable {
  marshalling(_messageSequence: rpc.MessageSequence): boolean {
    return true;
  }

  unmarshalling(_messageSequence: rpc.MessageSequence): boolean {
    return true;
  }
}

/**
 * 鸿蒙侧补充的两个通道：
 * - com.qingnovel.masiro/cookies：用 ArkWeb 原生读取 cookie（站点会话是 HttpOnly）。
 * - com.qingnovel.masiro/files：保存日志等文件（系统文件选择器）。
 */
export default class EntryAbility extends FlutterAbility {
  private initialRoute: string = '';
  private pendingShareWant?: Want;
  private mainWindowStage?: window.WindowStage;
  // 通知渠道只确保一次，避免每条通知都重建渠道、覆盖用户的渠道设置。
  private notificationSlotsReady: boolean = false;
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
  private ttsActive: boolean = false;
  private ttsStarting: boolean = false;
  private ttsStartingTimeoutTimer: number = -1;
  private ttsStartingToastTimer: number = -1;
  private ttsBackgroundRunning: boolean = false;
  private ttsBackgroundNotificationId: number = 0;
  private ttsBackgroundTaskId: number = 0;
  private ttsBackgroundTimeout: number = -1;
  private ttsBackgroundLaunch: boolean = false;
  private ttsShortcutLaunch: boolean = false;
  private ttsUiPending: boolean = false;
  private ttsUiChannel: MethodChannel | null = null;
  private pendingTtsWidgetCommand: string = '';
  private static sharedShortcutChannel: MethodChannel | null = null;

  // 鸿蒙后台保护：三种方式可叠加（定位与下载互斥），常驻通知独立。
  private backgroundProtectionDownloadEnabled: boolean = false;
  private backgroundProtectionLocationEnabled: boolean = false;
  private backgroundProtectionPipEnabled: boolean = false;
  private backgroundProtectionNotificationEnabled: boolean = false;
  private backgroundProtectionDownloadActive: boolean = false;
  private backgroundProtectionLocationRunning: boolean = false;
  private backgroundProtectionLocationTaskId: number = 0;
  private backgroundProtectionNotificationId: number = 4311;
  private backgroundProtectionNotificationPublished: boolean = false;
  private backgroundProtectionForeground: boolean = true;
  private locationChangeCallback = (): void => {};
  private pipManager: PipManager = PipManager.getInstance();
  private transferQueue: Promise<void> = Promise.resolve();
  private transferCancellation = (
    info: backgroundTaskManager.ContinuousTaskCancelInfo,
  ): void => {
    if (this.backgroundProtectionLocationRunning &&
      info.id === this.backgroundProtectionLocationTaskId) {
      this.backgroundProtectionLocationRunning = false;
      this.backgroundProtectionLocationTaskId = 0;
      return;
    }
    if (this.ttsBackgroundRunning && info.id === this.ttsBackgroundTaskId) {
      this.ttsBackgroundRunning = false;
      this.ttsBackgroundNotificationId = 0;
      this.ttsBackgroundTaskId = 0;
      return;
    }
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
    if (this.ttsBackgroundLaunch && !this.ttsShortcutLaunch) {
      this.ttsUiPending = true;
      this.deliverTtsUi();
    }
    // 页面加载完成后再设一次，覆盖引擎初始化期间可能的重置。
    this.applyWindowBackground(windowStage);
    // PiP 需要主窗口的 UIContext；放在 Flutter 引擎初始化完成之后创建。
    windowStage.getMainWindow().then((mainWindow: window.Window) => {
      this.pipManager.init(this.context, mainWindow.getUIContext());
    }).catch((error: BusinessError) => {
      console.error('init PiP after window stage failed:',
        this.errorText(error));
    });
  }

  onForeground(): void {
    this.backgroundProtectionForeground = true;
    super.onForeground();
    this.stopBackgroundProtection().catch((error: Error) => {
      console.error('stop background protection failed:', this.errorText(error));
    });
  }

  onBackground(): void {
    this.backgroundProtectionForeground = false;
    super.onBackground();
    this.applyBackgroundProtection().catch((error: Error) => {
      console.error('apply background protection failed:',
        this.errorText(error));
    });
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    super.onConfigurationUpdate(newConfig);
    // 深色/浅色切换时同步窗口底色，避免下次进入仍是旧颜色。
    if (this.mainWindowStage !== undefined) {
      this.applyWindowBackground(this.mainWindowStage);
    }
  }

  private shortcutChannel: MethodChannel | null = null;
  private ttsActionsChannel: MethodChannel | null = null;
  private ttsActionsReady: boolean = false;
  private shortcutService?: ShortcutService;
  private scanService?: ScanService;

  private enqueueTransfer(work: () => Promise<void>): Promise<void> {
    const next = this.transferQueue.then(work);
    this.transferQueue = next.catch(() => {});
    return next;
  }

  private hasActiveTransfer(): boolean {
    return this.backgroundDownloadActive ||
      this.backgroundSyncActive ||
      this.backgroundProtectionDownloadActive;
  }

  private currentTransferRoute(): string {
    if (this.backgroundDownloadActive) {
      return 'downloads';
    }
    if (this.backgroundSyncActive) {
      return 'sync-tasks';
    }
    return 'notice-push';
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
    if (this.backgroundSyncActive) {
      return 'WebDAV 同步中';
    }
    return '后台保护中';
  }

  private currentTransferProgress(): number {
    if (this.backgroundDownloadActive) {
      return Math.max(0, Math.min(100, this.backgroundDownloadProgress));
    }
    if (this.backgroundSyncActive) {
      return 1;
    }
    return 100;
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

  private async startTtsBackgroundTask(): Promise<void> {
    if (this.ttsBackgroundRunning) return;
    try {
      await notificationManager.requestEnableNotification(this.context);
    } catch (_) {
      // 通知权限缺失时由 startBackgroundRunning 返回具体错误。
    }
    if (this.backgroundTransferRunning) {
      await this.stopTransferTask();
    }
    if (this.backgroundProtectionLocationRunning) {
      await this.stopBackgroundLocation();
    }
    try {
      const agent = await this.createTransferAgent('tts');
      const notification = await backgroundTaskManager.startBackgroundRunning(
        this.context,
        ['audioPlayback'],
        agent,
      );
      this.ttsBackgroundRunning = true;
      this.ttsBackgroundNotificationId = notification.notificationId;
      this.ttsBackgroundTaskId = notification.continuousTaskId ?? 0;
      this.ttsBackgroundTimeout = setTimeout(() => {
        if (!this.ttsActive) {
          this.stopTtsBackgroundTask().catch(() => {});
        }
      }, 60000);
    } catch (error) {
      // 章节请求发生在真正出声之前；audioPlayback 任务若暂时不可用，
      // 退回到 dataTransfer 保活，至少先让后台能取到章节和书签。
      try {
        const agent = await this.createTransferAgent('tts');
        const notification = await backgroundTaskManager.startBackgroundRunning(
          this.context,
          ['dataTransfer'],
          agent,
        );
        this.ttsBackgroundRunning = true;
        this.ttsBackgroundNotificationId = notification.notificationId;
        this.ttsBackgroundTaskId = notification.continuousTaskId ?? 0;
        this.ttsBackgroundTimeout = setTimeout(() => {
          if (!this.ttsActive) {
            this.stopTtsBackgroundTask().catch(() => {});
          }
        }, 60000);
      } catch (fallbackError) {
        console.error('start TTS background task failed:',
          this.errorText(fallbackError));
      }
    }
  }

  private async stopTtsBackgroundTask(): Promise<void> {
    if (this.ttsBackgroundTimeout !== -1) {
      clearTimeout(this.ttsBackgroundTimeout);
      this.ttsBackgroundTimeout = -1;
    }
    if (!this.ttsBackgroundRunning) return;
    this.ttsBackgroundRunning = false;
    const notificationId = this.ttsBackgroundNotificationId;
    this.ttsBackgroundNotificationId = 0;
    this.ttsBackgroundTaskId = 0;
    if (notificationId !== 0) {
      notificationManager.cancel(notificationId).catch(() => {});
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(this.context);
    } catch (error) {
      console.error('stop TTS background task failed:', this.errorText(error));
    }
  }

  private async startTransferTask(): Promise<void> {
    if (this.ttsActive || this.ttsBackgroundRunning) return;
    // API 17 一个 UIAbility 同时只允许一个长时任务；定位模式让位给真实数据传输。
    if (this.backgroundProtectionLocationRunning) {
      await this.stopBackgroundLocation();
    }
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
    if (this.ttsActive || this.ttsBackgroundRunning) {
      await this.stopTransferTask();
      if (this.backgroundProtectionLocationRunning) {
        await this.stopBackgroundLocation();
      }
      return;
    }
    if (!this.hasActiveTransfer()) {
      await this.stopTransferTask();
      await this.maybeStartBackgroundLocation();
      return;
    }
    if (this.backgroundProtectionLocationRunning) {
      await this.stopBackgroundLocation();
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

  private async maybeStartBackgroundLocation(): Promise<void> {
    if (this.ttsActive ||
      this.backgroundProtectionForeground ||
      !this.backgroundProtectionLocationEnabled ||
      this.backgroundProtectionLocationRunning ||
      this.backgroundProtectionDownloadEnabled ||
      this.backgroundProtectionDownloadActive ||
      this.backgroundDownloadActive ||
      this.backgroundSyncActive) {
      return;
    }
    await this.startBackgroundLocation();
  }

  private async startBackgroundLocation(): Promise<void> {
    if (this.backgroundProtectionLocationRunning) {
      return;
    }
    let locationTaskStarted = false;
    try {
      const agent = await this.createTransferAgent('notice-push');
      const notification = await backgroundTaskManager.startBackgroundRunning(
        this.context,
        ['location'],
        agent,
      );
      locationTaskStarted = true;
      this.backgroundProtectionLocationTaskId =
        notification.continuousTaskId ?? 0;
      this.backgroundProtectionLocationRunning = true;
      const request: geoLocationManager.LocationRequest = {
        priority: geoLocationManager.LocationRequestPriority.LOW_POWER,
        timeInterval: 7200,
        distanceInterval: 10000,
        maxAccuracy: 1000,
      };
      geoLocationManager.on('locationChange', request, this.locationChangeCallback);
      console.info('background protection location started');
    } catch (error) {
      this.backgroundProtectionLocationRunning = false;
      this.backgroundProtectionLocationTaskId = 0;
      if (locationTaskStarted) {
        backgroundTaskManager.stopBackgroundRunning(this.context).catch(() => {
          // 定位订阅失败时尽量回收刚申请的长时任务。
        });
      }
      console.error('background protection location failed:',
        this.errorText(error));
    }
  }

  private async stopBackgroundLocation(): Promise<void> {
    if (!this.backgroundProtectionLocationRunning &&
      this.backgroundProtectionLocationTaskId === 0) {
      return;
    }
    this.backgroundProtectionLocationRunning = false;
    this.backgroundProtectionLocationTaskId = 0;
    try {
      geoLocationManager.off('locationChange');
    } catch (_) {
      // 任务未成功注册时忽略。
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(this.context);
      console.info('background protection location stopped');
    } catch (error) {
      console.error('stop background protection location failed:',
        this.errorText(error));
    }
  }

  private async publishBackgroundProtectionNotification(): Promise<void> {
    if (this.backgroundProtectionNotificationPublished) {
      return;
    }
    const agent = await this.createTransferAgent('notice-push');
    await notificationManager.publish({
      id: this.backgroundProtectionNotificationId,
      wantAgent: agent,
      isAlertOnce: true,
      tapDismissed: false,
      content: {
        notificationContentType:
          notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: '真白萌',
          text: '后台保护中',
        },
      },
      notificationSlotType: notificationManager.SlotType.OTHER_TYPES,
    });
    this.backgroundProtectionNotificationPublished = true;
  }

  private async cancelBackgroundProtectionNotification(): Promise<void> {
    if (!this.backgroundProtectionNotificationPublished) {
      return;
    }
    this.backgroundProtectionNotificationPublished = false;
    try {
      await notificationManager.cancel(this.backgroundProtectionNotificationId);
    } catch (_) {
      // 通知可能已被用户清除。
    }
  }

  private async applyBackgroundProtection(): Promise<void> {
    if (this.backgroundProtectionPipEnabled) {
      try {
        this.pipManager.setAutoStart(true);
        this.pipManager.startPip();
      } catch (error) {
        console.error('start background PiP failed:', this.errorText(error));
      }
    }
    if (this.backgroundProtectionNotificationEnabled) {
      try {
        await this.publishBackgroundProtectionNotification();
      } catch (error) {
        console.error('publish background protection notice failed:',
          this.errorText(error));
      }
    }
    if (this.backgroundProtectionDownloadEnabled) {
      this.backgroundProtectionDownloadActive = true;
      try {
        await this.enqueueTransfer(async (): Promise<void> => {
          await this.reconcileTransfer();
        });
      } catch (error) {
        console.error('start background protection download failed:',
          this.errorText(error));
      }
    }
    try {
      await this.maybeStartBackgroundLocation();
    } catch (error) {
      console.error('start background protection location failed:',
        this.errorText(error));
    }
  }

  private async stopBackgroundProtection(): Promise<void> {
    this.backgroundProtectionDownloadActive = false;
    await this.enqueueTransfer(async (): Promise<void> => {
      await this.reconcileTransfer();
    });
    await this.stopBackgroundLocation();
    this.pipManager.setAutoStart(false);
    this.pipManager.stopPip();
    await this.cancelBackgroundProtectionNotification();
  }

  private setBackgroundProtection(
    download: boolean,
    location: boolean,
    pip: boolean,
    notification: boolean,
  ): void {
    // 与 ClashBox 一致：定位与下载互斥；画中画和常驻通知可以叠加。
    this.backgroundProtectionDownloadEnabled = download;
    this.backgroundProtectionLocationEnabled = download ? false : location;
    this.backgroundProtectionPipEnabled = pip;
    this.backgroundProtectionNotificationEnabled = notification;
    if (!pip) {
      // 关闭画中画模式或用户从未开启时，清除系统自动启动标志并收起已有小窗。
      this.pipManager.setAutoStart(false);
      this.pipManager.stopPip();
    }
    if (this.backgroundProtectionForeground) {
      this.backgroundProtectionDownloadActive = false;
      return;
    }
    this.applyBackgroundProtection().catch((error: Error) => {
      console.error('apply background protection failed:',
        this.errorText(error));
    });
  }

  private async requestBackgroundLocationPermission(): Promise<boolean> {
    const manager = abilityAccessCtrl.createAtManager();
    const permissions: Permissions[] = [
      'ohos.permission.LOCATION',
      'ohos.permission.APPROXIMATELY_LOCATION',
      'ohos.permission.LOCATION_IN_BACKGROUND',
    ];
    try {
      const result = await manager.requestPermissionsFromUser(
        this.context,
        permissions,
      );
      return result.authResults.every((value: number) => value === 0);
    } catch (error) {
      console.error('request background location permission failed:',
        this.errorText(error));
      return false;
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
    });
  }

  private stopSyncCard(): Promise<void> {
    return this.enqueueTransfer(async (): Promise<void> => {
      this.backgroundSyncActive = false;
      await this.reconcileTransfer();
    });
  }

  private firstLinkInText(raw: string): string {
    const match = raw.match(
      /(?:https?:\/\/|masiro:\/\/)[^\s<>"']+|(?:www\.)?(?:masiro\.me|masiro\.moe|masi\.ro)(?:\/[^\s<>"']*)?/i,
    );
    if (!match || match.length === 0) {
      return '';
    }
    let link = match[0].replace(/[),.;，。；）】]+$/, '');
    if (!/^(?:https?|masiro):\/\//i.test(link)) {
      link = `https://${link}`;
    }
    return link;
  }

  private routeFromWant(want: Want): string {
    const shortcutRoute = want?.parameters?.['masiroRoute'];
    if (typeof shortcutRoute === 'string' && shortcutRoute.length > 0) {
      return shortcutRoute;
    }
    const uri = want?.uri;
    if (typeof uri === 'string' && /^(?:masiro|https?):\/\//.test(uri)) {
      return uri;
    }
    const params = want?.parameters as Record<string, Object> | undefined;
    const keys = [
      'ohos.want.params.TEXT',
      'ohos.want.params.URI',
      'text',
      'TEXT',
      'uri',
    ];
    for (const key of keys) {
      const value = params?.[key];
      if (typeof value === 'string') {
        const link = this.firstLinkInText(value);
        if (link.length > 0) {
          return link;
        }
      } else if (Array.isArray(value)) {
        const items = value as Array<Object>;
        for (const item of items) {
          if (typeof item === 'string') {
            const link = this.firstLinkInText(item);
            if (link.length > 0) {
              return link;
            }
          }
        }
      }
    }
    return '';
  }

  private hasSharePayload(want: Want): boolean {
    const params = want?.parameters as Record<string, Object> | undefined;
    if (params === undefined) {
      return false;
    }
    const keys = [
      'ohos.want.params.TEXT',
      'ohos.want.params.URI',
      'text',
      'TEXT',
      'uri',
    ];
    return keys.some((key: string) => params[key] !== undefined);
  }

  private async resolveShareRoute(want: Want): Promise<string> {
    const direct = this.routeFromWant(want);
    if (direct.length > 0) {
      return direct;
    }
    try {
      const data = await systemShareKit.getSharedData(want);
      const records = data.getRecords();
      for (const record of records) {
        if (record && typeof record.content === 'string') {
          const link = this.firstLinkInText(record.content);
          if (link.length > 0) {
            return link;
          }
        }
      }
    } catch (error) {
      // 分享数据不可读时忽略，保持普通启动。
      console.error(`MasiroShare read failed: ${error}`);
    }
    console.info(`MasiroShare no link action=${want.action ?? ''}`);
    return '';
  }

  getDartEntrypointFunctionName(): string {
    return this.ttsBackgroundLaunch ? 'ttsBackgroundMain' : 'main';
  }

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const launchParams = want.parameters as Record<string, Object> | undefined;
    const launchMethod = launchParams?.['method'];
    this.ttsBackgroundLaunch =
      typeof launchMethod === 'string' && launchMethod === 'ttsControl';
    const shortcutCommand = launchParams?.['command'];
    const shortcutLaunch = launchParams?.['shortcut'] === true;
    this.ttsShortcutLaunch = shortcutLaunch;
    if (shortcutLaunch && typeof shortcutCommand === 'string' &&
      shortcutCommand.length > 0 && this.beginTtsCommand(shortcutCommand)) {
      this.pendingTtsWidgetCommand = shortcutCommand;
    }
    // 桌面长按快捷方式、外部链接或系统分享：把目标页面记下来，交给 Flutter 启动后跳转。
    const route = this.routeFromWant(want);
    console.info(`MasiroIncoming cold action=${want.action ?? ''} route=${route}`);
    if (route.length > 0) {
      this.initialRoute = route;
    } else if (want.action === 'ohos.want.action.sendData' ||
      this.hasSharePayload(want)) {
      this.pendingShareWant = want;
    }
    try {
      backgroundTaskManager.on('continuousTaskCancel', this.transferCancellation);
    } catch (_) {
      // 注册失败时仍保留原有卡片逻辑。
    }
    try {
      this.callee.on('ttsControl', (data: rpc.MessageSequence) => {
        try {
          const raw = data.readString();
          const params = JSON.parse(raw) as Record<string, Object>;
          const command = `${params['command'] ?? ''}`;
          if (command.length > 0 && this.beginTtsCommand(command)) {
            this.pendingTtsWidgetCommand = command;
            this.deliverTtsWidgetCommand();
          }
        } catch (_) {
          // 卡片参数格式异常时忽略本次控制。
        }
        return new TtsControlResult();
      });
    } catch (_) {
      // 注册失败不影响正常启动。
    }
    super.onCreate(want, launchParam);
    this.ensureNotificationSlots();
  }

  private beginTtsCommand(command: string): boolean {
    if (this.ttsStarting) return false;
    if ((command === 'toggle' || command === 'play' || command === 'resume') &&
      !this.ttsActive) {
      this.ttsStarting = true;
      this.ttsStartingTimeoutTimer = setTimeout(() => {
        this.clearTtsStarting();
      }, 30000);
      // 与 Android 一致：卡片直连 TTS 后，600ms 仍未 active 才起 Toast 宿主。
      // 快捷方式启动不重复弹这个提示。
      if (!this.ttsShortcutLaunch) {
        this.ttsStartingToastTimer = setTimeout(() => {
          this.ttsStartingToastTimer = -1;
          if (this.ttsStarting) this.showTtsStartingToastHost();
        }, 600);
      }
    }
    return true;
  }

  private showTtsStartingToastHost(): void {
    const want: Want = {
      bundleName: this.context.abilityInfo.bundleName,
      moduleName: 'entry',
      abilityName: 'TtsStartAbility',
      parameters: { toastOnly: true },
    };
    this.context.startAbility(want).catch(() => {});
  }

  private clearTtsStarting(): void {
    this.ttsStarting = false;
    if (this.ttsStartingTimeoutTimer !== -1) {
      clearTimeout(this.ttsStartingTimeoutTimer);
      this.ttsStartingTimeoutTimer = -1;
    }
    if (this.ttsStartingToastTimer !== -1) {
      clearTimeout(this.ttsStartingToastTimer);
      this.ttsStartingToastTimer = -1;
    }
  }

  private deliverTtsUi(): void {
    if (!this.ttsUiPending || !this.ttsActionsReady) return;
    const channel = this.ttsUiChannel;
    if (channel === null) return;
    this.ttsUiPending = false;
    channel.invokeMethod('showUi', null);
  }

  private deliverTtsWidgetCommand(): void {
    if (this.pendingTtsWidgetCommand.length === 0) return;
    const actionChannel = this.ttsActionsChannel;
    if (actionChannel === null || !this.ttsActionsReady) return;
    const command = this.pendingTtsWidgetCommand;
    this.pendingTtsWidgetCommand = '';
    if (command === 'toggle' || command === 'play' || command === 'resume') {
      // 先保活再取章节；否则鸿蒙后台进程可能在网络请求返回前被挂起。
      this.startTtsBackgroundTask().then(() => {
        actionChannel.invokeMethod('command', command);
      }).catch(() => {
        actionChannel.invokeMethod('command', command);
      });
      return;
    }
    actionChannel.invokeMethod('command', command);
  }

  onDestroy(): void {
    this.backgroundProtectionForeground = true;
    this.backgroundProtectionLocationEnabled = false;
    this.backgroundProtectionPipEnabled = false;
    this.backgroundProtectionNotificationEnabled = false;
    this.backgroundProtectionDownloadActive = false;
    this.stopBackgroundProtection().catch(() => {
      // Ability 销毁时清理失败忽略。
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
    try {
      this.callee.off('ttsControl');
    } catch (_) {
      // call 监听移除失败不影响释放。
    }
    this.stopTtsBackgroundTask().catch(() => {});
    this.scanService?.dispose();
    this.scanService = undefined;
    super.onDestroy();
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const wantParams = want.parameters as Record<string, Object> | undefined;
    const wantCommand = wantParams?.['command'];
    if (wantParams?.['shortcut'] === true && typeof wantCommand === 'string' &&
      wantCommand.length > 0 && this.beginTtsCommand(wantCommand)) {
      this.pendingTtsWidgetCommand = wantCommand;
      this.deliverTtsWidgetCommand();
    }
    if (wantParams?.['method'] !== 'ttsControl' && this.ttsBackgroundLaunch) {
      this.ttsUiPending = true;
      this.deliverTtsUi();
    }
    const route = this.routeFromWant(want);
    console.info(`MasiroIncoming warm action=${want.action ?? ''} route=${route}`);
    if (route.length > 0) {
      // 应用已在运行时，直接把目标页面推给 Flutter，避免只把应用切到前台。
      this.shortcutChannel?.invokeMethod('onShortcut', route);
    } else if (want.action === 'ohos.want.action.sendData' ||
      this.hasSharePayload(want)) {
      this.resolveShareRoute(want).then((shareRoute: string) => {
        if (shareRoute.length > 0) {
          this.shortcutChannel?.invokeMethod('onShortcut', shareRoute);
        }
      }).catch(() => {});
    }
    super.onNewWant(want, launchParam);
  }

  configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    GeneratedPluginRegistrant.registerWith(flutterEngine)
    // WebDAV 二维码：鸿蒙系统 ScanKit 扫码通道。
    this.scanService = new ScanService(this.context, flutterEngine)

    // 升级后系统里可能仍保留旧的 formBindingData（例如缺少 compactProgress）。
    // 启动时把现有卡片按最新快照重新绑定一次；ReadingCard 自身也会用兜底，
    // 避免旧数据在刷新前导致 2×2/2×4 白板。
    new ReadingWidgetStore(this.context.filesDir).updateAll().catch((error: Error) => {
      console.error('refresh reading widgets after startup failed:',
        this.errorText(error));
    });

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

    const ttsControl = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/tts',
    );
    ttsControl.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
        if (call.method !== 'setTtsActive') {
          result.notImplemented();
          return;
        }
        const active = call.argument('active') === true;
        this.ttsActive = active;
        if (active) {
          this.clearTtsStarting();
          if (this.ttsBackgroundTimeout !== -1) {
            clearTimeout(this.ttsBackgroundTimeout);
            this.ttsBackgroundTimeout = -1;
          }
          this.startTtsBackgroundTask().then(() => this.stopTransferTask())
            .then(() => result.success(true)).catch(() => {
              result.success(true);
            });
        } else {
          this.clearTtsStarting();
          this.stopTtsBackgroundTask().then(() => this.reconcileTransfer())
            .then(() => result.success(true)).catch(() => {
              result.success(true);
            });
        }
      },
    });

    const ttsActions = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/tts_actions',
    );
    this.ttsActionsChannel = ttsActions;
    const ttsBackground = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/tts_background',
    );
    ttsBackground.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
        if (call.method !== 'ready') {
          result.notImplemented();
          return;
        }
        this.ttsActionsReady = true;
        result.success(true);
        this.deliverTtsWidgetCommand();
        this.deliverTtsUi();
      },
    });
    const ttsUi = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/ui',
    );
    this.ttsUiChannel = ttsUi;
    // Dart 可能已经启动完成；主动询问一次，避免漏掉 ready。
    ttsBackground.invokeMethod('checkReady', null);

    const shortcut = new MethodChannel(
      flutterEngine.dartExecutor,
      'com.qingnovel.masiro/shortcut',
    );
    this.shortcutChannel = shortcut;
    EntryAbility.sharedShortcutChannel = shortcut;
    this.shortcutService = new ShortcutService(this.context);
    setTimeout(() => this.deliverTtsWidgetCommand(), 600);
    shortcut.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
        if (call.method === 'getInitialRoute') {
          if (this.initialRoute.length > 0) {
            result.success(this.initialRoute);
            this.initialRoute = '';
            return;
          }
          const shareWant = this.pendingShareWant;
          if (shareWant !== undefined) {
            this.pendingShareWant = undefined;
            this.resolveShareRoute(shareWant).then((route: string) => {
              result.success(route);
            }).catch(() => result.success(''));
            return;
          }
          result.success('');
          return;
        }
        if (call.method === 'vibrate') {
          try {
            // 优先使用系统预置长按触感，和默认应用保持同一套振感；
            // 只有设备不支持时，才回退到较长的普通振动。
            let effectId = '';
            const presets = ['haptic.long_press_medium', 'haptic.effect.hard'];
            for (const preset of presets) {
              try {
                if (vibrator.isSupportEffectSync(preset)) {
                  effectId = preset;
                  break;
                }
              } catch (_) {
                // 某个预置效果不可用时继续尝试下一个。
              }
            }
            const vibration = effectId.length > 0
              ? vibrator.startVibration(
                  { type: 'preset', effectId: effectId, count: 1 },
                  { id: 0, usage: 'touch' },
                )
              : vibrator.startVibration(
                  { type: 'time', duration: 60 },
                  { id: 0, usage: 'touch' },
                );
            vibration.then(() => {
              result.success(true);
            }).catch((error: BusinessError) => {
              console.error(`MasiroVibrate failed: ${error.code} ${error.message}`);
              result.success(false);
            });
          } catch (error) {
            const e = error as BusinessError;
            console.error(`MasiroVibrate threw: ${e.code} ${e.message}`);
            result.success(false);
          }
          return;
        }
        if (call.method === 'pinShortcut') {
          const shortcutId = (call.argument('shortcutId') as string) ?? '';
          const label = (call.argument('label') as string) ?? '';
          const route = (call.argument('route') as string) ?? '';
          const iconPath = (call.argument('iconPath') as string) ?? '';
          this.shortcutService?.pin(shortcutId, label, route, iconPath)
            .then((added: boolean) => result.success(added))
            .catch(() => result.success(false));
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
        if (call.method === 'openFile') {
          const path = (call.argument('path') as string) ?? '';
          if (path.length === 0) {
            result.error('BAD_ARGS', 'path is required', null);
            return;
          }
          try {
            const uri = fileUri.getUriFromPath(path);
            const want: Want = {
              action: 'ohos.want.action.viewData',
              uri: uri,
              type: '*/*',
            };
            this.context.startAbility(want)
              .then(() => result.success(true))
              .catch((error: Error) => {
                result.error('OPEN_FILE_FAILED', `${error}`, null);
              });
          } catch (error) {
            result.error('OPEN_FILE_FAILED', `${error}`, null);
          }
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
        if (call.method === 'setBackgroundProtection') {
          const download = call.argument('download') as boolean;
          const location = call.argument('location') as boolean;
          const pip = call.argument('pip') as boolean;
          const notification = call.argument('notification') as boolean;
          if (typeof download !== 'boolean' ||
            typeof location !== 'boolean' ||
            typeof pip !== 'boolean' ||
            typeof notification !== 'boolean') {
            result.error('BACKGROUND_PROTECTION_ARGUMENT_ERROR',
              'Invalid background protection flags', null);
            return;
          }
          this.setBackgroundProtection(
            download,
            location,
            pip,
            notification,
          );
          result.success(true);
          return;
        }
        if (call.method === 'requestBackgroundLocationPermission') {
          this.requestBackgroundLocationPermission()
            .then((granted: boolean) => result.success(granted))
            .catch((error: BusinessError) => {
              result.error('BACKGROUND_LOCATION_REQUEST_FAILED',
                `${error.code} ${error.message}`, null);
            });
          return;
        }
        result.notImplemented();
      },
    });
  }

  /**
   * 小说更新/系统消息/回复按“社交通讯”发布；WebDAV 同步只使用系统长时
   * 任务要求的 LIVE_VIEW 卡片，不额外发“其他”消息。两个渠道仍只确保创建
   * 一次，保留“其他”渠道，避免系统设置页缺少该类别。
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
