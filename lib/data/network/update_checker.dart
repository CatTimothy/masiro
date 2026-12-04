import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:masiro/misc/app_version.dart';

/// GitHub Release 上的一条更新信息。
class AppUpdate {
  const AppUpdate({required this.version, required this.downloadUrl});

  final String version;
  final String downloadUrl;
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
    String? url;
    final assets = data['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is! Map) {
          continue;
        }
        final name = (asset['name'] as String? ?? '').toLowerCase();
        if (name.endsWith('.apk')) {
          url = asset['browser_download_url'] as String?;
          break;
        }
      }
    }
    url ??= data['html_url'] as String?;
    if (url == null) {
      return null;
    }
    return AppUpdate(version: tag, downloadUrl: url);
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
