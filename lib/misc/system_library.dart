import 'dart:io';

import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/ui/widgets/system_library_dialog.dart';

/// 桌面系统里需要另外安装的运行库或命令。
///
/// 缺少时只停用对应功能，不影响应用启动。直接链接进程序的库（GTK 等）
/// 缺少时进程起不来，应用内无法提醒，不在此列。
enum SystemLibrary {
  /// 所有朗读来源最后都经 libmpv 播放。
  mpv,

  /// Linux 系统语音的合成引擎。
  espeak,

  /// 打开下载好的更新文件。
  xdgOpen,
}

enum _Distro { debian, fedora, arch, suse }

const _packages = <SystemLibrary, Map<_Distro, String>>{
  SystemLibrary.mpv: {
    _Distro.debian: 'libmpv2',
    _Distro.fedora: 'mpv-libs',
    _Distro.arch: 'mpv',
    _Distro.suse: 'libmpv2',
  },
  SystemLibrary.espeak: {
    _Distro.debian: 'espeak-ng',
    _Distro.fedora: 'espeak-ng',
    _Distro.arch: 'espeak-ng',
    _Distro.suse: 'espeak-ng',
  },
  SystemLibrary.xdgOpen: {
    _Distro.debian: 'xdg-utils',
    _Distro.fedora: 'xdg-utils',
    _Distro.arch: 'xdg-utils',
    _Distro.suse: 'xdg-utils',
  },
};

/// 检查系统库，并在缺少时提醒安装。
class SystemLibraries {
  SystemLibraries._();

  static Object? _audioError;
  static StackTrace? _audioStackTrace;

  static Object? get audioError => _audioError;
  static StackTrace? get audioStackTrace => _audioStackTrace;

  /// 初始化桌面音频后端；失败时记下原因，不抛出。
  static void initializeAudio() {
    if (!Platform.isWindows && !Platform.isLinux) {
      return;
    }
    try {
      JustAudioMediaKit.ensureInitialized(windows: true, linux: true);
      _audioError = null;
      _audioStackTrace = null;
    } catch (error, stackTrace) {
      _audioError = error;
      _audioStackTrace = stackTrace;
    }
  }

  static bool isMissing(SystemLibrary library) => switch (library) {
        // libmpv 只在启动时加载一次，安装后要重启才生效。
        SystemLibrary.mpv => _audioError != null,
        SystemLibrary.espeak => Platform.isLinux &&
            !hasExecutable('espeak-ng') &&
            !hasExecutable('espeak'),
        SystemLibrary.xdgOpen => Platform.isLinux && !hasExecutable('xdg-open'),
      };

  /// 启动后提醒一次；勾选「不再提醒」后只在用到时提醒。
  static Future<void> maybeRemindOnStartup() async {
    final prefs = PreferencesRepository();
    if (prefs.systemLibraryDontRemind) {
      return;
    }
    final missing = SystemLibrary.values.where(isMissing).toList();
    final context = appRootNavigatorKey.currentContext;
    if (missing.isEmpty || context == null || !context.mounted) {
      return;
    }
    final dontRemind = await showSystemLibraryDialog(
      context,
      missing: missing,
      installCommand: installCommand(missing),
      showDontRemind: true,
    );
    if (dontRemind) {
      await prefs.setSystemLibraryDontRemind(true);
    }
  }

  /// 当前发行版的安装命令；认不出来时返回 `null`。
  static String? installCommand(List<SystemLibrary> libraries) {
    if (!Platform.isLinux) {
      return null;
    }
    try {
      return installCommandFor(
        libraries,
        File('/etc/os-release').readAsStringSync(),
      );
    } on FileSystemException {
      return null;
    }
  }
}

/// 在 PATH 里查找命令。不调用 `which`：精简系统里它也可能没有。
bool hasExecutable(String name, {String? path}) {
  final directories = (path ?? Platform.environment['PATH'] ?? '').split(':');
  return directories
      .where((directory) => directory.isNotEmpty)
      .any((directory) => File('$directory/$name').existsSync());
}

/// 按 os-release 的 `ID` / `ID_LIKE` 选择安装命令。
String? installCommandFor(List<SystemLibrary> libraries, String osRelease) {
  final distro = _parseDistro(osRelease);
  if (distro == null || libraries.isEmpty) {
    return null;
  }
  final packages =
      libraries.map((library) => _packages[library]![distro]!).join(' ');
  final install = switch (distro) {
    _Distro.debian => 'sudo apt install',
    _Distro.fedora => 'sudo dnf install',
    _Distro.arch => 'sudo pacman -S',
    _Distro.suse => 'sudo zypper install',
  };
  return '$install $packages';
}

_Distro? _parseDistro(String osRelease) {
  final ids = <String>{};
  for (final line in osRelease.split('\n')) {
    final match = RegExp(r'^(?:ID|ID_LIKE)=(.*)$').firstMatch(line.trim());
    if (match != null) {
      ids.addAll(
        match.group(1)!.replaceAll(RegExp('["\']'), '').toLowerCase().split(' '),
      );
    }
  }
  if (ids.contains('debian') || ids.contains('ubuntu')) {
    return _Distro.debian;
  }
  if (ids.contains('fedora')) {
    return _Distro.fedora;
  }
  if (ids.contains('arch')) {
    return _Distro.arch;
  }
  if (ids.any((id) => id.contains('suse'))) {
    return _Distro.suse;
  }
  return null;
}
