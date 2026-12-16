import 'package:flutter/foundation.dart';

/// What started a turn of a `PageTurnView` ([PageTurnStartDetails.cause]).
enum PageTurnCause {
  /// The reader's drag, as the view claimed it.
  drag,

  /// The view's controller: `nextPage`, `previousPage` or `animateToPage`.
  controller,

  /// A screen reader's scroll action.
  screenReader,
}

/// A turn that has started on a `PageTurnView` (`PageTurnView.onTurnStart`).
///
/// Pages are counted as `PageTurnController.page` counts them.
@immutable
class PageTurnStartDetails {
  /// Creates the details of a turn from the page [from] to the page [to],
  /// started by [cause].
  const PageTurnStartDetails({
    required this.from,
    required this.to,
    required this.cause,
  });

  /// The page the turn starts from.
  final int from;

  /// The page the turn turns to.
  final int to;

  /// What started the turn.
  final PageTurnCause cause;

  @override
  String toString() =>
      'PageTurnStartDetails(from: $from, to: $to, cause: ${cause.name})';
}

/// A turn that has ended on a `PageTurnView` (`PageTurnView.onTurnEnd`).
///
/// Pages are counted as `PageTurnController.page` counts them.
@immutable
class PageTurnEndDetails {
  /// Creates the details of a turn that ended with [page] shown, having
  /// [completed] or not.
  const PageTurnEndDetails({required this.page, required this.completed});

  /// The page shown once the turn has ended.
  final int page;

  /// Whether the turn landed on the page it turned to. False where it fell
  /// back to the page it started from, and where the view dropped it.
  final bool completed;

  @override
  String toString() => 'PageTurnEndDetails(page: $page, completed: $completed)';
}
