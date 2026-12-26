import 'package:injectable/injectable.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/profile.dart';
import 'package:masiro/data/repository/profile_page_cache.dart';
import 'package:masiro/di/get_it.dart';

@lazySingleton
class ProfileRepository {
  final _masiroRepository = getIt<MasiroRepository>();
  final _cache = const ProfilePageCacheStore();

  Profile? _cachedProfile;

  bool _needsRefresh = false;

  Future<int?> _currentUserId() async {
    try {
      return (await getIt<UserDao>().getCurrentUser())?.userId;
    } catch (_) {
      return null;
    }
  }

  Future<Profile?> getCachedProfile() async {
    if (_cachedProfile != null) {
      return _cachedProfile;
    }
    final userId = await _currentUserId();
    if (userId == null) {
      return null;
    }
    final cached = await _cache.load(userId);
    if (cached != null) {
      _cachedProfile = cached;
    }
    return cached;
  }

  Future<Profile> getProfile() async {
    if (_needsRefresh) {
      return refreshProfile();
    }
    final cached = await getCachedProfile();
    if (cached != null) {
      return cached;
    }
    final profile = await _masiroRepository.getProfile();
    _cachedProfile = profile;
    await _saveProfile(profile);
    return profile;
  }

  Future<Profile> refreshProfile() async {
    final profile = await _masiroRepository.getProfile();
    _cachedProfile = profile;
    _needsRefresh = false;
    await _saveProfile(profile);
    return profile;
  }

  Future<void> _saveProfile(Profile profile) async {
    final userId = await _currentUserId();
    if (userId != null) {
      await _cache.save(userId, profile);
    }
  }

  /// 切换账号后必须清掉，否则会一直显示上一个账号的资料。
  void clearCache() {
    _cachedProfile = null;
    _needsRefresh = false;
  }

  void setNeedsRefresh(bool needsRefresh) {
    _needsRefresh = needsRefresh;
  }
}
