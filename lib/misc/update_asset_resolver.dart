import 'dart:io';

import 'package:flutter/services.dart';
import 'package:masiro/data/network/update_checker.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/update_build_variant.dart';

/// 按当前平台、Flutter 版本和桌面构建形态选择对应的 Release 资产。
class UpdateAssetResolver {
  UpdateAssetResolver._();

  static const _channel = MethodChannel('com.qingnovel.masiro/files');

  static Future<AppUpdateAsset?> resolve(AppUpdate update) async {
    final assets = update.assets;

    AppUpdateAsset? find(String suffix) {
      for (final asset in assets) {
        if (asset.name.endsWith(suffix)) {
          return asset;
        }
      }
      return null;
    }

    if (isAndroid) {
      if (updateFlutter327Build) {
        return find('-android-universal-flutter327.apk');
      }
      final abi = await _androidAbi();
      if (abi != null) {
        final asset = find('-android-$abi.apk');
        if (asset != null) {
          return asset;
        }
      }
      return find('-android-universal.apk');
    }

    if (isOhos) {
      return find('-harmonyos-unsigned.hap');
    }
    if (isIOS) {
      return find('-ios-unsigned.zip');
    }
    if (Platform.isWindows) {
      return find(
        updateNoWebViewBuild
            ? '-windows-x64-no-webview-setup.exe'
            : '-windows-x64-setup.exe',
      );
    }
    if (Platform.isLinux) {
      return find(
        updateNoWebViewBuild
            ? '-linux-amd64-no-webview.deb'
            : '-linux-amd64.deb',
      );
    }
    if (Platform.isMacOS) {
      return find(
        updateNoWebViewBuild
            ? '-macos-unsigned-no-webview.dmg'
            : '-macos-unsigned.dmg',
      );
    }
    return null;
  }

  static Future<String?> _androidAbi() async {
    try {
      return await _channel.invokeMethod<String>('androidAbi');
    } catch (_) {
      return null;
    }
  }
}
