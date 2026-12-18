## 真白萌 2.0.1

2.0.1 是 2.0.0 的修复版本：修复 Android 正式版桌面长按快捷方式可能拉起测试版的问题。

### 一、修复

- **Android 快捷方式拉起测试版**：静态 `shortcuts.xml` 原来只写隐式 `masiro://` 链接，正式版/测试版都注册同一 scheme，系统可能解析到另一个包。现在按 **applicationId（包名）** 选择静态快捷方式资源：
  - 正式版 `targetPackage=com.qingnovel.masiro`；
  - 测试版 `targetPackage=com.qingnovel.masiro.debug`；
  - 两者 `targetClass` 都是当前真实类 `com.qingnovel.masiro.MainActivity`。
  调试包实际是 release buildType + `.debug` applicationId，`src/debug/res` 不会生效，所以 Gradle 按 `MASIRO_PACKAGE_SUFFIX` 选择 `shortcutsRelease` / `shortcutsDebug` 资源。
- 移除运行时的动态快捷方式覆盖，避免和静态快捷方式 ID 冲突或重复；CI 不变量同时校验两份资源的目标包和类名。
- 其余功能与 2.0.0 相同。

### 二、安装包

按平台选择，Android 同时提供 Flutter 3.29 与 3.27 两个版本：

| 文件 | 适用 |
| --- | --- |
| `masiro-v2.0.1-android-universal.apk` | Android 通用包（Flutter 3.29），新设备优先 |
| `masiro-v2.0.1-android-arm64-v8a.apk` | 绝大多数现代安卓手机（Flutter 3.29） |
| `masiro-v2.0.1-android-armeabi-v7a.apk` | 较老的 32 位设备（Flutter 3.29） |
| `masiro-v2.0.1-android-x86_64.apk` | 模拟器 / x86_64 设备（Flutter 3.29） |
| `masiro-v2.0.1-android-universal-flutter327.apk` | 兼容包（Flutter 3.27），登录卡在安全验证时改用这个 |
| `masiro-v2.0.1-harmonyos-unsigned.hap` | HarmonyOS NEXT，需用 DevEco 签名后安装 |
| `masiro-v2.0.1-windows-x64.zip` | Windows 64 位，解压后运行 `masiro.exe` |
| `masiro-v2.0.1-linux-x64.zip` | Linux x64，解压后运行 `masiro` |
| `masiro-v2.0.1-macos-unsigned.zip` | macOS，未签名，首次需右键 → 打开 |
| `masiro-v2.0.1-ios-unsigned.zip` | iOS 未签名包，需自备证书重签后安装 |

> 32 位 x86 已被 Flutter 官方移除 release 引擎，无法出包。
> 鸿蒙 HAP 未签名，需用 DevEco Studio 的自动签名或自有证书签名后再安装。
> macOS / iOS 为未签名包；iOS 无法直接安装到真机。

### 三、Android 兼容包（重要）

部分较老设备（例如 **Android 10**）自带的 WebView 在 Flutter 3.29 构建的包里无法通过 Cloudflare 安全验证，表现为登录页一直显示「正在进行安全验证」。

这不是功能缺陷，而是 Flutter 3.29 引擎与该版本 WebView 的兼容问题。为此 Android 额外提供一份 **Flutter 3.27** 构建的包：

| 文件 | 说明 |
| --- | --- |
| `masiro-v2.0.1-android-*.apk` | 主版本（Flutter 3.29），新设备优先用这个 |
| `masiro-v2.0.1-android-universal-flutter327.apk` | 兼容版（Flutter 3.27），登录卡在安全验证时改用这个 |

两个包功能一致，只是使用的 Flutter 引擎版本不同；兼容版仅提供 universal 包。
