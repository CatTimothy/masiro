import 'dart:convert';

import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';

/// 评论输入草稿。完整表单包含正文 HTML 和 @ 用户列表。
class CommentDraft {
  const CommentDraft({
    required this.content,
    required this.atUserIds,
  });

  final String content;
  final List<int> atUserIds;

  bool get isEmpty => content.trim().isEmpty && atUserIds.isEmpty;

  Map<String, dynamic> toJson() => {
        'content': content,
        'at': atUserIds,
      };

  static CommentDraft? fromJson(Map<String, dynamic> json) {
    final content = json['content'];
    final rawAt = json['at'];
    if (content is! String) {
      return null;
    }
    final ids = <int>[];
    if (rawAt is List) {
      for (final value in rawAt) {
        final id = int.tryParse('$value');
        if (id != null) {
          ids.add(id);
        }
      }
    }
    return CommentDraft(content: content, atUserIds: ids);
  }
}

/// 发帖 / 编辑帖子草稿。完整表单包含标题、正文、分类与撒币字段。
class ForumPostDraft {
  const ForumPostDraft({
    required this.title,
    required this.content,
    this.type = 1,
    this.hb = '',
    this.splitNumber = '',
    this.rate = '',
    this.cost = '',
  });

  final String title;
  final String content;
  final int type;
  final String hb;
  final String splitNumber;
  final String rate;
  final String cost;

  bool get isEmpty =>
      title.trim().isEmpty &&
      content.trim().isEmpty &&
      hb.trim().isEmpty &&
      splitNumber.trim().isEmpty &&
      rate.trim().isEmpty &&
      cost.trim().isEmpty;

  Map<String, dynamic> toJson() => {
        'title': title,
        'content': content,
        'type': type,
        'hb': hb,
        'split_number': splitNumber,
        'rate': rate,
        'cost': cost,
      };

  static ForumPostDraft? fromJson(Map<String, dynamic> json) {
    final title = json['title'];
    final content = json['content'];
    if (title is! String || content is! String) {
      return null;
    }
    final type = int.tryParse('${json['type'] ?? 1}') ?? 1;
    return ForumPostDraft(
      title: title,
      content: content,
      type: type >= 1 && type <= 4 ? type : 1,
      hb: '${json['hb'] ?? ''}',
      splitNumber: '${json['split_number'] ?? ''}',
      rate: '${json['rate'] ?? ''}',
      cost: '${json['cost'] ?? ''}',
    );
  }
}

/// 评论、发帖、编辑帖子的本地草稿。
///
/// 按账号隔离；草稿只在本机恢复，不随 WebDAV 同步。
class DraftRepository {
  DraftRepository([PreferencesRepository? preferences])
      : _preferences = preferences ?? PreferencesRepository();

  final PreferencesRepository _preferences;
  int? _cachedAccountId;

  Future<String> _accountScope() async {
    final cached = _cachedAccountId;
    if (cached != null) {
      return '$cached';
    }
    var userId = 0;
    if (getIt.isRegistered<UserRepository>()) {
      userId = (await getIt<UserRepository>().getCurrentUser())?.userId ?? 0;
    }
    _cachedAccountId = userId;
    return '$userId';
  }

  Future<String> _key(String scope) async =>
      'draft_v1_${await _accountScope()}_$scope';

  String _commentScope({
    int? chapterId,
    int? novelId,
    int? postId,
    int? replyId,
  }) {
    if (postId != null) {
      return 'comment_post_${postId}_reply_${replyId ?? 0}';
    }
    if (chapterId != null) {
      return 'comment_chapter_${chapterId}_reply_${replyId ?? 0}';
    }
    return 'comment_novel_${novelId ?? 0}_reply_${replyId ?? 0}';
  }

  Future<CommentDraft?> loadCommentDraft({
    int? chapterId,
    int? novelId,
    int? postId,
    int? replyId,
  }) async {
    try {
      final key = await _key(
        _commentScope(
          chapterId: chapterId,
          novelId: novelId,
          postId: postId,
          replyId: replyId,
        ),
      );
      final raw = await _preferences.getDraft(key);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return CommentDraft.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCommentDraft({
    int? chapterId,
    int? novelId,
    int? postId,
    int? replyId,
    required CommentDraft draft,
  }) async {
    try {
      final key = await _key(
        _commentScope(
          chapterId: chapterId,
          novelId: novelId,
          postId: postId,
          replyId: replyId,
        ),
      );
      await _preferences.putDraft(key, jsonEncode(draft.toJson()));
    } catch (_) {
      // 草稿失败不影响评论。
    }
  }

  Future<void> clearCommentDraft({
    int? chapterId,
    int? novelId,
    int? postId,
    int? replyId,
  }) async {
    try {
      final key = await _key(
        _commentScope(
          chapterId: chapterId,
          novelId: novelId,
          postId: postId,
          replyId: replyId,
        ),
      );
      await _preferences.removeDraft(key);
    } catch (_) {
      // 忽略清理失败。
    }
  }

  String _postScope({required int forumId, int? postId}) =>
      postId == null ? 'forum_new_$forumId' : 'forum_edit_$postId';

  Future<ForumPostDraft?> loadForumPostDraft({
    required int forumId,
    int? postId,
  }) async {
    try {
      final key = await _key(_postScope(forumId: forumId, postId: postId));
      final raw = await _preferences.getDraft(key);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return ForumPostDraft.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveForumPostDraft({
    required int forumId,
    int? postId,
    required ForumPostDraft draft,
  }) async {
    try {
      final key = await _key(_postScope(forumId: forumId, postId: postId));
      await _preferences.putDraft(key, jsonEncode(draft.toJson()));
    } catch (_) {
      // 草稿失败不影响发帖。
    }
  }

  Future<void> clearForumPostDraft({
    required int forumId,
    int? postId,
  }) async {
    try {
      final key = await _key(_postScope(forumId: forumId, postId: postId));
      await _preferences.removeDraft(key);
    } catch (_) {
      // 忽略清理失败。
    }
  }
}
