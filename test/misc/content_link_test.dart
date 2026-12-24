import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/misc/announcement_link.dart';

void main() {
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
}
