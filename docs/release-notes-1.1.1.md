## 真白萌 1.1.1

1.1.1 是 1.1.0 的修复版本：主要修掉登录页的一系列问题，并为老设备补充 Android 兼容包。

### 一、新增

- **Android 兼容包**：额外提供一份 Flutter 3.27 构建的 universal APK，供无法通过 Cloudflare 验证的老设备使用。
- **登录页诊断（仅 debug 包）**：顶栏可导出 WebView UA / 页面报错（弹窗展示并复制到剪贴板），日志页保留抓取类调试入口。

### 二、修改

- **登录页安全区配色**：顶栏（含状态栏）保持主题色，网页四周恢复白色，不再整片变紫或侵入状态栏。
- **登录页状态栏图标**：首次冷启动进入登录页时图标颜色跟随主题（之前是白底白图标）。
- **Android 启动流程**：启动占位页只在鸿蒙启用，Android 恢复单次 `runApp`，避免打断 WebView 重绘。
- **Android 渲染后端**：关闭 Impeller，回退 Skia，提升老设备兼容性。

### 三、移除 / 精简

- 移除登录页多余的 SafeArea/ColoredBox 嵌套（会导致老设备 WebView 停止重绘）。
- 登录页的 UA 伪装只保留在鸿蒙，「额外 dart-define」等调试开关仅 debug 构建生效。

### 四、修复

- 鸿蒙登录页状态栏区域颜色与网页不一致（顶栏紫色、内容白色）。
- 登录页安全区把状态栏整块盖成白色。
- Android 10 上登录页 WebView 卡在「正在进行安全验证」（改用随包提供的 Flutter 3.27 兼容版）。
- 旧 Flutter 版本构建失败（`Color.toARGB32` 仅 3.29+ 提供，改为自行计算通道值）。
- CI：登录页导入顺序 / 未使用导入导致的分析失败。

### 五、安装包

按平台选择，Android 同时提供 3.29 与 3.27 两个版本：

| 文件 | 适用 |
| --- | --- |
| `masiro-v1.1.1-android-universal.apk` | Android 通用包（Flutter 3.29），新设备优先 |
| `masiro-v1.1.1-android-arm64-v8a.apk` | 绝大多数现代安卓手机（Flutter 3.29） |
| `masiro-v1.1.1-android-armeabi-v7a.apk` | 较老的 32 位设备（Flutter 3.29） |
| `masiro-v1.1.1-android-x86_64.apk` | 模拟器 / x86_64 设备（Flutter 3.29） |
| `masiro-v1.1.1-android-universal-flutter327.apk` | 兼容包（Flutter 3.27），登录卡在安全验证时改用这个 |
| `masiro-v1.1.1-harmonyos-unsigned.hap` | HarmonyOS NEXT，需用 DevEco 签名后安装 |
| `masiro-v1.1.1-windows-x64.zip` | Windows 64 位，解压后运行 `masiro.exe` |
| `masiro-v1.1.1-linux-x64.zip` | Linux x64，解压后运行 `masiro` |
| `masiro-v1.1.1-macos-unsigned.zip` | macOS，未签名，首次需右键 → 打开 |
| `masiro-v1.1.1-ios-unsigned.zip` | iOS 未签名包，需自备证书重签后安装 |

> 32 位 x86 已被 Flutter 官方移除 release 引擎，无法出包。

### 六、Android 兼容包（重要）

部分较老设备（例如 **Android 10**）自带的 WebView 在 Flutter 3.29 构建的包里**无法通过 Cloudflare 安全验证**，表现为登录页一直显示「正在进行安全验证」。

这不是功能缺陷，而是 Flutter 3.29 引擎与该版本 WebView 的兼容问题。为此 Android 额外提供一份 **Flutter 3.27** 构建的包：

| 文件 | 说明 |
| --- | --- |
| `masiro-v1.1.1-android-*.apk` | 主版本（Flutter 3.29），新设备优先用这个 |
| `masiro-v1.1.1-android-universal-flutter327.apk` | 兼容版（Flutter 3.27），登录卡在安全验证时改用这个 |

两个包功能一致，只是使用的 Flutter 引擎版本不同；兼容版仅提供 universal 包。
