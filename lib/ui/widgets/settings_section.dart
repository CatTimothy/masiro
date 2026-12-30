import 'dart:async';

import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/motion.dart';

/// 可收起的设置分类：点标题展开 / 收起。
///
/// 默认是否展开由 [initiallyExpanded] 决定；用户点过之后
/// 按 [id] 记在内存里（本次运行内有效），
/// 阅读页设置面板关掉再打开时保持上次的展开情况。
class SettingsSection extends StatefulWidget {
  /// 区分分类的稳定 id（同一页面内唯一）。
  final String id;
  final String title;
  final List<Widget> children;

  /// 标题上方是否画分隔线（第一个分类不画）。
  final bool showDivider;

  /// 用户还没点过标题时是否展开。
  final bool initiallyExpanded;

  /// 是否把展开/收起状态写入本地设置。
  final bool persistCollapsed;

  /// 打开页面时一定展开（要定位到里面的某一项），不改动记住的状态。
  final bool forceExpanded;

  const SettingsSection({
    super.key,
    required this.id,
    required this.title,
    required this.children,
    this.showDivider = true,
    this.initiallyExpanded = true,
    this.persistCollapsed = false,
    this.forceExpanded = false,
  });

  static final Map<String, bool> _expandedById = {};

  @override
  State<SettingsSection> createState() => _SettingsSectionState();
}

class _SettingsSectionState extends State<SettingsSection> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = _initialExpanded();
  }

  bool _initialExpanded() {
    if (widget.forceExpanded) {
      return true;
    }
    if (widget.persistCollapsed) {
      final collapsed =
          PreferencesRepository().settingsSectionCollapsed(widget.id);
      if (collapsed != null) {
        return !collapsed;
      }
    }
    return SettingsSection._expandedById[widget.id] ?? widget.initiallyExpanded;
  }

  void _toggle() {
    final next = !_expanded;
    setState(() => _expanded = next);
    SettingsSection._expandedById[widget.id] = next;
    if (widget.persistCollapsed) {
      unawaited(
        PreferencesRepository().setSettingsSectionCollapsed(
          widget.id,
          !next,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = reduceMotionOf(context);
    const duration = Duration(milliseconds: 200);
    final body = _expanded
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: widget.children,
          )
        : const SizedBox(width: double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showDivider) const Divider(),
        Semantics(
          button: true,
          expanded: _expanded,
          child: InkWell(
            onTap: _toggle,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Expanded(
                    child:
                        Text(widget.title, style: theme.textTheme.titleSmall),
                  ),
                  AnimatedRotation(
                    turns: _expanded ? 0 : -0.25,
                    duration: reduceMotion ? Duration.zero : duration,
                    child: const Icon(Icons.expand_more_rounded),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (reduceMotion)
          body
        else
          AnimatedSize(
            duration: duration,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: body,
          ),
      ],
    );
  }
}
