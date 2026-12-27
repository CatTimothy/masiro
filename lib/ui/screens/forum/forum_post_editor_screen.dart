import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/draft_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 原生论坛发帖 / 编辑帖子页。
///
/// 发帖使用站点 /admin/post；编辑使用 /admin/postEdit 和 /admin/postTitleEdit。
class ForumPostEditorScreen extends StatefulWidget {
  const ForumPostEditorScreen({
    super.key,
    required this.forumId,
    required this.csrfToken,
    this.postId,
    this.initialTitle = '',
    this.initialContent = '',
  });

  final int forumId;
  final String csrfToken;
  final int? postId;
  final String initialTitle;
  final String initialContent;

  @override
  State<ForumPostEditorScreen> createState() => _ForumPostEditorScreenState();
}

class _ForumPostEditorScreenState extends State<ForumPostEditorScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  final _hbController = TextEditingController();
  final _splitController = TextEditingController();
  final _rateController = TextEditingController();
  final _costController = TextEditingController();

  int _type = 1;
  bool _preview = false;
  final FocusNode _inputFocus = FocusNode();
  final _drafts = DraftRepository();
  Timer? _draftTimer;
  var _draftDirty = false;
  var _completed = false;
  bool _sending = false;
  String _error = '';

  bool get _isEdit => widget.postId != null;

  /// 发帖正文里 @ 的 uid，提交时随 `at` 一并发送。
  final Set<int> _atUserIds = {};

  static const List<int> _smileyIndexes = [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10,
    11, 12, 13, 14, 15, 16, 17, 18, 19,
    21, 22, 23, 24, 25, 26, 27, 28, 29, 30,
    31, 32, 33, 34, 35, 36, 43, 46, 47, 48,
    49, 50,
  ];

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

  static const List<String> _unicodeEmojis = [
    '😀', '😄', '😁', '😆', '😅', '😂', '🙂', '😉', '😊', '😍',
    '😘', '😜', '🤪', '🤔', '😐', '😑', '😶', '🙄', '😏', '😣',
    '😥', '😮', '😯', '😪', '😫', '😴', '😌', '😔', '😢', '😭',
    '😤', '😠', '😡', '🤬', '😱', '😨', '😰', '👍', '👎', '👏',
    '🙏', '🤝', '💪', '🎉', '🔥', '💯', '❤️', '💔', '🌹', '☕',
  ];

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
          builder: (dialogContext, setDialogState) {
            Future<void> search() async {
              final keyword = searchController.text.trim();
              if (keyword.isEmpty) {
                return;
              }
              setDialogState(() => loading = true);
              final users = await getIt<MasiroRepository>().searchUsers(keyword);
              if (!dialogContext.mounted) {
                return;
              }
              setDialogState(() {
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
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (sheetContext, setSheetState) {
              final Widget grid;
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
                              onPressed: () =>
                                  setSheetState(() => tab = index),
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
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialTitle);
    _contentController = TextEditingController(text: widget.initialContent);
    _inputFocus.addListener(_onInputFocusChanged);
    for (final controller in [
      _titleController,
      _contentController,
      _hbController,
      _splitController,
      _rateController,
      _costController,
    ]) {
      controller.addListener(_onDraftChanged);
    }
  }

  void _onInputFocusChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    for (final controller in [
      _titleController,
      _contentController,
      _hbController,
      _splitController,
      _rateController,
      _costController,
    ]) {
      controller.removeListener(_onDraftChanged);
    }
    if (!_completed && _draftDirty) {
      unawaited(_saveDraft(_currentDraft()));
    }
    _titleController.dispose();
    _contentController.dispose();
    _hbController.dispose();
    _splitController.dispose();
    _rateController.dispose();
    _costController.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  ForumPostDraft _currentDraft() => ForumPostDraft(
        title: _titleController.text,
        content: _contentController.text,
        type: _type,
        hb: _hbController.text,
        splitNumber: _splitController.text,
        rate: _rateController.text,
        cost: _costController.text,
      );

  void _onDraftChanged() {
    _draftDirty = true;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 800), () {
      _draftTimer = null;
      unawaited(_saveDraft(_currentDraft()));
    });
  }

  Future<void> _saveDraft(ForumPostDraft draft) {
    return _drafts.saveForumPostDraft(
      forumId: widget.forumId,
      postId: widget.postId,
      draft: draft,
    );
  }

  Future<void> _restoreDraft() async {
    final localizations = context.localizations();
    final draft = await _drafts.loadForumPostDraft(
      forumId: widget.forumId,
      postId: widget.postId,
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
    _titleController.text = draft.title;
    _contentController.text = draft.content;
    _titleController.selection = TextSelection.collapsed(
      offset: _titleController.text.length,
    );
    _contentController.selection = TextSelection.collapsed(
      offset: _contentController.text.length,
    );
    if (!_isEdit) {
      setState(() => _type = draft.type);
      _hbController.text = draft.hb;
      _splitController.text = draft.splitNumber;
      _rateController.text = draft.rate;
      _costController.text = draft.cost;
    }
    setState(() {});
  }

  String get _selectionText {
    final selection = _contentController.selection;
    final text = _contentController.text;
    if (!selection.isValid || selection.isCollapsed) {
      return '';
    }
    return text.substring(selection.start, selection.end);
  }

  void _wrap(String before, String after, {String placeholder = '文字'}) {
    final controller = _contentController;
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
    final controller = _contentController;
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
    if (!mounted) {
      return;
    }
    if (action == 'url') {
      await _insertImageByUrl();
    } else if (action == 'upload') {
      await _uploadImage();
    }
  }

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
    final result = await getIt<MasiroRepository>().uploadForumPostImage(
      filePath: file.path,
      csrfToken: widget.csrfToken,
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

  String _toHtml(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    if (RegExp(r'<[a-zA-Z][^>]*>').hasMatch(trimmed)) {
      return trimmed;
    }
    final lines = trimmed
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty);
    return lines.map((line) => '<p>$line</p>').join();
  }

  Future<void> _submit() async {
    if (_sending) {
      return;
    }
    final localizations = context.localizations();
    final title = _titleController.text.trim();
    final contentText = _contentController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = localizations.forumPostTitleEmpty);
      return;
    }
    if (contentText.isEmpty) {
      setState(() => _error = localizations.forumPostBodyEmpty);
      return;
    }
    final content = _toHtml(contentText);
    setState(() {
      _sending = true;
      _error = '';
    });
    try {
      final repository = getIt<MasiroRepository>();
      if (!_isEdit) {
        final result = await repository.createForumPost(
          forumId: widget.forumId,
          type: _type,
          title: title,
          content: content,
          csrfToken: widget.csrfToken,
          hb: _hbController.text.trim(),
          splitNumber: _splitController.text.trim(),
          rate: _rateController.text.trim(),
          cost: _costController.text.trim(),
          atUserIds: _atUserIds.toList(),
        );
        if (!mounted) {
          return;
        }
        if (!result.ok) {
          setState(() {
            _sending = false;
            final msg = result.msg;
            _error = (msg == null || msg.isEmpty || msg.contains('Exception'))
                ? localizations.operationFailed
                : msg;
          });
          return;
        }
        _completed = true;
        _draftTimer?.cancel();
        await _drafts.clearForumPostDraft(
          forumId: widget.forumId,
        );
        if (!mounted) {
          return;
        }
        final postId = result.postId;
        if (postId != null && postId > 0) {
          // 用新帖详情替换编辑页，返回时回到论坛详情。
          context.pushReplacement(
            RoutePath.forumPost,
            extra: {'postId': postId},
          );
        } else {
          localizations.forumPostPublished.toast();
          context.pop(true);
        }
        return;
      }

      final postId = widget.postId!;
      var changed = false;
      if (title != widget.initialTitle) {
        final titleResult = await repository.editForumPostTitle(
          postId: postId,
          title: title,
        );
        if (!mounted) {
          return;
        }
        if (!titleResult.ok) {
          setState(() {
            _sending = false;
            final msg = titleResult.msg;
            _error = (msg == null || msg.isEmpty || msg.contains('Exception'))
                ? localizations.operationFailed
                : msg;
          });
          return;
        }
        changed = true;
      }
      if (content != widget.initialContent) {
        final contentResult = await repository.editForumPost(
          postId: postId,
          forumId: widget.forumId,
          content: content,
          csrfToken: widget.csrfToken,
        );
        if (!mounted) {
          return;
        }
        if (!contentResult.ok) {
          setState(() {
            _sending = false;
            final msg = contentResult.msg;
            _error = (msg == null || msg.isEmpty || msg.contains('Exception'))
                ? localizations.operationFailed
                : msg;
          });
          return;
        }
        changed = true;
      }
      if (changed) {
        _completed = true;
        _draftTimer?.cancel();
        await _drafts.clearForumPostDraft(
          forumId: widget.forumId,
          postId: postId,
        );
        if (!mounted) {
          return;
        }
        localizations.saved.toast();
      }
      context.pop(changed);
    } catch (_) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = localizations.operationFailed;
        });
      }
    }
  }

  Widget _numberField(TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label),
    );
  }

  Widget _toolButton({
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      onPressed: _sending ? null : onPressed,
      icon: Icon(icon),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final editing = _isEdit;
    return Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          editing ? localizations.forumPostEdit : localizations.forumNewPost,
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
                  TextField(
                    controller: _titleController,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: localizations.forumPostTitleHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (!editing) ...[
                    const SizedBox(height: 14),
                    Text(
                      localizations.forumPostType,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final (value, label) in [
                          (1, localizations.forumPostTypeChat),
                          (2, localizations.forumPostTypeWater),
                          (3, localizations.forumPostTypeTranslation),
                          (4, localizations.forumPostTypeGiveaway),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: _type == value,
                            onSelected: _sending
                                ? null
                                : (_) {
                                    setState(() => _type = value);
                                    _onDraftChanged();
                                  },
                          ),
                      ],
                    ),
                    if (_type == 4) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _numberField(
                              _hbController,
                              localizations.forumPostHb,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _numberField(
                              _splitController,
                              localizations.forumPostSplit,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _numberField(
                              _rateController,
                              localizations.forumPostRate,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _numberField(
                              _costController,
                              localizations.forumPostCost,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                  const SizedBox(height: 14),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _toolButton(
                        icon: Icons.format_bold,
                        onPressed: () => _wrap('<b>', '</b>'),
                      ),
                      _toolButton(
                        icon: Icons.strikethrough_s,
                        onPressed: () => _wrap('<s>', '</s>'),
                      ),
                      _toolButton(
                        icon: Icons.format_quote,
                        onPressed: () =>
                            _wrap('<blockquote>', '</blockquote>'),
                      ),
                      _toolButton(
                        icon: Icons.link,
                        onPressed: () => unawaited(_insertLink()),
                      ),
                      _toolButton(
                        icon: Icons.image_outlined,
                        onPressed: () => unawaited(_pickImageAction()),
                      ),
                      _toolButton(
                        icon: Icons.emoji_emotions_outlined,
                        onPressed: _showEmojiPicker,
                      ),
                      _toolButton(
                        icon: Icons.alternate_email,
                        onPressed: () => unawaited(_insertAtUser()),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _preview = !_preview;
                          if (_preview) {
                            _inputFocus.unfocus();
                          }
                        }),
                        icon: Icon(
                          _preview
                              ? Icons.edit_note_rounded
                              : Icons.visibility_outlined,
                        ),
                        label: Text(localizations.commentPreview),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _contentController,
                    focusNode: _inputFocus,
                    keyboardType: TextInputType.multiline,
                    minLines: 12,
                    maxLines: null,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: localizations.forumPostBodyHint,
                      alignLabelWithHint: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  // 与评论编辑器一致：输入框保留，预览额外显示在下方；
                  // 输入聚焦时不渲染，避免键盘动画中反复重排。
                  if (_preview && !_inputFocus.hasFocus)
                    Container(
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
                        _toHtml(_contentController.text).isEmpty
                            ? '<p></p>'
                            : _toHtml(_contentController.text),
                        textStyle: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  if (_error.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  OutlinedButton(
                    onPressed: _sending ? null : _restoreDraft,
                    child: Text(localizations.draftRestore),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _sending ? null : _submit,
                      child: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: AppLoadingIndicator(strokeWidth: 2),
                            )
                          : Text(
                              editing
                                  ? localizations.forumPostSave
                                  : localizations.forumPostPublish,
                            ),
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
