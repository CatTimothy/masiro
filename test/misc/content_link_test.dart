import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/misc/announcement_link.dart';

void main() {
  test('作品/章节/论坛/帖子分享 masi.ro 短链，且能被应用识别', () {
    expect(novelShareLink(1325), 'https://masi.ro/n1325');
    expect(chapterShareLink(2529), 'https://masi.ro/c2529');
    expect(forumShareLink(38), 'https://masi.ro/f38');
    expect(postShareLink(21339), 'https://masi.ro/p21339');
    expect(novelIdFromUrl(novelShareLink(1325)), 1325);
    expect(chapterIdFromUrl(chapterShareLink(2529)), 2529);
    expect(forumIdFromUrl(forumShareLink(38)), 38);
    expect(postIdFromUrl(postShareLink(21339)), 21339);
  });

  test('章节链接支持 cid 和 chapter_id', () {
    expect(
      chapterIdFromUrl('https://masiro.me/admin/novelReading?cid=22611'),
      22611,
    );
    expect(
      chapterIdFromUrl('/admin/novelReading?chapter_id=22611'),
      22611,
    );
    expect(
      chapterIdFromUrl('/admin/novelReading?cid=0'),
      isNull,
    );
  });

  test('章节链接不会误判成小说详情链接', () {
    expect(
      novelIdFromUrl('https://masiro.me/admin/novelReading?cid=22611'),
      isNull,
    );
    expect(
      chapterIdFromUrl('https://masiro.me/admin/novelView?novel_id=1237'),
      isNull,
    );
    expect(
      novelIdFromUrl('https://masiro.me/admin/novelView?novel_id=1237'),
      1237,
    );
  });

  test('短链 p/c 与 masiro.moe 域名', () {
    expect(postIdFromUrl('https://masi.ro/p21339'), 21339);
    expect(postIdFromUrl('https://masiro.moe/p21339'), 21339);
    expect(
      postIdFromUrl('https://masiro.me/admin/post?post_id=21339'),
      21339,
    );
    expect(chapterIdFromUrl('https://masi.ro/c2529'), 2529);
    expect(chapterIdFromUrl('https://masiro.moe/admin/novelReading?cid=22611'), 22611);
    expect(isMasiroInternalUrl('https://masiro.moe/n123'), isTrue);
    expect(novelIdFromUrl('https://masiro.moe/n123'), 123);
    expect(forumIdFromUrl('https://masiro.moe/f38'), 38);
  });

  test('从分享文本中提取第一个链接', () {
    expect(
      firstLinkInText('标题\nhttps://masi.ro/c2529，'),
      'https://masi.ro/c2529',
    );
    expect(
      firstLinkInText('masiro://post?post_id=1'),
      'masiro://post?post_id=1',
    );
    expect(firstLinkInText('没有链接'), isNull);
    expect(firstLinkInText('masiro.me/p21339'), 'https://masiro.me/p21339');
    expect(firstLinkInText('masi.ro/c2529'), 'https://masi.ro/c2529');
  });
}
