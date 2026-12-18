## 真白萌 2.0.1

2.0.1 是 2.0.0 的修复版本：修复 Android 正式版桌面长按快捷方式可能拉起测试版的问题，统一 Android 各安装包的内部版本号，并为 Windows / macOS / Linux 新增单文件桌面安装程序；原有的 zip 压缩包继续保留。

### 一、新增

- **Windows 安装程序**：提供 `masiro-v2.0.1-windows-x64-setup.exe`，使用 Inno Setup 打包为单文件，双击即可安装，无需先解压压缩包；安装到 Program Files，创建开始菜单快捷方式，并可选创建桌面快捷方式。
- **macOS 安装盘**：提供 `masiro-v2.0.1-macos-unsigned.dmg`，打开后把「真白萌」拖入 Applications 即可；未签名，首次打开需要在系统设置中手动放行。
- **Linux 安装包**：提供 `masiro-v2.0.1-linux-amd64.deb`（Debian / Ubuntu x64），可用软件中心安装，或执行 `sudo apt install ./masiro-v2.0.1-linux-amd64.deb`。

### 二、修改

- **桌面端交付**：保留原有的 zip 压缩包（解压后可免安装运行），同时新增 Windows `.exe` 安装器、macOS `.dmg` 安装盘和 Linux `.deb` 安装包；用户可按习惯选择安装程序或压缩包。
- **Android 内部版本号统一**：2.0.0 的 Android 分 ABI 包因为 Flutter `--split-per-abi` 被加了偏移（armeabi-v7a 3200、arm64-v8a 4200、x86_64 6200）；2.0.1 所有 Android 包统一为基础内部版本号 **2201**，调试包也是 2201。
- **2.0.0 更新说明修正**：翻页动画只在左右模式支持；上下模式是上下滚动，不支持默认 / 覆盖 / 景深 / 仿真 / 平移这些翻页动画。

### 三、修复

- **Android 快捷方式拉起测试版**：静态 `shortcuts.xml` 原来只写隐式 `masiro://` 链接，正式版/测试版都注册同一 scheme，系统可能解析到另一个包。现在按 **applicationId（包名）** 选择静态快捷方式资源：
  - 正式版 `targetPackage=com.qingnovel.masiro`；
  - 测试版 `targetPackage=com.qingnovel.masiro.debug`；
  - 两者 `targetClass` 都是当前真实类 `com.qingnovel.masiro.MainActivity`。
  调试包实际是 release buildType + `.debug` applicationId，`src/debug/res` 不会生效，所以 Gradle 按 `MASIRO_PACKAGE_SUFFIX` 选择 `shortcutsRelease` / `shortcutsDebug` 资源。
- 移除运行时动态快捷方式覆盖，避免和静态快捷方式 ID 冲突或重复；CI 不变量同时校验两份资源的目标包和类名。
- 其余功能与 2.0.0 相同。

### 四、Android 升级提示（重要）

2.0.0 的 Android 分 ABI 包内部版本号是 3200/4200/6200；2.0.1 统一回到 `2.0.1+2201` 的基础内部版本号 **2201**。调试包和正式包的内部版本号现在也保持一致。

- 2.0.0 通用包（2200）和 Flutter 3.27 通用包（2200）可以直接升级到 2.0.1（2201）。
- **已安装 2.0.0 分 ABI 包的用户，直接覆盖安装 2.0.1 会因目标版本号低于已安装版本而被系统拒绝。请先备份数据，再卸载 2.0.0，然后安装 2.0.1。**
- 调试包仍是 `com.qingnovel.masiro.debug`，与正式包 `com.qingnovel.masiro` 独立，可共存。

### 五、安装包

按平台选择，Android 同时提供 Flutter 3.29 与 3.27 两个版本：

| 文件 | 适用 |
| --- | --- |
| `masiro-v2.0.1-android-universal.apk` | Android 通用包（Flutter 3.29），新设备优先 |
| `masiro-v2.0.1-android-arm64-v8a.apk` | 绝大多数现代安卓手机（Flutter 3.29） |
| `masiro-v2.0.1-android-armeabi-v7a.apk` | 较老的 32 位设备（Flutter 3.29） |
| `masiro-v2.0.1-android-x86_64.apk` | 模拟器 / x86_64 设备（Flutter 3.29） |
| `masiro-v2.0.1-android-universal-flutter327.apk` | 兼容包（Flutter 3.27），登录卡在安全验证时改用这个 |
| `masiro-v2.0.1-harmonyos-unsigned.hap` | HarmonyOS NEXT，需用 DevEco 签名后安装 |
| `masiro-v2.0.1-windows-x64-setup.exe` | Windows 64 位安装程序，双击安装，无需解压 |
| `masiro-v2.0.1-windows-x64.zip` | Windows 64 位免安装包，解压后运行 `masiro.exe` |
| `masiro-v2.0.1-linux-amd64.deb` | Debian / Ubuntu x64 安装包 |
| `masiro-v2.0.1-linux-x64.zip` | Linux x64 免安装包，解压后运行 `masiro` |
| `masiro-v2.0.1-macos-unsigned.dmg` | macOS 安装盘，未签名，打开后拖入 Applications |
| `masiro-v2.0.1-macos-unsigned.zip` | macOS 未签名应用压缩包，解压后运行应用 |
| `masiro-v2.0.1-ios-unsigned.zip` | iOS 未签名包，需自备证书重签后安装 |

> 32 位 x86 已被 Flutter 官方移除 release 引擎，无法出包。
> Windows 安装器未签名，SmartScreen 可能提示；macOS / iOS 为未签名包；鸿蒙 HAP 需用 DevEco Studio 的自动签名或自有证书签名后再安装。
> macOS 首次打开需在「系统设置 → 隐私与安全性」里手动放行；iOS 无法直接安装到真机。

### 六、Android 兼容包（重要）

部分较老设备（例如 **Android 10**）自带的 WebView 在 Flutter 3.29 构建的包里无法通过 Cloudflare 安全验证，表现为登录页一直显示「正在进行安全验证」。

这不是功能缺陷，而是 Flutter 3.29 引擎与该版本 WebView 的兼容问题。为此 Android 额外提供一份 **Flutter 3.27** 构建的包：

| 文件 | 说明 |
| --- | --- |
| `masiro-v2.0.1-android-*.apk` | 主版本（Flutter 3.29），新设备优先用这个 |
| `masiro-v2.0.1-android-universal-flutter327.apk` | 兼容版（Flutter 3.27），登录卡在安全验证时改用这个 |

两个包功能一致，只是使用的 Flutter 引擎版本不同；兼容版仅提供 universal 包。
