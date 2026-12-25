import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/repository/draft_repository.dart';

void main() {
  test('评论草稿完整表单 JSON 往返', () {
    const draft = CommentDraft(
      content: '<p>你好 @某人</p>',
      atUserIds: [12, 34],
    );
    final restored = CommentDraft.fromJson(draft.toJson());
    expect(restored, isNotNull);
    expect(restored!.content, draft.content);
    expect(restored.atUserIds, draft.atUserIds);
    expect(restored.isEmpty, isFalse);
  });

  test('帖子草稿完整表单 JSON 往返', () {
    const draft = ForumPostDraft(
      title: '标题',
      content: '<p>正文</p>',
      type: 4,
      hb: '100',
      splitNumber: '5',
      rate: '10',
      cost: '20',
    );
    final restored = ForumPostDraft.fromJson(draft.toJson());
    expect(restored, isNotNull);
    expect(restored!.title, draft.title);
    expect(restored.content, draft.content);
    expect(restored.type, 4);
    expect(restored.hb, '100');
    expect(restored.splitNumber, '5');
    expect(restored.rate, '10');
    expect(restored.cost, '20');
    expect(restored.isEmpty, isFalse);
  });

  test('空草稿可识别', () {
    expect(const CommentDraft(content: '  ', atUserIds: []).isEmpty, isTrue);
    expect(const ForumPostDraft(title: '', content: '').isEmpty, isTrue);
  });
}
