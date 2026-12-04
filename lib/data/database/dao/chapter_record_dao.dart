import 'package:injectable/injectable.dart';
import 'package:isar/isar.dart';
import 'package:masiro/data/database/entity/chapter_record_entity.dart';
import 'package:masiro/data/database/json/json_store.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/platform.dart';

@injectable
class ChapterRecordDao {
  Isar get _isar => getIt<Isar>();

  JsonStore get _json => JsonStore.instance;

  Future<ChapterRecordEntity?> getChapterRecord(Id id) async {
    if (isOhos) {
      return _json.getChapterRecord(id);
    }
    return _isar.chapterRecordEntitys.get(id);
  }

  Future<Id> putChapterRecord(ChapterRecordEntity chapterRecord) async {
    if (isOhos) {
      return _json.putChapterRecord(chapterRecord);
    }
    return _isar.writeTxn(() async {
      return _isar.chapterRecordEntitys.put(chapterRecord);
    });
  }

  Future<ChapterRecordEntity?> findChapterRecord(
    int userId,
    int chapterId,
    ChapterReadingMode readingMode,
  ) async {
    // 鸿蒙没有 Isar，必须走 JSON 存储（之前漏了这个方法，导致阅读页报错）。
    if (isOhos) {
      return _json.findChapterRecord(userId, chapterId, readingMode);
    }
    return _isar.chapterRecordEntitys
        .filter()
        .userIdEqualTo(userId)
        .chapterIdEqualTo(chapterId)
        .readingModeEqualTo(readingMode)
        .findFirst();
  }

  Future<List<ChapterRecordEntity>> getAllChapterRecords() async {
    if (isOhos) {
      return _json.getAllChapterRecords();
    }
    return _isar.chapterRecordEntitys.where().findAll();
  }

  Future<List<Id>> putAllChapterRecords(
    List<ChapterRecordEntity> chapterRecords,
  ) async {
    if (isOhos) {
      return _json.putAllChapterRecords(chapterRecords);
    }
    return _isar.writeTxn(() async {
      return _isar.chapterRecordEntitys.putAll(chapterRecords);
    });
  }

  Future<void> clearChapterRecords() async {
    if (isOhos) {
      return _json.clearChapterRecords();
    }
    return _isar.writeTxn(() async {
      return _isar.chapterRecordEntitys.clear();
    });
  }
}
