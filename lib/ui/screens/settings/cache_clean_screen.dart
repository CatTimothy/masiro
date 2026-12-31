import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/repository/image_cache_cleaner.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/image_cache.dart';
import 'package:masiro/misc/offline_download.dart';
import 'package:masiro/misc/reader_font.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 缓存分类与清理。
///
/// 只清理“可再生成”的数据：图片缓存、阅读纸张图片、日志、临时导出文件。
/// 数据库（书架/进度）只显示占用，不提供清理。
class CacheCleanScreen extends StatefulWidget {
  const CacheCleanScreen({super.key});

  @override
  State<CacheCleanScreen> createState() => _CacheCleanScreenState();
}

class _CacheCleanScreenState extends State<CacheCleanScreen> {
  var _loading = true;
  var _sizes = <String, int>{};

  /// 手动下载的小说：不算缓存，只能在下载管理里删除。
  var _downloadedSize = 0;
  final _prefs = PreferencesRepository();
  late bool _autoCleanImageCache;
  late int _autoCleanImageSeconds;
  late bool _keepAvatarCache;

  static const _otherImageLabel = '其他图片缓存';
  static const _avatarImageLabel = '头像缓存';

  static const _intervalOptions = <(int, String)>[
    (6 * 60 * 60, 'sixHours'),
    (12 * 60 * 60, 'twelveHours'),
    (24 * 60 * 60, 'oneDay'),
    (3 * 24 * 60 * 60, 'threeDays'),
    (7 * 24 * 60 * 60, 'sevenDays'),
    (15 * 24 * 60 * 60, 'fifteenDays'),
    (30 * 24 * 60 * 60, 'thirtyDays'),
  ];

  @override
  void initState() {
    super.initState();
    _autoCleanImageCache = _prefs.autoCleanImageCache;
    _autoCleanImageSeconds = _prefs.autoCleanImageCacheSeconds;
    _keepAvatarCache = _prefs.keepAvatarCacheOnAutoClean;
    _measure();
  }

  Future<void> _pickImageCacheInterval() async {
    final localizations = context.localizations();
    final selected = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(localizations.autoCleanImageInterval),
        children: [
          for (final (seconds, key) in _intervalOptions)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(seconds),
              child: Row(
                children: [
                  Expanded(child: Text(_intervalLabel(key))),
                  if (seconds == _autoCleanImageSeconds)
                    const Icon(Icons.check_rounded),
                ],
              ),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() => _autoCleanImageSeconds = selected);
    await _prefs.setAutoCleanImageCacheSeconds(selected);
    await ImageCacheCleaner.runIfDue(force: true);
  }

  String _intervalLabel(String key) {
    final localizations = context.localizations();
    return switch (key) {
      'sixHours' => localizations.sixHours,
      'twelveHours' => localizations.twelveHours,
      'oneDay' => localizations.oneDay,
      'threeDays' => localizations.threeDays,
      'sevenDays' => localizations.sevenDays,
      'fifteenDays' => localizations.fifteenDays,
      'thirtyDays' => localizations.thirtyDays,
      _ => localizations.sevenDays,
    };
  }

  String _intervalValue() {
    for (final (seconds, key) in _intervalOptions) {
      if (seconds == _autoCleanImageSeconds) {
        return _intervalLabel(key);
      }
    }
    return _intervalLabel('sevenDays');
  }

  Future<Directory> _support() => getApplicationSupportDirectory();

  Future<Directory> _temp() => getTemporaryDirectory();

  Future<Directory> _imageCacheDirectory(ImageCacheKind kind) async {
    final temp = await _temp();
    return Directory(
      p.join(temp.path, imageCacheManagerFor(kind).config.cacheKey),
    );
  }

  /// 清空一个图片缓存类别：先走 CacheManager，再把目录里的遗留文件删干净。
  /// 仅删除该类别自己的 cacheKey 目录内容，不碰头像/普通图片的另一类。
  Future<bool> _clearImageCache(ImageCacheKind kind) async {
    final dir = await _imageCacheDirectory(kind);
    final before = await _dirSize(dir);
    final manager = imageCacheManagerFor(kind);
    try {
      await manager.emptyCache();
    } catch (_) {
      // 即使 CacheManager 索引清理失败，仍继续清理真实目录。
    }
    try {
      if (await dir.exists()) {
        await for (final entity in dir.list(followLinks: false)) {
          try {
            await entity.delete(recursive: true);
          } catch (_) {
            // 单个文件被占用时继续试其它文件，最后以真实目录大小判断结果。
          }
        }
      }
    } catch (_) {
      // 目录不存在或遍历失败时由下面的 after 判断。
    }
    await ImageCacheCleaner.clearUsage(kind: kind);
    final after = await _dirSize(dir);
    if (getIt.isRegistered<Logger>()) {
      getIt<Logger>().i(
        'image cache clear kind=${kind.name} dir=${dir.path} '
        'before=$before after=$after',
      );
    }
    return after == 0;
  }

  Future<int> _dirSize(Directory dir) async {
    if (!await dir.exists()) {
      return 0;
    }
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {
          // 忽略单个文件读取失败
        }
      }
    }
    return total;
  }

  Future<void> _measure() async {
    final support = await _support();
    final temp = await _temp();
    final otherImageDir = Directory(
      p.join(temp.path, imageCacheManagerFor(ImageCacheKind.other).config.cacheKey),
    );
    final avatarImageDir = Directory(
      p.join(temp.path, imageCacheManagerFor(ImageCacheKind.avatar).config.cacheKey),
    );
    // 数据库只统计 isar 文件。鸿蒙/桌面上 isar 不一定直接在支持目录根下，
    // 所以递归找（日志在 files/logs，不会被算进来）。
    var dbSize = 0;
    // isar 在不同平台可能落在支持目录或文档目录，两个都扫。
    final documents = await getApplicationDocumentsDirectory();
    for (final root in [support, documents]) {
      if (!await root.exists()) {
        continue;
      }
      await for (final entity
          in root.list(recursive: true, followLinks: false)) {
        // 鸿蒙用 JSON 存储（masiro_store.json），其它平台用 isar
        if (entity is File &&
            (entity.path.endsWith('.isar') ||
                entity.path.endsWith('masiro_store.json'))) {
          try {
            dbSize += await entity.length();
          } catch (_) {
            // 忽略读取失败
          }
        }
      }
    }
    final offline = await OfflineDownloadManager.instance.storageUsage();
    final sizes = <String, int>{
      _otherImageLabel: await _dirSize(otherImageDir),
      _avatarImageLabel: await _dirSize(avatarImageDir),
      '背景图片': await _dirSize(Directory(p.join(support.path, 'reader_paper'))),
      '字体缓存': await _dirSize(Directory(p.join(support.path, 'reader_fonts'))) +
          await _dirSize(Directory(p.join(support.path, 'app_fonts'))),
      '小说缓存': offline.autoSaved,
      '日志': await _dirSize(Directory(p.join(support.path, 'logs'))),
      '数据库': dbSize,
    };
    if (!mounted) {
      return;
    }
    setState(() {
      _sizes = sizes;
      _downloadedSize = offline.downloaded;
      _loading = false;
    });
  }

  String _mb(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).toStringAsFixed(0)} KB'
      : '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

  Future<void> _clear(String label) async {
    final support = await _support();
    switch (label) {
      case _otherImageLabel:
        if (!await _clearImageCache(ImageCacheKind.other)) {
          if (mounted) {
            context.localizations().errorUnknown.toast();
          }
          return;
        }
      case _avatarImageLabel:
        if (!await _clearImageCache(ImageCacheKind.avatar)) {
          if (mounted) {
            context.localizations().errorUnknown.toast();
          }
          return;
        }
      case '背景图片':
        final dir = Directory(p.join(support.path, 'reader_paper'));
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      case '字体缓存':
        for (final name in ['reader_fonts', 'app_fonts']) {
          final dir = Directory(p.join(support.path, name));
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        }
        // 清掉字体文件后要把选择也重置，否则界面仍按“已注册的字体”显示，
        // 必须去设置里点删除才能恢复系统字体。
        final prefs = PreferencesRepository();
        await prefs.setReaderFontFilePath(null);
        await prefs.setReaderFontFamily('system');
        await prefs.setUiFontFilePath(null);
        await prefs.setUiFontFamily('system');
        readerFontFamilyNotifier.value = 'system';
        uiFontFamilyNotifier.value = 'system';
      case '小说缓存':
        await OfflineDownloadManager.instance.clearAutoSaved();
      case '日志':
        final dir = Directory(p.join(support.path, 'logs'));
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      default:
        return;
    }
    if (!mounted) {
      return;
    }
    // ignore: use_build_context_synchronously
    context.localizations().cacheCleared.toast();
    await _measure();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(localizations.cacheClean),
      ),
      body: _loading
          ? const Center(child: AppLoadingIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                for (final entry in _sizes.entries)
                  if (entry.key != '数据库')
                    Card(
                      child: switch (entry.key) {
                        _otherImageLabel => Column(
                            children: [
                              ListTile(
                                title: Text(localizations.otherImageCache),
                                subtitle: Text(_mb(entry.value)),
                                trailing: TextButton(
                                  onPressed: () => _clear(entry.key),
                                  child: Text(localizations.clear),
                                ),
                              ),
                              SwitchListTile(
                                title: Text(localizations.autoCleanImage),
                                subtitle: Text(localizations.autoCleanImageHint),
                                value: _autoCleanImageCache,
                                onChanged: (value) async {
                                  setState(() => _autoCleanImageCache = value);
                                  await _prefs.setAutoCleanImageCache(value);
                                  if (value) {
                                    await ImageCacheCleaner.runIfDue(force: true);
                                  }
                                },
                              ),
                              ListTile(
                                enabled: _autoCleanImageCache,
                                title: Text(localizations.autoCleanImageInterval),
                                trailing: Text(_intervalValue()),
                                onTap: _autoCleanImageCache
                                    ? _pickImageCacheInterval
                                    : null,
                              ),
                            ],
                          ),
                        _avatarImageLabel => Column(
                            children: [
                              ListTile(
                                title: Text(localizations.avatarCache),
                                subtitle: Text(_mb(entry.value)),
                                trailing: TextButton(
                                  onPressed: () => _clear(entry.key),
                                  child: Text(localizations.clear),
                                ),
                              ),
                              CheckboxListTile(
                                value: _keepAvatarCache,
                                title: Text(localizations.keepAvatarCache),
                                onChanged: (value) async {
                                  if (value == null) {
                                    return;
                                  }
                                  setState(() => _keepAvatarCache = value);
                                  await _prefs.setKeepAvatarCacheOnAutoClean(
                                    value,
                                  );
                                },
                              ),
                            ],
                          ),
                        _ => ListTile(
                            title: Text(
                              entry.key == '小说缓存'
                                  ? localizations.novelReadCache
                                  : entry.key,
                            ),
                            subtitle: Text(_mb(entry.value)),
                            trailing: TextButton(
                              onPressed: () => _clear(entry.key),
                              child: Text(localizations.clear),
                            ),
                          ),
                      },
                    ),
                Card(
                  child: ListTile(
                    title: Text(localizations.downloadedNovels),
                    subtitle: Text(
                      '${_mb(_downloadedSize)}\n'
                      '${localizations.downloadedNovelsHint}',
                    ),
                    isThreeLine: true,
                    trailing: TextButton(
                      onPressed: () async {
                        await context.push(RoutePath.downloads);
                        if (mounted) {
                          await _measure();
                        }
                      },
                      child: Text(localizations.manage),
                    ),
                  ),
                ),
                if (_sizes.containsKey('数据库'))
                  Card(
                    child: ListTile(
                      title: const Text('数据库（书架/进度）'),
                      subtitle: Text(_mb(_sizes['数据库'] ?? 0)),
                      trailing: const Text('不可清理'),
                    ),
                  ),
              ],
            ),
    );
  }
}
