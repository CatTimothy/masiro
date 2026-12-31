import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 直排时修正选取手柄的拖动方向。
///
/// 直排正文是把整页转 90° 画出来的，手柄跟着一起转，框架收到的拖动量
/// 也就是转过的：手指往下拖，选取范围却往旁边走。这里把它转回屏幕方向。
class VerticalSelectionDelegate extends StaticSelectionContainerDelegate {
  VerticalSelectionDelegate({required this.mirrored});

  /// 列从左往右排（整页又左右镜像了一次）。
  bool mirrored;

  Offset? _startAnchor;
  Offset? _endAnchor;

  /// 按下手柄时记住两端的位置，拖动量从这里算起。
  void beginHandleDrag() {
    _startAnchor = _globalPoint(value.startSelectionPoint);
    _endAnchor = _globalPoint(value.endSelectionPoint);
  }

  /// 直接在正文上按下、拖动时坐标本来就对，不用修正。
  void endHandleDrag() {
    _startAnchor = null;
    _endAnchor = null;
  }

  Offset? _globalPoint(SelectionPoint? point) => point == null || !hasSize
      ? null
      : MatrixUtils.transformPoint(
          getTransformTo(null),
          point.localPosition,
        );

  @override
  SelectionResult dispatchSelectionEvent(SelectionEvent event) {
    // 只在入口修正：基类内部会用修正过的位置再调用 handleSelectionEdgeUpdate。
    return super.dispatchSelectionEvent(
      event is SelectionEdgeUpdateEvent ? _corrected(event) : event,
    );
  }

  SelectionEdgeUpdateEvent _corrected(SelectionEdgeUpdateEvent event) {
    final isStart = event.type == SelectionEventType.startEdgeUpdate;
    final anchor = isStart ? _startAnchor : _endAnchor;
    if (anchor == null) {
      return event;
    }
    // 框架给的是「起点 + 拖动量 - 半行高」，后两项都在转过的坐标系里。
    final local = event.globalPosition - anchor;
    final position =
        anchor + Offset(mirrored ? local.dy : -local.dy, local.dx);
    return isStart
        ? SelectionEdgeUpdateEvent.forStart(
            globalPosition: position,
            granularity: event.granularity,
          )
        : SelectionEdgeUpdateEvent.forEnd(
            globalPosition: position,
            granularity: event.granularity,
          );
  }
}
