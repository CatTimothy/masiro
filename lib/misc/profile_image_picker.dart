import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:masiro/misc/platform.dart';

/// 头像图片选择。鸿蒙没有 file_selector 实现，沿用 EntryAbility 的
/// DocumentViewPicker 通道；其他平台用 file_selector。
Future<Uint8List?> pickProfileImageBytes() async {
  if (isOhos) {
    try {
      const channel = MethodChannel('com.qingnovel.masiro/files');
      final path = await channel.invokeMethod<String>('pickFile');
      if (path == null || path.isEmpty) {
        return null;
      }
      final file = File(path);
      final bytes = await file.readAsBytes();
      try {
        await file.delete();
      } catch (_) {
        // 临时文件删除失败不影响读取。
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'images',
        extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'],
      ),
    ],
  );
  if (file == null) {
    return null;
  }
  return file.readAsBytes();
}
