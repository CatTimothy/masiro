import 'package:flutter/material.dart';

class ManualTooltip extends StatelessWidget {
  final Widget icon;
  final String tooltip;

  const ManualTooltip({
    super.key,
    required this.icon,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final tooltipKey = GlobalKey<TooltipState>();

    return Tooltip(
      key: tooltipKey,
      triggerMode: TooltipTriggerMode.manual,
      message: tooltip,
      child: IconButton(
        // 桌面端（Windows/macOS/Linux）同样需要点击可见，
        // 之前这里只在移动端生效，导致桌面上点了没反应。
        onPressed: () => tooltipKey.currentState?.ensureTooltipVisible(),
        icon: icon,
      ),
    );
  }
}
