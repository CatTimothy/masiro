import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:masiro/misc/app_version.dart';

/// GitHub Release 上的一个安装包资产。
class AppUpdateAsset {
  const AppUpdateAsset({
    required this.name,
    required this.downloadUrl,
    this.size,
    this.digest,
  });

  final String name;
  final String downloadUrl;
  final int? size;
  final String? digest;
}

/// GitHub Release 上的一条更新信息。
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.releaseUrl,
    required this.assets,
  });

  final String version;
  final String releaseUrl;
  final List<AppUpdateAsset> assets;
}

/// 通过 GitHub Releases 检查是否发布了更新的版本。
class UpdateChecker {
  static const _api =
      'https://api.github.com/repos/Qing-Novel/masiro/releases/latest';

  static final _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'masiro-app',
      },
    ),
  );

  /// 有新版本时返回更新信息，否则返回 null。
  static Future<AppUpdate?> check() async {
    final response = await _dio.get<Map<String, dynamic>>(
      _api,
      options: Options(validateStatus: (status) => status == 200),
    );
    final data = response.data;
    if (data == null) {
      return null;
    }
    final tag = (data['tag_name'] as String? ?? '').replaceFirst('v', '');
    if (tag.isEmpty || !isNewer(tag, appVersion)) {
      return null;
    }
    final releaseUrl = data['html_url'] as String? ?? '';
    final assets = <AppUpdateAsset>[];
    final rawAssets = data['assets'];
    if (rawAssets is List) {
      for (final raw in rawAssets) {
        if (raw is! Map) {
          continue;
        }
        final name = (raw['name'] as String? ?? '').trim();
        final url = (raw['browser_download_url'] as String? ?? '').trim();
        if (name.isEmpty || url.isEmpty) {
          continue;
        }
        assets.add(
          AppUpdateAsset(
            name: name,
            downloadUrl: url,
            size: raw['size'] is int ? raw['size'] as int : null,
            digest: raw['digest'] is String ? raw['digest'] as String : null,
          ),
        );
      }
    }
    if (releaseUrl.isEmpty && assets.isEmpty) {
      return null;
    }
    return AppUpdate(
      version: tag,
      releaseUrl: releaseUrl,
      assets: assets,
    );
  }

  /// 比较 x.y.z，忽略 build 号。
  @visibleForTesting
  static bool isNewer(String remote, String local) {
    final a = remote.split('.').map(int.tryParse).toList();
    final b = local.split('.').map(int.tryParse).toList();
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? (a[i] ?? 0) : 0;
      final y = i < b.length ? (b[i] ?? 0) : 0;
      if (x != y) {
        return x > y;
      }
    }
    return false;
  }
}
