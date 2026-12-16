/// Whether a page turns away from view or into view. How each moves over
/// each edge is in [PageTurnEdge]'s table.
enum PageTurnDirection {
  /// The page turns away from view, revealing what lies beneath: on to the
  /// next page or item.
  forward,

  /// The page turns into view, covering what lies beneath: back to the page
  /// or item before. It is the forward turn from its end back to its start.
  backward,
}
