import 'dart:async';

import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/network/gacha_parser.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/shop_kind.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/easy_refresh.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 蛋池页面（四个蛋池标签）。
class GachaScreen extends StatefulWidget {
  const GachaScreen({super.key, this.initialTab});

  final String? initialTab;

  @override
  State<GachaScreen> createState() => _GachaScreenState();
}

class _GachaScreenState extends State<GachaScreen>
    with TickerProviderStateMixin {
  GachaIndexPage? _page;
  Object? _error;
  bool _loading = true;
  bool _drawing = false;
  TabController? _tabController;
  int _tabIndex = 0;
  bool _selectInitialTab = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final page = await getIt<MasiroRepository>().getGachaIndex();
      if (!mounted) {
        return;
      }
      setState(() {
        _page = page;
        _error = null;
        _loading = false;
        if (_selectInitialTab) {
          _selectInitialTab = false;
          final wanted = widget.initialTab;
          if (wanted != null && wanted.isNotEmpty) {
            final index = page.tabs.indexWhere((tab) => tab.title == wanted);
            if (index >= 0) {
              _tabIndex = index;
            }
          }
        }
      });
      _syncTabController(page);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _syncTabController(GachaIndexPage page) {
    final old = _tabController;
    if (old != null && old.length == page.tabs.length) {
      return;
    }
    old?.dispose();
    final controller = TabController(
      animationDuration: tabAnimationDuration(context),
      length: page.tabs.length,
      initialIndex: _tabIndex.clamp(0, page.tabs.length - 1),
      vsync: this,
    );
    controller.addListener(() {
      if (!controller.indexIsChanging && controller.index != _tabIndex) {
        setState(() => _tabIndex = controller.index);
      }
    });
    _tabController = controller;
  }

  Future<void> _draw(GachaDrawButton button) async {
    if (_drawing) {
      return;
    }
    final message = '确定要花费${button.num * 10}金币${_drawLabel(button)}抽吗？';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('扭蛋'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _drawing = true);
    try {
      final page = _page!;
      final result = await getIt<MasiroRepository>().drawGacha(
        gid: button.gid,
        num: button.num,
        csrfToken: page.csrfToken,
      );
      if (!mounted) {
        return;
      }
      if (result.code != 1) {
        await _showMessage(result.message.isEmpty ? '扭蛋失败' : result.message);
        return;
      }
      await _showHtmlResult(result.html, money: result.money);
      await _load();
    } catch (error) {
      if (mounted) {
        await _showMessage('扭蛋失败，请稍后重试');
      }
    } finally {
      if (mounted) {
        setState(() => _drawing = false);
      }
    }
  }

  Future<void> _showHtmlResult(String html, {String? money}) {
    final content = _absoluteHtml(html);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('扭蛋结果'),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.65,
          ),
          child: SingleChildScrollView(
            child: content.trim().isEmpty
                ? const Text('抽取完成')
                : HtmlWidget(content),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('返回'),
          ),
        ],
      ),
    );
  }

  Future<void> _showMessage(String message) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('提示'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final controller = _tabController;
    return Scaffold(
      appBar: AppBar(title: const Text('蛋池')),
      body: SafeArea(
        top: false,
        child: _loading
          ? const Center(child: AppLoadingIndicator())
          : page == null || controller == null
              ? _RetryView(
                  message: _error?.toString() ?? '蛋池加载失败',
                  onRetry: () {
                    setState(() {
                      _loading = true;
                      _error = null;
                    });
                    unawaited(_load());
                  },
                )
              : Column(
                  children: [
                    TabBar(
                      controller: controller,
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      dividerColor: Colors.transparent,
                      tabs: [for (final tab in page.tabs) Tab(text: tab.title)],
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: controller,
                        children: [
                          for (final tab in page.tabs)
                            _GachaTabView(
                              tab: tab,
                              drawing: _drawing,
                              onRefresh: _load,
                              onDraw: _draw,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),),
    );
  }
}

class _GachaTabView extends StatelessWidget {
  const _GachaTabView({
    required this.tab,
    required this.drawing,
    required this.onRefresh,
    required this.onDraw,
  });

  final GachaTab tab;
  final bool drawing;
  final Future<void> Function() onRefresh;
  final ValueChanged<GachaDrawButton> onDraw;

  @override
  Widget build(BuildContext context) {
    return EasyRefresh(
      header: classicHeader(context),
      onRefresh: onRefresh,
      child: tab.pools.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(
                  height: 280,
                  child: Center(child: Text('暂无蛋池')),
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
              itemCount: tab.pools.length,
              itemBuilder: (context, index) => _GachaPoolCard(
                pool: tab.pools[index],
                drawing: drawing,
                onDraw: onDraw,
              ),
            ),
    );
  }
}

class _GachaPoolCard extends StatelessWidget {
  const _GachaPoolCard({
    required this.pool,
    required this.drawing,
    required this.onDraw,
  });

  final GachaPool pool;
  final bool drawing;
  final ValueChanged<GachaDrawButton> onDraw;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.hardEdge,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    pool.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(pool.balance, style: theme.textTheme.bodySmall),
              ],
            ),
            if (pool.imageUrl.isNotEmpty) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: CachedImage(
                    url: pool.imageUrl.toUrl(),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                for (final button in pool.buttons) ...[
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: drawing ? null : () => onDraw(button),
                      child: Text(_drawLabel(button)),
                    ),
                  ),
                  if (button != pool.buttons.last) const SizedBox(width: 8),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _drawLabel(GachaDrawButton button) {
  final clean = button.label.replaceAll(' ', '').trim();
  if (clean.isNotEmpty) {
    return clean;
  }
  return switch (button.num) {
    10 => '十连',
    100 => '百连',
    _ => '单抽',
  };
}

String _absoluteHtml(String html) {
  return html
      .replaceAll('src="/', 'src="https://masiro.me/')
      .replaceAll("src='/", "src='https://masiro.me/")
      .replaceAll('href="/', 'href="https://masiro.me/')
      .replaceAll("href='/", "href='https://masiro.me/");
}

/// 扭蛋记录。
class GachaRecordsScreen extends HtmlRecordsScreen {
  const GachaRecordsScreen({super.key});

  @override
  Future<HtmlRecordsData> loadRecords() async {
    final page = await getIt<MasiroRepository>().getGachaRecords();
    return HtmlRecordsData(
      title: '近期扭蛋记录',
      html: page.contentHtml,
    );
  }
}

/// 祈愿记录。
class WishingRecordsScreen extends HtmlRecordsScreen {
  const WishingRecordsScreen({super.key});

  @override
  Future<HtmlRecordsData> loadRecords() async {
    final page = await getIt<MasiroRepository>().getWishingRecords();
    return HtmlRecordsData(
      title: '近期祈愿记录',
      html: _withFortuneLabels(page.contentHtml),
    );
  }
}

class HtmlRecordsData {
  const HtmlRecordsData({required this.title, required this.html});

  final String title;
  final String html;
}

abstract class HtmlRecordsScreen extends StatefulWidget {
  const HtmlRecordsScreen({super.key});

  Future<HtmlRecordsData> loadRecords();

  @override
  State<HtmlRecordsScreen> createState() => _HtmlRecordsScreenState();
}

class _HtmlRecordsScreenState extends State<HtmlRecordsScreen> {
  HtmlRecordsData? _data;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final data = await widget.loadRecords();
      if (!mounted) {
        return;
      }
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final empty = data != null && data.html.trim().isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget is WishingRecordsScreen ? '祈愿记录' : '扭蛋记录',
        ),
      ),
      body: SafeArea(
        top: false,
        child: _loading
          ? const Center(child: AppLoadingIndicator())
          : data == null
              ? _RetryView(
                  message: _error?.toString() ?? '记录加载失败',
                  onRetry: () {
                    setState(() {
                      _loading = true;
                      _error = null;
                    });
                    unawaited(_load());
                  },
                )
              : EasyRefresh(
                  header: classicHeader(context),
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(12),
                    children: [
                      Text(
                        data.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      if (empty)
                        const SizedBox(
                          height: 220,
                          child: Center(child: Text('暂无记录')),
                        )
                      else
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: HtmlWidget(_absoluteHtml(data.html)),
                          ),
                        ),
                    ],
                  ),
                ),),
    );
  }
}

/// 日常祈愿。
class WishingScreen extends StatefulWidget {
  const WishingScreen({super.key});

  @override
  State<WishingScreen> createState() => _WishingScreenState();
}

class _WishingScreenState extends State<WishingScreen> {
  WishingPage? _page;
  Object? _error;
  bool _loading = true;
  bool _wishing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final page = await getIt<MasiroRepository>().getWishingPage();
      if (!mounted) {
        return;
      }
      setState(() {
        _page = page;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _wish() async {
    if (_wishing) {
      return;
    }
    final controller = TextEditingController(text: '0');
    final cost = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('投钱参拜'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          maxLength: 2,
          decoration: const InputDecoration(
            labelText: '投币数量（0-10）',
            helperText: '默认不投，最多 10 枚',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              Navigator.of(context).pop(value);
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (cost == null || !mounted) {
      return;
    }
    if (cost < 0 || cost > 10) {
      await _message('投币金额必须在 0-10 之间');
      return;
    }
    setState(() => _wishing = true);
    try {
      final result = await getIt<MasiroRepository>().drawWishing(
        cost: cost,
        csrfToken: _page!.csrfToken,
      );
      if (!mounted) {
        return;
      }
      if (result.code != 1) {
        await _message(result.message.isEmpty ? '祈愿失败' : result.message);
        return;
      }
      await _showResult(result);
    } catch (_) {
      if (mounted) {
        await _message('祈愿失败，请稍后重试');
      }
    } finally {
      if (mounted) {
        setState(() => _wishing = false);
      }
    }
  }

  Future<void> _showResult(WishingActionResult result) async {
    final label = _fortuneLabel(result.fortuneId);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('祈愿结果'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              result.name,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: _parseColor(result.color),
                  ),
            ),
            const SizedBox(height: 8),
            Text(label, style: Theme.of(context).textTheme.headlineSmall),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('返回'),
          ),
        ],
      ),
    );
  }

  Future<void> _message(String message) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('提示'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return Scaffold(
      appBar: AppBar(title: const Text('祈愿池')),
      body: SafeArea(
        top: false,
        child: _loading
          ? const Center(child: AppLoadingIndicator())
          : page == null
              ? _RetryView(
                  message: _error?.toString() ?? '祈愿池加载失败',
                  onRetry: () {
                    setState(() {
                      _loading = true;
                      _error = null;
                    });
                    unawaited(_load());
                  },
                )
              : EasyRefresh(
                  header: classicHeader(context),
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Text(
                                page.title,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                page.info,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              if (page.imageUrl.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: AspectRatio(
                                    aspectRatio: 4 / 3,
                                    child: CachedImage(
                                      url: page.imageUrl.toUrl(),
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 20),
                              FilledButton.tonal(
                                onPressed: _wishing ? null : _wish,
                                child: const Text('祈愿'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),),
    );
  }
}

String _fortuneLabel(String raw) {
  final id = int.tryParse(raw.trim());
  if (id == null) {
    return raw;
  }
  const daJi = {1, 8, 9, 10, 11, 12, 13, 62, 78, 80, 85, 86, 87, 89, 90, 96, 99};
  const ji = {
    4, 16, 18, 20, 21, 22, 23, 25, 26, 27, 29, 32, 33, 34, 35, 42, 43, 44,
    45, 47, 49, 50, 51, 53, 55, 57, 68, 72, 73, 76, 79, 91, 92, 93, 95,
  };
  const moJi = {6, 14, 31, 36, 41, 65};
  const moXiaoJi = {19, 40, 56};
  const xiaoJi = {2, 48, 60, 81};
  if (daJi.contains(id)) return '大吉';
  if (ji.contains(id)) return '吉';
  if (moJi.contains(id)) return '末吉';
  if (xiaoJi.contains(id)) return '小吉';
  if (moXiaoJi.contains(id)) return '末小吉';
  return '凶';
}

String _withFortuneLabels(String html) {
  return html.replaceAllMapped(
    RegExp(r'<span[^>]*class="[^"]*\bfid\b[^"]*"[^>]*>(\d+)</span>'),
    (match) {
      final label = _fortuneLabel(match.group(1) ?? '');
      return '${match.group(0)}<span style="color:red">$label</span>';
    },
  );
}

Color? _parseColor(String value) {
  final raw = value.trim().replaceFirst('#', '');
  if (raw.isEmpty) {
    return null;
  }
  final hex = raw.length == 6 ? 'FF$raw' : raw;
  final number = int.tryParse(hex, radix: 16);
  return number == null ? null : Color(number);
}

/// 道具商城 / 样式商城。
class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key, required this.kind});

  final ShopKind kind;

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  final _keywordController = TextEditingController();
  final _scrollController = ScrollController();
  final List<ShopItem> _items = [];
  String _keyword = '';
  String _order = '';
  String _csrf = '';
  String _balance = '';
  List<ShopSortOption> _orders = const [];
  int _pageNumber = 1;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _buying = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load(reset: true));
  }

  @override
  void dispose() {
    _keywordController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      if (mounted) {
        setState(() {
          _loading = true;
          _error = null;
        });
      }
    } else {
      if (_loadingMore || !_hasMore) {
        return;
      }
      setState(() => _loadingMore = true);
    }
    try {
      final page = await getIt<MasiroRepository>().getShopPage(
        widget.kind,
        page: reset ? 1 : _pageNumber + 1,
        keyword: _keyword,
        order: _order,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _csrf = page.csrfToken;
        _balance = page.balance;
        _orders = page.orders;
        if (_order.isEmpty) {
          _order = page.order;
        }
        _pageNumber = page.page;
        _hasMore = page.hasMore;
        if (reset) {
          _items
            ..clear()
            ..addAll(page.items);
        } else {
          _items.addAll(page.items);
        }
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (reset) {
          _error = error;
        }
      });
    }
  }

  Future<void> _search({String? order}) async {
    final keyword = _keywordController.text.trim();
    FocusScope.of(context).unfocus();
    setState(() {
      _keyword = keyword;
      if (order != null) {
        _order = order;
      }
    });
    await _load(reset: true);
  }

  Future<void> _buy(ShopItem item) async {
    if (_buying) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('购买'),
        content: Text(
          '确定购买“${item.name}”吗？\n数量:${item.quantity}  价格:${item.priceText}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _buying = true);
    try {
      final result = await getIt<MasiroRepository>().buyShopItem(
        id: item.id,
        price: item.price,
        csrfToken: _csrf,
        kind: widget.kind,
      );
      if (!mounted) {
        return;
      }
      if (result.code != 1) {
        await _message(result.message.isEmpty ? '购买失败' : result.message);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.message.isEmpty ? '购买成功' : result.message)),
        );
        await _load(reset: true);
      }
    } catch (_) {
      if (mounted) {
        await _message('购买失败，请稍后重试');
      }
    } finally {
      if (mounted) {
        setState(() => _buying = false);
      }
    }
  }

  Future<void> _message(String message) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('提示'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.kind.label)),
      body: SafeArea(
        top: false,
        child: _loading && _items.isEmpty
          ? const Center(child: AppLoadingIndicator())
          : _error != null && _items.isEmpty
              ? _RetryView(
                  message: _error.toString(),
                  onRetry: () => unawaited(_load(reset: true)),
                )
              : EasyRefresh(
                  header: classicHeader(context),
                  onRefresh: () => _load(reset: true),
                  child: ListView(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    children: [
                      _buildSearchBar(context),
                      const SizedBox(height: 8),
                      for (final item in _items)
                        _ShopItemCard(
                          item: item,
                          buying: _buying,
                          onBuy: () => _buy(item),
                        ),
                      if (_items.isEmpty)
                        const SizedBox(
                          height: 240,
                          child: Center(child: Text('没有找到商品')),
                        ),
                      if (_hasMore)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: OutlinedButton(
                            onPressed: _loadingMore
                                ? null
                                : () => unawaited(_load(reset: false)),
                            child: Text(_loadingMore ? '加载中...' : '加载更多'),
                          ),
                        ),
                    ],
                  ),
                ),),
    );
  }

  Widget _buildSearchBar(BuildContext context) {
    final theme = Theme.of(context);
    final order = _order.isEmpty && _orders.isNotEmpty
        ? _orders.first.value
        : _order;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('余额:$_balance', style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('排序'),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _orders.any((item) => item.value == order)
                      ? order
                      : null,
                  items: [
                    for (final item in _orders)
                      DropdownMenuItem(
                        value: item.value,
                        child: Text(item.label),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      unawaited(_search(order: value));
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _keywordController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => unawaited(_search()),
                    decoration: const InputDecoration(
                      hintText: '道具名',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => unawaited(_search()),
                  child: const Text('搜索'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ShopItemCard extends StatelessWidget {
  const _ShopItemCard({
    required this.item,
    required this.buying,
    required this.onBuy,
  });

  final ShopItem item;
  final bool buying;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.hardEdge,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (item.seller.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(item.seller, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
            if (item.imageUrl.isNotEmpty) ...[
              const SizedBox(height: 8),
              KeyboardControl(
                onActivate: () => context.push(
                  RoutePath.imageViewer,
                  extra: {'url': item.imageUrl.toUrl()},
                ),
                child: GestureDetector(
                  onTap: () => context.push(
                    RoutePath.imageViewer,
                    extra: {'url': item.imageUrl.toUrl()},
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: CachedImage(
                        url: item.imageUrl.toUrl(),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (item.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(item.description, style: theme.textTheme.bodySmall),
            ],
            if (item.memo.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '卖方留言:${item.memo}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '数量:${item.quantity}  价格:${item.priceText}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                FilledButton.tonal(
                  onPressed: item.canBuy && !buying ? onBuy : null,
                  child: const Text('购买'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RetryView extends StatelessWidget {
  const _RetryView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(message, textAlign: TextAlign.center),
          ),
          OutlinedButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}
