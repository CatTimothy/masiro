import 'package:flutter/material.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';

/// 评论 / 回复编辑弹窗：输入文字后发到站点。
///
/// [replyTo] 不为空时是回复该条评论（楼层/用户），否则是发表新评论。
Future<bool> showCommentComposer(
  BuildContext context, {
  required int? chapterId,
  required int? novelId,
  Comment? replyTo,
}) async {
  final controller = TextEditingController();
  final postedMessage = context.localizations().commentPosted;
  var sending = false;
  var error = '';

  final sent = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final localizations = dialogContext.localizations();
      return StatefulBuilder(
        builder: (dialogContext, setState) {
          return AlertDialog(
            title: Text(
              replyTo == null ? localizations.comment : localizations.reply,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (replyTo != null) ...[
                  Text(
                    '@${replyTo.name}：',
                    style: Theme.of(dialogContext).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(dialogContext)
                          .colorScheme
                          .surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      replyTo.content.replaceAll(RegExp(r'<[^>]+>'), ''),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(dialogContext).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: controller,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 8,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    hintText: localizations.commentInputHint,
                    border: const OutlineInputBorder(),
                    errorText: error.isEmpty ? null : error,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: sending ? null : () => Navigator.of(context).pop(),
                child: Text(localizations.cancel),
              ),
              FilledButton(
                onPressed: sending
                    ? null
                    : () async {
                        final text = controller.text.trim();
                        if (text.isEmpty) {
                          setState(() => error = localizations.commentEmpty);
                          return;
                        }
                        setState(() {
                          sending = true;
                          error = '';
                        });
                        final result = await getIt<MasiroRepository>()
                            .postComment(
                              chapterId: chapterId,
                              novelId: novelId,
                              content: text,
                              parentId: replyTo?.id ?? 0,
                              topId: replyTo == null
                                  ? 0
                                  : (replyTo.parentId > 0
                                      ? replyTo.topId
                                      : replyTo.id),
                              replyUser: replyTo?.userId ?? 0,
                            );
                        if (!dialogContext.mounted) {
                          return;
                        }
                        if (result.ok) {
                          Navigator.of(context).pop(true);
                          return;
                        }
                        setState(() {
                          sending = false;
                          error = result.msg ?? localizations.commentFailed;
                        });
                      },
                child: sending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(localizations.send),
              ),
            ],
          );
        },
      );
    },
  );
  controller.dispose();
  if ((sent ?? false) && context.mounted) {
    postedMessage.toast();
  }
  return sent ?? false;
}
