## 真白萌 1.1.2

1.1.2 是 1.1.1 的修复版本：修掉详情页断网后无法重试、状态栏图标在部分设备上不可见、以及快速切换账号会串号的问题。

### 一、新增

- **详情页加载失败可重试**：断网等情况下加载失败后，可直接在页面上**下拉刷新**重新请求，交互与首页、收藏页一致。

### 二、修改

- **系统栏图标颜色**：改为按当前主题动态计算（浅色主题用深色图标，深色主题用浅色图标），不再固定为一种。
- **账号切换**：切换操作改为串行执行，快速连续切换时排队处理，不会并发改写 Cookie。
- **调试包包名**：Android 调试包改为 `com.qingnovel.masiro.debug`，鸿蒙调试包改为 `com.qingnovel.masiro.harmony.debug`，可与正式版共存安装（仅影响调试构建，正式包名不变）。

### 三、移除 / 精简

- 移除全局写死的 `AppBarTheme.systemOverlayStyle`，改为按主题生成。

### 四、修复

- 详情页断网后只显示错误、无法刷新重试。
- Android 10 等设备上状态栏图标是白色、在浅色背景上看不见（尤其 Flutter 3.27 兼容包）。
- 两个账号快速切换时，界面仍显示上一个账号的信息，且无法再切回来（需要重新登录）。
- 调试包与正式版包名相同、无法共存的问题。

### 五、安装包

按平台选择，Android 同时提供 3.29 与 3.27 两个版本：

| 文件 | 适用 |
| --- | --- |
| `masiro-v1.1.2-android-universal.apk` | Android 通用包（Flutter 3.29），新设备优先 |
| `masiro-v1.1.2-android-arm64-v8a.apk` | 绝大多数现代安卓手机（Flutter 3.29） |
| `masiro-v1.1.2-android-armeabi-v7a.apk` | 较老的 32 位设备（Flutter 3.29） |
| `masiro-v1.1.2-android-x86_64.apk` | 模拟器 / x86_64 设备（Flutter 3.29） |
| `masiro-v1.1.2-android-universal-flutter327.apk` | 兼容包（Flutter 3.27），登录卡在安全验证时改用这个 |
| `masiro-v1.1.2-harmonyos-unsigned.hap` | HarmonyOS NEXT，需用 DevEco 签名后安装 |
| `masiro-v1.1.2-windows-x64.zip` | Windows 64 位，解压后运行 `masiro.exe` |
| `masiro-v1.1.2-linux-x64.zip` | Linux x64，解压后运行 `masiro` |
| `masiro-v1.1.2-macos-unsigned.zip` | macOS，未签名，首次需右键 → 打开 |
| `masiro-v1.1.2-ios-unsigned.zip` | iOS 未签名包，需自备证书重签后安装 |

> 32 位 x86 已被 Flutter 官方移除 release 引擎，无法出包。

### 六、Android 兼容包（重要）

部分较老设备（例如 **Android 10**）自带的 WebView 在 Flutter 3.29 构建的包里**无法通过 Cloudflare 安全验证**，表现为登录页一直显示「正在进行安全验证」。

这不是功能缺陷，而是 Flutter 3.29 引擎与该版本 WebView 的兼容问题。为此 Android 额外提供一份 **Flutter 3.27** 构建的包：

| 文件 | 说明 |
| --- | --- |
| `masiro-v1.1.2-android-*.apk` | 主版本（Flutter 3.29），新设备优先用这个 |
| `masiro-v1.1.2-android-universal-flutter327.apk` | 兼容版（Flutter 3.27），登录卡在安全验证时改用这个 |

两个包功能一致，只是使用的 Flutter 引擎版本不同；兼容版仅提供 universal 包。
