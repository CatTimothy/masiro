import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/draft_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/build_profiler.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 评论 / 回复编辑弹窗（原生，输出站点接受的 HTML）。
Future<bool> showCommentComposer(
  BuildContext context, {
  required int? chapterId,
  required int? novelId,
  int? postId,
  int? forumId,
  int page = 1,
  bool onlyAuthor = false,
  Comment? replyTo,
}) async {
  final controller = TextEditingController();
  final postedMessage = context.localizations().commentPosted;
  final sent = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => _CommentEditorDialog(
      controller: controller,
      chapterId: chapterId,
      novelId: novelId,
      postId: postId,
      forumId: forumId,
      page: page,
      onlyAuthor: onlyAuthor,
      replyTo: replyTo,
    ),
  );
  controller.dispose();
  if ((sent ?? false) && context.mounted) {
    postedMessage.toast();
  }
  return sent ?? false;
}

class _CommentEditorDialog extends StatefulWidget {
  const _CommentEditorDialog({
    required this.controller,
    required this.chapterId,
    required this.novelId,
    required this.replyTo,
    this.postId,
    this.forumId,
    this.page = 1,
    this.onlyAuthor = false,
  });

  final TextEditingController controller;
  final int? chapterId;
  final int? novelId;
  final Comment? replyTo;
  final int? postId;
  final int? forumId;
  final int page;
  final bool onlyAuthor;

  @override
  State<_CommentEditorDialog> createState() => _CommentEditorDialogState();
}

class _CommentEditorDialogState extends State<_CommentEditorDialog> {
  var _sending = false;
  final _drafts = DraftRepository();
  Timer? _draftTimer;
  var _draftDirty = false;
  var _completed = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onContentChanged);
    // 只在评论弹窗打开期间打印「哪个 widget 在重建」
    if (showDebugTools) {
      debugPrintRebuildDirtyWidgets = true;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onContentChanged);
    _draftTimer?.cancel();
    if (!_completed && _draftDirty) {
      final draft = CommentDraft(
        content: widget.controller.text,
        atUserIds: _atUserIds.toList(),
      );
      unawaited(_saveDraft(draft));
    }
    _inputFocus.dispose();
    super.dispose();
  }

  int? get _replyId => widget.replyTo?.id;

  void _onContentChanged() {
    _draftDirty = true;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 800), () {
      _draftTimer = null;
      unawaited(
        _saveDraft(
          CommentDraft(
            content: widget.controller.text,
            atUserIds: _atUserIds.toList(),
          ),
        ),
      );
    });
  }

  Future<void> _saveDraft(CommentDraft draft) {
    return _drafts.saveCommentDraft(
      chapterId: widget.chapterId,
      novelId: widget.novelId,
      postId: widget.postId,
      replyId: _replyId,
      draft: draft,
    );
  }

  Future<void> _restoreDraft() async {
    final localizations = context.localizations();
    final draft = await _drafts.loadCommentDraft(
      chapterId: widget.chapterId,
      novelId: widget.novelId,
      postId: widget.postId,
      replyId: _replyId,
    );
    if (!mounted) {
      return;
    }
    if (draft == null || draft.isEmpty) {
      localizations.draftNoCache.toast();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.draftRestore),
        content: Text(localizations.draftRestoreConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(localizations.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final content = draft.content;
    widget.controller.value = TextEditingValue(
      text: content,
      selection: TextSelection.collapsed(offset: content.length),
    );
    _atUserIds
      ..clear()
      ..addAll(draft.atUserIds);
    setState(() {});
  }

  /// 输入框焦点：有焦点（正在打字/键盘弹出）时不渲染预览，
  /// 避免 HTML 预览在键盘收起时重排造成 300ms 卡顿。
  final FocusNode _inputFocus = FocusNode();

  /// 诊断：上次记录的键盘高度，用于观察收起键盘时的变化。
  double _lastKeyboardInset = 0;
  var _error = '';
  /// 默认不渲染预览：HtmlWidget 的重排是键盘动画里 300ms 卡顿的来源。
  var _showPreview = false;

  /// 评论里 @ 的 uid（提交时要带 `at`，否则站点 PHP 会 500）。
  final Set<int> _atUserIds = {};

  /// 贴吧表情：站点图床 https://masiro.me/smiley/<n>.png
  /// 编号按站点实际存在的取（37~42、44、45 不存在，会显示成空白）。
  static const List<int> _smileyIndexes = [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10,
    11, 12, 13, 14, 15, 16, 17, 18, 19,
    21, 22, 23, 24, 25, 26, 27, 28, 29, 30,
    31, 32, 33, 34, 35, 36, 43, 46, 47, 48,
    49, 50,
  ];

  /// 新浪表情（外链，抓取到的部分；后续按日志补全）。
  static const List<(String, String)> _sinaEmojis = [
    (
      '草泥马',
      'http://img.t.sinajs.cn/t35/style/images/common/face/ext/normal/7a/shenshou_thumb.gif',
    ),
    (
      '神马',
      'http://img.t.sinajs.cn/t35/style/images/common/face/ext/normal/60/horse2_thumb.gif',
    ),
    (
      '浮云',
      'http://img.t.sinajs.cn/t35/style/images/common/face/ext/normal/bc/fuyun_thumb.gif',
    ),
  ];

  /// emoji 一组用 Unicode 字符（站点按文字保存，显示一致）。
  static const List<String> _unicodeEmojis = [
    '😀', '😄', '😁', '😆', '😅', '😂', '🙂', '😉', '😊', '😍',
    '😘', '😜', '🤪', '🤔', '😐', '😑', '😶', '🙄', '😏', '😣',
    '😥', '😮', '😯', '😪', '😫', '😴', '😌', '😔', '😢', '😭',
    '😤', '😠', '😡', '🤬', '😱', '😨', '😰', '👍', '👎', '👏',
    '🙏', '🤝', '💪', '🎉', '🔥', '💯', '❤️', '💔', '🌹', '☕',
  ];

  String get _selectionText {
    final selection = widget.controller.selection;
    final text = widget.controller.text;
    if (!selection.isValid || selection.isCollapsed) {
      return '';
    }
    return text.substring(selection.start, selection.end);
  }

  void _wrap(String before, String after, {String placeholder = '文字'}) {
    final controller = widget.controller;
    final text = controller.text;
    final selection = controller.selection;
    final selected = _selectionText;
    final inner = selected.isEmpty ? placeholder : selected;
    final inserted = '$before$inner$after';
    if (selection.isValid) {
      final next = text.replaceRange(selection.start, selection.end, inserted);
      controller.value = TextEditingValue(
        text: next,
        selection: TextSelection(
          baseOffset: selection.start + before.length,
          extentOffset: selection.start + before.length + inner.length,
        ),
      );
    } else {
      controller.text = text + inserted;
      controller.selection =
          TextSelection.collapsed(offset: controller.text.length);
    }
    setState(() {});
  }

  void _insert(String value) {
    final controller = widget.controller;
    final selection = controller.selection;
    final offset = selection.isValid ? selection.start : controller.text.length;
    final next = controller.text.replaceRange(
      offset,
      selection.isValid ? selection.end : offset,
      value,
    );
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: offset + value.length),
    );
    setState(() {});
  }

  Future<void> _insertLink() async {
    final urlController = TextEditingController();
    final textController = TextEditingController(text: _selectionText);
    final result = await showDialog<(String, String)?>(
      context: context,
      builder: (context) {
        final localizations = context.localizations();
        return AlertDialog(
          title: Text(localizations.commentLink),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: textController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: localizations.commentLinkText,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: urlController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(hintText: 'https://…'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text(localizations.cancel),
            ),
            FilledButton(
              onPressed: () {
                final url = urlController.text.trim();
                if (url.isEmpty) {
                  return;
                }
                Navigator.of(context).pop((url, textController.text.trim()));
              },
              child: Text(localizations.commentLinkInsert),
            ),
          ],
        );
      },
    );
    urlController.dispose();
    textController.dispose();
    if (result == null) {
      return;
    }
    final (url, label) = result;
    final inner = label.isEmpty ? url : label;
    _wrap('<a href="$url">', '</a>', placeholder: inner);
  }

  /// 插入网络图片（站点「网络图片」那一路，不走 5G 上传）。
  Future<void> _insertImageByUrl() async {
    final urlController = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (context) {
        final localizations = context.localizations();
        return AlertDialog(
          title: Text(localizations.commentImage),
          content: TextField(
            controller: urlController,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              hintText: localizations.commentImageHint,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text(localizations.cancel),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(urlController.text.trim()),
              child: Text(localizations.commentLinkInsert),
            ),
          ],
        );
      },
    );
    urlController.dispose();
    if (url == null || url.isEmpty) {
      return;
    }
    _insert('<img src="$url" alt="[图片]" data-w-e="1" style="max-width:300px;">');
  }

  /// 图片：网络图片（填 URL）或上传（每张 5G）。
  Future<void> _pickImageAction() async {
    final localizations = context.localizations();
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.link_rounded),
              title: Text(localizations.commentImageByUrl),
              onTap: () => Navigator.of(sheetContext).pop('url'),
            ),
            ListTile(
              leading: const Icon(Icons.upload_file_rounded),
              title: Text(localizations.commentImageUpload),
              subtitle: Text(localizations.commentImageUploadHint),
              onTap: () => Navigator.of(sheetContext).pop('upload'),
            ),
          ],
        ),
      ),
    );
    if (action == 'url') {
      await _insertImageByUrl();
    } else if (action == 'upload') {
      await _uploadImage();
    }
  }

  /// 选图并上传到站点图床，成功后插入 `<img>`。
  Future<void> _uploadImage() async {
    final localizations = context.localizations();
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'images',
          extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp'],
        ),
      ],
    );
    if (file == null || !mounted) {
      return;
    }
    setState(() {
      _sending = true;
      _error = '';
    });
    final result = await getIt<MasiroRepository>().uploadCommentImage(
      filePath: file.path,
      chapterId: widget.chapterId,
      novelId: widget.novelId,
      postId: widget.postId,
    );
    if (!mounted) {
      return;
    }
    setState(() => _sending = false);
    final url = result.url;
    if (result.ok && url != null && url.isNotEmpty) {
      _insert('<img src="$url" alt="[图片]" data-w-e="1" style="max-width:300px;">');
      return;
    }
    setState(() {
      _error = result.msg ?? localizations.commentImageUploadFailed;
    });
  }

  /// @ 用户：调站点 `/admin/searchUser`，插入 `<span class="at-u" data-id=…>`。
  Future<void> _insertAtUser() async {
    final localizations = context.localizations();
    final searchController = TextEditingController();
    var results = <({int id, String name, String? avatar})>[];
    var loading = false;
    var searched = false;

    final picked = await showDialog<({int id, String name})>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setState) {
            Future<void> search() async {
              final keyword = searchController.text.trim();
              if (keyword.isEmpty) {
                return;
              }
              setState(() => loading = true);
              final users =
                  await getIt<MasiroRepository>().searchUsers(keyword);
              if (!dialogContext.mounted) {
                return;
              }
              setState(() {
                loading = false;
                searched = true;
                results = users;
              });
            }

            return AlertDialog(
              title: Text(localizations.commentMention),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: searchController,
                      autofocus: true,
                      onSubmitted: (_) => search(),
                      decoration: InputDecoration(
                        hintText: localizations.commentMentionHint,
                        suffixIcon: IconButton(
                          onPressed: search,
                          icon: const Icon(Icons.search_rounded),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (loading)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: AppLoadingIndicator(),
                      )
                    else if (searched && results.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(localizations.commentMentionEmpty),
                      )
                    else
                      SizedBox(
                        height: 240,
                        child: ListView(
                          children: [
                            for (final user in results)
                              ListTile(
                                dense: true,
                                title: Text(user.name),
                                subtitle: Text('uid ${user.id}'),
                                onTap: () => Navigator.of(dialogContext)
                                    .pop((id: user.id, name: user.name)),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(null),
                  child: Text(localizations.cancel),
                ),
              ],
            );
          },
        );
      },
    );
    searchController.dispose();
    if (picked == null) {
      return;
    }
    _atUserIds.add(picked.id);
    _insert(
      '<span class="at-u" data-id="${picked.id}" '
      'style="color:DarkTurquoise;">@${picked.name}</span>&nbsp;',
    );
  }

  void _showEmojiPicker() {
    var tab = 0;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            Widget grid;
            if (tab == 0) {
              grid = Wrap(
                children: [
                  for (final index in _smileyIndexes)
                    _emojiCell(
                      sheetContext,
                      Image.network(
                        'https://masiro.me/smiley/$index.png',
                        width: 28,
                        height: 28,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.emoji_emotions_outlined),
                      ),
                      () => _insert(
                        '<img src="https://masiro.me/smiley/$index.png" '
                        'alt="[表情]" data-w-e="1">',
                      ),
                    ),
                ],
              );
            } else if (tab == 1) {
              grid = Wrap(
                children: [
                  for (final (name, url) in _sinaEmojis)
                    _emojiCell(
                      sheetContext,
                      Image.network(
                        url,
                        width: 28,
                        height: 28,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.emoji_emotions_outlined),
                      ),
                      () => _insert(
                        '<img src="$url" alt="[$name]" data-w-e="1">',
                      ),
                    ),
                ],
              );
            } else {
              grid = Wrap(
                children: [
                  for (final emoji in _unicodeEmojis)
                    _emojiCell(
                      sheetContext,
                      Text(emoji, style: const TextStyle(fontSize: 22)),
                      () => _insert(emoji),
                    ),
                ],
              );
            }
            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      for (final (index, label) in const [
                        (0, '贴吧'),
                        (1, '新浪'),
                        (2, 'emoji'),
                      ])
                        Expanded(
                          child: TextButton(
                            onPressed: () => setSheetState(() => tab = index),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontWeight: tab == index
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                      IconButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                  const Divider(height: 1),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: grid,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _emojiCell(BuildContext context, Widget child, VoidCallback onTap) {
    return InkWell(
      onTap: () {
        onTap();
        Navigator.of(context).pop();
      },
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(child: child),
      ),
    );
  }

  Future<void> _submit() async {
    final localizations = context.localizations();
    final text = widget.controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = localizations.commentEmpty);
      return;
    }
    setState(() {
      _sending = true;
      _error = '';
    });
    final replyTo = widget.replyTo;
    final repository = getIt<MasiroRepository>();
    final result = widget.postId != null
        ? await repository.postPostComment(
            postId: widget.postId!,
            forumId: widget.forumId ?? 0,
            content: text,
            parentId: replyTo?.id ?? 0,
            topId: replyTo == null
                ? 0
                : (replyTo.parentId > 0 ? replyTo.topId : replyTo.id),
            replyUser: replyTo?.userId ?? 0,
            page: widget.page,
            onlyAuthor: widget.onlyAuthor,
            atUserIds: _atUserIds.toList(),
          )
        : await repository.postComment(
            chapterId: widget.chapterId,
            novelId: widget.novelId,
            content: text,
            parentId: replyTo?.id ?? 0,
            topId: replyTo == null
                ? 0
                : (replyTo.parentId > 0 ? replyTo.topId : replyTo.id),
            replyUser: replyTo?.userId ?? 0,
            atUserIds: _atUserIds.toList(),
          );
    if (!mounted) {
      return;
    }
    if (result.ok) {
      _completed = true;
      _draftTimer?.cancel();
      await _drafts.clearCommentDraft(
        chapterId: widget.chapterId,
        novelId: widget.novelId,
        postId: widget.postId,
        replyId: _replyId,
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _sending = false;
      final msg = result.msg;
      _error = (msg == null || msg.isEmpty || msg.contains('Exception'))
          ? localizations.commentFailed
          : msg;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sw = Stopwatch()..start();
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    if ((inset - _lastKeyboardInset).abs() > 1) {
      getIt<Logger>().i(
        'comment-keyboard: inset=${inset.toStringAsFixed(1)} '
        'prev=${_lastKeyboardInset.toStringAsFixed(1)}',
      );
      _lastKeyboardInset = inset;
    }
    final localizations = context.localizations();
    final replyTo = widget.replyTo;
    final started = sw.elapsedMilliseconds;
    final dialog = AlertDialog(
      title: Text(
        replyTo == null ? localizations.comment : localizations.reply,
      ),
      // 弹窗内容屏蔽键盘 insets：弹窗本身仍会避让键盘，
      // 但内容不会随每一帧 insets 重新布局（收起键盘那一下的卡顿）。
      content: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (replyTo != null) ...[
                Text(
                  '@${replyTo.name}：',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    replyTo.content.replaceAll(RegExp(r'<[^>]+>'), ''),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              TimedBuild(
                name: 'dialog.toolbar',
                builder: (context) => Wrap(
                spacing: 4,
                children: [
                  IconButton(
                    tooltip: localizations.commentBold,
                    onPressed: () => _wrap('<strong>', '</strong>'),
                    icon: const Icon(Icons.format_bold_rounded),
                  ),
                  IconButton(
                    tooltip: localizations.commentStrike,
                    onPressed: () => _wrap('<s>', '</s>'),
                    icon: const Icon(Icons.format_strikethrough_rounded),
                  ),
                  IconButton(
                    tooltip: localizations.commentQuote,
                    onPressed: () => _wrap('<blockquote>', '</blockquote>'),
                    icon: const Icon(Icons.format_quote_rounded),
                  ),
                  IconButton(
                    tooltip: localizations.commentLink,
                    onPressed: _insertLink,
                    icon: const Icon(Icons.link_rounded),
                  ),
                  IconButton(
                    tooltip: localizations.commentEmoji,
                    onPressed: _showEmojiPicker,
                    icon: const Icon(Icons.emoji_emotions_outlined),
                  ),
                  IconButton(
                    tooltip: localizations.commentImage,
                    onPressed: _pickImageAction,
                    icon: const Icon(Icons.image_outlined),
                  ),
                  IconButton(
                    tooltip: localizations.commentMention,
                    onPressed: _insertAtUser,
                    icon: const Icon(Icons.alternate_email_rounded),
                  ),
                  IconButton(
                    tooltip: localizations.commentPreview,
                    onPressed: () =>
                        setState(() {
                          _showPreview = !_showPreview;
                          if (_showPreview) {
                            _inputFocus.unfocus();
                          }
                        }),
                    icon: Icon(
                      _showPreview
                          ? Icons.edit_note_rounded
                          : Icons.visibility_outlined,
                    ),
                  ),
                ],
                ),
              ),
              TimedBuild(
                name: 'dialog.input',
                builder: (context) => TextField(
                controller: widget.controller,
                focusNode: _inputFocus,
                autofocus: true,
                minLines: 6,
                maxLines: 12,
                maxLength: 2000,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: localizations.commentInputHint,
                  border: const OutlineInputBorder(),
                  errorText: _error.isEmpty ? null : _error,
                ),
                ),
              ),
              // 键盘弹出时先不渲染预览：HTML 预览在键盘动画里会反复重排，
              // 安卓上表现为收起键盘时卡一下。
              // 键盘/输入框聚焦期间不渲染预览：HTML 预览重排是那 300ms 卡顿的来源；
              // 失焦（收起键盘并点别处）后再显示预览。
              if (_showPreview && !_inputFocus.hasFocus)
                TimedBuild(
                  name: 'dialog.preview',
                  builder: (context) => MediaQuery.removeViewInsets(
                  context: context,
                  removeBottom: true,
                  child: RepaintBoundary(
                    child: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: HtmlWidget(
                        widget.controller.text.isEmpty
                            ? '<p></p>'
                            : widget.controller.text.replaceAll('\n', '<br>'),
                      ),
                    ),
                  ),
                ),
                ),
            ],
          ),
        ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : _restoreDraft,
          child: Text(localizations.draftRestore),
        ),
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: Text(localizations.cancel),
        ),
        FilledButton(
          onPressed: _sending ? null : _submit,
          child: _sending
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: AppLoadingIndicator(strokeWidth: 2),
                )
              : Text(localizations.send),
        ),
      ],
    );
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().i(
        'comment-build: setup=${started}ms total=${sw.elapsedMilliseconds}ms '
        'inset=${inset.toStringAsFixed(1)}',
      );
    }
    return dialog;
  }
}
