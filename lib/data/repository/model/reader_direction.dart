import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// 阅读方向：上下滚动，或左右翻页（从左往右 / 从右往左）。
enum ReaderDirection {
  vertical,
  horizontalLtr,
  horizontalRtl;

  bool get isHorizontal => this != ReaderDirection.vertical;

  /// PageView 需要 `reverse`：从右往左阅读时反向排布。
  bool get isRightToLeft => this == ReaderDirection.horizontalRtl;

  static ReaderDirection fromName(String? name) {
    return ReaderDirection.values.firstWhere(
      (direction) => direction.name == name,
      orElse: () => ReaderDirection.vertical,
    );
  }
}

/// 左右翻页动画：默认（跟手滑动）/ 无动画 / 覆盖 / 景深 / 仿真 / 平移。
enum ReaderPageTurn {
  none,

  /// 无动画：点击和滑动都直接换页。
  instant,
  cover,

  /// 覆盖（透明）：旧页淡出，新页滑入。
  coverFade,

  /// 景深：旧“仿真”，整页绕左侧/右侧旋转的 3D 效果。
  curl,

  /// 仿真：从角掀起的纸张翻折效果。
  peel,
  translate;

  static ReaderPageTurn fromName(String? name) {
    return ReaderPageTurn.values.firstWhere(
      (value) => value.name == name,
      orElse: () => ReaderPageTurn.none,
    );
  }
}

/// 当前生效的翻页动画。
///
/// 用一个全局 notifier 而不是只靠 widget 参数：设置面板改完之后，
/// 阅读页有时不会立刻用新参数重建，动画就会「看起来没生效」。
/// 动画组件直接监听它，改完立即生效。
/// 当前生效的字号：设置面板改完后直接由它驱动阅读页重排，
/// 不依赖阅读页是否因状态事件重建。
final ValueNotifier<int?> readerFontSizeNotifier = ValueNotifier<int?>(null);

final ValueNotifier<ReaderPageTurn> readerPageTurnNotifier =
    ValueNotifier<ReaderPageTurn>(ReaderPageTurn.none);

/// 当前是否「长按图片全屏查看」。
///
/// 图片页会被 PageView/正文缓存复用，只把设置作为普通构造参数传进去时，
/// 已显示的图片页可能仍保留旧的点击手势。图片点击组件直接监听这个
/// notifier，设置切换后当前页立即生效。
final ValueNotifier<bool> readerLongPressImageNotifier = ValueNotifier<bool>(
  true,
);

/// 默认行高倍数：与界面正文（Material 3 bodyMedium）一致，老用户排版不变。
const double readerDefaultLineHeight = 1.43;

/// 阅读设置：方向作用范围（全局 / 仅当前作品）+ 是否连续翻章。
class ReaderSettings extends Equatable {
  final ReaderDirection direction;

  /// true 表示 [direction] 只对当前作品生效。
  final bool perNovel;

  final bool autoNextChapter;

  /// 打开章节时自动存成离线章节。
  final bool autoDownloadRead;

  /// 长按图片全屏查看；关闭后单击图片直接全屏查看。
  final bool longPressImage;

  /// 正文行高（字号的倍数）。
  final double lineHeight;

  /// 左右留白（像素），竖排/横排都生效。
  final double horizontalMargin;

  /// 上下留白（像素）。
  final double verticalMargin;

  /// 音量键翻页开关。
  final bool volumeKeysPageTurn;

  /// 是否显示原文段落之间的空行（默认隐藏）。
  final bool showOriginalBlank;

  /// 首行缩进：段落首行缩进两字（原文已有空格的段落保持原样）。
  final bool firstLineIndent;

  /// 阅读页悬浮按钮（点赞/分享/打赏），默认显示。
  final bool showChapterActions;

  /// 每章最后显示评论区。
  final bool showEndComments;

  /// 长按文字可复制，默认关闭。
  final bool allowTextSelection;

  /// 左右模式的翻页动画。
  final ReaderPageTurn pageTurn;

  /// 文字直排，列的顺序跟随 [direction]；只在左右翻页时生效。
  final bool verticalWriting;

  const ReaderSettings({
    this.direction = ReaderDirection.vertical,
    this.perNovel = false,
    this.autoNextChapter = true,
    this.autoDownloadRead = true,
    this.longPressImage = true,
    this.lineHeight = readerDefaultLineHeight,
    this.horizontalMargin = 20,
    this.verticalMargin = 12,
    this.volumeKeysPageTurn = true,
    this.showOriginalBlank = false,
    this.firstLineIndent = true,
    this.showChapterActions = true,
    this.showEndComments = true,
    this.allowTextSelection = false,
    this.pageTurn = ReaderPageTurn.none,
    this.verticalWriting = false,
  });

  /// 实际是否直排：上下滚动时始终横排。
  bool get isVerticalWriting => verticalWriting && direction.isHorizontal;

  ReaderSettings copyWith({
    ReaderDirection? direction,
    bool? perNovel,
    bool? autoNextChapter,
    bool? autoDownloadRead,
    bool? longPressImage,
    double? lineHeight,
    double? horizontalMargin,
    double? verticalMargin,
    bool? volumeKeysPageTurn,
    bool? showOriginalBlank,
    bool? firstLineIndent,
    bool? showChapterActions,
    bool? showEndComments,
    bool? allowTextSelection,
    ReaderPageTurn? pageTurn,
    bool? verticalWriting,
  }) {
    return ReaderSettings(
      direction: direction ?? this.direction,
      perNovel: perNovel ?? this.perNovel,
      autoNextChapter: autoNextChapter ?? this.autoNextChapter,
      autoDownloadRead: autoDownloadRead ?? this.autoDownloadRead,
      longPressImage: longPressImage ?? this.longPressImage,
      lineHeight: lineHeight ?? this.lineHeight,
      horizontalMargin: horizontalMargin ?? this.horizontalMargin,
      verticalMargin: verticalMargin ?? this.verticalMargin,
      volumeKeysPageTurn: volumeKeysPageTurn ?? this.volumeKeysPageTurn,
      showOriginalBlank: showOriginalBlank ?? this.showOriginalBlank,
      firstLineIndent: firstLineIndent ?? this.firstLineIndent,
      showChapterActions: showChapterActions ?? this.showChapterActions,
      showEndComments: showEndComments ?? this.showEndComments,
      allowTextSelection: allowTextSelection ?? this.allowTextSelection,
      pageTurn: pageTurn ?? this.pageTurn,
      verticalWriting: verticalWriting ?? this.verticalWriting,
    );
  }

  @override
  List<Object?> get props => [
        direction,
        perNovel,
        autoNextChapter,
        autoDownloadRead,
        longPressImage,
        lineHeight,
        horizontalMargin,
        verticalMargin,
        volumeKeysPageTurn,
        showOriginalBlank,
        firstLineIndent,
        showChapterActions,
        showEndComments,
        allowTextSelection,
        pageTurn,
        verticalWriting,
      ];
}
