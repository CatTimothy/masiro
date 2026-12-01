import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';

/// 全屏搜索输入页。
///
/// 没有沿用 Material 的 `SearchAnchor` 视图：它在横屏（宽屏）下会把视图停靠
/// 成半屏侧栏，内部 AppBar 的分隔线也不遵守安全区。自建页面可以完全控制
/// 布局与边距。
class SearchInputScreen extends StatefulWidget {
  const SearchInputScreen({super.key});

  @override
  State<SearchInputScreen> createState() => _SearchInputScreenState();
}

class _SearchInputScreenState extends State<SearchInputScreen> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final keyword = _controller.text.trim();
    context.pop(keyword.isEmpty ? null : keyword);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: localizations.searchHint,
            border: InputBorder.none,
          ),
          onSubmitted: (_) => _submit(),
        ),
        actions: [
          IconButton(
            onPressed: _submit,
            icon: const Icon(Icons.search_rounded),
          ),
        ],
      ),
      body: const SizedBox.shrink(),
    );
  }
}
