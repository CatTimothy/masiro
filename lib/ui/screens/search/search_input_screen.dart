import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/search_request.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/deep_link_handler.dart';
import 'package:masiro/misc/masiro_content_link.dart';
import 'package:masiro/misc/masiro_link_target.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/screens/search/search_filter_sheet.dart';

/// 全屏搜索输入页。
///
/// 没有沿用 Material 的 `SearchAnchor` 视图：它在横屏（宽屏）下会把视图停靠
/// 成半屏侧栏，内部 AppBar 的分隔线也不遵守安全区。自建页面可以完全控制
/// 布局与边距，输入框也能做成和首页一致的胶囊样式。
class SearchInputScreen extends StatefulWidget {
  const SearchInputScreen({
    super.key,
    this.popWithResult = false,
    this.editing = false,
    this.initialKeyword = '',
    this.initialFilter = NovelFilter.none,
    this.filterOptions,
  });

  /// true 时提交后进入收藏搜索结果，false 时进入全站搜索结果。
  final bool popWithResult;

  /// 从搜索结果页回来修改条件：提交后把 [SearchRequest] 交还给原页面，
  /// 不再打开新的结果页。
  final bool editing;

  final String initialKeyword;
  final NovelFilter initialFilter;

  /// 筛选面板的选项；null 时从站点获取。收藏搜索传入本机收藏的选项。
  final NovelFilterOptions? filterOptions;

  @override
  State<SearchInputScreen> createState() => _SearchInputScreenState();
}

class _SearchInputScreenState extends State<SearchInputScreen> {
  late final TextEditingController _controller;
  late NovelFilter _filter = widget.initialFilter;
  final _preferences = PreferencesRepository();
  late List<String> _history = _preferences.searchHistory;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialKeyword);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final keyword = _controller.text.trim();
    final link = firstLinkInText(keyword);
    if (link != null) {
      FocusManager.instance.primaryFocus?.unfocus();
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      // 等键盘收起后再回首页，避免首页首帧被键盘压掉一排封面。
      await Future<void>.delayed(const Duration(milliseconds: 150));
      if (!mounted) {
        return;
      }
      final target = masiroLinkTargetFromUrl(link);
      if (target?.location == RoutePath.home && !widget.popWithResult) {
        // 首页就在搜索页下面，直接回到已有页面，避免 go(home) 重建首页时闪一帧少一排。
        Navigator.of(context).popUntil((route) => route.isFirst);
        return;
      }
      if (link.startsWith('masiro://')) {
        await handleMasiroDeepLink(link);
      } else {
        await openMasiroContentLink(context, link);
      }
      return;
    }
    unawaited(
      _preferences.addSearchHistory(keyword).then((_) {
        if (mounted) {
          setState(() => _history = _preferences.searchHistory);
        }
      }),
    );
    if (widget.editing) {
      context.pop(SearchRequest(keyword: keyword, filter: _filter));
      return;
    }
    if (widget.popWithResult) {
      context.pushReplacement(
        RoutePath.favoritesSearch,
        extra: {
          'keyword': keyword,
          'filter': _filter,
          'filterOptions': widget.filterOptions,
        },
      );
      return;
    }
    context.pushReplacement(
      RoutePath.search,
      extra: {'keyword': keyword, 'filter': _filter},
    );
  }

  Future<void> _openFilter() async {
    final selected = await SearchFilterSheet.show(
      context,
      _filter,
      options: widget.filterOptions,
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() => _filter = selected);
    // 选完筛选直接出结果，不用再点一次搜索
    if (!selected.isEmpty) {
      unawaited(_submit());
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final colorScheme = context.colorScheme();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
          child: Material(
            color: colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  const Icon(Icons.search),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: localizations.searchHint,
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      onSubmitted: (_) => _submit(),
                    ),
                  ),
                  IconButton(
                    tooltip: localizations.filterOptions,
                    onPressed: _openFilter,
                    icon: Icon(
                      _filter.isEmpty
                          ? Icons.filter_list_rounded
                          : Icons.filter_list_off_rounded,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: _history.isEmpty
          ? const SizedBox.shrink()
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          localizations.searchHistory,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          await _preferences.clearSearchHistory();
                          setState(() => _history = const []);
                        },
                        child: Text(localizations.clearAll),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final keyword in _history)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.history),
                          title: Text(keyword),
                          onTap: () {
                            _controller.text = keyword;
                            _submit();
                          },
                          trailing: IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () async {
                              await _preferences.removeSearchHistory(keyword);
                              setState(() {
                                _history = _preferences.searchHistory;
                              });
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
    );
  }
}
