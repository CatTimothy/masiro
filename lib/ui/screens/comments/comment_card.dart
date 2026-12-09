import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/color_compat.dart';
import 'package:masiro/misc/comment_probe.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/screens/comments/comment_card_header.dart';
import 'package:masiro/ui/screens/comments/comment_card_reply_list.dart';
import 'package:masiro/ui/screens/comments/comment_composer.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

class CommentCard extends StatefulWidget {
  final Comment comment;
  final Comment? parentComment;
  final int? replyIndex;

  /// 发表/回复成功后刷新列表。
  final VoidCallback? onPosted;

  /// 当前展示的页码（删除评论时提交给站点）。
  final int page;

  const CommentCard({
    super.key,
    required this.comment,
    this.parentComment,
    this.replyIndex,
    this.onPosted,
    this.page = 1,
  });

  @override
  State<CommentCard> createState() => _CommentCardState();
}

class _CommentCardState extends State<CommentCard> {
  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme();

    final comment = widget.comment;
    final replies = comment.replies;
    final parentComment = widget.parentComment;
    final isReply = parentComment != null;

    const spacing = SizedBox(height: 10);

    final avatar = ClipOval(
      child: CachedImage(
        url: comment.avatar.toUrl(),
        width: 40,
        height: 40,
      ),
    );

    return Card(
      elevation: isReply ? 0 : null,
      margin: const EdgeInsets.symmetric(vertical: 5),
      color: isReply ? colorScheme.surfaceContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            avatar,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: CommentCardHeader(
                          comment: comment,
                          parentComment: parentComment,
                          replyIndex: widget.replyIndex,
                        ),
                      ),
                      PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        tooltip: '',
                        onSelected: (value) {
                          if (value == 'delete') {
                            _delete(context);
                          } else if (value == 'report') {
                            _report(context);
                          }
                        },
                        itemBuilder: (context) => [
                          if (_isMine)
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                context.localizations().commentDelete,
                              ),
                            )
                          else
                            PopupMenuItem(
                              value: 'report',
                              child: Text(
                                context.localizations().commentReport,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  spacing,
                  SelectionArea(
                    child: HtmlWidget(
                      comment.content,
                      onTapUrl: (url) async {
                        await _copy(context, url);
                        return true;
                      },
                      customStylesBuilder: (element) {
                        if (element.localName == 'blockquote') {
                          final primary = colorScheme.primary;
                          final color = '#${colorToArgb32(primary).toRadixString(16)}';
                          return {
                            'border-left': '5px solid $color',
                            'margin': '0px',
                            'padding-left': '20px',
                          };
                        }
                        return null;
                      },
                    ),
                  ),
                  spacing,
                  Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton.icon(
                          onPressed: () => _reply(context),
                      icon: const Icon(Icons.reply_rounded, size: 18),
                      label: Text(
                        context.localizations().reply,
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                        ),
                      ],
                    ),
                  ),
                  if (replies.isNotEmpty)
                    CommentCardReplyList(
                      comment: comment,
                      replies: replies,
                      onPosted: widget.onPosted,
                      page: widget.page,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool get _isMine {
    final myId = getIt<MasiroRepository>().myUserId;
    return myId != null && myId == widget.comment.userId;
  }

  /// 举报他人的评论：接口还没抓到，先在 WebView 里打开同一页让用户操作，
  /// 抓取脚本会把举报请求记进日志。
  Future<void> _report(BuildContext context) async {
    final localizations = context.localizations();
    final comment = widget.comment;
    final url = comment.chapterId > 0
        ? 'https://masiro.me/admin/novelReading?cid=${comment.chapterId}'
        : 'https://masiro.me/admin/novelView?novel_id=${comment.novelId}';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.commentReport),
        content: Text(localizations.commentReportHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              context.push(
                RoutePath.webView,
                extra: {
                  'url': url,
                  'title': localizations.commentReport,
                  'script': commentProbeScript,
                  'channel': 'MasiroDiag',
                },
              );
            },
            child: Text(localizations.commentReportOpen),
          ),
        ],
      ),
    );
  }

  /// 删除自己的评论（站点 `deleteChapterComment` / `deleteComment`）。
  Future<void> _delete(BuildContext context) async {
    final localizations = context.localizations();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(localizations.commentDelete),
        content: Text(localizations.commentDelete),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(localizations.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    final comment = widget.comment;
    final result = await getIt<MasiroRepository>().deleteComment(
      chapterId: comment.chapterId > 0 ? comment.chapterId : null,
      novelId: comment.chapterId > 0 ? null : comment.novelId,
      commentId: comment.id,
      page: widget.page,
    );
    if (!context.mounted) {
      return;
    }
    if (result.ok) {
      localizations.commentDeleted.toast();
      widget.onPosted?.call();
    } else {
      (result.msg ?? localizations.commentDeleteFailed).toast();
    }
  }

  /// 回复这条评论（回复的回复会把 top_id 指回顶层评论）。
  Future<void> _reply(BuildContext context) async {
    final posted = await showCommentComposer(
      context,
      chapterId: widget.comment.chapterId > 0
          ? widget.comment.chapterId
          : null,
      novelId: widget.comment.chapterId > 0 ? null : widget.comment.novelId,
      replyTo: widget.comment,
    );
    if (posted) {
      widget.onPosted?.call();
    }
  }

  Future<void> _copy(BuildContext context, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) {
      return;
    }
    context.localizations().copied.toast();
  }
}
