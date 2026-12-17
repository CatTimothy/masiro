import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:archive/archive_io.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/platform.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// 备份文件读写：选文件导入、保存成文件导出。
class BackupFile {
  BackupFile._();

  static const _extensions = ['zip', 'txt', 'json', 'dsh', 'bak'];

  static const _innerName = 'backup.masiro';

  /// 最近一次导入时还原出来的自定义纸张图片路径。
  /// 导入流程里 prefs 会带着「旧设备上的绝对路径」覆盖掉它，
  /// 所以 BackupService.import 结束时要用这个值再写回一次。
  static String? restoredPaperImage;
  static String? restoredReaderFont;
  static String? restoredUiFont;
  static const _paperDirName = 'reader_paper';
  static const _readerFontDirName = 'reader_fonts';
  static const _uiFontDirName = 'app_fonts';

  /// 让用户选一个备份文件，返回内容（取消返回 null）。
  ///
  /// 鸿蒙上没有 file_selector 插件实现（MissingPluginException），
  /// 改走 EntryAbility 的 pickFile：用系统 DocumentViewPicker 选文件，
  /// 拷到缓存目录后把路径返回给 Dart 读取。
  static Future<String?> pick() async {
    final bytes = await _pickBytes();
    if (bytes == null) {
      return null;
    }
    // 压缩包：取出 backup.masiro，并恢复自定义纸张图片
    if (bytes.length > 2 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
      final archive = ZipDecoder().decodeBytes(bytes);
      String? content;
      for (final entry in archive) {
        if (!entry.isFile) {
          continue;
        }
        final data = entry.content as List<int>;
        if (entry.name == _innerName) {
          content = utf8.decode(data);
        } else if (entry.name.startsWith('$_paperDirName/')) {
          final restored = await _restorePaperImage(entry.name, data);
          if (restored != null) {
            restoredPaperImage = restored;
            await PreferencesRepository().setReaderPaperImage(restored);
          }
        } else if (entry.name.startsWith('$_readerFontDirName/') ||
            entry.name.startsWith('$_uiFontDirName/')) {
          final isReader = entry.name.startsWith('$_readerFontDirName/');
          final restored = await _restoreFont(
            isReader ? _readerFontDirName : _uiFontDirName,
            entry.name,
            data,
          );
          if (restored != null) {
            if (isReader) {
              restoredReaderFont = restored;
              await PreferencesRepository().setReaderFontFilePath(restored);
            } else {
              restoredUiFont = restored;
              await PreferencesRepository().setUiFontFilePath(restored);
            }
          }
        }
      }
      return content;
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  static Future<Uint8List?> _pickBytes() async {
    if (isOhos) {
      try {
        final path = await _filesChannel.invokeMethod<String>('pickFile');
        if (path == null || path.isEmpty) {
          return null;
        }
        final file = File(path);
        final bytes = await file.readAsBytes();
        try {
          await file.delete();
        } catch (_) {
          // 临时文件删除失败不影响导入。
        }
        return bytes;
      } catch (_) {
        return null;
      }
    }
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'backup', extensions: _extensions),
      ],
    );
    if (file == null) {
      return null;
    }
    return file.readAsBytes();
  }

  /// 把压缩包里的图片写回应用目录，返回新路径。
  static Future<String?> _restorePaperImage(
    String entryName,
    List<int> data,
  ) async {
    try {
      final dir = await getApplicationSupportDirectory();
      final paperDir = Directory('${dir.path}/$_paperDirName');
      if (!await paperDir.exists()) {
        await paperDir.create(recursive: true);
      }
      final name = entryName.split('/').last;
      final file = File('${paperDir.path}/$name');
      await file.writeAsBytes(data);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// 把压缩包里的字体写回应用目录，返回新路径。
  static Future<String?> _restoreFont(
    String dirName,
    String entryName,
    List<int> data,
  ) async {
    try {
      final dir = await getApplicationSupportDirectory();
      final fontDir = Directory('${dir.path}/$dirName');
      if (!await fontDir.exists()) {
        await fontDir.create(recursive: true);
      }
      final name = entryName.split('/').last;
      final file = File('${fontDir.path}/$name');
      await file.writeAsBytes(data);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// 保存备份到文件，返回保存位置（取消返回 null）。
  ///
  /// Android 走系统「另存为」；不支持时写到应用文档目录并调起系统分享，
  /// 用户可以再存到网盘/文件管理里。
  static Future<String?> save(
    String content, {
    String? name,
    bool includeFonts = true,
  }) async {
    final fileName = name ?? 'masiro-backup-${_stamp()}.zip';
    final bytes = await _pack(content, includeFonts: includeFonts);
    // 安卓/鸿蒙/iOS 都走系统「另存为」（与导出日志同一条原生通道）：
    // Android 用 ACTION_CREATE_DOCUMENT，鸿蒙用 DocumentViewPicker，
    // iOS 用 UIDocumentPickerViewController 导出到「文件」。
    if (isOhos || Platform.isAndroid || Platform.isIOS) {
      try {
        final saved = await _filesChannel.invokeMethod<String>(
          'saveWithPicker',
          {
            'name': fileName,
            'bytes': bytes,
            'mimeType': 'application/zip',
          },
        );
        return saved;
      } catch (_) {
        // 落到下面的兜底
      }
    }
    try {
      final location = await getSaveLocation(suggestedName: fileName);
      if (location == null) {
        return null;
      }
      final file = XFile.fromData(
        bytes,
        name: fileName,
        mimeType: 'application/zip',
      );
      await file.saveTo(location.path);
      return location.path;
    } catch (_) {
      final dir = await getApplicationDocumentsDirectory();
      final path = '${dir.path}/$fileName';
      await File(path).writeAsBytes(bytes);
      if (!isMobilePhone) {
        return path;
      }
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path, mimeType: 'application/zip')]),
      );
      return path;
    }
  }

  static const _filesChannel = MethodChannel('com.qingnovel.masiro/files');

  /// 打包：备份串 + 自定义纸张图片（如果有）。
  static Future<Uint8List> _pack(
    String content, {
    bool includeFonts = true,
  }) async {
    final archive = Archive()
      ..addFile(
        ArchiveFile(
          _innerName,
          utf8.encode(content).length,
          utf8.encode(content),
        ),
      );
    final paperPath = PreferencesRepository().readerPaperImage;
    if (paperPath != null) {
      final file = File(paperPath);
      if (await file.exists()) {
        final data = await file.readAsBytes();
        archive.addFile(
          ArchiveFile(
            '$_paperDirName/${paperPath.split('/').last}',
            data.length,
            data,
          ),
        );
      }
    }
    if (includeFonts) {
      for (final dirName in [_readerFontDirName, _uiFontDirName]) {
        final dir = Directory('${(await getApplicationSupportDirectory()).path}/$dirName');
        if (!await dir.exists()) {
          continue;
        }
        await for (final entity in dir.list()) {
          if (entity is! File) {
            continue;
          }
          final name = entity.path.split('/').last;
          final data = await entity.readAsBytes();
          archive.addFile(
            ArchiveFile('$dirName/$name', data.length, data),
          );
        }
      }
    }
    final zipped = ZipEncoder().encode(archive);
    return Uint8List.fromList(zipped ?? const <int>[]);
  }

  static String _stamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}';
  }
}
