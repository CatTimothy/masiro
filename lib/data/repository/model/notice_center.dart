/// 消息中心三个分类。
enum NoticeTab { novelUpdate, system, reply }

/// 一条消息。小说更新、系统消息、回复共用基础结构。
class NoticeItem {
  final String id;
  final NoticeTab tab;
  final String title;
  final String content;
  final DateTime? createdAt;
  final String avatar;
  final String userName;
  final int userId;
  final String targetUrl;
  final String contextText;
  final int novelId;
  final String novelTitle;
  final bool isRead;

  const NoticeItem({
    required this.id,
    required this.tab,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.avatar,
    required this.userName,
    required this.userId,
    required this.targetUrl,
    required this.contextText,
    this.novelId = 0,
    this.novelTitle = '',
    this.isRead = false,
  });

  NoticeItem copyWith({
    String? content,
    String? novelTitle,
    bool? isRead,
  }) {
    return NoticeItem(
      id: id,
      tab: tab,
      title: title,
      content: content ?? this.content,
      createdAt: createdAt,
      avatar: avatar,
      userName: userName,
      userId: userId,
      targetUrl: targetUrl,
      contextText: contextText,
      novelId: novelId,
      novelTitle: novelTitle ?? this.novelTitle,
      isRead: isRead ?? this.isRead,
    );
  }
}

/// 一页消息列表。
class NoticePage {
  final List<NoticeItem> items;
  final int page;
  final int pages;
  final int total;

  const NoticePage({
    required this.items,
    required this.page,
    required this.pages,
    required this.total,
  });

  bool get hasMore => page < pages;
}


/// 回复中间页解析出来的来源信息：来源地址、来源类型和目标评论。
class NoticeMiddleInfo {
  final String url;
  final int type;
  final int novelId;
  final int chapterId;
  final int postId;
  final int? commentId;
  final int? topCommentId;

  const NoticeMiddleInfo({
    required this.url,
    required this.type,
    required this.novelId,
    required this.chapterId,
    required this.postId,
    this.commentId,
    this.topCommentId,
  });

  bool get isPostSource => type == 3;
}
