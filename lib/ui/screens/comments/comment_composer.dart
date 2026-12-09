import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';

/// 评论 / 回复编辑弹窗（原生富文本子集）。
///
/// 站点评论的 `comment` 字段是 HTML（wangEditor 的 innerHTML），所以这里
/// 用带格式标记的文本编辑，提交前就是 HTML：
/// - 加粗 `<strong>`、删除线 `<s>`、引用 `<blockquote>`、链接 `<a href>`；
/// - 表情先用 Unicode emoji（站点图片表情等拿到上传/表情资源接口再补）；
/// - @ 用户先按纯文字「@名字」插入（站点按 uid 的 @ 需要用户列表接口）。
Future<bool> showCommentComposer(
  BuildContext context, {
  required int? chapterId,
  required int? novelId,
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
  });

  final TextEditingController controller;
  final int? chapterId;
  final int? novelId;
  final Comment? replyTo;

  @override
  State<_CommentEditorDialog> createState() => _CommentEditorDialogState();
}

class _CommentEditorDialogState extends State<_CommentEditorDialog> {
  var _sending = false;
  var _error = '';
  var _showPreview = true;

  /// 常用表情（Unicode，站点按普通文字保存/显示）。
  static const _emojis = [
    '😀', '😄', '😁', '😆', '😅', '😂', '🙂', '😉', '😊', '😍',
    '😘', '😜', '🤪', '🤔', '🤨', '😐', '😑', '😶', '🙄', '😏',
    '😣', '😥', '😮', '😯', '😪', '😫', '🥱', '😴', '😌', '😔',
    '😢', '😭', '😤', '😠', '😡', '🤬', '😱', '😨', '😰', '😥',
    '👍', '👎', '👏', '🙏', '🤝', '💪', '🎉', '🔥', '💯', '❤️',
  ];

  String get _selectionText {
    final selection = widget.controller.selection;
    final text = widget.controller.text;
    if (!selection.isValid || selection.isCollapsed) {
      return '';
    }
    return text.substring(selection.start, selection.end);
  }

  /// 用 [before]/[after] 包住选中文字；没有选中就插入 [placeholder]。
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
      controller.selection = TextSelection.collapsed(offset: controller.text.length);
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

  void _showEmojiPicker() {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  children: [
                    for (final emoji in _emojis)
                      InkWell(
                        onTap: () {
                          _insert(emoji);
                          Navigator.of(context).pop();
                        },
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Center(
                            child: Text(
                              emoji,
                              style: const TextStyle(fontSize: 22),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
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
    final result = await getIt<MasiroRepository>().postComment(
      chapterId: widget.chapterId,
      novelId: widget.novelId,
      content: text,
      parentId: replyTo?.id ?? 0,
      topId: replyTo == null ? 0 : (replyTo.parentId > 0 ? replyTo.topId : replyTo.id),
      replyUser: replyTo?.userId ?? 0,
    );
    if (!mounted) {
      return;
    }
    if (result.ok) {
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
    final localizations = context.localizations();
    final replyTo = widget.replyTo;
    return AlertDialog(
      title: Text(
        replyTo == null ? localizations.comment : localizations.reply,
      ),
      content: SizedBox(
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
              // 工具栏
              Wrap(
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
                    tooltip: localizations.commentMention,
                    onPressed: () => _insert('@'),
                    icon: const Icon(Icons.alternate_email_rounded),
                  ),
                  IconButton(
                    tooltip: localizations.commentPreview,
                    onPressed: () =>
                        setState(() => _showPreview = !_showPreview),
                    icon: Icon(
                      _showPreview
                          ? Icons.edit_note_rounded
                          : Icons.visibility_outlined,
                    ),
                  ),
                ],
              ),
              TextField(
                controller: widget.controller,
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
              if (_showPreview)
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
                    widget.controller.text.isEmpty
                        ? '<p></p>'
                        : widget.controller.text
                            .replaceAll('\n', '<br>'),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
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
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(localizations.send),
        ),
      ],
    );
  }
}
