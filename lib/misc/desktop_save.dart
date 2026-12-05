import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

/// 桌面端保存文件：弹出系统"另存为"对话框，由用户选择位置。
/// 返回实际保存路径；用户取消时返回 null。
Future<String?> saveBytesWithPicker({
  required String suggestedName,
  required Uint8List bytes,
  required String mimeType,
  required String extension,
}) async {
  final location = await getSaveLocation(
    suggestedName: suggestedName,
    acceptedTypeGroups: [
      XTypeGroup(label: extension.toUpperCase(), extensions: [extension]),
    ],
  );
  if (location == null) {
    return null;
  }
  final path = location.path;
  await XFile.fromData(
    bytes,
    mimeType: mimeType,
    name: suggestedName,
  ).saveTo(path);
  return path;
}
