class PagedCommentResponse {
  int code;
  String msg;
  List<CommentResponse> comments;
  List<CommentResponse> replies;
  int total;
  int hasAuth;
  List<dynamic> rating;

  PagedCommentResponse({
    required this.code,
    required this.msg,
    required this.comments,
    required this.replies,
    required this.total,
    required this.hasAuth,
    required this.rating,
  });

  factory PagedCommentResponse.fromJson(Map<String, dynamic> json) {
    final rawTotal = json['total'];
    final total = rawTotal is String ? int.parse(rawTotal) : rawTotal;
    final rawComments = json['comments'];
    final rawReplies = json['replys'];
    final rawRating = json['rating'];
    return PagedCommentResponse(
      code: json['code'] is num
          ? (json['code'] as num).toInt()
          : int.tryParse('${json['code'] ?? 1}') ?? 1,
      msg: '${json['msg'] ?? ''}',
      comments: <CommentResponse>[
        if (rawComments is List)
          for (final item in rawComments)
            if (item is Map)
              CommentResponse.fromJson(Map<String, dynamic>.from(item)),
      ],
      replies: <CommentResponse>[
        if (rawReplies is List)
          for (final item in rawReplies)
            if (item is Map)
              CommentResponse.fromJson(Map<String, dynamic>.from(item)),
      ],
      total: total is num ? total.toInt() : 0,
      hasAuth: json['has_auth'] is num
          ? (json['has_auth'] as num).toInt()
          : int.tryParse('${json['has_auth'] ?? '0'}') ?? 0,
      rating: <dynamic>[
        if (rawRating is List) ...rawRating,
      ],
    );
  }
}

class CommentResponse {
  int id;
  int novelId;
  int userId;
  int parentId;
  String content;
  int ban;
  DateTime createdAt;
  int topId;
  int replyUser;
  int chapterId;
  int forumId;
  int postId;
  dynamic type;
  int floor;
  int thumbUp;
  int hotComment;
  String name;
  String avatar;
  String? badges;

  CommentResponse({
    required this.id,
    required this.novelId,
    required this.userId,
    required this.parentId,
    required this.content,
    required this.ban,
    required this.createdAt,
    required this.topId,
    required this.replyUser,
    required this.chapterId,
    required this.forumId,
    required this.postId,
    required this.type,
    required this.floor,
    required this.thumbUp,
    required this.hotComment,
    required this.name,
    required this.avatar,
    required this.badges,
  });

  factory CommentResponse.fromJson(Map<String, dynamic> json) =>
      CommentResponse(
        id: json['id'],
        novelId: json['novel_id'] ?? 0,
        userId: json['user_id'],
        parentId: json['parent_id'],
        content: json['content'],
        ban: json['ban'],
        createdAt: DateTime.parse(json['created_at']),
        topId: json['top_id'],
        replyUser: json['reply_user'],
        chapterId: json['chapter_id'] ?? 0,
        forumId: json['forum_id'] ?? 0,
        postId: json['post_id'] ?? 0,
        type: json['type'],
        floor: json['floor'],
        thumbUp: json['thumb_up'],
        hotComment: json['hot_comment'],
        name: json['name'],
        avatar: json['avatar'],
        badges: json['badges'],
      );
}
