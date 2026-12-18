# Masiro 项目开发规范

> 本文件是 **项目级、长期有效** 的开发规范（代码风格、架构约束、质量门禁）。
> 所有在本仓库工作的贡献者与 AI 助手都必须遵守。修改本文件需在 PR 中说明理由。
>
> 配套文档：
> - 开发工作流与操作手册：`.opencode/skills/masiro-flutter-dev/SKILL.md`
> - 后续开发计划与技术债：`docs/ROADMAP.md`

## 1. 项目定位

- 基于 Flutter 的第三方「真白萌 (masiro.me)」客户端，主要目标是 **Android + 桌面端（Linux/Windows/macOS）**，iOS 暂无计划。
- Dart SDK：`>=3.4.4 <4.0.0`（见 `pubspec.yaml`）；**CI 固定 Flutter 3.29.0**（Android 构建）。
- 技术栈：`flutter_bloc`(状态) · `go_router`(路由) · `get_it` + `injectable`(依赖注入) · `dio`(网络) · `isar`(本地库) · `easy_refresh`(下拉刷新) · `flutter_localizations`(国际化)。
- License：GPL-3.0。新增文件默认沿用仓库现有 License 头/风格。

## 2. 架构分层（强约束）

```
                UI (lib/ui)
                 │  只通过 Bloc 交互，不直接访问数据源
                 ▼
              BLoC (lib/bloc)          ← 全局 bloc: lib/bloc/global，页面 bloc: lib/bloc/screen/<feature>
                 │
                 ▼
          Repository (lib/data/repository)
            ├── MasiroApi (lib/data/network)   ← HTTP/HTML 解析
            └── DAO + Entity (lib/data/database) ← Isar 持久化
```

- 依赖方向 **只能向内**：`ui → bloc → repository → (network | database)`。
- **UI 层禁止** import `dio`、`isar`、`data/network`、`data/database`。
- **BLoC 层禁止** import `flutter/material.dart` 构建 UI（只允许 `flutter_bloc`、model、repository）。
- **Repository 层禁止** import `ui/*` 或 `bloc/*`。
- 网络响应模型（`data/network/response`）与领域模型（`data/repository/model`）必须通过 `data/repository/adapter` 中的转换函数解耦，禁止在 UI/BLoC 直接使用 response 类型。

## 3. 目录与命名

| 类型 | 位置 | 命名 |
| --- | --- | --- |
| 页面 | `lib/ui/screens/<feature>/<feature>_screen.dart` | `XxxScreen` |
| 页面局部组件 | 同 `screens/<feature>/` 下 | `XxxCard` / `XxxBar` / `XxxList` |
| 通用组件 | `lib/ui/widgets/` | 同上 |
| 页面 Bloc/Event/State | `lib/bloc/screen/<feature>/` | `XxxScreenBloc` / `XxxScreenEvent` / `XxxScreenState` |
| 全局 Bloc | `lib/bloc/global/` | 如 `UserBloc`、`AppThemeCubit` |
| 仓库 | `lib/data/repository/<name>_repository.dart` | `XxxRepository` |
| 网络 API | `lib/data/network/masiro_api.dart` | 静态方法 |
| 响应模型 | `lib/data/network/response/` | `XxxResponse` |
| 领域模型 | `lib/data/repository/model/` | 纯 Dart 类 |
| 转换器 | `lib/data/repository/adapter/` | 顶层函数 `xxxResponseToXxx` / `xxxToEntity` |
| Isar 实体 | `lib/data/database/entity/` | `XxxEntity`（`part 'xxx_entity.g.dart';`） |
| DAO | `lib/data/database/dao/` | `XxxDao` |
| 工具 | `lib/misc/` | 顶层函数或 extension |

- 文件：`snake_case.dart`；类/枚举：`PascalCase`；方法/字段/局部变量：`lowerCamelCase`。
- 常量（含 `const`）用 `lowerCamelCase`（如 `defaultThemeColor`、`dbCurrentVersion`）；仅私有顶层常量允许 `_` 前缀。
- 私有成员/局部变量以 `_` 前缀。
- 新增页面必须在 `lib/misc/router.dart` 的 `RoutePath` 中登记路径常量，并复用现有 `GoRoute` 结构。

## 4. 代码风格（必须通过 `analysis_options.yaml`）

以 `analysis_options.yaml`（`flutter_lints` + 自定义规则）为唯一风格基准。要点：

- **单引号**、**2 空格缩进**、**尾随逗号**（`require_trailing_commas`）。
- **导入一律使用 package 绝对路径**（`always_use_package_imports`），并按 `directives_ordering` 排序分组（dart → package → 相对/part）。
- 所有函数显式声明返回类型（`always_declare_return_types`）。
- 局部变量尽量 `final`（`prefer_final_locals` / `prefer_final_fields` / `prefer_final_in_for_each`）。
- 使用 `enum` 而非 `int` 常量枚举（`use_enums`）；优先 `contains` / `isEmpty` / `is!` / `?.` / `??` / 集合展开等惯用法。
- 禁止 `print`（`avoid_print`），日志使用 `getIt<Logger>()`。
- 业务字符串用 `use_raw_strings`；URL 等放入 `lib/misc/url.dart`。
- 不为了通过分析而随意 `// ignore:`；确需忽略必须写清原因。
- 新代码遵循 **不可变** 原则：model 字段用 `final` + `extends Equatable` + `props`（历史可变类按需逐步重构）。
- 文档注释用 `///`；TODO 必须是 `// TODO(user): 说明`（`flutter_style_todos`），并在 `docs/ROADMAP.md` 登记。

## 5. 状态管理（BLoC）

- 每个页面一组 `bloc/event/state`，`state` 用 **sealed class**，至少三种状态：`XxxScreenInitialState` / `XxxScreenLoadedState` / `XxxScreenErrorState`。
- `state`/`event` 必须 `extends Equatable` 并实现 `props`；`LoadedState` 提供 `copyWith`。
- 事件处理器命名 `_onXxx`，签名 `(Event event, Emitter<State> emit)`；异步处理器用 `async` 并 `try/catch` → `ErrorState`（禁止空 catch）。
- 去抖/防抖等事件流变换统一走 `lib/bloc/util/event_transformer.dart`（如 `debounce(...)`），不要在 UI 里散落计时器。
- 页面级 Bloc 在 `BlocProvider` 中 `create` 并派发初始事件；跨页面共享状态放 `lib/bloc/global/`。
- 依赖通过 `getIt<Repository>()` 获取；**不要在 `build` 方法里访问 `getIt`**。

## 6. 数据层

- `MasiroApi` 只负责发请求与把原始数据交给 `Response.fromJson/fromHtml`；**不写业务逻辑**。
- HTML 解析统一用 `package:html`，选择器集中在对应 `Response` 的 `fromHtml/fromDocument`。
- 仓库负责组合、缓存与领域模型转换；转换函数写在 `adapter/`，命名为 `<source>To<Model>`，保持纯函数、可单测。
- Isar：写操作必须包在 `isar.writeTxn` 内（参考各 `Dao`）。
- **修改/新增 Isar 实体时**：必须同步 `lib/data/database/core.dart` 的 `dbCurrentVersion` 并在 `lib/data/database/migration/` 新增迁移文件、加入 `migrations` 列表，保证老用户数据可平滑升级。
- 新增仓库用 `@lazySingleton` / `@injectable` 注解注册，然后运行 `make watch` 重新生成 `lib/di/injectable.config.dart`。

## 7. 错误处理

- 禁止空 `catch`；至少记录日志或转换为业务错误。
- **不要**把 `e.toString()` 直接展示给用户；面向用户的错误必须走本地化文案 + 统一的错误展示组件（`ui/widgets/error_message.dart`、`misc/toast.dart`）。
- 网络错误应逐步收敛到统一拦截器/错误映射（当前 `MasiroRepository` 有 TODO，见 `docs/ROADMAP.md`）。
- 状态属性可能为空时禁止滥用 `!`，先判空再使用。

## 8. 国际化（i18n）

- 所有用户可见文案写入 `lib/l10n/app_zh.arb`，并 **同步** `app_zh_hant_hk.arb`、`app_zh_hant_tw.arb` 两个繁体文件。
- 通过 `context.localizations()`（`lib/misc/context.dart`）取文案；**禁止在 Widget 中硬编码中英文**。
- 修改 ARB 后运行 `make gen-l10n`；生成的 `lib/l10n/app_localizations*.dart` 不手改。

## 9. 生成代码（禁止手改）

以下文件由工具生成，**只通过命令重新生成，不手工编辑**：

- `lib/**/*.g.dart`（Isar）
- `lib/di/injectable.config.dart`（injectable）
- `lib/l10n/app_localizations*.dart`（flutter gen-l10n）
- `*/flutter/generated_plugin_registrant.*`、`*/flutter/generated_plugins.cmake`
- `lib/misc/oss_licenses.dart`（`make licenses`）

改动了实体/注解/ARB 后必须把 **重新生成的结果与源码改动放在同一个提交**，禁止提交"生成物与源码不一致"的状态。

## 10. 提交前必做（Definition of Done）

任一改动合并前必须满足：

1. `make format`（`dart fix --apply` + `dart format .`）后无 diff。
2. `flutter analyze` **不新增任何 error/warning/info**（当前基线存在 18 条 info/warning，见 `docs/ROADMAP.md`，新增问题一律先修）。
3. `flutter test` 通过；修复 bug 必须附带 **回归测试**。
4. 每个异步页面都有 loading / empty / error 三态。
5. 涉及实体、DI、ARB 的改动已重新生成且一致。
6. 平台相关代码用 `isDesktop` / `isMobilePhone`（`lib/misc/platform.dart`）隔离，并在目标平台自测。

## 11. Git 与协作

- 使用 **Conventional Commits**：`feat:` / `fix:` / `refactor:` / `chore:` / `ci:` / `docs:` / `test:` / `perf:`（与现有提交历史一致）。
- 一个提交/PR 只做一件事；描述里写清"改了什么、为什么、如何验证"。
- 禁止提交：密钥/令牌、`.dart_tool/`、`build/`、本地 IDE 配置、与本次改动无关的生成物漂移。
- 主分支保持绿色；不直接向 `main` 推送构建演示性改动。

## 12. 依赖与工具链稳定性（长期）

- **固定 Flutter 版本**：CI 与本地保持一致（推荐 FVM / `.fvmrc`，并统一目前 `stable` 与 `3.29.0` 的差异）。
- 依赖使用 **精确或 caret 范围**，**禁止 `any`**（如 `intl: any`、`build_runner: any`）。
- **禁止 git 分支依赖**（如 `webview_cookie_manager` 指向 `master`）；必须改为不可变 `tag`/`commit` 或发布版本，保证可复现构建。
- `pubspec.lock` 必须提交；升级依赖单独成提交，并写清升级原因与验证结果。
- 升级 Flutter/依赖后必须修复由升级引入的 deprecation（如 `withOpacity`、`Radio.groupValue/onChanged`、`Color.value`）。

## 13. 安全与隐私

- 禁止在日志中输出 Cookie、CSRF Token、密码等敏感信息。
- 所有网络请求走 HTTPS；签名密钥通过 GitHub Actions Secrets 注入，禁止入库。
- 用户凭据仅存储于本地 Isar（Cookie），不得外发。

## 14. 性能与体验

- 优先 `const` 构造；列表使用 `builder` 且懒加载；图片统一 `cached_network_image`（`ui/widgets/cached_image.dart`）。
- 避免在主 isolate 做重计算；高频事件（滚动位置、输入）必须去抖。
- 保持 Edge-to-Edge 与安全区适配；可点击区域满足最小触摸尺寸。

## 15. 常用命令

```bash
flutter pub get            # 拉取依赖
make watch                 # 监听并生成 Isar / injectable 代码
make gen-l10n              # 生成国际化代码
make format                # 自动修复 + 格式化
make licenses              # 重新生成 OSS 许可清单
flutter analyze            # 静态分析（合并门禁）
flutter test               # 单元/Widget 测试
```

平台构建：`flutter build linux` / `flutter build windows` / `flutter build apk --split-per-abi --no-tree-shake-icons`。
