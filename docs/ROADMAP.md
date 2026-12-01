# 开发路线图与技术债

> 本文由代码扫描（`lib/`、`test/`、`.github/`、`pubspec.yaml`）结合 GitHub Issues 整理，作为长期维护的**待办清单**。
> 新增/完成条目请更新本文件；代码中的 TODO 必须与本文件对应。落地流程见 `.opencode/skills/masiro-flutter-dev/SKILL.md`。

## 0. 现状速览

- 已实现：登录（桌面 WebView / 手机）、收藏、搜索、小说详情、阅读器（滚动模式、字号、阅读进度、付费章节）、评论（分页）、设置（主题模式/主题色）、关于、许可、每日签到、多用户切换。
- 未完成 / 占位：**首页**（`HomeScreen` 已存在但未接入路由，`/home` 实际指向搜索页）、搜索筛选、排行榜、最近更新、翻页阅读模式、简繁切换、通知提醒。
- 平台：Android + Linux 可用；Windows/macOS 未测试；iOS/HarmonyOS 无计划（见 issues）。
- 质量基线：无 CI 分析/测试门禁；`test/` 仅有占位用例；`flutter analyze` 在 3.41 下有 18 条 deprecation/未使用告警。

---

## 1. 功能路线（来自 Issues 与代码缺口）

| 优先级 | 事项 | 依据 | 代码落点 |
| --- | --- | --- | --- |
| P1 | **首页内容**（推荐 / 最近更新 / 榜单入口） | issue #30；`HomeScreen` 占位、`MasiroUrl.recentUpdates` 已定义未用 | `ui/screens/home/`、新 `bloc/screen/home/`、`data/network` |
| P1 | **搜索筛选**（原创/译作、排序等） | `search_top_bar.dart:54` TODO；issue #1 | `bloc/screen/search`、`masiro_api.searchNovels` 已支持 `isOriginal` |
| P1 | **书籍详情页数据补全**（译者、状态、连载等展示） | issue #13/#18 | `novel` 页面组件 |
| P2 | **排行榜 / 最近更新** | `MasiroUrl.novelRankUrl`/`recentUpdates` 定义但未使用 | 新页面 + repository |
| P2 | **翻页阅读模式** | `ReadingMode.page` 已定义但仅用 `scroll`；issue #2/#19 | `reader_screen_bloc`、`chapter_content_scroll` |
| P2 | **简繁切换** | issue #21；`PreferencesRepository.language` 已存在但未接线/未注册 | `l10n`、settings、DI |
| P2 | **评论日期格式与楼层** | issue #28 | `comment_card*`、`misc/time.dart` |
| P2 | **消息 / 签到提醒** | issue #8/#10 | 新功能 |
| P3 | **应用名本地化（中文名）** | issue #26 | `android/`、`macos/`、`linux/` 平台配置 |
| P3 | **Edge-to-edge / 底部抬高 / 状态栏反色** 体验项 | issue #33/#25/#17（部分已修） | `ui/`、`misc/chrome.dart` |
| P3 | **滚动条** | issue #32 | 阅读器/列表 |
| P3 | **页面切换动画** | issue #15 | `router.dart`（`CustomTransitionPage`） |
| P3 | **横屏 / 平板适配** | issue #23 | 布局 |
| P3 | **iOS / HarmonyOS** | issue #35/#34 | 平台工程（非当前目标） |

---

## 2. 架构与技术债

| 优先级 | 问题 | 现状 | 建议 |
| --- | --- | --- | --- |
| **P0** | **全局错误处理缺失** | `masiro_repository.dart:15` TODO；各 Bloc `catch (e)` 后把 `e.toString()` 交给 UI | 引入统一 `Failure`/错误拦截器，网络错误映射为本地化文案；Bloc 只处理业务错误 |
| **P0** | **路由参数弱类型** | 全部用 `state.extra as Map` + `params['x']!` 强转 | 定义路由参数模型或改用类型化参数，避免运行期崩溃 |
| **P1** | **测试几乎为零** | 仅 `test/widget_test.dart` 占位 | 为 adapter（纯函数）先补单测，再为关键 Bloc 补 `bloc_test`，为关键页面补 widget test |
| **P1** | **无 CI 质量门禁** | `prerelease.yaml` 只在手动触发时构建发布，不跑 analyze/test/format | 新增 `ci.yaml`：`pull_request` 上跑 `make format` 校验、`flutter analyze`、`flutter test` |
| **P1** | **未使用代码/资源** | `HomeScreen` 未接线；`PreferencesRepository` 未注册；`chapter_content_scroll.dart:128 _jumpToReadPosition` 未用 | 要么接线，要么删除，保持分析零告警 |
| **P2** | **模型可变性不一致** | `Novel` 等已 `final + Equatable`，但 `ChapterRecord`、`*Response` 为可变字段 | 新代码强制不可变；旧类逐步重构 |
| **P2** | **调试配置常开** | `router.dart` `debugLogDiagnostics: true`；`LogInterceptor` 恒在 | 用 `kDebugMode`/`kReleaseMode` 包裹 |
| **P2** | **User-Agent 硬编码** | `get_it.dart:15` TODO | 抽为配置项 |
| **P3** | **`ChapterRecordEntity.progress` 已弃用未移除** | 标了 `@Deprecated` | 下一个 DB 版本删除并写迁移 |

---

## 3. 长期稳定性（依赖 / 工具链 / 构建）

| 优先级 | 问题 | 现状 | 建议 |
| --- | --- | --- | --- |
| **P0** | **git 分支依赖** | `webview_cookie_manager` 指向 GitHub `master`（且该包已 discontinued） | 改为不可变 `tag`/`commit`，或迁到维护中的替代方案 |
| **P0** | **`any` 版本约束** | `intl: any`、`build_runner: any` | 固定 caret/精确版本，保证可复现构建 |
| **P0** | **Flutter 版本漂移** | CI Android 固定 3.29.0，Linux 用 `stable`，本地可能更高 | 用 FVM + `.fvmrc` 统一；CI 矩阵显式 pin 版本 |
| **P0** | **Gradle 版本低于 Flutter 3.41 要求** | 项目 Gradle 8.12.0，Flutter 3.41.4 要求 ≥ **9.3.1**，`flutter build apk` 直接失败（2026-12-01 实测） | 见下方「Flutter 3.41 升级受阻」：当前被上游兼容性卡死，出包固定 3.29.0，分析仍用 3.41 |
| **P1** | **Deprecation 堆积** | 3.41 下 18 条（`withOpacity`、`Radio.groupValue/onChanged`、`Color.value`、`empty_catches`） | 升级 Flutter 时集中修复并清零基线，之后 CI 才能设 `--fatal-infos` |
| **P1** | **l10n 配置弃用** | `l10n.yaml` 的 `synthetic-package: false` 已失效告警 | 移除该字段，确认生成路径仍正确 |
| **P1** | **Isar 3.1.0 偏旧** | 社区版 isar，后续 Flutter 兼容性风险 | 评估升级 isar_community 或制定迁移方案 |
| **P2** | **依赖健康度** | `flutter pub outdated` 显示 59 个包有更新 | 定期小步升级，单独提交并跑门禁 |

---

## 3.1 Flutter 3.41 升级受阻（2026-12-01 实测结论）

目标是把「出包 3.29 / 分析 3.41」的双轨合并到 3.41。实际尝试后确认**当前不可行**，
原因是上游形成一个死锁，三轮 CI 实证如下（分支 `flutter-341` 保留了这些尝试）：

| 轮次 | 配置 | 结果 |
| --- | --- | --- |
| 1 | Gradle 9.3.1 + AGP 9.3.1 | AGP 报 `Minimum supported Gradle version is 9.5.0` |
| 2 | Gradle 9.5.0 + AGP 9.3.1 | AGP 9 内置 Kotlin，禁止再声明 `kotlin-android` 插件 |
| 3 | 移除 `kotlin-android`、改用 `kotlin { jvmToolchain(17) }` | 应用 `dev.flutter.flutter-gradle-plugin` 时 `java.lang.NullPointerException` |

第 3 轮 Flutter 自己打印了根因：

> `[!] Starting AGP 9+, only the new DSL interface will be read. This results in a build failure when applying the Flutter Gradle plugin`

即 **Flutter 3.41 的 Gradle 插件尚未适配 AGP 9 的新 DSL**。而死锁在于：

```
Flutter 3.41 要求 Gradle >= 9.3.1
Gradle 9.x 需要 AGP 9
AGP 9 让 Flutter 插件 NPE
```

**结论**：保留双轨（出包 3.29.0 / 分析 3.41.4），等 Flutter 官方适配 AGP 9 后再升级。
届时的操作路径已经验证过一半：`gradle-wrapper` → 最新 9.x、`settings.gradle` 用 AGP 9.x、
移除 `kotlin-android` 并改用 `kotlin { jvmToolchain(17) }`、`android/build.gradle` 里
`project.buildDir` 已改为 `layout.buildDirectory`。剩下只差插件兼容。

---

## 4. 代码中的 TODO 清单（需与实现对应）

- `lib/di/get_it.dart:15` — 可配置的 User-Agent。
- `lib/data/repository/masiro_repository.dart:15` — 全局错误处理/拦截器。
- `lib/ui/screens/search/search_top_bar.dart:54` — 实现搜索筛选。

> 规范：新增 TODO 一律 `// TODO(user): 说明`，并在此清单登记。

---

## 5. 建议的推进顺序

1. **打地基（P0）**：修 git 分支依赖与 `any` 版本 → 固定 Flutter 版本 → 新增 CI 门禁（analyze/test/format）→ 清 deprecation 基线。
2. **定规矩（P0/P1）**：统一错误处理 → 路由参数类型化 → 补 adapter/Bloc 测试。
3. **补功能（P1）**：首页内容 → 搜索筛选 → 详情页补全。
4. **再扩展（P2/P3）**：翻页模式、简繁切换、排行榜/最近更新、体验与平台适配。

---

## 6. 用户需求迭代计划（v2）

> 来源：维护者反馈。原则：**先基础设施，再功能**；落地规范见 `AGENTS.md` 与 `.opencode/skills/masiro-flutter-dev/SKILL.md`。

### 阶段 P0 · 基础设施
- **日志系统**：`logger` 增加文件输出（按天滚动、保留 7 天），捕获未处理异常（`FlutterError.onError` / `PlatformDispatcher.onError`），设置页加「日志」入口（查看/复制/清空）。目的：让用户能提供日志定位问题。
- **统一错误处理 + 中文报错**：Repository/Dio 层把异常归类为 `Failure` 并映射 ARB 中文文案（网络超时/无网、401/403、解析失败、站点错误）；推广 #12/#13「报错时也能下拉刷新」。

### 阶段 P1 · 问题修复
- **登录改造（Windows）**：桌面端改为**应用内嵌 WebView**（免装外部 Chrome），按 `masiro.me` 域读取并保存 cookie，自动判定登录成功（含超时与错误提示）；新增「手动导入 Cookie」兜底（满足"别纯 webview"）；修复 `findChrome` 只查 HKLM 的问题。
- **Android 小白条 / edge-to-edge**：#33 底部抬高白块、#25 状态栏图标明暗、正确消费 `viewPadding/viewInsets`。
- **关于页链接**（#18）：单击跳转 + 长按复制；项目地址以维护者指定 URL 为准。
- **更多页头像清晰度**：按原图分辨率加载（`cacheWidth` / `filterQuality` 或高清地址）。

### 阶段 P2 · 功能补齐
- **评论区回复**：新增发帖接口（POST + CSRF）+ 输入 UI，提交后刷新。
- **小说详情页全功能**：译者/状态/原作/标签/简介展开/卷章交互/评分/评论入口，对标网页 `novelView`。
- **首页**（#30）：最近更新 / 排行榜 / 推荐板块；默认落地页改为首页。
- **自动多账户签到**：Android 用 `workmanager` 周期任务，遍历所有账号签到并通知（对齐"天使动漫"）。

### 阶段 P3 · 可选
- 简繁切换（#21；需先修正两处实为简体的繁体 ARB）。
- 鸿蒙 / iOS（#34/#35）。
