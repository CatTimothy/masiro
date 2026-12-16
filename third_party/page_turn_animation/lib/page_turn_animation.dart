/// Pages that turn like paper.
///
/// [PageTurnView] is a view of pages for books, notepads and calendars: the
/// reader drags a page to turn it, and a [PageTurnController] turns the pages
/// from code. [PageTurnAnimation] draws one page turn from an image you
/// supply, for a transition of your own.
///
/// ```dart
/// import 'package:page_turn_animation/page_turn_animation.dart';
///
/// PageTurnView.builder(
///   itemCount: pages.length,
///   itemBuilder: (context, index) => MyPage(pages[index]),
/// )
/// ```
///
/// The package's README is the full guide, with an example of each feature.
library;

export 'src/page_turn_animation_widget.dart';
export 'src/page_turn_direction.dart';
export 'src/page_turn_drag_progress.dart';
export 'src/page_turn_edge.dart';
export 'src/page_turn_inputs.dart';
export 'src/page_turn_style.dart' show PageTurnStyle;
export 'src/static_image_painter.dart';
export 'src/view/page_turn_details.dart';
export 'src/view/page_turn_drag.dart' show PageTurnDrag;
export 'src/view/page_turn_layout.dart' show PageTurnBackTurn, PageTurnLayout;
export 'src/view/page_turn_view.dart';
