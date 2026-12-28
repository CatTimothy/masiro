import 'package:shared_preferences/shared_preferences.dart';

/// Device-local cache for the message icon red dot on Home / Forum.
class NoticeBadgeCacheStore {
  const NoticeBadgeCacheStore();

  static const String prefix = 'notice_badge_cache_v1_';

  String _key(int userId) => '$prefix$userId';

  Future<bool?> load(int userId) async {
    if (userId <= 0) {
      return null;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey(_key(userId))) {
      return null;
    }
    return prefs.getBool(_key(userId));
  }

  Future<void> save(int userId, bool hasUnread) async {
    if (userId <= 0) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(userId), hasUnread);
  }
}
