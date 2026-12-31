import 'package:flutter/material.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/list.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/ui/screens/comments/comment_card.dart';

const _defaultSize = 3;

class CommentCardReplyList extends StatefulWidget {
  final Comment comment;
  final List<Comment> replies;
  final VoidCallback? onPosted;
  final int page;
  final int? targetCommentId;
  final GlobalKey? targetCommentKey;
  final bool onlyAuthor;

  const CommentCardReplyList({
    super.key,
    required this.comment,
    required this.replies,
    this.onPosted,
    this.page = 1,
    this.targetCommentId,
    this.targetCommentKey,
    this.onlyAuthor = false,
  });

  @override
  State<CommentCardReplyList> createState() => _CommentCardReplyListState();
}

class _CommentCardReplyListState extends State<CommentCardReplyList> {
  late bool isExpanded;

  @override
  void initState() {
    super.initState();
    isExpanded = _shouldInitiallyExpand(widget);
  }

  @override
  void didUpdateWidget(covariant CommentCardReplyList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.comment.id != oldWidget.comment.id) {
      isExpanded = _shouldInitiallyExpand(widget);
    } else if (widget.targetCommentId != null &&
        widget.replies.any((reply) => reply.id == widget.targetCommentId)) {
      isExpanded = true;
    } else if (widget.replies.length <= _defaultSize) {
      isExpanded = true;
    }
  }

  bool _shouldInitiallyExpand(CommentCardReplyList value) {
    return value.replies.length <= _defaultSize ||
        value.replies.any((reply) => reply.id == value.targetCommentId);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme();
    final localizations = context.localizations();

    final comment = widget.comment;
    final replies = widget.replies;
    final size = replies.length <= _defaultSize ? replies.length : _defaultSize;
    final hiddenCount = replies.length - size;
    final truncatedList = isExpanded ? replies : replies.sublist(0, size);

    return ClipRRect(
      borderRadius: BorderRadius.circular(12.0),
      child: Container(
        padding: const EdgeInsets.all(10),
        color: colorScheme.surfaceContainer,
        child: animatedSize(
          context,
          Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...indexedMap(truncatedList, (index, reply) {
              final isTarget = reply.id == widget.targetCommentId;
              return CommentCard(
                key: isTarget ? widget.targetCommentKey : null,
                comment: reply,
                parentComment: comment,
                replyIndex: index,
                onPosted: widget.onPosted,
                page: widget.page,
                onlyAuthor: widget.onlyAuthor,
              );
            }),
            if (!isExpanded && hiddenCount > 0)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => isExpanded = !isExpanded),
                  child: Text(
                    localizations.viewMoreReplies(hiddenCount),
                  ),
                ),
              ),
          ],
          ),
        ),
      ),
    );
  }
}
