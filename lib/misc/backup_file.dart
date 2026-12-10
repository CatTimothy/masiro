import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:masiro/misc/platform.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// 备份文件读写：选文件导入、保存成文件导出。
class BackupFile {
  BackupFile._();

  static const _extensions = ['txt', 'json', 'dsh', 'bak'];

  /// 让用户选一个备份文件，返回内容（取消返回 null）。
  static Future<String?> pick() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'backup', extensions: _extensions),
      ],
    );
    if (file == null) {
      return null;
    }
    return file.readAsString();
  }

  /// 保存备份到文件，返回保存位置（取消返回 null）。
  ///
  /// Android 走系统「另存为」；不支持时写到应用文档目录并调起系统分享，
  /// 用户可以再存到网盘/文件管理里。
  static Future<String?> save(String content, {String? name}) async {
    final fileName = name ?? 'masiro-backup-${_stamp()}.txt';
    try {
      final location = await getSaveLocation(suggestedName: fileName);
      if (location == null) {
        return null;
      }
      final file = XFile.fromData(
        utf8.encode(content),
        name: fileName,
        mimeType: 'text/plain',
      );
      await file.saveTo(location.path);
      return location.path;
    } catch (_) {
      final dir = await getApplicationDocumentsDirectory();
      final path = '${dir.path}/$fileName';
      await File(path).writeAsString(content);
      if (!isMobilePhone) {
        return path;
      }
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path, mimeType: 'text/plain')]),
      );
      return path;
    }
  }

  static String _stamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}';
  }
}
