import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/comment_probe.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/desktop_save.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/haptic.dart';
import 'package:masiro/misc/log.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/profile_probe.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/webview_cookies.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Shows the application logs so users can copy, share or export them.
///
/// Two tabs: the current run (kept in memory, survives a crash) and the
/// per-day history stored on disk.
/// 与 Android 侧沟通「保存到下载目录」的通道。
const _filesChannel = MethodChannel('com.qingnovel.masiro/files');

/// 调试抓包中心的一项目标页面。
typedef _CaptureTask = ({String section, String title, String url});

class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen>
    with SingleTickerProviderStateMixin {
  late final LogStore _logStore;
  late final TabController _tabController;

  List<LogDay> _days = const [];
  final Set<String> _selectedIds = <String>{};
  DateTime? _previewDate;

  /// 每秒轮询一次，让日志随应用运行实时出现。
  Timer? _refreshTimer;
  int _lastSessionCount = 0;
  int _previewSize = 0;

  @override
  void initState() {
    super.initState();
    _logStore = getIt<LogStore>();
    _tabController = TabController(
      length: 2,
      vsync: this,
      animationDuration: tabAnimationDuration(context),
    )
      ..addListener(_onTabChanged);
    _lastSessionCount = _logStore.sessionLineCount;
    _reload();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _autoRefresh(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  /// 内容有变化时才重建：避免每秒整段重排大文本。
  void _autoRefresh() {
    if (!mounted || _selectedIds.isNotEmpty) {
      return;
    }
    if (_tabController.index == 0) {
      final count = _logStore.sessionLineCount;
      if (count != _lastSessionCount) {
        setState(() => _lastSessionCount = count);
      }
      return;
    }
    final previewDate = _previewDate;
    if (previewDate != null) {
      final size = _logStore.daySizeInBytes(previewDate);
      if (size != _previewSize) {
        setState(() => _previewSize = size);
      }
      return;
    }
    final days = _logStore.days();
    final changed = days.length != _days.length ||
        (days.isNotEmpty &&
            _days.isNotEmpty &&
            days.first.sizeInBytes != _days.first.sizeInBytes);
    if (changed) {
      setState(() => _days = days);
    }
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) {
      return;
    }
    setState(() {
      _previewDate = null;
      _selectedIds.clear();
    });
  }

  void _reload() {
    setState(() {
      _days = _logStore.days();
    });
  }

  /// Text the toolbar actions operate on, or an empty string.
  String get _currentText {
    if (_tabController.index == 0) {
      return _logStore.sessionLog;
    }
    final previewDate = _previewDate;
    return previewDate == null ? '' : _logStore.readDay(previewDate);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final isSelecting = _selectedIds.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _onBackPressed,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(
          isSelecting
              ? localizations.logsSelectedCount(_selectedIds.length)
              : localizations.logs,
        ),
        actions: _buildActions(context),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: localizations.logsCurrentRun),
            Tab(text: localizations.logsHistory),
          ],
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildSessionTab(context),
            _buildHistoryTab(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildActions(BuildContext context) {
    final localizations = context.localizations();
    if (_selectedIds.isNotEmpty) {
      return [
        IconButton(
          tooltip: localizations.selectAllLogs,
          onPressed: _selectedIds.length == _days.length ? null : _selectAll,
          icon: const Icon(Icons.select_all_rounded),
        ),
        IconButton(
          tooltip: localizations.deleteLogs,
          onPressed: _deleteSelected,
          icon: const Icon(Icons.delete_outline_rounded),
        ),
        IconButton(
          tooltip: localizations.cancel,
          onPressed: _clearSelection,
          icon: const Icon(Icons.close_rounded),
        ),
      ];
    }

    // 避免每次 build 都把整段日志拼成字符串
    final hasText = _tabController.index == 0
        ? _logStore.sessionLineCount > 0
        : _currentText.isNotEmpty;
    return [
      if (hasText) ...[
        IconButton(
          tooltip: localizations.copyLogs,
          onPressed: _copy,
          icon: const Icon(Icons.copy_rounded),
        ),
        IconButton(
          tooltip: localizations.shareLogs,
          onPressed: _share,
          icon: const Icon(Icons.ios_share_rounded),
        ),
        IconButton(
          tooltip: localizations.exportLogs,
          onPressed: _export,
          icon: const Icon(Icons.save_alt_rounded),
        ),
      ],
      PopupMenuButton<String>(
        onSelected: (value) {
          if (value == 'clearAll') {
            _confirmClearAll();
          } else if (showDebugTools && value == 'dumpFilter') {
            _dump('filter');
          } else if (showDebugTools && value == 'dumpRecent') {
            _dump('recent');
          } else if (showDebugTools && value == 'dumpHome') {
            _dump('home');
          } else if (showDebugTools && value == 'dumpProbe') {
            _dump('probe');
          } else if (showDebugTools && value == 'dumpCollectForm') {
            _dump('collectForm');
          } else if (showDebugTools && value == 'dumpAnnouncement') {
            _dump('announcement');
          } else if (showDebugTools && value == 'dumpForumList') {
            _dump('forumList');
          } else if (showDebugTools && value == 'dumpForumDetail') {
            _dump('forumDetail');
          } else if (showDebugTools && value == 'dumpForumPost') {
            _dump('forumPost');
          } else if (showDebugTools && value == 'probeForumCollection') {
            _probeForumCollection();
          } else if (showDebugTools && value == 'probeForumNewPost') {
            _probeForumNewPost();
          } else if (showDebugTools && value == 'probePaidChapter') {
            _probePaidChapter();
          } else if (showDebugTools && value == 'probePostMenu') {
            _probePostMenu();
          } else if (showDebugTools && value == 'probeCommentEditor') {
            _probeCommentEditor();
          } else if (showDebugTools && value == 'probeProfile') {
            _probeProfile();
          } else if (showDebugTools && value == 'probeProfileSettings') {
            _probeProfileSettings();
          } else if (showDebugTools && value == 'probeUserCenterById') {
            _probeUserCenterById();
          } else if (showDebugTools && value == 'probeNoticeCenter') {
            _probeNoticeCenter();
          } else if (showDebugTools && value == 'probeCaptureHub') {
            _probeCaptureHub();
          } else if (showDebugTools && value == 'dumpSiteFeatures') {
            _dump('siteFeatures');
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'clearAll',
            child: Text(localizations.clearAllLogs),
          ),
          if (showDebugTools) ...[
            PopupMenuItem(
              value: 'dumpFilter',
              child: Text(localizations.dumpFilterForm),
            ),
            PopupMenuItem(
              value: 'dumpRecent',
              child: Text(localizations.dumpRecentUpdates),
            ),
            PopupMenuItem(
              value: 'dumpHome',
              child: Text(localizations.dumpHomeSections),
            ),
            PopupMenuItem(
              value: 'dumpProbe',
              child: Text(localizations.dumpProbe),
            ),
            PopupMenuItem(
              value: 'dumpCollectForm',
              child: Text(localizations.dumpCollectForm),
            ),
            const PopupMenuItem(
              value: 'dumpAnnouncement',
              child: Text('抓取公告页面（调试）'),
            ),
            const PopupMenuItem(
              value: 'dumpForumList',
              child: Text('抓取论坛列表（调试）'),
            ),
            const PopupMenuItem(
              value: 'dumpForumDetail',
              child: Text('抓取论坛详情（调试）'),
            ),
            const PopupMenuItem(
              value: 'dumpForumPost',
              child: Text('抓取帖子详情（调试）'),
            ),
            const PopupMenuItem(
              value: 'probePostMenu',
              child: Text('抓取帖子点赞菜单（调试）'),
            ),
            const PopupMenuItem(
              value: 'probePaidChapter',
              child: Text('抓取付费章节（调试）'),
            ),
            const PopupMenuItem(
              value: 'probeForumCollection',
              child: Text('抓取论坛收藏（调试）'),
            ),
            const PopupMenuItem(
              value: 'probeForumNewPost',
              child: Text('抓取论坛发帖（调试）'),
            ),
            PopupMenuItem(
              value: 'probeCommentEditor',
              child: Text(localizations.probeCommentEditor),
            ),
            const PopupMenuItem(
              value: 'probeProfile',
              child: Text('抓取个人主页（调试）'),
            ),
            const PopupMenuItem(
              value: 'probeProfileSettings',
              child: Text('抓取个人设置（调试）'),
            ),
            const PopupMenuItem(
              value: 'probeUserCenterById',
              child: Text('抓取指定用户主页（调试）'),
            ),
            const PopupMenuItem(
              value: 'probeNoticeCenter',
              child: Text('抓取消息中心（调试）'),
            ),
            const PopupMenuItem(
              value: 'probeCaptureHub',
              child: Text('抓取个人中心/设置/申请（调试）'),
            ),
            const PopupMenuItem(
              value: 'dumpSiteFeatures',
              child: Text('抓取排行榜/扭蛋页面（调试）'),
            ),
          ],
        ],
      ),
    ];
  }

  Widget _buildSessionTab(BuildContext context) {
    final localizations = context.localizations();
    final text = _logStore.sessionLog;
    if (text.isEmpty) {
      return Center(child: Text(localizations.noLogs));
    }
    return _LogContent(text: text);
  }

  Widget _buildHistoryTab(BuildContext context) {
    final localizations = context.localizations();

    final previewDate = _previewDate;
    if (previewDate != null) {
      final text = _logStore.readDay(previewDate);
      if (text.isEmpty) {
        return Center(child: Text(localizations.noLogs));
      }
      return _LogContent(text: text);
    }

    if (_days.isEmpty) {
      return Center(child: Text(localizations.noHistoryLogs));
    }

    return ListView.builder(
      itemCount: _days.length,
      itemBuilder: (context, index) {
        final day = _days[index];
        final isSelecting = _selectedIds.isNotEmpty;
        final isSelected = _selectedIds.contains(day.id);
        return ListTile(
          leading: isSelecting
              ? Checkbox(
                  value: isSelected,
                  onChanged: (value) => _toggleSelection(day.id),
                )
              : const Icon(Icons.description_outlined),
          title: Text(day.id),
          subtitle: Text(_formatSize(day.sizeInBytes)),
          selected: isSelected,
          onTap: () {
            if (isSelecting) {
              _toggleSelection(day.id);
            } else {
              setState(() {
                _previewDate = day.date;
                _previewSize = day.sizeInBytes;
              });
            }
          },
          onLongPress: () {
            triggerLongPressHaptic();
            _toggleSelection(day.id);
          },
        );
      },
    );
  }

  void _onBackPressed() {
    if (_previewDate != null) {
      setState(() => _previewDate = null);
      return;
    }
    context.pop();
  }

  void _toggleSelection(String id) {
    setState(() {
      if (!_selectedIds.remove(id)) {
        _selectedIds.add(id);
      }
    });
  }

  void _selectAll() {
    setState(() {
      _selectedIds
        ..clear()
        ..addAll(_days.map((day) => day.id));
    });
  }

  void _clearSelection() {
    setState(_selectedIds.clear);
  }

  Future<void> _copy() async {
    final text = _currentText;
    if (text.isEmpty) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    context.localizations().copied.toast();
  }

  Future<void> _share() async {
    final text = _currentText;
    if (text.isEmpty) {
      return;
    }
    // 鸿蒙走 EntryAbility 的系统分享面板。
    // 日志动辄几百 KB，超过 systemShare.SharedData 的 IPC 约 200KB 上限，
    // 不能把整段文本塞进 shareText；改成把日志写到缓存文件后分享文件 URI。
    if (isOhos) {
      try {
        final dir = await getTemporaryDirectory();
        final file = File(p.join(dir.path, 'masiro-log-share.log'));
        await file.writeAsString(text);
        final shared = await _filesChannel.invokeMethod<bool>(
          'shareFile',
          {'path': file.path},
        );
        if (shared ?? false) {
          return;
        }
      } catch (_) {
        // 分享不可用时退回保存。
      }
      await _export();
      return;
    }
    try {
      // 安卓的 Intent 有 ~1MB 事务上限，日志一大就分享失败（表现为“点了没反应”）。
      // 超过 80KB 改成分享文件。
      if (text.length > 80000) {
        final dir = await getTemporaryDirectory();
        final file = File(p.join(dir.path, 'masiro-log-share.log'));
        await file.writeAsString(text);
        await SharePlus.instance.share(
          ShareParams(files: [XFile(file.path, mimeType: 'text/plain')]),
        );
        return;
      }
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (_) {
      // 桌面等没有分享面板的平台退回剪贴板，保证功能可用。
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) {
        return;
      }
      context.localizations().copied.toast();
    }
  }

  Future<void> _export() async {
    final localizations = context.localizations();
    final text = _currentText;
    if (text.isEmpty) {
      return;
    }
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-')
        .substring(0, 19);
    final name = 'masiro-logs-$stamp.log';

    // 桌面端：系统另存为对话框。
    if (isDesktop) {
      try {
        final path = await saveBytesWithPicker(
          suggestedName: name,
          bytes: Uint8List.fromList(utf8.encode(text)),
          mimeType: 'text/plain',
          extension: 'log',
        );
        if (!mounted) {
          return;
        }
        if (path == null) {
          return;
        }
        localizations.logSaved.toast();
        return;
      } catch (_) {
        // 保存失败时继续走分享兜底。
      }
    }

    // Android：SAF 选择器；鸿蒙：原生 EntryAbility 里的 DocumentViewPicker；
    // iOS：AppDelegate 里的 UIDocumentPickerViewController 导出到「文件」。
    if (Platform.isAndroid || isOhos || Platform.isIOS) {
      try {
        final savedPath = await _filesChannel.invokeMethod<String>(
          'saveWithPicker',
          {
            'name': name,
            'bytes': Uint8List.fromList(utf8.encode(text)),
          },
        );
        if (!mounted) {
          return;
        }
        if (savedPath == null) {
          // 用户在选择器里取消了，不提示。
          return;
        }
        localizations.logSaved.toast();
        return;
      } catch (_) {
        // 选择器不可用时回落到系统分享。
      }
    }

    try {
      final directory = await getTemporaryDirectory();
      final file = File(p.join(directory.path, name));
      await file.writeAsString(text);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/plain')],
          subject: localizations.logFileSubject,
        ),
      );
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) {
        return;
      }
      localizations.copied.toast();
    }
  }

  Future<void> _deleteSelected() async {
    final localizations = context.localizations();
    final count = _selectedIds.length;
    final confirmed = await _confirm(
      title: localizations.deleteLogs,
      message: localizations.deleteLogsConfirm(count),
    );
    if (confirmed != true) {
      return;
    }
    final dates = _days
        .where((day) => _selectedIds.contains(day.id))
        .map((day) => day.date)
        .toList();
    await _logStore.deleteDays(dates);
    if (!mounted) {
      return;
    }
    setState(_selectedIds.clear);
    _reload();
    localizations.logsDeleted.toast();
  }

  /// 抓取论坛发帖页：打开论坛网页，用户点站点「发帖」后记录表单与提交请求。
  /// 仅 debug 包可用。
  Future<void> _probeForumNewPost() async {
    if (!showDebugTools) {
      return;
    }
    final controller = TextEditingController();
    final input = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final localizations = dialogContext.localizations();
        return AlertDialog(
          title: const Text('抓取论坛发帖（调试）'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: '论坛 ID',
              hintText: '例如 38',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(localizations.cancel),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: Text(localizations.confirm),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (!mounted || input == null || input.isEmpty) {
      return;
    }
    final forumId = int.tryParse(input);
    if (forumId == null || forumId <= 0) {
      '论坛 ID 无效'.toast();
      return;
    }
    await _syncProbeAccountCookies();
    if (!mounted) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {
        'url': 'https://masiro.me/admin/forum?forum_id=$forumId',
        'title': '抓取论坛发帖（调试）',
        'script': profileProbeScript,
        'channel': 'MasiroDiag',
      },
    );
  }

  /// 抓取论坛收藏页面：打开 /admin/postCollection，用户点「论坛/帖子」
  /// 后，页面 HTML、切换请求与响应会写进日志。
  Future<void> _probeForumCollection() async {
    if (!showDebugTools) {
      return;
    }
    await _syncProbeAccountCookies();
    if (!mounted) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {
        'url': 'https://masiro.me/admin/postCollection',
        'title': '抓取论坛收藏（调试）',
        'script': profileProbeScript,
        'channel': 'MasiroDiag',
      },
    );
  }

  /// 抓取付费章节：输入章节 ID 或完整章节 URL，打开原网页并记录
  /// 页面 HTML、书名/章节链接、请求和响应。仅 debug 包可用。
  Future<void> _probePaidChapter() async {
    if (!showDebugTools) {
      return;
    }
    final controller = TextEditingController();
    final input = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final localizations = dialogContext.localizations();
        return AlertDialog(
          title: const Text('抓取付费章节（调试）'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '章节 ID 或链接',
              hintText: '例如 22611 或 https://masiro.me/admin/novelReading?cid=22611',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(localizations.cancel),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (!mounted || input == null || input.isEmpty) {
      return;
    }
    final chapterId = int.tryParse(input) ??
        chapterIdFromUrl(absoluteMasiroUrl(input)) ??
        chapterIdFromUrl(input);
    if (chapterId == null || chapterId <= 0) {
      return;
    }
    await _syncProbeAccountCookies();
    if (!mounted) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {
        'url': 'https://masiro.me/admin/novelReading?cid=$chapterId',
        'title': '抓取付费章节（调试）',
        'script': profileProbeScript,
        'channel': 'MasiroDiag',
      },
    );
  }

  /// 抓取帖子右上角点赞菜单：页面 HTML、点赞/评分/打赏/收藏的
  /// fetch/XHR 请求与响应都会写进日志；点赞菜单需要用户手动点开。
  Future<void> _probePostMenu() async {
    if (!showDebugTools) {
      return;
    }
    final controller = TextEditingController();
    final idText = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final localizations = dialogContext.localizations();
        return AlertDialog(
          title: const Text('抓取帖子点赞菜单（调试）'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '帖子 ID',
              hintText: '例如 31582',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(localizations.cancel),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (!mounted || idText == null || idText.isEmpty) {
      return;
    }
    final postId = int.tryParse(idText);
    if (postId == null || postId <= 0) {
      return;
    }
    await _syncProbeAccountCookies();
    if (!mounted) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {
        'url': 'https://masiro.me/admin/post?post_id=$postId&page=1',
        'title': '抓取帖子点赞菜单（调试）',
        'script': profileProbeScript,
        'channel': 'MasiroDiag',
      },
    );
  }

  /// 调试入口：把站点原始数据写进日志。
  /// 打开站点原生的评论框，抓表情 / @ / 图片上传的请求与图片地址。
  Future<void> _probeCommentEditor() async {
    if (!showDebugTools) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {
        'url': 'https://masiro.me/admin/novelView?novel_id=70',
        'title': context.localizations().probeCommentEditor,
        'script': commentProbeScript,
        'channel': 'MasiroDiag',
      },
    );
  }

  /// 个人中心、阅读设置、我的申请等的抓包中心。
  ///
  /// 每次从菜单选一项打开对应站点页面；返回后自动回到菜单，方便逐页抓取。
  Future<void> _probeCaptureHub() async {
    if (!showDebugTools) {
      return;
    }
    const tasks = <_CaptureTask>[
      (
        section: '阅读设置',
        title: '阅读设置',
        url: 'https://masiro.me/admin/readingConfig/1/edit',
      ),
      (
        section: '个人中心',
        title: '我的物品',
        url: 'https://masiro.me/admin/myItemBox',
      ),
      (
        section: '个人中心',
        title: '我的样式',
        url: 'https://masiro.me/admin/myStyle',
      ),
      (
        section: '个人中心',
        title: '道具拍卖',
        url: 'https://masiro.me/admin/shop',
      ),
      (
        section: '个人中心',
        title: '样式拍卖',
        url: 'https://masiro.me/admin/styleShop',
      ),
      (
        section: '个人中心',
        title: '道具拍卖-新增',
        url: 'https://masiro.me/admin/shop/create',
      ),
      (
        section: '个人中心',
        title: '样式拍卖-新增',
        url: 'https://masiro.me/admin/styleShop/create',
      ),
      (
        section: '个人中心',
        title: '样式商城',
        url: 'https://masiro.me/admin/styleShopIndex',
      ),
      (
        section: '我的申请',
        title: '权限申请',
        url: 'https://masiro.me/admin/authApply',
      ),
      (
        section: '我的申请',
        title: '权限申请-新增（若存在）',
        url: 'https://masiro.me/admin/authApply/create',
      ),
      (
        section: '我的申请',
        title: '小说申请',
        url: 'https://masiro.me/admin/novelApply',
      ),
      (
        section: '我的申请',
        title: '小说申请-新增',
        url: 'https://masiro.me/admin/novelApply/create',
      ),
      (
        section: '我的申请',
        title: '论坛申请',
        url: 'https://masiro.me/admin/forumApply',
      ),
      (
        section: '我的申请',
        title: '论坛申请-新增（若存在）',
        url: 'https://masiro.me/admin/forumApply/create',
      ),
      (
        section: '我的申请',
        title: '解封申请',
        url: 'https://masiro.me/admin/unsealApply',
      ),
      (
        section: '我的申请',
        title: '解封申请-新增',
        url: 'https://masiro.me/admin/unsealApply/create',
      ),
      (
        section: '我的申请',
        title: '我的举报',
        url: 'https://masiro.me/admin/tipOff',
      ),
      (
        section: '站点功能',
        title: '小说排行',
        url: 'https://masiro.me/admin/novelRank',
      ),
      (
        section: '站点功能',
        title: '论坛排行',
        url: 'https://masiro.me/admin/forumRank',
      ),
      (
        section: '站点功能',
        title: '翻译排行',
        url: 'https://masiro.me/admin/translatorRank',
      ),
      (
        section: '站点功能',
        title: '作者排行',
        url: 'https://masiro.me/admin/authorRank',
      ),
      (
        section: '站点功能',
        title: '爱抖露榜',
        url: 'https://masiro.me/admin/aidoruRank',
      ),
      (
        section: '站点功能',
        title: '土豪榜',
        url: 'https://masiro.me/admin/tuhaoRank',
      ),
      (
        section: '站点功能',
        title: '负豪榜',
        url: 'https://masiro.me/admin/fuhaoRank',
      ),
      (
        section: '站点功能',
        title: '战斗榜',
        url: 'https://masiro.me/admin/guguRank',
      ),
      (
        section: '站点功能',
        title: '蛋池',
        url: 'https://masiro.me/admin/gachiyaIndex',
      ),
      (
        section: '站点功能',
        title: '扭蛋记录',
        url: 'https://masiro.me/admin/gachiyaRecords',
      ),
      (
        section: '站点功能',
        title: '祈愿池',
        url: 'https://masiro.me/admin/wishingPondIndex',
      ),
      (
        section: '站点功能',
        title: '祈愿记录',
        url: 'https://masiro.me/admin/wishingPondRecords',
      ),
      (
        section: '站点功能',
        title: '道具商城',
        url: 'https://masiro.me/admin/itemShopIndex',
      ),
      (
        section: '站点功能',
        title: '样式商城',
        url: 'https://masiro.me/admin/styleShopIndex',
      ),
    ];
    while (true) {
      if (!mounted) {
        return;
      }
      final task = await showModalBottomSheet<_CaptureTask>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) {
          final localizations = sheetContext.localizations();
          final children = <Widget>[];
          String? currentSection;
          for (final item in tasks) {
            if (item.section != currentSection) {
              currentSection = item.section;
              children.add(
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text(
                    item.section,
                    style: Theme.of(sheetContext).textTheme.titleSmall,
                  ),
                ),
              );
            }
            children.add(
              ListTile(
                dense: true,
                title: Text(item.title),
                subtitle: Text(item.url),
                onTap: () => Navigator.of(sheetContext).pop(item),
              ),
            );
          }
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.78,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '抓包中心（调试）',
                            style: Theme.of(sheetContext).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(
                      '只需逐页打开，不用点页面里的按钮；返回会自动回到本菜单。'
                      '新增表单、样式商城也已直接列出。',
                      style: Theme.of(sheetContext).textTheme.bodySmall,
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(children: children),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        child: Text(localizations.close),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
      if (task == null || !mounted) {
        return;
      }
      await _openCapturePage(task.url, task.title);
    }
  }

  Future<void> _openCapturePage(String url, String title) async {
    await _syncProbeAccountCookies();
    if (!mounted) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {
        'url': url,
        'title': '抓取$title（调试）',
        'script': pageCaptureProbeScript,
        'channel': 'MasiroDiag',
      },
    );
  }

  /// 调试抓取前把当前账号的 Cookie 同步到 WebView，避免抓到的其实是
  /// 未登录页面或上一个账号的页面。
  Future<void> _syncProbeAccountCookies() async {
    try {
      final cookies = await getCookies();
      if (cookies.isEmpty) {
        return;
      }
      await setWebViewCookies(
        cookies,
        origin: MasiroUrl.baseUrlWithoutSlash,
      );
    } catch (_) {
      // 同步失败不阻断抓取；WebView 里原有的 Cookie 仍可能可用。
    }
  }

  /// 抓取个人主页：页面 HTML、链接/表单、fetch/XHR 都会写进日志。
  Future<void> _probeProfile() async {
    if (!showDebugTools) {
      return;
    }
    await _syncProbeAccountCookies();
    if (!mounted) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {
        'url': 'https://masiro.me/admin/userCenterShow',
        'title': '抓取个人主页（调试）',
        'script': profileProbeScript,
        'channel': 'MasiroDiag',
      },
    );
  }

  /// 抓取个人设置：先打开站点首页，让用户从右上角菜单进入设置页；
  /// 脚本会在页面加载和点击「抓取当前页」时导出 DOM/请求。
  Future<void> _probeProfileSettings() async {
    if (!showDebugTools) {
      return;
    }
    await _syncProbeAccountCookies();
    if (!mounted) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {
        'url': 'https://masiro.me/admin',
        'title': '抓取个人设置（调试）',
        'script': profileProbeScript,
        'channel': 'MasiroDiag',
      },
    );
  }

  /// 抓取他人个人主页（关注/打钱/徽章等页面结构）。
  Future<void> _probeUserCenterById() async {
    if (!showDebugTools) {
      return;
    }
    final controller = TextEditingController();
    final idText = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final localizations = dialogContext.localizations();
        return AlertDialog(
          title: const Text('抓取指定用户主页（调试）'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '用户 ID',
              hintText: '例如 52331',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(localizations.cancel),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (!mounted || idText == null || idText.isEmpty) {
      return;
    }
    final userId = int.tryParse(idText);
    if (userId == null || userId <= 0) {
      return;
    }
    await _syncProbeAccountCookies();
    if (!mounted) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {
        'url': 'https://masiro.me/admin/userCenterShow?user_id=$userId',
        'title': '抓取用户 $userId 的主页（调试）',
        'script': profileProbeScript,
        'channel': 'MasiroDiag',
      },
    );
  }

  /// 抓取消息中心：三个 Tab、分页请求、消息点击目标都会写进日志。
  Future<void> _probeNoticeCenter() async {
    if (!showDebugTools) {
      return;
    }
    await _syncProbeAccountCookies();
    if (!mounted) {
      return;
    }
    await context.push(
      RoutePath.webView,
      extra: {
        'url': 'https://masiro.me/admin/noticeCenter?is_sys=2',
        'title': '抓取消息中心（调试）',
        'script': profileProbeScript,
        'channel': 'MasiroDiag',
      },
    );
  }

  Future<void> _dump(String kind) async {
    if (!showDebugTools) {
      return;
    }
    final localizations = context.localizations();
    final repository = getIt<MasiroRepository>();
    try {
      final count = switch (kind) {
        'filter' => await repository.dumpFilterForm(),
        'home' => await repository.dumpHomeSections(),
        'probe' => await repository.dumpProbe(),
        'collectForm' => await repository.dumpCollectForm(),
        'announcement' => await repository.dumpAnnouncementPages(),
        'forumList' => await repository.dumpForumList(),
        'forumDetail' => await repository.dumpForumDetail(),
        'forumPost' => await repository.dumpForumPost(),
        'siteFeatures' => await repository.dumpSiteFeatures(),
        _ => await repository.dumpRecentUpdates(),
      };
      if (!mounted) {
        return;
      }
      localizations.dumpFilterFormDone(count).toast();
    } catch (e) {
      if (!mounted) {
        return;
      }
      toFailure(e).localizedMessage(localizations).toast();
    }
  }

  Future<void> _confirmClearAll() async {
    final localizations = context.localizations();
    final confirmed = await _confirm(
      title: localizations.clearAllLogs,
      message: localizations.clearAllLogsConfirm,
    );
    if (confirmed != true) {
      return;
    }
    await _logStore.clearAll();
    if (!mounted) {
      return;
    }
    setState(() {
      _previewDate = null;
      _selectedIds.clear();
    });
    _reload();
    localizations.logsCleared.toast();
  }

  Future<bool?> _confirm({required String title, required String message}) {
    return showDialog<bool>(
      context: context,
      builder: (context) {
        final localizations = context.localizations();
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(localizations.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(localizations.confirm),
            ),
          ],
        );
      },
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }
    final kb = bytes / 1024;
    if (kb < 1024) {
      return '${kb.toStringAsFixed(1)} KB';
    }
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }
}

class _LogContent extends StatelessWidget {
  final String text;

  const _LogContent({required this.text});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: SelectableText(
        text,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
      ),
    );
  }
}
