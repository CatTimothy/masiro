import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/body_text.dart';
import 'package:masiro/misc/color_compat.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/image_cache.dart';
import 'package:masiro/misc/masiro_content_link.dart';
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

  /// 从消息跳转时要定位的回复评论。
  final int? targetCommentId;
  final GlobalKey? targetCommentKey;
  final bool onlyAuthor;

  const CommentCard({
    super.key,
    required this.comment,
    this.parentComment,
    this.replyIndex,
    this.onPosted,
    this.page = 1,
    this.targetCommentId,
    this.targetCommentKey,
    this.onlyAuthor = false,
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

    final avatar = InkWell(
      customBorder: const CircleBorder(),
      onTap: () => _openUser(context),
      child: ClipOval(
        child: CachedImage(
          url: comment.avatar.toUrl(),
              cacheKind: ImageCacheKind.avatar,
          width: 40,
          height: 40,
        ),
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
                          onUserTap: () => _openUser(context),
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
                      textStyle:
                          Theme.of(context).textTheme.bodyMedium?.enlarged,
                      onTapUrl: (url) =>
                          openMasiroContentLink(context, url),
                      onTapImage: (image) =>
                          openMasiroHtmlImage(context, image),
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
                      key: ValueKey<String>('replies-${comment.id}'),
                      comment: comment,
                      replies: replies,
                      onPosted: widget.onPosted,
                      page: widget.page,
                      onlyAuthor: widget.onlyAuthor,
                      targetCommentId: widget.targetCommentId,
                      targetCommentKey: widget.targetCommentKey,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openUser(BuildContext context) {
    final userId = widget.comment.userId;
    if (userId <= 0) {
      return;
    }
    context.push('${RoutePath.userCenter}?user_id=$userId');
  }

  bool get _isForumPost => widget.comment.postId > 0;

  bool get _isMine {
    final myId = getIt<MasiroRepository>().myUserId;
    return myId != null && myId == widget.comment.userId;
  }

  /// 举报他人的评论：`POST /admin/tipoffComment`。
  Future<void> _report(BuildContext context) async {
    final localizations = context.localizations();
    final reasonController = TextEditingController();
    var sending = false;
    var error = '';
    final comment = widget.comment;

    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: Text(localizations.commentReport),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: reasonController,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 200,
                  decoration: InputDecoration(
                    hintText: localizations.commentReportReason,
                    border: const OutlineInputBorder(),
                    errorText: error.isEmpty ? null : error,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  sending ? null : () => Navigator.of(dialogContext).pop(null),
              child: Text(localizations.cancel),
            ),
            FilledButton(
              onPressed: sending
                  ? null
                  : () {
                      final text = reasonController.text.trim();
                      if (text.isEmpty) {
                        setState(() => error = localizations.commentReportEmpty);
                        return;
                      }
                      Navigator.of(dialogContext).pop(text);
                    },
              child: Text(localizations.confirm),
            ),
          ],
        ),
      ),
    );
    reasonController.dispose();
    if (reason == null) {
      return;
    }
    sending = true;
    final result = await getIt<MasiroRepository>().reportComment(
      commentId: comment.id,
      tipOffUser: comment.userId,
      // 1 = 作品评论，2 = 章节评论
      commentType: _isForumPost
          ? 3
          : comment.chapterId > 0
              ? 2
              : 1,
      reason: reason,
    );
    sending = false;
    if (!context.mounted) {
      return;
    }
    final msg = result.msg;
    if (result.ok) {
      (msg ?? localizations.commentReported).toast();
    } else {
      (msg ?? localizations.commentReportFailed).toast();
    }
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
    final repository = getIt<MasiroRepository>();
    final result = _isForumPost
        ? await repository.deletePostComment(
            postId: comment.postId,
            commentId: comment.id,
            page: widget.page,
          )
        : await repository.deleteComment(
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
      postId: _isForumPost ? widget.comment.postId : null,
      forumId: _isForumPost ? widget.comment.forumId : null,
      page: widget.page,
      onlyAuthor: widget.onlyAuthor,
      replyTo: widget.comment,
    );
    if (posted) {
      widget.onPosted?.call();
    }
  }

}
