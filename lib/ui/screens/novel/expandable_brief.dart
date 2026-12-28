import 'package:flutter/material.dart';
import 'package:masiro/misc/body_text.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/after_layout.dart';
import 'package:masiro/ui/widgets/linkified_text.dart';

const _maskHeight = 40.0;
const _defaultMaxHeight = 200.0;

class ExpandableBrief extends StatefulWidget {
  final String brief;

  /// Whether the brief is drawn over the dark cover background.
  final bool onCoverBackground;

  /// Called with the full expanded height of the brief, including its bottom
  /// mask. Used to keep the detail background size stable while collapsed.
  final ValueChanged<double>? onFullHeight;

  const ExpandableBrief({
    super.key,
    required this.brief,
    this.onCoverBackground = false,
    this.onFullHeight,
  });

  @override
  State<ExpandableBrief> createState() => _ExpandableBriefState();
}

class _ExpandableBriefState extends State<ExpandableBrief> {
  bool isExpanded = false;
  bool isExpandable = false;
  late double intrinsicHeight;
  double? _reportedFullHeight;

  @override
  Widget build(BuildContext context) {
    final baseTextTheme = context.textTheme();
    final textTheme = widget.onCoverBackground
        ? baseTextTheme.apply(
            bodyColor: Colors.white,
            displayColor: Colors.white,
          )
        : baseTextTheme;
    final localizations = context.localizations();
    final surfaceColor = context.colorScheme().surface;

    final boxDecoration = widget.onCoverBackground
        ? BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.transparent,
                Colors.black.withValues(alpha: 0.65),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          )
        : BoxDecoration(
            gradient: LinearGradient(
              colors: [
                surfaceColor.withValues(alpha: 0.5),
                surfaceColor.withValues(alpha: 1.0),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          );

    return Stack(
      children: [
        AnimatedContainer(
          constraints: BoxConstraints(
            maxHeight: isExpanded
                ? intrinsicHeight + _maskHeight
                : _defaultMaxHeight + _maskHeight,
          ),
          height: isExpanded ? intrinsicHeight + _maskHeight : null,
          duration: motionDuration(context, const Duration(milliseconds: 300)),
          curve: Curves.fastOutSlowIn,
          clipBehavior: Clip.hardEdge,
          decoration: const BoxDecoration(),
          child: AfterLayout(
            callback: (value) {
              final maxHeight = value.getMaxIntrinsicHeight(value.size.width);
              final nextExpandable = maxHeight > _defaultMaxHeight;
              final fullHeight =
                  maxHeight + (nextExpandable ? _maskHeight : 0);
              if (maxHeight != intrinsicHeight ||
                  nextExpandable != isExpandable) {
                setState(() {
                  intrinsicHeight = maxHeight;
                  isExpandable = nextExpandable;
                });
              }
              if (_reportedFullHeight != fullHeight) {
                _reportedFullHeight = fullHeight;
                widget.onFullHeight?.call(fullHeight);
              }
            },
            child: SelectionArea(
              child: LinkifiedText(
                ZhConversion.convert(widget.brief),
                style: textTheme.bodyLarge?.enlarged,
                linkColor: widget.onCoverBackground ? Colors.white : null,
              ),
            ),
          ),
        ),
        if (isExpandable)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              height: _maskHeight,
              decoration: boxDecoration,
              alignment: Alignment.center,
              child: TextButton(
                onPressed: () => setState(() => isExpanded = !isExpanded),
                style: widget.onCoverBackground
                    ? TextButton.styleFrom(foregroundColor: Colors.white)
                    : null,
                child: Text(
                  isExpanded ? localizations.collapse : localizations.expand,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
