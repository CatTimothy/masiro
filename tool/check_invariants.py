#!/usr/bin/env python3
"""本地回归护栏：检查容易改坏的关键约束。

只做静态检查，不需要 Flutter SDK。用法：
    python3 tool/check_invariants.py
退出码 0 = 全部通过，1 = 有失败项。
"""
import os
import re
import sys
from xml.etree import ElementTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
failures = []
checks = 0


def ok(name):
    global checks
    checks += 1
    print(f"  [OK]   {name}")


def bad(name, detail):
    global checks
    checks += 1
    failures.append(f"{name} :: {detail}")
    print(f"  [FAIL] {name} :: {detail}")


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        return f.read()


def exists(path):
    return os.path.exists(os.path.join(ROOT, path))


def check_file_exists(path, name):
    ok(name) if exists(path) else bad(name, f"缺少文件 {path}")


def check_contains(path, needle, name):
    if not exists(path):
        bad(name, f"缺少文件 {path}")
        return
    ok(name) if needle in read(path) else bad(name, f"{path} 里没有 {needle!r}")


def check_not_contains(path, needle, name):
    if not exists(path):
        bad(name, f"缺少文件 {path}")
        return
    if needle in read(path):
        bad(name, f"{path} 不应出现 {needle!r}")
    else:
        ok(name)


print("== 1. 关键文件存在性 ==")
for p in [
    "lib/misc/responsive.dart",
    "lib/misc/back_exit_handler.dart",
    "lib/misc/deep_link_handler.dart",
    "lib/misc/sign_in_notifier.dart",
    "lib/misc/home_revisit_notifier.dart",
    "lib/data/network/update_checker.dart",
    "lib/ui/screens/history/history_screen.dart",
    "lib/ui/screens/novel/image_viewer_screen.dart",
    "lib/ui/screens/settings/auto_sign_in_card.dart",
    "lib/ui/screens/settings/back_exit_card.dart",
    "lib/ui/screens/settings/update_card.dart",
    "android/app/src/shortcutsRelease/res/xml/shortcuts.xml",
    "android/app/src/shortcutsDebug/res/xml/shortcuts.xml",
    "android/app/src/main/res/values/strings_shortcuts.xml",
    "android/app/src/main/res/drawable/ic_shortcut_history.xml",
    "android/app/src/main/res/drawable/ic_shortcut_favorites.xml",
    "android/app/src/main/res/drawable/ic_shortcut_signin.xml",
    "android/app/src/main/res/drawable/launch_background.xml",
    "android/app/src/main/res/values/colors_launch.xml",
    "ios/MasiroShareExtension/ShareViewController.swift",
    "ios/MasiroShareExtension/Info.plist",
    "ios/MasiroShareExtension/MasiroShareExtension.entitlements",
    "lib/misc/desktop_shortcut.dart",
]:
    check_file_exists(p, p)

print("== 2. 快捷方式配置 ==")
shortcut_files = [
    ("android/app/src/shortcutsRelease/res/xml/shortcuts.xml", "com.qingnovel.masiro"),
    ("android/app/src/shortcutsDebug/res/xml/shortcuts.xml", "com.qingnovel.masiro.debug"),
]
for path, expected_pkg in shortcut_files:
    try:
        tree = ElementTree.parse(os.path.join(ROOT, path))
        shortcuts = tree.getroot().findall("shortcut")
        ids = [s.get("{http://schemas.android.com/apk/res/android}shortcutId") for s in shortcuts]
        if ids == ["history", "favorites", "signin", "tts_resume"]:
            ok(f"{path} 快捷方式顺序为 历史/收藏/签到/继续播放")
        else:
            bad(f"{path} 快捷方式顺序", f"实际为 {ids}")

        icons = [
            s.get("{http://schemas.android.com/apk/res/android}icon") or ""
            for s in shortcuts
        ]
        if all(i.startswith("@drawable/") for i in icons):
            ok(f"{path} 四个快捷方式都有自定义图标")
        else:
            bad(f"{path} 快捷方式图标", f"实际为 {icons}")

        intents = [i for s in shortcuts for i in s.findall("intent")]
        datas = [i.get("{http://schemas.android.com/apk/res/android}data") for i in intents]
        expected = ["masiro://history", "masiro://favorites", "masiro://signin", "masiro://tts/control?command=resume"]
        if datas == expected:
            ok(f"{path} 快捷方式深链地址正确")
        else:
            bad(f"{path} 快捷方式深链", f"实际为 {datas}")

        packages = [i.get("{http://schemas.android.com/apk/res/android}targetPackage") for i in intents]
        classes = [i.get("{http://schemas.android.com/apk/res/android}targetClass") for i in intents]
        if packages and all(p == expected_pkg for p in packages):
            ok(f"{path} targetPackage={expected_pkg}")
        else:
            bad(f"{path} targetPackage", f"实际为 {packages}")
        expected_classes = [
            "com.qingnovel.masiro.MainActivity",
            "com.qingnovel.masiro.MainActivity",
            "com.qingnovel.masiro.MainActivity",
            "com.qingnovel.masiro.TtsShortcutActivity",
        ]
        if classes == expected_classes:
            ok(f"{path} targetClass 指向真实入口")
        else:
            bad(f"{path} targetClass", f"实际为 {classes}")
    except Exception as e:  # noqa: BLE001
        bad(f"解析 {path}", str(e))

check_contains(
    "android/app/src/main/AndroidManifest.xml",
    "android.app.shortcuts",
    "Manifest 挂载了 shortcuts",
)
check_contains(
    "android/app/src/main/AndroidManifest.xml",
    'android:scheme="masiro"',
    "Manifest 注册了 masiro scheme",
)
check_not_contains(
    "android/app/src/main/AndroidManifest.xml",
    'android:taskAffinity=""',
    "不能把分享目标压进本应用任务栈",
)
check_contains(
    "android/app/src/main/kotlin/com/qingnovel/masiro/MainActivity.kt",
    "FLAG_ACTIVITY_NEW_TASK",
    "Android 分享目标使用独立任务栈",
)
check_contains(
    "android/app/src/main/AndroidManifest.xml",
    "android:host=\"masiro.moe\"",
    "Manifest 识别 masiro.moe",
)
check_contains(
    "android/app/src/main/AndroidManifest.xml",
    "android.intent.action.SEND",
    "Android 支持从系统分享面板接收链接",
)

print("== 3. 防止改坏的关键约束 ==")
check_not_contains(
    "android/app/src/main/kotlin/com/qingnovel/masiro/MainActivity.kt",
    "killProcess",
    "退出不再强杀进程（否则有闪退观感）",
)
check_contains(
    "lib/misc/back_exit_handler.dart",
    "close()",
    "退出前关闭 Isar 释放文件锁",
)
check_contains(
    "lib/misc/back_exit_handler.dart",
    "canPop()",
    "返回键优先返回上一页",
)
check_contains(
    "lib/misc/back_exit_handler.dart",
    "'/home'",
    "只有首页触发连按两次退出",
)
check_contains(
    "lib/data/repository/user_repository.dart",
    "User-Agent",
    "自动签到请求带 User-Agent（避免 403）",
)
check_contains(
    "lib/data/repository/user_repository.dart",
    "millisecondsSinceEpoch",
    "签到时间戳使用毫秒",
)
check_not_contains(
    "lib/data/repository/user_repository.dart",
    "switchCurrentUser(user.userId);\n        // 任意页面",
    "自动签到不再切换全局账号",
)
check_contains(
    "lib/di/get_it.dart",
    "inspector: !kReleaseMode",
    "release 包关闭 Isar inspector",
)
check_contains(
    "lib/di/get_it.dart",
    "MemCacheStore",
    "HTTP 缓存使用内存存储",
)
check_contains(
    "lib/misc/deep_link_handler.dart",
    "RoutePath.home",
    "快捷方式先回首页再跳转",
)
check_contains(
    "android/app/src/main/kotlin/com/qingnovel/masiro/MainActivity.kt",
    "intent = Intent()",
    "启动 intent 用完即清，避免复用",
)
check_contains(
    "lib/ui/screens/novel/image_viewer_screen.dart",
    "mimeType",
    "保存图片传 mimeType（否则变 .txt）",
)
check_contains(
    "lib/ui/screens/novel/novel_screen.dart",
    "toUrl()",
    "历史封面存绝对地址",
)
check_contains(
    "lib/ui/screens/reader/top_bar.dart",
    "scrolledUnderElevation: 0",
    "阅读顶栏滚动不变深",
)
check_contains(
    "lib/ui/screens/reader/bottom_bar.dart",
    "colorScheme.surface",
    "阅读底栏与安全区同色",
)
check_contains(
    "lib/ui/screens/more/sign_in_card.dart",
    "FittedBox",
    "签到标题单行不换行",
)
check_contains(
    "lib/ui/screens/more/more_screen.dart",
    "isBigScreen",
    "更多页区分大屏与手机横屏",
)
check_contains(
    "lib/ui/widgets/router_outlet_with_nav_bar.dart",
    "notifyHomeRevisited",
    "回到首页会通知刷新",
)
check_contains(
    "lib/data/repository/preferences_repository.dart",
    "?? false",
    "启动恢复分页开关默认关闭",
)
check_contains(
    "lib/ui/screens/home/home_screen.dart",
    "_sessionTabId",
    "首页分页有会话内记忆（切走再回来保持）",
)
check_contains(
    "lib/main.dart",
    "RoutePath.login",
    "未登录时初始页面为登录页",
)
check_contains(
    "lib/misc/router.dart",
    "cookies.isEmpty ? RoutePath.login : null",
    "首页在未登录时重定向到登录页",
)

print("== 3.1 稳定性约束（破坏性场景） ==")
check_contains(
    "lib/data/repository/user_repository.dart",
    "connectTimeout",
    "签到请求有连接超时（弱网不无限等待）",
)
check_contains(
    "lib/data/network/update_checker.dart",
    "connectTimeout",
    "检查更新有连接超时",
)
check_contains(
    "lib/data/network/update_checker.dart",
    "isNewer",
    "版本比较对异常输入安全",
)
check_contains(
    "lib/ui/screens/home/home_screen.dart",
    "catch",
    "首页后台任务有异常兜底",
)
check_contains(
    "lib/misc/deep_link_handler.dart",
    "tryParse",
    "深链地址解析容错",
)
check_contains(
    "lib/data/repository/preferences_repository.dart",
    "take(50)",
    "阅读历史有上限，避免无限增长",
)
check_contains(
    "lib/data/repository/preferences_repository.dart",
    "catch (_)",
    "偏好 JSON 损坏时不崩溃",
)
check_contains(
    "lib/ui/screens/history/history_screen.dart",
    "isEmpty",
    "历史页空数据有占位提示",
)
check_contains(
    "lib/ui/screens/novel/image_viewer_screen.dart",
    "catch",
    "图片保存失败有兜底",
)
check_contains(
    "lib/misc/back_exit_handler.dart",
    "try",
    "关闭数据库失败不影响退出",
)

check_contains(
    "lib/misc/debug_tools.dart",
    "kDebugMode || bool.fromEnvironment('MASIRO_DEBUG_TOOLS')",
    "调试工具仅 debug 包或显式开启时可见",
)
check_file_exists("README.md", "README 存在")
check_file_exists("docs/release-notes-1.0.0.md", "1.0.0 发布说明存在")
check_contains("README.md", "### 支持平台", "README 含支持平台章节")
check_contains(
    ".github/workflows/release.yaml",
    "target-platform android-arm64",
    "发布工作流按 ABI 分别构建",
)
check_not_contains(
    ".github/workflows/release.yaml",
    "flutter build apk --release --split-per-abi",
    "发布工作流不再用 split-per-abi（避免 ABI 内部版本号偏移）",
)
check_contains(
    ".github/workflows/release.yaml",
    "gh release edit",
    "发布后通过 gh 写入 Release 正文",
)
check_contains(
    ".github/workflows/release.yaml",
    "linux/packaging/build_deb.sh",
    "发布工作流构建 Linux 安装包",
)
check_contains(
    ".github/workflows/release.yaml",
    "macos/packaging/build_dmg.sh",
    "发布工作流构建 macOS 安装盘",
)
check_contains(
    ".github/workflows/release.yaml",
    "windows/installer/build.ps1",
    "发布工作流构建 Windows 安装器",
)
check_contains(
    ".github/workflows/release.yaml",
    "Compress-Archive",
    "发布工作流保留 Windows zip 压缩包",
)
check_contains(
    ".github/workflows/release.yaml",
    "linux-x64.zip",
    "发布工作流保留 Linux zip 压缩包",
)
check_contains(
    ".github/workflows/release.yaml",
    "macos-unsigned.zip",
    "发布工作流保留 macOS zip 压缩包",
)

print("== 3.2 鸿蒙适配 ==")
check_file_exists("ohos/AppScope/app.json5", "鸿蒙工程存在")
check_contains(
    "ohos/AppScope/app.json5",
    "com.qingnovel.masiro.harmony",
    "鸿蒙包名使用 .harmony 后缀",
)
check_contains("ohos/entry/src/main/module.json5", '"tablet"', "声明平板设备")
check_contains("ohos/entry/src/main/module.json5", '"2in1"', "声明 2in1/PC 设备")
check_file_exists(
    "ohos/AppScope/resources/zh_CN/element/string.json",
    "中文应用名资源存在",
)
check_contains(
    "ohos/AppScope/resources/zh_CN/element/string.json",
    "真白萌",
    "中文应用名为真白萌",
)
check_contains(
    "ohos/AppScope/resources/en_US/element/string.json",
    "masiro",
    "英文应用名为 masiro",
)
check_contains("lib/misc/platform.dart", "isOhos", "平台判断包含鸿蒙")
check_contains(
    "lib/misc/platform.dart",
    "Platform.isAndroid || Platform.isIOS || isOhos",
    "鸿蒙归入移动端",
)
check_file_exists(
    "lib/data/database/json/json_store.dart",
    "鸿蒙 JSON 存储存在",
)
check_contains("lib/di/get_it.dart", "JsonStore.instance.init", "鸿蒙启动初始化 JSON 存储")
check_contains("lib/main.dart", "BootstrapLoadingApp", "启动占位页存在")
check_contains("lib/main.dart", "BootstrapErrorApp", "启动失败兜底页存在")
check_contains(
    ".github/workflows/harmonyos.yml",
    "add_ohos_deps.py",
    "鸿蒙构建用脚本补 OHOS 依赖",
)
check_file_exists("tool/add_ohos_deps.py", "OHOS 依赖脚本存在")
check_file_exists(
    "ohos/entry/src/main/resources/base/profile/shortcuts_config.json",
    "鸿蒙快捷方式配置存在",
)
check_contains(
    "ohos/entry/src/main/module.json5",
    "ohos.ability.shortcuts",
    "鸿蒙模块声明快捷方式",
)
check_contains(
    "tool/add_ohos_deps.py",
    "path_provider_ohos",
    "脚本包含 path_provider_ohos",
)

print("== 4. 调试门禁 ==")
check_contains("lib/misc/debug_tools.dart", "kDebugMode", "调试工具默认只在 debug 构建开启")
check_contains(
    "lib/misc/debug_tools.dart",
    "MASIRO_DEBUG_TOOLS",
    "仅显式传入调试 define 才允许测试包开启调试工具",
)
check_contains(
    "lib/ui/screens/logs/logs_screen.dart",
    "if (showDebugTools) ...[",
    "日志页调试菜单统一受 showDebugTools 控制",
)
check_contains(
    "lib/ui/screens/logs/logs_screen.dart",
    "showDebugTools && value == 'dumpAnnouncement'",
    "日志页调试动作也受 showDebugTools 控制",
)
for release_workflow in [
    ".github/workflows/release.yaml",
    ".github/workflows/release-selected.yml",
    ".github/workflows/package-desktop.yml",
]:
    check_not_contains(
        release_workflow,
        "MASIRO_DEBUG_TOOLS",
        f"{release_workflow} 不得给 release 包注入调试工具",
    )

print("== 无 WebView 版 ==")
sys.path.insert(0, os.path.join(ROOT, "tool"))
sys.dont_write_bytecode = True
from prepare_no_webview import COPY, OVERLAY, uncovered_webview_files  # noqa: E402

uncovered = uncovered_webview_files()
if uncovered:
    bad(
        "引用 WebView 的文件都有无 WebView 替代",
        f"{', '.join(uncovered)} 需要在 tool/prepare_no_webview.py 里处理",
    )
else:
    ok("引用 WebView 的文件都有无 WebView 替代")
for template in COPY:
    check_file_exists(f"{OVERLAY.relative_to(ROOT)}/{template}", f"模板存在：{template}")

print("== 5. 版本一致性 ==")
pubspec = read("pubspec.yaml")
m = re.search(r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+(\d+)", pubspec, re.M)
app_ver = read("lib/misc/app_version.dart")
mv = re.search(r"appVersion\s*=\s*'([0-9]+\.[0-9]+\.[0-9]+)'", app_ver)
if m and mv:
    if m.group(1) == mv.group(1):
        ok(f"pubspec 与 app_version 版本一致（{m.group(1)}）")
    else:
        bad("版本不一致", f"pubspec={m.group(1)} app_version={mv.group(1)}")
else:
    bad("版本解析", "无法解析 pubspec 或 app_version")

print()
print(f"共 {checks} 项检查，失败 {len(failures)} 项")
if failures:
    print("\n失败明细：")
    for f in failures:
        print(f"  - {f}")
    sys.exit(1)
print("全部通过 ✅")
