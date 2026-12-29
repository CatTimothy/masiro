## 真白萌 3.2.1

3.2.1 是 3.2.0 之后的更新版本，主要加入软件内更新、Android 安装包 ABI 精简，并修复详情页背景首次打开时的高度跳动和缓存命中不淡入的问题。

### 一、新增

**软件内更新**

- 检查更新新增「GitHub 下载」和「软件内下载」两个入口。
- 软件内下载会按当前平台、Flutter 版本和 Android ABI 自动匹配 GitHub Release 中的安装包。
- 下载过程中显示进度，可取消；下载完成后校验文件大小和 SHA-256，再调用系统安装流程。
- Android 下载完成后直接调用系统安装器，不再进入通用文件选择流程；未授予「安装未知应用」权限时会跳转设置页，授权返回后自动继续安装。
- HarmonyOS / iOS 调用系统打开文件命令，由用户选择已安装的软件打开；Windows / macOS / Linux 打开对应的安装包。
- 现有「GitHub 下载」按钮保留，仍可直接打开匹配的安装包下载地址。

### 二、修改

- Android 安装包按目标 ABI 过滤插件 native 库：arm64-v8a 包只保留 `arm64-v8a`；通用包保留 `arm64-v8a`、`armeabi-v7a`、`x86_64`，不再包含没有 Flutter 引擎的 `x86` 目录。
- 继续不使用 `--split-per-abi`，各 Android 包的内部版本号统一为 **3210**，Flutter 3.27 兼容包同为 **3210**。
- 详情页背景在高度测量完成前继续使用深色占位，保留顶部背景延伸；改为在最终高度、图片首帧和页面转场都就绪后再淡入。
- 背景图缓存命中时不再直接出现，也会在页面转场结束后淡入。

### 三、修复

- 修复详情页背景首次打开时因高度切换造成的跳动。
- 修复详情页背景在图片已缓存时直接出现、没有淡入的问题；现在内存缓存、磁盘缓存和网络加载都使用同一段约 200ms 的淡入。
- 修复详情页背景淡入可能被页面转场遮住的问题：等页面转场结束后再开始。

### 四、安装包

按平台选择，Android 同时提供 Flutter 3.29 与 3.27 两个版本：

| 文件 | 适用 |
| --- | --- |
| `masiro-v3.2.1-android-universal.apk` | Android 通用包（Flutter 3.29），新设备优先 |
| `masiro-v3.2.1-android-arm64-v8a.apk` | 绝大多数现代安卓手机（Flutter 3.29），仅含 arm64-v8a |
| `masiro-v3.2.1-android-armeabi-v7a.apk` | 较老的 32 位设备（Flutter 3.29），仅含 armeabi-v7a |
| `masiro-v3.2.1-android-x86_64.apk` | 模拟器 / x86_64 设备（Flutter 3.29），仅含 x86_64 |
| `masiro-v3.2.1-android-universal-flutter327.apk` | 兼容包（Flutter 3.27），登录卡在安全验证时改用这个 |
| `masiro-v3.2.1-harmonyos-unsigned.hap` | HarmonyOS NEXT，需用 DevEco 签名后安装 |
| `masiro-v3.2.1-windows-x64-setup.exe` | Windows 64 位安装器 |
| `masiro-v3.2.1-windows-x64.zip` | Windows 64 位免安装 ZIP |
| `masiro-v3.2.1-windows-x64-no-webview-setup.exe` | Windows 无 WebView 安装器（使用系统浏览器登录） |
| `masiro-v3.2.1-windows-x64-no-webview.zip` | Windows 无 WebView 免安装 ZIP |
| `masiro-v3.2.1-linux-amd64.deb` | Linux x64 安装包 |
| `masiro-v3.2.1-linux-x64.zip` | Linux x64 免安装 ZIP |
| `masiro-v3.2.1-linux-amd64-no-webview.deb` | Linux 无 WebView 安装包 |
| `masiro-v3.2.1-linux-x64-no-webview.zip` | Linux 无 WebView 免安装 ZIP |
| `masiro-v3.2.1-macos-unsigned.dmg` | macOS 未签名包，首次需在隐私与安全性中放行 |
| `masiro-v3.2.1-macos-unsigned.zip` | macOS 未签名 ZIP |
| `masiro-v3.2.1-macos-unsigned-no-webview.dmg` | macOS 无 WebView 未签名包 |
| `masiro-v3.2.1-macos-unsigned-no-webview.zip` | macOS 无 WebView 未签名 ZIP |
| `masiro-v3.2.1-ios-unsigned.zip` | iOS 未签名包，需自备证书重签后安装 |

> 32 位 x86 已被 Flutter 官方移除 release 引擎，无法出包。
> 鸿蒙 HAP 未签名，需用 DevEco Studio 自动签名或自有证书签名后再安装。
> macOS / iOS 未签名包不能直接安装到真机，iOS 需自有证书重签。

### 五、Android 兼容包说明

部分较老设备（例如 Android 10）自带的 WebView 在 Flutter 3.29 构建的包里可能无法通过 Cloudflare 安全验证，表现为登录页一直显示「正在进行安全验证」。如果遇到这种情况，请改用 Flutter 3.27 的 universal 兼容包。两个包功能一致，只是 Flutter 引擎版本不同。

本版 Android 内部版本号统一为 **3210**，Flutter 3.27 兼容包同为 **3210**；HarmonyOS 内部版本号为 3210000。
