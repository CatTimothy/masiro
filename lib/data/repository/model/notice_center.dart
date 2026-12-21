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
  });

  NoticeItem copyWith({
    String? content,
    String? novelTitle,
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
