import 'package:flutter/gestures.dart';

import '../page_turn_edge.dart';

/// Recognizes the reader's drag on a page that turns over [edge].
///
/// A drag is accepted once the pointer has moved a scrolling widget's
/// threshold along the page, toward its hinge or away from it, or a pan's
/// threshold in any direction. So a drag along the page is claimed as soon as
/// a scrolling widget would claim it, and a drag across it only where no
/// widget that scrolls that way claims it first. The thresholds are those of
/// the pointer's kind if scrolling widgets drag with it ([scrollDevices]),
/// and a finger's if they do not, as with a mouse: its own are a pixel or
/// two, which a click that drifts would cross.
///
/// A drag the view has no page to turn for ([canDrag]) is not accepted, so a
/// widget around the view that drags the same way, such as a `PageView`, can
/// take it.
///
/// Only the pointer that starts a drag is followed, until it lifts. When the
/// drag is accepted, [onClaim] is told where it was accepted and the movement
/// by which it was, and the drag's updates are its moves after that. A
/// release that has moved Flutter's least distance for a fling along the page
/// ends the drag with its speed, however slow: what speed makes a flick is
/// the view's to decide. Any other release ends the drag with no speed.
class PageTurnDragRecognizer extends PanGestureRecognizer {
  /// Creates a recognizer of the reader's drag.
  PageTurnDragRecognizer({super.debugOwner}) {
    onlyAcceptDragOnThreshold = true;
    minFlingVelocity = 0;
    dragStartBehavior = DragStartBehavior.start;
    onStart = (details) => onClaim(details.localPosition, _moved);
  }

  /// The edge the page turns over, which sets the way the page's length runs.
  late PageTurnEdge edge;

  /// The kinds of pointer scrolling widgets drag with
  /// ([ScrollBehavior.dragDevices]).
  late Set<PointerDeviceKind> scrollDevices;

  /// Called when the followed pointer is cancelled, before the recognizer
  /// ends its drag as a release.
  GestureDragCancelCallback? onPointerCancel;

  /// Whether a drag that has [moved] in the view since its pointer went down
  /// has a page to turn. A drag without one is not accepted.
  late bool Function(Offset moved) canDrag;

  /// Called when a drag is accepted, with where it was accepted and the
  /// movement by which it was ([canDrag]'s), in the view.
  late void Function(Offset at, Offset moved) onClaim;

  /// How far the followed pointer has moved in the view.
  Offset _moved = Offset.zero;

  /// Whether a pointer is being followed.
  bool _following = false;

  /// How far the followed pointer has moved along the page, on screen.
  double _alongPage = 0;

  @override
  void addPointer(PointerDownEvent event) {
    if (!_following) super.addPointer(event);
  }

  @override
  void addPointerPanZoom(PointerPanZoomStartEvent event) {
    if (!_following) super.addPointerPanZoom(event);
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _following = true;
  }

  @override
  void addAllowedPointerPanZoom(PointerPanZoomStartEvent event) {
    super.addAllowedPointerPanZoom(event);
    _following = true;
  }

  @override
  void handleEvent(PointerEvent event) {
    switch (event) {
      case PointerMoveEvent():
        _moveAlongPage(event, event.localDelta, event.localPosition);
      case PointerPanZoomUpdateEvent():
        _moveAlongPage(
          event,
          event.localPanDelta,
          event.localPosition + event.localPan,
        );
      case PointerCancelEvent():
        onPointerCancel?.call();
    }
    super.handleEvent(event);
  }

  /// Counts the part along the page of a move by [localDelta] to
  /// [localPosition], measured on screen as Flutter's drag recognizers
  /// measure a move along their axis.
  void _moveAlongPage(
    PointerEvent event,
    Offset localDelta,
    Offset localPosition,
  ) {
    _moved += localDelta;
    final alongPage = edge.isVerticalAxis
        ? Offset(0, localDelta.dy)
        : Offset(localDelta.dx, 0);
    final transform = event.transform;
    _alongPage +=
        PointerEvent.transformDeltaViaPositions(
          transform: transform == null ? null : Matrix4.tryInvert(transform),
          untransformedDelta: alongPage,
          untransformedEndPosition: localPosition,
        ).distance *
        (alongPage.dx + alongPage.dy).sign;
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    final kind = scrollDevices.contains(pointerDeviceKind)
        ? pointerDeviceKind
        : PointerDeviceKind.touch;
    return (_alongPage.abs() > computeHitSlop(kind, gestureSettings) ||
            super.hasSufficientGlobalDistanceToAccept(kind, deviceTouchSlop)) &&
        canDrag(_moved);
  }

  @override
  bool isFlingGesture(VelocityEstimate estimate, PointerDeviceKind kind) {
    final alongPage = edge.isVerticalAxis
        ? estimate.offset.dy
        : estimate.offset.dx;
    return alongPage.abs() > computeHitSlop(kind, gestureSettings);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    super.didStopTrackingLastPointer(pointer);
    _following = false;
    _alongPage = 0;
    _moved = Offset.zero;
  }
}
