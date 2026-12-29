import 'dart:io';

import 'package:flutter/services.dart';
import 'package:masiro/misc/platform.dart';

const _filesChannel = MethodChannel('com.qingnovel.masiro/files');

/// Android 直接交给系统 PackageInstaller，不经过通用文件选择器。
Future<void> installOrOpenUpdateFile(String path) async {
  if (isAndroid) {
    final installed = await _filesChannel.invokeMethod<bool>(
      'installApk',
      {'path': path},
    );
    if (installed != true) {
      throw const FileSystemException('系统没有接受安装请求');
    }
    return;
  }
  await openUpdateFile(path);
}

/// 其他平台只调用系统的“打开文件”动作，由用户选择已安装的软件。
Future<void> openUpdateFile(String path) async {
  if (isIOS || isOhos) {
    final opened = await _filesChannel.invokeMethod<bool>(
      'openFile',
      {'path': path},
    );
    if (opened != true) {
      throw const FileSystemException('系统没有可打开该文件的应用');
    }
    return;
  }

  if (Platform.isWindows) {
    await Process.start(
      'cmd',
      ['/c', 'start', '', path],
      runInShell: true,
    );
    return;
  }
  if (Platform.isMacOS) {
    await Process.start('open', [path]);
    return;
  }
  if (Platform.isLinux) {
    await Process.start('xdg-open', [path]);
    return;
  }
  throw const FileSystemException('当前平台不支持打开文件');
}
