import { BuilderNode, NodeController, PiPWindow, typeNode } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { AVPlayer } from './PipPlayer';

class PipParams {
  text: string = '';
}

@Builder
function PipBackgroundBuilder(params: PipParams) {
  Column() {
    Text('真白萌').fontSize(18).fontWeight(FontWeight.Bold).fontColor(Color.White)
    Text('后台保护中').fontSize(12).fontColor(Color.White).margin({ top: 4 })
  }.width('100%').height('100%')
  .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
  .backgroundColor('#CC000000')
}

class PipBackgroundNodeController extends NodeController {
  private pipBackgroundNode: BuilderNode<[PipParams]> | null = null;
  private wrapBuilder: WrappedBuilder<[PipParams]> = wrapBuilder(PipBackgroundBuilder);

  makeNode(uiContext: UIContext): FrameNode {
    if (this.pipBackgroundNode == null) {
      this.pipBackgroundNode = new BuilderNode(uiContext);
      this.pipBackgroundNode.build(this.wrapBuilder, { text: '' });
    }
    return this.pipBackgroundNode!.getFrameNode()!;
  }
}

class CustomXComponentController extends XComponentController {
  onSurfaceCreated(surfaceId: string): void {
    console.info(`PiP surface created ${surfaceId}`);
    const manager = PipManager.getInstance();
    if (manager.player.surfaceID === surfaceId) {
      return;
    }
    manager.player.surfaceID = surfaceId;
    manager.player.avPlayerFdSrc();
  }

  onSurfaceDestroyed(surfaceId: string): void {
    console.info(`PiP surface destroyed ${surfaceId}`);
  }
}

export class PipManager {
  private static instance: PipManager = new PipManager();
  player: AVPlayer;
  private pipController?: PiPWindow.PiPController;
  private mXComponentController: XComponentController;
  private xComponent: typeNode.XComponent | null = null;
  private backgroundNodeController: PipBackgroundNodeController | null = null;
  private initialized: boolean = false;
  private pipAvailable: boolean = false;
  // 默认不允许系统在退后台时自动拉起 PiP；只有用户打开“模拟画中画”后
  // 才由 EntryAbility 在进入后台时显式开启。
  private autoStartEnabled: boolean = false;

  public static getInstance(): PipManager {
    return PipManager.instance;
  }

  constructor() {
    this.player = new AVPlayer();
    this.mXComponentController = new CustomXComponentController();
  }

  isAvailable(): boolean {
    return this.pipAvailable;
  }

  private onActionEvent(control: PiPWindow.ControlEventParam): void {
    console.info(`PiP action ${control.controlType}`);
  }

  private onStateChange(state: PiPWindow.PiPState, reason: string): void {
    console.info(`PiP state ${state} ${reason}`);
  }

  /// 必须在窗口创建后、应用前台时调用。初始化失败时只记录，不影响普通阅读。
  init(ctx: Context, uiContext: UIContext): void {
    if (this.initialized) {
      return;
    }
    this.initialized = true;
    if (!PiPWindow.isPiPEnabled()) {
      console.error('PiP is disabled for current OS');
      return;
    }
    try {
      this.makeTypeNode(uiContext);
      const nodeController = new PipBackgroundNodeController();
      this.backgroundNodeController = nodeController;
      const config: PiPWindow.PiPConfiguration = {
        context: ctx,
        componentController: new XComponentController(),
        templateType: PiPWindow.PiPTemplateType.VIDEO_PLAY,
        contentWidth: 160,
        contentHeight: 90,
        customUIController: nodeController,
      };
      PiPWindow.create(config, this.xComponent).then((controller: PiPWindow.PiPController) => {
        this.pipController = controller;
        this.pipAvailable = true;
        this.pipController.setAutoStartEnabled(this.autoStartEnabled);
        this.pipController.on('stateChange', (state: PiPWindow.PiPState, reason: string) => {
          this.onStateChange(state, reason);
        });
        this.pipController.on('controlEvent', (control: PiPWindow.ControlEventParam) => {
          this.onActionEvent(control);
        });
      }).catch((err: BusinessError) => {
        console.error(`PiP create failed ${err.code}: ${err.message}`);
      });
    } catch (err) {
      console.error(`PiP init failed ${JSON.stringify(err)}`);
    }
  }

  startPip(): void {
    if (!this.pipController) {
      return;
    }
    this.pipController.startPiP().then(() => {
      console.info('PiP started');
    }).catch((err: BusinessError) => {
      console.error(`PiP start failed ${err.code}: ${err.message}`);
    });
  }

  stopPip(): void {
    if (!this.pipController) {
      return;
    }
    this.pipController.stopPiP().then(() => {
      console.info('PiP stopped');
    }).catch((err: BusinessError) => {
      console.error(`PiP stop failed ${err.code}: ${err.message}`);
    });
  }

  setAutoStart(enabled: boolean): void {
    this.autoStartEnabled = enabled;
    this.pipController?.setAutoStartEnabled(enabled);
  }

  private makeTypeNode(uiContext: UIContext): void {
    if (this.xComponent !== null) {
      return;
    }
    this.xComponent = typeNode.createNode(uiContext, 'XComponent', {
      type: XComponentType.SURFACE,
      controller: this.mXComponentController,
    });
  }
}
