import 'dart:convert';

import 'package:masiro/data/repository/model/read_position.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 最近一次 TTS 断点。快捷方式、桌面卡片和冷启动续播都读取这里。
class TtsBookmark {
  const TtsBookmark({
    required this.novelId,
    required this.chapterId,
    required this.userId,
    required this.novelTitle,
    required this.chapterTitle,
    required this.coverUrl,
    required this.position,
    required this.pageIndex,
    required this.segmentIndex,
    required this.updatedAt,
  });

  final int novelId;
  final int chapterId;
  final int userId;
  final String novelTitle;
  final String chapterTitle;
  final String coverUrl;
  final ReadPosition position;
  final int pageIndex;
  final int segmentIndex;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
        'novelId': novelId,
        'chapterId': chapterId,
        'userId': userId,
        'novelTitle': novelTitle,
        'chapterTitle': chapterTitle,
        'coverUrl': coverUrl,
        'position': <String, Object?>{
          'elementIndex': position.elementIndex,
          'elementTopOffset': position.elementTopOffset,
          'elementCharacterIndex': position.elementCharacterIndex,
          'articleCharacterIndex': position.articleCharacterIndex,
        },
        'pageIndex': pageIndex,
        'segmentIndex': segmentIndex,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  static TtsBookmark? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final positionJson = raw['position'];
    if (positionJson is! Map) return null;
    final elementIndex = positionJson['elementIndex'];
    final top = positionJson['elementTopOffset'];
    final elementCharacter = positionJson['elementCharacterIndex'];
    final articleCharacter = positionJson['articleCharacterIndex'];
    if (elementIndex is! num || top is! num) return null;
    final novelId = raw['novelId'];
    final chapterId = raw['chapterId'];
    final userId = raw['userId'];
    if (novelId is! num || chapterId is! num || userId is! num) return null;
    return TtsBookmark(
      novelId: novelId.toInt(),
      chapterId: chapterId.toInt(),
      userId: userId.toInt(),
      novelTitle: raw['novelTitle'] is String
          ? raw['novelTitle'] as String
          : '',
      chapterTitle: raw['chapterTitle'] is String
          ? raw['chapterTitle'] as String
          : '',
      coverUrl: raw['coverUrl'] is String ? raw['coverUrl'] as String : '',
      position: ReadPosition(
        elementIndex: elementIndex.toInt(),
        elementTopOffset: top.toDouble(),
        elementCharacterIndex:
            elementCharacter is num ? elementCharacter.toInt() : null,
        articleCharacterIndex:
            articleCharacter is num ? articleCharacter.toInt() : null,
      ),
      pageIndex: raw['pageIndex'] is num ? (raw['pageIndex'] as num).toInt() : 0,
      segmentIndex:
          raw['segmentIndex'] is num ? (raw['segmentIndex'] as num).toInt() : 0,
      updatedAt: DateTime.tryParse(raw['updatedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// TTS 断点的持久化入口。键名不带设备前缀，因此会随 appSettings 一起同步。
class TtsBookmarkStore {
  TtsBookmarkStore._();

  static final TtsBookmarkStore instance = TtsBookmarkStore._();
  static const String preferenceKey = 'tts_resume_bookmark_v1';

  Future<TtsBookmark?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(preferenceKey);
      if (raw == null || raw.isEmpty) return null;
      return TtsBookmark.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(TtsBookmark bookmark) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(preferenceKey, jsonEncode(bookmark.toJson()));
    } catch (_) {
      // 断点写入失败不应中断 TTS 播放。
    }
  }

  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(preferenceKey);
    } catch (_) {
      // 忽略清理失败。
    }
  }
}
