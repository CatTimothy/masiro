import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/user_center.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

bool _isChinese(BuildContext context) =>
    Localizations.localeOf(context).languageCode.startsWith('zh');

String _localized(
  BuildContext context, {
  required String zh,
  required String en,
}) =>
    _isChinese(context) ? zh : en;

/// 个人主页（当前账号或 user_id 指定的用户）。
///
/// 站点接口和字段来自 /admin/userCenterShow 及 user-center-show.js：
/// - 帖子 POST /admin/loadMoreUserPost
/// - 关注 GET /admin/userCenterFollows
/// - 粉丝 GET /admin/userCenterFans
/// - 资历 GET /admin/userCenterBooks
enum _UserCenterTab { badges, posts, follows, fans, books }

class UserCenterScreen extends StatefulWidget {
  const UserCenterScreen({super.key, this.userId});

  final int? userId;

  @override
  State<UserCenterScreen> createState() => _UserCenterScreenState();
}

class _UserCenterScreenState extends State<UserCenterScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;

  UserCenterProfile? _profile;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  int _generation = 0;

  List<UserCenterPost> _posts = [];
  bool _postsLoaded = false;
  bool _postsLoading = false;
  bool _postsNoMore = false;
  int _postsPage = 0;
  String? _postsError;

  List<UserCenterUser> _follows = [];
  bool _followsLoaded = false;
  bool _followsLoading = false;
  String? _followsError;

  List<UserCenterUser> _fans = [];
  bool _fansLoaded = false;
  bool _fansLoading = false;
  String? _fansError;

  UserCenterBooks? _books;
  bool _booksLoaded = false;
  bool _booksLoading = false;
  String? _booksError;

  Map<int, UserCenterBadgeDefinition> _badgeDefinitions = {};
  bool _badgesLoaded = false;
  bool _badgesLoading = false;
  String? _badgesError;
  bool _followBusy = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this)
      ..addListener(_onTabChanged);
    unawaited(_loadProfile());
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  List<_UserCenterTab> get _tabs {
    final hasBadges = _profile?.badges.isNotEmpty ?? false;
    return [
      if (hasBadges) _UserCenterTab.badges,
      _UserCenterTab.posts,
      _UserCenterTab.follows,
      _UserCenterTab.fans,
      _UserCenterTab.books,
    ];
  }

  void _onTabChanged() {
    if (_profile == null) {
      return;
    }
    unawaited(_ensureTabLoaded(_tabController.index));
  }

  void _syncTabController(UserCenterProfile profile) {
    final expected = profile.badges.isEmpty ? 4 : 5;
    if (_tabController.length == expected) {
      return;
    }
    final old = _tabController;
    old.removeListener(_onTabChanged);
    _tabController = TabController(length: expected, vsync: this)
      ..addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  Future<void> _loadProfile() async {
    final generation = ++_generation;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final profile = await getIt<MasiroRepository>().getUserCenter(
        userId: widget.userId,
      );
      if (!mounted || generation != _generation) {
        return;
      }
      _syncTabController(profile);
      setState(() {
        _profile = profile;
        _loading = false;
        _error = null;
        _badgeDefinitions = {};
        _badgesLoaded = false;
        _badgesLoading = false;
        _badgesError = null;
      });
      await _ensureTabLoaded(_tabController.index);
    } catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      final message = toFailure(error).localizedMessage(context.localizations());
      if (_profile != null) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      } else {
        setState(() {
          _loading = false;
          _error = message;
        });
      }
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      return;
    }
    setState(() {
      _refreshing = true;
      _posts = [];
      _postsLoaded = false;
      _postsLoading = false;
      _postsNoMore = false;
      _postsPage = 0;
      _postsError = null;
      _follows = [];
      _followsLoaded = false;
      _followsLoading = false;
      _followsError = null;
      _fans = [];
      _fansLoaded = false;
      _fansLoading = false;
      _fansError = null;
      _books = null;
      _booksLoaded = false;
      _booksLoading = false;
      _booksError = null;
      _badgeDefinitions = {};
      _badgesLoaded = false;
      _badgesLoading = false;
      _badgesError = null;
    });
    await _loadProfile();
    if (mounted) {
      setState(() => _refreshing = false);
    }
  }

  Future<void> _ensureTabLoaded(int index) async {
    final tabs = _tabs;
    if (index < 0 || index >= tabs.length) {
      return;
    }
    switch (tabs[index]) {
      case _UserCenterTab.badges:
        if (!_badgesLoaded) {
          await _loadBadges();
        }
        return;
      case _UserCenterTab.posts:
        if (!_postsLoaded) {
          await _loadPosts(reset: true);
        }
        return;
      case _UserCenterTab.follows:
        if (!_followsLoaded) {
          await _loadUsers(fans: false);
        }
        return;
      case _UserCenterTab.fans:
        if (!_fansLoaded) {
          await _loadUsers(fans: true);
        }
        return;
      case _UserCenterTab.books:
        if (!_booksLoaded) {
          await _loadBooks();
        }
        return;
    }
  }

  Future<void> _loadPosts({bool reset = false}) async {
    final profile = _profile;
    if (profile == null || _postsLoading) {
      return;
    }
    if (!reset && _postsNoMore) {
      return;
    }
    final generation = _generation;
    final requested = reset ? 1 : _postsPage + 1;
    setState(() {
      _postsLoading = true;
      _postsError = null;
      if (reset) {
        _posts = [];
        _postsPage = 0;
        _postsNoMore = false;
      }
    });
    try {
      final page = await getIt<MasiroRepository>().loadUserPosts(
        userId: profile.id,
        page: requested,
        csrfToken: profile.csrfToken,
      );
      if (!mounted || generation != _generation) {
        return;
      }
      if (!page.ok) {
        setState(() {
          _postsLoading = false;
          _postsError = page.msg ??
              _localized(context, zh: '加载失败', en: 'Could not load posts.');
        });
        return;
      }
      setState(() {
        _posts = reset ? page.posts : [..._posts, ...page.posts];
        _postsPage = page.page > 0 ? page.page : requested;
        _postsNoMore = page.noMore;
        _postsLoaded = true;
        _postsLoading = false;
        _postsError = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _postsLoading = false;
        _postsError = toFailure(error).localizedMessage(context.localizations());
      });
    }
  }

  Future<void> _loadUsers({required bool fans}) async {
    final profile = _profile;
    if (profile == null) {
      return;
    }
    if (fans ? _fansLoading : _followsLoading) {
      return;
    }
    final generation = _generation;
    setState(() {
      if (fans) {
        _fansLoading = true;
        _fansError = null;
      } else {
        _followsLoading = true;
        _followsError = null;
      }
    });
    try {
      final users = fans
          ? await getIt<MasiroRepository>().getUserCenterFans(profile.id)
          : await getIt<MasiroRepository>().getUserCenterFollows(profile.id);
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        if (fans) {
          _fans = users;
          _fansLoaded = true;
          _fansLoading = false;
          _fansError = null;
        } else {
          _follows = users;
          _followsLoaded = true;
          _followsLoading = false;
          _followsError = null;
        }
      });
    } catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      final message = toFailure(error).localizedMessage(context.localizations());
      setState(() {
        if (fans) {
          _fansLoading = false;
          _fansError = message;
        } else {
          _followsLoading = false;
          _followsError = message;
        }
      });
    }
  }

  Future<void> _loadBooks() async {
    final profile = _profile;
    if (profile == null || _booksLoading) {
      return;
    }
    final generation = _generation;
    setState(() {
      _booksLoading = true;
      _booksError = null;
    });
    try {
      final books =
          await getIt<MasiroRepository>().getUserCenterBooks(profile.id);
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _books = books;
        _booksLoaded = true;
        _booksLoading = false;
        _booksError = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _booksLoading = false;
        _booksError =
            toFailure(error).localizedMessage(context.localizations());
      });
    }
  }

  Future<void> _loadBadges() async {
    final profile = _profile;
    if (profile == null || _badgesLoading) {
      return;
    }
    final generation = _generation;
    setState(() {
      _badgesLoading = true;
      _badgesError = null;
    });
    try {
      final definitions =
          await getIt<MasiroRepository>().getBadgeDefinitions(
        scriptUrl: profile.badgeScriptUrl,
        ids: profile.badges.map((badge) => badge.id),
      );
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _badgeDefinitions = definitions;
        _badgesLoaded = true;
        _badgesLoading = false;
        _badgesError = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _badgesLoading = false;
        _badgesError =
            toFailure(error).localizedMessage(context.localizations());
      });
    }
  }

  void _showMessage(String message) {
    if (!mounted || message.isEmpty) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _toggleFollow(UserCenterProfile profile) async {
    if (_followBusy || profile.isSelf) {
      return;
    }
    setState(() => _followBusy = true);
    final next = !profile.isFollowing;
    final result = await getIt<MasiroRepository>().setUserFollow(
      userId: profile.id,
      follow: next,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _followBusy = false;
      if (result.ok) {
        _profile = profile.copyWith(
          isFollowing: next,
          fanCount: profile.fanCount + (next ? 1 : -1),
        );
      }
    });
    final message = result.msg ??
        (result.ok
            ? (next
                ? _localized(context, zh: '关注成功！', en: 'Followed.')
                : _localized(context, zh: '取消关注成功!', en: 'Unfollowed.'))
            : _localized(context, zh: '操作失败，请重试', en: 'Action failed.'));
    _showMessage(message);
  }

  Future<void> _tipUser(UserCenterProfile profile) async {
    if (profile.isSelf) {
      return;
    }
    final cost = await _askTipAmount();
    if (cost == null || !mounted) {
      return;
    }
    final result = await getIt<MasiroRepository>().payUser(
      userId: profile.id,
      cost: cost,
      csrfToken: profile.csrfToken,
    );
    if (!mounted) {
      return;
    }
    _showMessage(
      result.msg ??
          (result.ok
              ? _localized(context, zh: '打赏成功！', en: 'Tip sent.')
              : _localized(context, zh: '打赏失败，请重试', en: 'Tip failed.')),
    );
  }

  Future<int?> _askTipAmount() async {
    final controller = TextEditingController();
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        var error = '';
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final cost = int.tryParse(controller.text.trim());
            final tax = cost == null
                ? null
                : cost <= 100
                    ? 1.0
                    : 1 + cost * 0.01;
            final taxText = tax == null
                ? ''
                : tax == tax.roundToDouble()
                    ? tax.toStringAsFixed(0)
                    : tax.toStringAsFixed(2);
            return AlertDialog(
              title: Text(_localized(context, zh: '打赏', en: 'Tip')),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _localized(
                        context,
                        zh: '本金 ≤ 100G 时税 1G；大于 100G 时税为 1G + 本金的 1%。',
                        en:
                            'Tax is 1G for up to 100G, then 1G plus 1% of the principal.',
                      ),
                    ),
                    if (taxText.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        _localized(
                          context,
                          zh: '预计税金：$taxText G',
                          en: 'Estimated tax: $taxText G',
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      maxLength: 10,
                      onChanged: (_) => setDialogState(() {
                        error = '';
                      }),
                      decoration: InputDecoration(
                        labelText: _localized(
                          context,
                          zh: '金额',
                          en: 'Amount',
                        ),
                        errorText: error.isEmpty ? null : error,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(_localized(context, zh: '取消', en: 'Cancel')),
                ),
                FilledButton(
                  onPressed: () {
                    final raw = controller.text.trim();
                    final value = int.tryParse(raw);
                    if (value == null || value <= 0) {
                      setDialogState(() {
                        error = _localized(
                          context,
                          zh: '请输入正整数金额',
                          en: 'Enter a positive integer.',
                        );
                      });
                      return;
                    }
                    Navigator.of(dialogContext).pop(value);
                  },
                  child: Text(_localized(context, zh: '确定', en: 'Confirm')),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
    return result;
  }

  String _tabTitle(_UserCenterTab tab) {
    return switch (tab) {
      _UserCenterTab.badges =>
        _localized(context, zh: '徽章', en: 'Badges'),
      _UserCenterTab.posts => _localized(context, zh: '帖子', en: 'Posts'),
      _UserCenterTab.follows =>
        _localized(context, zh: '关注', en: 'Following'),
      _UserCenterTab.fans => _localized(context, zh: '粉丝', en: 'Fans'),
      _UserCenterTab.books => _localized(context, zh: '资历', en: 'Books'),
    };
  }

  Color? _badgeColor(String value) {
    final hex = value.trim().replaceFirst('#', '');
    if (hex.length != 6 && hex.length != 8) {
      return null;
    }
    final parsed = int.tryParse(hex, radix: 16);
    if (parsed == null) {
      return null;
    }
    if (hex.length == 6) {
      return Color.fromARGB(
        255,
        (parsed >> 16) & 0xff,
        (parsed >> 8) & 0xff,
        parsed & 0xff,
      );
    }
    return Color.fromARGB(
      (parsed >> 24) & 0xff,
      (parsed >> 16) & 0xff,
      (parsed >> 8) & 0xff,
      parsed & 0xff,
    );
  }

  Widget _buildBadgesTab() {
    final profile = _profile;
    if (profile == null) {
      return const SizedBox.shrink();
    }
    if (_badgesLoading && _badgeDefinitions.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_badgesError != null && _badgeDefinitions.isEmpty) {
      return _buildError(_badgesError!, _loadBadges);
    }
    final badges = profile.badges.where((badge) => !badge.hidden).toList();
    if (badges.isEmpty) {
      return _buildEmpty(_localized(context, zh: '无', en: 'No badges'));
    }
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Wrap(
          spacing: 18,
          runSpacing: 18,
          children: [
            for (final badge in badges)
              SizedBox(
                width: 96,
                child: Column(
                  children: [
                    Builder(
                      builder: (context) {
                        final definition = _badgeDefinitions[badge.id];
                        final texture = definition?.texture ?? '';
                        return Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _badgeColor(definition?.baseColor ?? '') ??
                                scheme.primaryContainer,
                            border: Border.all(
                              color: scheme.outlineVariant,
                              width: 2,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: texture.isNotEmpty
                              ? Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: CachedImage(
                                    width: 72,
                                    height: 72,
                                    url:
                                        'https://masiro.me/masiroImg/badge/$texture.webp',
                                    fit: BoxFit.contain,
                                  ),
                                )
                              : Icon(
                                  Icons.military_tech_outlined,
                                  size: 38,
                                  color: scheme.onPrimaryContainer,
                                ),
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _badgeDefinitions[badge.id]?.name ?? '${badge.id}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _openSettings() async {
    final changed = await context.push<bool>(RoutePath.userSettings);
    if ((changed ?? false) && mounted) {
      await _refresh();
    }
  }

  void _openUser(int userId) {
    context.push('${RoutePath.userCenter}?user_id=$userId');
  }

  void _openPost(UserCenterPost post) {
    unawaited(
      context.push(
        RoutePath.webView,
        extra: {
          'url': 'https://masiro.me/admin/post?post_id=${post.id}',
          'title': _localized(context, zh: '帖子', en: 'Post'),
          'interceptNavigation': _handlePostNavigation,
        },
      ),
    );
  }

  /// 帖子页面里点小说/章节/用户时改开原生页面；其他链接继续留在 WebView。
  bool _handlePostNavigation(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.host.endsWith('masiro.me')) {
      return false;
    }
    switch (uri.path) {
      case '/admin/novelView':
        final novelId = int.tryParse(uri.queryParameters['novel_id'] ?? '');
        if (novelId != null && novelId > 0) {
          context.push(RoutePath.novel, extra: {'novelId': novelId});
          return true;
        }
        return false;
      case '/admin/novelReading':
        final chapterId = int.tryParse(uri.queryParameters['cid'] ?? '');
        if (chapterId != null && chapterId > 0) {
          unawaited(_openChapter(uri, chapterId));
          return true;
        }
        return false;
      case '/admin/userCenterShow':
        final userId = int.tryParse(uri.queryParameters['user_id'] ?? '');
        if (userId != null && userId > 0) {
          _openUser(userId);
        } else {
          context.push(RoutePath.userCenter);
        }
        return true;
    }
    return false;
  }

  Future<void> _openChapter(Uri uri, int chapterId) async {
    int? novelId = int.tryParse(uri.queryParameters['novel_id'] ?? '');
    if (novelId == null) {
      try {
        novelId =
            await getIt<MasiroRepository>().resolveNovelIdForChapter(chapterId);
      } catch (_) {
        novelId = null;
      }
    }
    if (!mounted || novelId == null || novelId <= 0) {
      return;
    }
    unawaited(
      context.push(
        RoutePath.reader,
        extra: {
          'novelId': novelId,
          'chapterId': chapterId,
        },
      ),
    );
  }

  void _openBook(UserCenterBook book) {
    context.push(
      RoutePath.novel,
      extra: {'novelId': book.id},
    );
  }

  String _postTypeLabel(int type) {
    return switch (type) {
      1 => _localized(context, zh: '杂谈', en: 'Chat'),
      2 => _localized(context, zh: '水贴', en: 'Off-topic'),
      3 => _localized(context, zh: '翻译', en: 'Translation'),
      4 => _localized(context, zh: '撒币', en: 'Giveaway'),
      _ => _localized(context, zh: '帖子', en: 'Post'),
    };
  }

  String _postTime(DateTime? time) {
    if (time == null) {
      return '';
    }
    final now = DateTime.now();
    final diff = now.difference(time);
    if (!_isChinese(context)) {
      String two(int value) => value.toString().padLeft(2, '0');
      return '${time.year}-${two(time.month)}-${two(time.day)} '
          '${two(time.hour)}:${two(time.minute)}';
    }
    if (diff.inMinutes < 1) {
      return '刚刚';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes}分钟前';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours}小时前';
    }
    if (diff.inDays < 30) {
      return '${diff.inDays}天前';
    }
    if (diff.inDays < 365) {
      return '${diff.inDays ~/ 30}个月前';
    }
    return '${diff.inDays ~/ 365}年前';
  }

  Widget _stat(String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 2),
        Text(value),
      ],
    );
  }

  Widget _buildHeader(UserCenterProfile profile) {
    final scheme = Theme.of(context).colorScheme;
    final avatar = (profile.avatar.isEmpty
            ? MasiroUrl.defaultAvatar
            : profile.avatar)
        .toUrl();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Card(
        elevation: 0,
        color: scheme.surfaceContainer,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Row(
                children: [
                  ClipOval(
                    child: CachedImage(
                      width: 88,
                      height: 88,
                      url: avatar,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              profile.name.isEmpty ? '-' : profile.name,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Badge(label: Text('Lv${profile.level}')),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'ID: ${profile.id}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 22,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  _stat(
                    _localized(context, zh: '金币', en: 'Coins'),
                    '${profile.coinCount}',
                  ),
                  _stat(
                    _localized(context, zh: '经验值', en: 'EXP'),
                    profile.expText,
                  ),
                  _stat(
                    _localized(context, zh: '粉丝', en: 'Fans'),
                    '${profile.fanCount}',
                  ),
                  _stat(
                    _localized(context, zh: '帖子', en: 'Posts'),
                    '${profile.postCount}',
                  ),
                  _stat(
                    _localized(context, zh: '资历', en: 'Days'),
                    _isChinese(context)
                        ? '${profile.days}天'
                        : '${profile.days} d',
                  ),
                ],
              ),
              if (!profile.isSelf) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _tipUser(profile),
                      icon: const Icon(Icons.paid_outlined),
                      label: Text(
                        _localized(context, zh: '打钱', en: 'Tip'),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _followBusy
                          ? null
                          : () => _toggleFollow(profile),
                      icon: Icon(
                        profile.isFollowing
                            ? Icons.person_remove_alt_1_outlined
                            : Icons.person_add_alt_1_outlined,
                      ),
                      label: Text(
                        profile.isFollowing
                            ? _localized(context, zh: '取消关注', en: 'Unfollow')
                            : _localized(context, zh: '+关注', en: 'Follow'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildError(String message, VoidCallback onRetry) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onRetry,
              child: Text(_localized(context, zh: '重试', en: 'Retry')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(String message) {
    return Center(
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }

  Widget _buildPostsTab() {
    if (_postsLoading && _posts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_postsError != null && _posts.isEmpty) {
      return _buildError(_postsError!, () => _loadPosts(reset: true));
    }
    if (_postsLoaded && _posts.isEmpty && _postsNoMore) {
      return _buildEmpty(_localized(context, zh: '无', en: 'No posts'));
    }
    if (_posts.isEmpty && !_postsLoading) {
      return _buildEmpty(_localized(context, zh: '无', en: 'No posts'));
    }

    final itemCount = _posts.length + 1;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index == _posts.length) {
          return _buildPostsFooter();
        }
        return _buildPostCard(_posts[index]);
      },
    );
  }

  Widget _buildPostsFooter() {
    if (_postsLoading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_postsError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Text(
              _postsError!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(
              onPressed: () => _loadPosts(),
              child: Text(_localized(context, zh: '重试', en: 'Retry')),
            ),
          ],
        ),
      );
    }
    if (_postsNoMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text(
            _localized(context, zh: '已经没有更多了', en: 'No more posts'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: TextButton(
          onPressed: _loadPosts,
          child: Text(
            _localized(context, zh: '点击加载更多', en: 'Load more'),
          ),
        ),
      ),
    );
  }

  Widget _buildPostCard(UserCenterPost post) {
    final scheme = Theme.of(context).colorScheme;
    final title = post.title.isEmpty ? post.plainText : post.title;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.hardEdge,
      child: InkWell(
        onTap: () => _openPost(post),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (post.refinement) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _localized(context, zh: '精华', en: 'Featured'),
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onErrorContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    _postTypeLabel(post.type),
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const Spacer(),
                  Text(
                    _postTime(post.postTime),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
              if (title.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  title,
                  maxLines: title == post.plainText ? 3 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
              if (post.plainText.isNotEmpty && title != post.plainText) ...[
                const SizedBox(height: 6),
                Text(
                  post.plainText,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  if (post.cost > 0)
                    Text(
                      _localized(
                        context,
                        zh: '付费 ${post.cost}',
                        en: 'Paid ${post.cost}',
                      ),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  const Spacer(),
                  Icon(
                    Icons.mode_comment_outlined,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text('${post.replyCount}'),
                  const SizedBox(width: 14),
                  Icon(
                    Icons.remove_red_eye_outlined,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text('${post.viewCount}'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserList({
    required List<UserCenterUser> users,
    required bool loading,
    required String? error,
    required VoidCallback onRetry,
  }) {
    if (loading && users.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error != null && users.isEmpty) {
      return _buildError(error, onRetry);
    }
    if (users.isEmpty) {
      return _buildEmpty(_localized(context, zh: '无', en: 'No users'));
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      itemCount: users.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final user = users[index];
        return ListTile(
          leading: ClipOval(
            child: CachedImage(
              width: 44,
              height: 44,
              url: (user.avatar.isEmpty
                      ? MasiroUrl.defaultAvatar
                      : user.avatar)
                  .toUrl(),
              fit: BoxFit.cover,
            ),
          ),
          title: Text(user.name.isEmpty ? '-' : user.name),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => _openUser(user.id),
        );
      },
    );
  }

  Widget _buildBooksTab() {
    if (_booksLoading && _books == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_booksError != null && _books == null) {
      return _buildError(_booksError!, _loadBooks);
    }
    final books = _books;
    if (books == null || books.isEmpty) {
      return _buildEmpty(_localized(context, zh: '无', en: 'No books'));
    }
    final children = <Widget>[];
    void addSection(String title, List<UserCenterBook> items) {
      if (items.isEmpty) {
        return;
      }
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      );
      for (final book in items) {
        children.add(
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            clipBehavior: Clip.hardEdge,
            child: ListTile(
              leading: Icon(
                book.original
                    ? Icons.auto_stories_outlined
                    : Icons.translate_rounded,
              ),
              title: Text('《${book.title}》'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _openBook(book),
            ),
          ),
        );
      }
    }

    addSection(
      _localized(context, zh: '翻译小说', en: 'Translated novels'),
      books.translated,
    );
    addSection(
      _localized(context, zh: '原创小说', en: 'Original novels'),
      books.original,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: children,
    );
  }

  Widget _buildTabView() {
    final follows = _buildUserList(
      users: _follows,
      loading: _followsLoading,
      error: _followsError,
      onRetry: () => _loadUsers(fans: false),
    );
    final fans = _buildUserList(
      users: _fans,
      loading: _fansLoading,
      error: _fansError,
      onRetry: () => _loadUsers(fans: true),
    );
    final children = <Widget>[
      for (final tab in _tabs)
        switch (tab) {
          _UserCenterTab.badges => _buildBadgesTab(),
          _UserCenterTab.posts => _buildPostsTab(),
          _UserCenterTab.follows => follows,
          _UserCenterTab.fans => fans,
          _UserCenterTab.books => _buildBooksTab(),
        },
    ];
    return TabBarView(
      controller: _tabController,
      children: children,
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(_localized(context, zh: '个人主页', en: 'Profile')),
        actions: [
          if (profile != null)
            IconButton(
              tooltip: _localized(context, zh: '刷新', en: 'Refresh'),
              onPressed: _refreshing ? null : _refresh,
              icon: _refreshing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Icon(Icons.refresh_rounded),
            ),
          if (profile?.isSelf ?? false)
            IconButton(
              tooltip: _localized(context, zh: '个人设置', en: 'Profile settings'),
              onPressed: _openSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: profile == null
            ? (_loading
                ? const Center(child: CircularProgressIndicator())
                : _buildError(
                    _error ??
                        _localized(context, zh: '加载失败', en: 'Load failed'),
                    _loadProfile,
                  ))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: NestedScrollView(
                    headerSliverBuilder: (context, innerBoxIsScrolled) => [
                      SliverToBoxAdapter(child: _buildHeader(profile)),
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _UserCenterTabBarDelegate(
                          tabBar: Material(
                            color: scheme.surface,
                            child: TabBar(
                              controller: _tabController,
                              isScrollable: _tabs.length > 4,
                              tabAlignment: _tabs.length > 4
                                  ? TabAlignment.start
                                  : TabAlignment.fill,
                              tabs: [
                                for (final tab in _tabs)
                                  Tab(text: _tabTitle(tab)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    body: _buildTabView(),
                  ),
                ),
              ),
      ),
    );
  }
}


class _UserCenterTabBarDelegate extends SliverPersistentHeaderDelegate {
  const _UserCenterTabBarDelegate({required this.tabBar});

  final Widget tabBar;

  @override
  double get minExtent => 48;

  @override
  double get maxExtent => 48;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox.expand(child: tabBar);
  }

  @override
  bool shouldRebuild(covariant _UserCenterTabBarDelegate oldDelegate) {
    return oldDelegate.tabBar != tabBar;
  }
}
