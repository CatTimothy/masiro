import 'dart:convert';

import 'package:masiro/data/network/home_sections_parser.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 首页已固定的板块/随机推荐快照。按账号保存在设备本地，不参与 WebDAV 同步。
class HomePageCacheData {
  const HomePageCacheData({
    this.sections = HomeSections.empty,
    this.randomItems = const <RecentUpdateItem>[],
  });

  factory HomePageCacheData.fromJson(Map<String, dynamic> json) {
    final sectionsRaw = json['sections'];
    final randomRaw = json['randomItems'];
    return HomePageCacheData(
      sections: sectionsRaw is Map
          ? HomeSections.fromJson(Map<String, dynamic>.from(sectionsRaw))
          : HomeSections.empty,
      randomItems: <RecentUpdateItem>[
        if (randomRaw is List)
          for (final value in randomRaw)
            if (value is Map)
              RecentUpdateItem.fromCacheJson(Map<String, dynamic>.from(value)),
      ],
    );
  }

  final HomeSections sections;
  final List<RecentUpdateItem> randomItems;

  Map<String, Object?> toJson() => <String, Object?>{
        'sections': sections.toJson(),
        'randomItems': [
          for (final item in randomItems) item.toCacheJson(),
        ],
      };
}

class HomePageCacheStore {
  const HomePageCacheStore();

  static const String keyPrefix = 'home_page_cache_v1_';

  static String keyFor(int accountId) => '$keyPrefix$accountId';

  Future<HomePageCacheData?> load(int accountId) async {
    if (accountId <= 0) {
      return null;
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyFor(accountId));
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }
      return HomePageCacheData.fromJson(
        Map<String, dynamic>.from(decoded),
      );
    } catch (_) {
      // 缓存损坏时按没有缓存处理，后续会重新抓取并覆盖。
      return null;
    }
  }

  Future<void> save(int accountId, HomePageCacheData data) async {
    if (accountId <= 0) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyFor(accountId), jsonEncode(data.toJson()));
  }
}
