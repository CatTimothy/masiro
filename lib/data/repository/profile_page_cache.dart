import 'dart:convert';

import 'package:masiro/data/repository/model/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 更多页个人资料的按账号快照。仅在本地保存，不参与 WebDAV 同步。
class ProfilePageCacheStore {
  const ProfilePageCacheStore();

  static const String keyPrefix = 'profile_page_cache_v1_';

  static String keyFor(int accountId) => '$keyPrefix$accountId';

  Future<Profile?> load(int accountId) async {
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
      return Profile.fromCacheJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(int accountId, Profile profile) async {
    if (accountId <= 0) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      keyFor(accountId),
      jsonEncode(profile.toCacheJson()),
    );
  }
}
