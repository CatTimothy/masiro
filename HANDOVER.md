# Masiro 项目交接文档

> 交接对象：接手 Masiro（真白萌第三方客户端）开发的同学
> 生成日期：2026-11-24
> 代码基线：`main` 分支，工作区包含交接前的未提交改动（见文末「当前工作区状态」）

---

## 0. 三分钟上手

```bash
# 1) 装环境：Flutter 3.41.x + Android SDK + JDK 17/21（Windows 桌面另需 VS2022 C++ 工具集）
flutter --version

# 2) 拉依赖
flutter pub get

# 3) 生成代码（Isar / injectable / 多语言）
dart run build_runner build --delete-conflicting-outputs
flutter gen-l10n

# 4) 跑起来
flutter run -d windows          # Windows 桌面
flutter run -d <android-device> # Android
```

质量门禁：

```bash
flutter analyze   # 当前基线 18 条 info/warning、0 error，新增问题必须修
flutter test      # 当前 4 个用例全绿
```

> 构建、登录、日志等细节见下文；后续需求计划见 `docs/ROADMAP.md` 第 6 节；代码规范见 `AGENTS.md`。

---

## 1. 项目是什么

- 基于 Flutter 的**第三方「真白萌」(masiro.me) 客户端**，主要面向 **Android + 桌面端（Windows/Linux/macOS）**。
- 站点没有公开 API，数据来自**网页 HTML 解析 + 站点内部接口**，登录态依赖站点 Cookie（站点有 Cloudflare，纯 HTTP 登录不可行，所以走 WebView / 浏览器登录拿 Cookie）。
- License：GPL-3.0。
- 上游仓库：`https://github.com/qixiaoo/masiro`（当前 `origin` 指向上游，接手后请改成你的 fork）。

## 2. 当前状态

### 2.1 已实现

- 登录：移动端 **WebView 登录**（`mobile_phone_login.dart`）；桌面端 **puppeteer 拉起本机 Chrome**（`desktop_login.dart`，**已知有问题**，见 7.1）。
- 收藏（列表 / 下拉刷新 / 收藏/取消收藏）
- 搜索（关键词、原创筛选的后端参数已具备；筛选 UI 未做）
- 小说详情（卷/章列表、简介、收藏、继续阅读）
- 阅读器（滚动模式、字号、阅读进度持久化、付费章节购买）
- 评论（章节评论 / 小说评论，**只读**、分页）
- 设置（主题模式、主题色、账号切换、多账户、登出、关于、开源许可）
- 每日签到（手动）
- 日志（按天滚动文件 + 设置页「日志」入口，可复制/清空）
- 多平台窗口/托盘（桌面）

### 2.2 未完成 / 已知缺口

- **首页**：`HomeScreen` 只是占位，`/home` 实际指向搜索页。
- **搜索筛选 UI**（`search_top_bar.dart` 有 TODO）。
- 排行榜 / 最近更新（`MasiroUrl.novelRankUrl` / `recentUpdates` 已定义未使用）。
- 翻页阅读模式（`ReadingMode.page` 已定义，实际只用 `scroll`）。
- 简繁切换（`PreferencesRepository.language` 存在但未接线；且两份繁体 ARB 目前内容其实是简体）。
- 评论区**回复**（缺发帖接口）。
- 自动多账户签到、消息/章节更新提醒。
- Windows 登录、Android 小白条/edge-to-edge、关于页链接交互、头像清晰度、小说详情页全功能。
- 详见 `docs/ROADMAP.md`。

## 3. 技术栈与架构

| 关注点 | 方案 |
| --- | --- |
| 状态管理 | `flutter_bloc` |
| 路由 | `go_router`（`lib/misc/router.dart`） |
| 依赖注入 | `get_it` + `injectable`（生成 `lib/di/injectable.config.dart`） |
| 网络 | `dio` + `dio_cookie_manager` + `dio_cache_interceptor`(Isar 存储) |
| 本地库 | `isar` 3.1.0（手写迁移） |
| 国际化 | `flutter gen-l10n` + ARB（`lib/l10n`） |
| 刷新 | `easy_refresh` |
| 图片 | `cached_network_image` |
| 日志 | `logger` + 自定义文件输出（`lib/misc/log.dart`） |

分层（依赖只能向内）：

```
UI (lib/ui) → BLoC (lib/bloc) → Repository (lib/data/repository)
                                   ├── MasiroApi (lib/data/network)  HTTP + HTML 解析
                                   └── DAO + Entity (lib/data/database)  Isar
```

- 网络响应 `data/network/response` 与领域模型 `data/repository/model` 通过 `data/repository/adapter` 的 `<src>To<Model>` 纯函数转换。
- 规范详见 `AGENTS.md` 与 `.opencode/skills/masiro-flutter-dev/`。

## 4. 目录结构（要点）

```
lib/
├── main.dart               入口：窗口初始化 → setupGetIt → 错误捕获 → 迁移 → runApp
├── ui/                     页面与通用组件
├── bloc/                   全局状态 + 页面级 bloc/event/state
├── data/
│   ├── network/            masiro_api.dart + response/
│   ├── database/           Isar core/dao/entity/migration
│   └── repository/         repository + adapter/ + model/
├── di/                     get_it / injectable / 生成配置
├── l10n/                   ARB + 生成代码
└── misc/                   工具：log / cookie / url / router / platform / toast ...
```

## 5. 开发环境

| 项 | 本次交接机器上的值 | 说明 |
| --- | --- | --- |
| Flutter | **3.41.4 stable** | CI 的 Android 构建仍固定 **3.29.0**，建议尽快统一（见 8.2） |
| Dart | 3.11.1 | `pubspec.yaml` 约束 `>=3.4.4 <4.0.0` |
| JDK | **21**（Android Studio JBR） | Gradle 8.12 支持 21 |
| Gradle | **8.12** | `android/gradle/wrapper` |
| AGP / Kotlin | **8.7.3 / 2.1.0** | 本次升级；见 8.1 |
| Android compileSdk | 36（Flutter 默认） | build-tools 35 用于 isar 子工程 |
| Android SDK | 本机为 `D:\Users\Administrator\AppData\Local`（非常规根目录） | 接手机器请把 `ANDROID_HOME`/`ANDROID_SDK_ROOT` 指向真实 SDK 根，并 `flutter config --android-sdk <path>` |
| Windows 桌面 | Visual Studio 2022 Build Tools（C++） | `flutter build windows` 需要 |
| Linux 桌面 | 未在 Windows 上验证 | CI 用 Ubuntu 构建 |
| macOS | 无机器验证 | — |

> 本机的 `ANDROID_HOME` 指向了不存在的 `...\Android\Sdk`，真正生效的是 `flutter config` 里的 SDK 路径。接手时先跑 `flutter doctor -v` 确认。

## 6. 构建与运行

```bash
flutter pub get

# 代码生成（改了 @collection / @injectable / ARB 之后）
dart run build_runner build --delete-conflicting-outputs   # 或 make watch
flutter gen-l10n

# 运行
flutter run -d windows
flutter run -d <android-device>

# 打包
flutter build apk --release --no-tree-shake-icons
flutter build windows --release
flutter build linux
```

`Makefile` 里另有 `make format`、`make licenses`、`make launcher-icons`、`make gen-l10n`。

### 6.1 已构建产物

见交接包内 `artifacts/`：

- `masiro-0.1.0+15-universal.apk`（63.1MB，通用 ABI）
- `masiro-0.1.0+15-windows-x64.zip`（14.3MB，解压运行 `masiro.exe`）

> APK 是**用调试签名打的 release 包**（项目默认，见 `android/app/build.gradle`），只能侧载，不能上架、不能覆盖 CI 签名版。正式签名见 8.1/9。

## 7. 关键实现说明

### 7.1 登录与 Cookie（重点，也是当前最大问题）

- **移动端**：`mobile_phone_login.dart` 用 `webview_flutter` 打开站点登录页，用户点右上角确认后用 `webview_cookie_manager` 按域取 Cookie，交给 `UserBloc.saveCurrentCookieAndUser`。
- **桌面端**：`desktop_login.dart` 用 `puppeteer` + 本机 Chrome（`misc/chrome.dart` 查注册表），等 `admin/recentUpdates` 响应后用 DevTools `Storage.getCookies` 取 **全部** Cookie。
  - **已知缺陷**：`onResponse` 在 `goto` 之后才注册，Cloudflare 跳转下可能永远等不到；`Storage.getCookies` 未按 `masiro.me` 域过滤；只查 `HKLM`，查不到 Edge 等其他 Chromium。
  - 交接后的计划：桌面改用**应用内嵌 WebView**（读域内 Cookie），并加「手动粘贴 Cookie」兜底。详见 `docs/ROADMAP.md`。
- **Cookie 持久化**：`PersistCookieJar` + 自定义 `CookieStorage` → Isar（`CurrentCookieEntity` / `UserEntity`）；切换账号时 `resetCookieManager()` 重建拦截器。

### 7.2 阅读进度

- `ChapterRecordEntity`（Isar）存 `positionJson`（元素索引/字符偏移）；阅读器 `chapter_content_scroll.dart` 负责位置换算与节流保存（`reader_screen_bloc` 500ms debounce）。

### 7.3 数据库迁移

- `lib/data/database/core.dart` 的 `dbCurrentVersion` + `lib/data/database/migration/`，改实体必须升版本并写迁移。

### 7.4 日志

- `lib/misc/log.dart`：`LogStore` 写 `<应用 support 目录>/logs/app-YYYY-MM-DD.log`，保留 7 天；`logger` 同时输出控制台。
- 未处理异常：`main.dart` 里 `FlutterError.onError` + `PlatformDispatcher.onError`。
- 网络拦截器**不记录 header/body**（避免 Cookie/CSRF 泄露）。
- 用户取日志：设置 → 日志 → 复制。

## 8. 构建坑与工具链改动（重要）

### 8.1 本次已做的 Android 升级

原项目是 Flutter 3.29 时代的 AGP 7.3 / Gradle 7.6.3 / Kotlin 1.7.10 / Java 8。为了在本机 Flutter 3.41 + JDK 21 下出包，已升级：

- `android/gradle/wrapper/gradle-wrapper.properties`：Gradle **8.12**
- `android/settings.gradle`：AGP **8.7.3**、Kotlin **2.1.0**
- `android/app/build.gradle`：Java **17**，删除重复 `minSdkVersion`
- `android/build.gradle`：去掉全局强制 compileSdk 34，改为**仅 isar 子工程** compileSdk 35（修 `android:attr/lStar not found`，isar #1654）
- `android/gradle.properties`：`kotlin.incremental=false`（pub 缓存与工程跨盘时增量缓存会报错）

> 该套配置对 Flutter 3.29 可用，但**并非对 3.41 可用**（原文此处判断有误，已修正）。
> 2026-12-01 实测：Flutter 3.41.4 要求 **Gradle ≥ 9.3.1**，本项目仍是 8.12.0，
> `flutter build apk` 会在 `Build APK` 步骤直接失败：
> `Your project's Gradle version (8.12.0) is lower than Flutter's minimum supported version of 9.3.1`。
> 因此在 Gradle/AGP 升级完成前，**出包固定使用 Flutter 3.29.0**
> （见 `.github/workflows/build-apk.yaml`）。

### 8.2 仍存在的工具链风险

- **Flutter 版本漂移**：CI Android 固定 3.29.0，Linux 用 `stable`，本地 3.41.4。建议用 FVM 统一并写 `.fvmrc`。
- **Gradle 下载**：`services.gradle.org` 在国内会超时。临时改 `distributionUrl` 到腾讯/华为镜像可解决，但**不要提交镜像地址**（CI 在海外）。
- **依赖**：`intl: any`、`build_runner: any` 未锁版本；`webview_cookie_manager` 指向 GitHub `master`（且包已 discontinued）——建议改为 tag/commit 或替代方案。
- **l10n**：`l10n.yaml` 的 `synthetic-package` 已被新版 Flutter 忽略，可删除。
- **Windows C++**：`windows/runner/main.cpp` 不能出现非 ASCII 字符（MSVC C4819，项目把警告当错误）；窗口标题用 `\u771f\u767d\u840c` 转义。
- **applicationId**：仍是占位 `com.example.masiro`，上架前必须改，并同步改 `namespace`。

## 9. 构建产物与签名

正式签名已建立（2026-12-01 接手后）：

- keystore：PKCS12，别名 `masiro`，证书主体 `CN=Qing-Novel`，有效期至 2056-12-01
- 证书 SHA-256 指纹（apksigner 输出）：
  `3d8f1476e0b1a2725cae34d2d0835a3bbdb178662b5de28ea1a3174dea959c54`
- **keystore 不入库**（`android/.gitignore` 已忽略 `key.properties`、`*.jks`），
  通过 GitHub Actions Secrets 注入：`SIGNING_KEY`(base64) / `ALIAS` /
  `KEY_STORE_PASSWORD` / `KEY_PASSWORD`
- `android/app/build.gradle` 在缺少 `android/key.properties` 时自动回落到
  `signingConfigs.debug`，保证本地 `flutter run --release` 仍可用
- **发布流程**：打 tag（`v*`）即触发 `.github/workflows/build-apk.yaml`，
  产出通用 ABI 的正式签名 APK，并用 `keytool` 与 `apksigner` 做双重校验
- ⚠️ keystore 本体务必备份到仓库之外的安全位置；丢失将**无法覆盖升级**已发布版本

### 9.1 Flutter 版本双轨（当前状态）

- **出包固定 Flutter 3.29.0**，**静态分析用 3.41.4**（能提前暴露 deprecation）。
- 想统一到 3.41 会撞上 AGP 9 兼容死锁，详见 `docs/ROADMAP.md` 第 3.1 节
  （含三轮实测报错）。在 Flutter 适配 AGP 9 之前不要尝试合并。

## 10. 质量门禁与基线

- `flutter analyze`：当前 **18 条**（0 error）。主要是 Flutter 3.32+ 的 deprecation（`withOpacity`、`Radio.groupValue/onChanged`、`Color.value`）与 `misc/chrome.dart` 两个空 catch、`chapter_content_scroll.dart` 一个未使用方法。
- `flutter test`：4 个用例（评论日期 1 + 日志 3）。
- 规范：`AGENTS.md`（分层、命名、风格、DoD、提交规范、依赖稳定性）。

## 11. 后续开发计划

`docs/ROADMAP.md`：
- P0 已完成：日志系统。
- P0 待做：统一错误处理 + 中文报错（含「收藏报错中文」）。
- P1：Windows 登录改造、Android 小白条、关于页链接、头像清晰度。
- P2：评论回复、小说详情全功能、首页、自动多账户签到。
- P3：简繁切换、鸿蒙/iOS。

## 12. 交接清单（需要原负责人提供/确认）

- [ ] GitHub 仓库写权限 / 是否把 `origin` 改到你的 fork
- [ ] Android 签名 keystore + 别名 + 两个密码（以及 CI Secrets 的维护权限）
- [ ] 应用商店/分发渠道账号（如有）
- [ ] 站点侧是否有账号/合作约定（本项目无官方 API，接口可能随站点改版失效）
- [ ] 用户反馈渠道（Issue/群）与发布节奏

## 13. 常见问题排查

| 现象 | 处理 |
| --- | --- |
| `Unsupported class file major version 65` | Gradle 太旧 / JDK 太新，本项目已升 Gradle 8.12；确认没回退 |
| `android:attr/lStar not found` | isar 子工程 compileSdk 太低；保留 `android/build.gradle` 里对 isar 的 compileSdk 35 |
| Gradle 下载超时 | 临时换 `distributionUrl` 镜像，或预热 `~/.gradle/wrapper/dists` |
| `C4819` / 中文乱码编译失败 | Windows C++ 源文件保持 ASCII，标题用 `\u` 转义 |
| l10n 生成告警 `synthetic-package` | 旧配置项失效，删除 `l10n.yaml` 中该行 |
| 桌面登录后仍显示未登录 | 已知问题，见 7.1；先用「设置 → 日志」导出日志定位 |
| 头像模糊 | 待处理：站点头像原图分辨率或加载尺寸问题（见 ROADMAP） |

## 14. 当前工作区状态（交接时）

仓库历史停在 `47cc934`，以下改动**尚未提交**，已包含在交接包中：

- 新增：`AGENTS.md`、`.opencode/skills/masiro-flutter-dev/`、`docs/ROADMAP.md`、`lib/misc/log.dart`、`lib/ui/screens/logs/`、`lib/ui/screens/settings/logs_card.dart`、`test/misc/log_test.dart`、`test/ui/screens/comments/comment_card_header_test.dart`、`HANDOVER.md`
- 修改：应用名「真白萌」、评论日期顺序、收藏错误态下拉刷新、Android 构建链升级、日志接入、l10n 文案、`test/widget_test.dart` 删除（原模板测试无法运行）

> 接手后建议先 `git add -A && git commit` 固化当前状态，再开始新工作。
