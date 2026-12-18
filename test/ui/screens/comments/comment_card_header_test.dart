import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/comments/comment_card_header.dart';

Comment _comment({required DateTime createdAt}) {
  return Comment(
    id: 1,
    novelId: 1,
    userId: 1,
    parentId: 0,
    content: 'test',
    createdAt: createdAt,
    topId: 0,
    replyUser: 0,
    chapterId: 1,
    floor: 1,
    thumbUp: 0,
    name: 'tester',
    avatar: '',
    badges: null,
    replies: const [],
  );
}

void main() {
  testWidgets('评论日期按 年/月/日 顺序显示', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CommentCardHeader(
            comment: _comment(createdAt: DateTime(2024, 1, 2)),
          ),
        ),
      ),
    );

    // 回归测试（issue #28）：年份在最前，而不是旧实现的 月/日/年。
    expect(find.text('2024/1/2'), findsOneWidget);
  });
}
