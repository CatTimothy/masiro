import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';

/// 「第 x/y 页」按钮：点击弹出页码列表，选中后回调。
class PageIndicatorButton extends StatelessWidget {
  const PageIndicatorButton({
    super.key,
    required this.page,
    required this.totalPages,
    required this.onPageSelected,
  });

  final int page;
  final int totalPages;
  final ValueChanged<int> onPageSelected;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return TextButton(
      onPressed: totalPages > 1 ? () => _select(context) : null,
      child: Text(localizations.historyPageOf(page, totalPages)),
    );
  }

  Future<void> _select(BuildContext context) async {
    final selected = await showDialog<int>(
      context: context,
      builder: (_) => PaginationDialog(
        totalPages: totalPages,
        currentPage: page,
      ),
    );
    if (selected != null && context.mounted) {
      onPageSelected(selected);
    }
  }
}

/// 页码列表；点某一页时以该页码作为结果关闭。
class PaginationDialog extends StatefulWidget {
  const PaginationDialog({
    super.key,
    required this.totalPages,
    required this.currentPage,
  });

  final int totalPages;
  final int currentPage;

  @override
  State<PaginationDialog> createState() => _PaginationDialogState();
}

class _PaginationDialogState extends State<PaginationDialog> {
  static const _itemExtent = 48.0;

  /// 打开时当前页前面留两项，页数很多时不用从头找。
  late final _controller = ScrollController(
    initialScrollOffset:
        ((widget.currentPage - 3) * _itemExtent).clamp(0, double.infinity),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return AlertDialog(
      title: Text(localizations.jumpTo),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: SizedBox(
        width: 280,
        height: (widget.totalPages * _itemExtent).clamp(0, 400),
        child: ListView.builder(
          controller: _controller,
          itemExtent: _itemExtent,
          itemCount: widget.totalPages,
          itemBuilder: (context, index) {
            final page = index + 1;
            final selected = page == widget.currentPage;
            return ListTile(
              selected: selected,
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Text('$page'),
              trailing: selected ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.of(context).pop(page),
            );
          },
        ),
      ),
    );
  }
}
