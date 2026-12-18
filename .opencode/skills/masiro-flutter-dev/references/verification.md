# 验证与质量门禁

任何改动在提交前都要跑通本文件流程。目标是**长期稳定**：不引入新的分析告警、不让生成物与源码漂移、不在缺依赖版本约束的情况下合入。

## 1. 环境基线

| 项 | 值 / 说明 |
| --- | --- |
| Dart SDK | `>=3.4.4 <4.0.0`（`pubspec.yaml`） |
| CI Flutter | Android 固定 **3.29.0**；Linux 用 `stable`（存在版本漂移风险，见 ROADMAP） |
| 本地建议 | 用 FVM 固定与 CI 一致的 Flutter 版本，避免出现"本地能过、CI 不过"或反之 |

> ⚠️ 若本地 Flutter 版本高于 CI，`flutter analyze` 可能出现只由版本差异导致的 deprecation 告警（见下文基线），**不要**为消除它们而随意改业务代码或加 `// ignore`，应先对齐版本。

## 2. 标准命令

```bash
flutter pub get

# 改动涉及 @collection / @injectable 注解 → 生成 Isar + DI 代码
make watch                 # dart run build_runner watch --delete-conflicting-outputs
# 一次性生成可用：dart run build_runner build --delete-conflicting-outputs

# 改动涉及 ARB → 生成国际化代码
make gen-l10n              # 或用 flutter gen-l10n

# 格式
make format                # dart fix --apply && dart format .

# 静态分析（合并门禁）
flutter analyze

# 测试
flutter test
```

## 3. 合并门禁（Definition of Done）

1. `make format` 后 `git diff` 无新增变化（说明已格式化）。
2. `flutter analyze` **无新增 error/warning/info**。
3. `flutter test` 全绿；bug 修复附带回归测试。
4. 生成物（`*.g.dart` / `injectable.config.dart` / `app_localizations*.dart`）与源码改动在同一提交，且内容一致。
5. 实体改动已同步 `dbCurrentVersion` 与迁移，并用旧数据手测升级路径。
6. 跨平台改动在目标平台（Android 真机/模拟器 + 至少一个桌面平台）自测过。

## 4. 已知基线（务必对照）

在 **Flutter 3.41.4** 下运行 `flutter analyze`，当前有 **18 条 info/warning，0 error**，全部为旧版本 API 的 deprecation 与一个未使用元素：

- `lib/misc/chrome.dart:34,52` → `empty_catches`
- `comment_card.dart:79`、`theme_color_card.dart:93` → `Color.value` 弃用
- `pagination_dialog.dart:32-33`、`theme_mode_card.dart:72-91` → `Radio.groupValue/onChanged` 弃用（v3.32+ 改用 `RadioGroup`）
- `expandable_brief.dart:30`、`pointer_area_indicator.dart:16,25,39` → `withOpacity` 弃用（改用 `withValues`）
- `chapter_content_scroll.dart:128` → 未使用的 `_jumpToReadPosition`（warning）

处理原则：**升级 Flutter 版本时集中修复**（见 ROADMAP），不要零散改动；但**任何新增告警必须先修**。

> 由于存在基线告警，`flutter analyze` 返回码非 0。若要让 CI 强制门禁，需么先清零基线，要么用「对比基线数量」的方式实现，详见 ROADMAP。

## 5. 常见生成问题排查

- **`injectable.config.dart` 不更新**：确认新类带了 `@injectable`/`@lazySingleton`，然后 `make watch`；生成文件在 `lib/di/`，是提交物。
- **Isar `*.g.dart` 缺失/报错**：`make watch`；确认实体有 `part 'xxx_entity.g.dart';`，新集合已在 `core.dart` 的 `dbSchemas` 注册。
- **l10n 生成告警 `synthetic-package no longer has any effect`**：当前 `l10n.yaml` 的 `synthetic-package: false` 已在新版 Flutter 失效，属于 ROADMAP 的清理项；生成仍会进行，但应尽快移除该字段。
- **`webview_cookie_manager` 拉取失败**：该依赖指向 GitHub `master` 分支，网络波动会导致 `pub get` 失败；这也是 ROADMAP 中"改用不可变引用"的原因。

## 6. 平台构建冒烟

```bash
flutter build linux
flutter build windows
flutter build apk --split-per-abi --no-tree-shake-icons
```

UI 改动建议同时跑一次 debug 运行，确认无 overflow / 无未捕获异常。
