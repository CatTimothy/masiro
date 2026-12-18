---
name: Masiro Flutter 开发
description: 在本仓库（masiro Flutter 客户端）中新增或修改功能、修复缺陷、评审代码时使用。涵盖分层架构落地、页面/BLoC/Repository/Dio API/Isar 实体与迁移/ARB 文案/路由的增改流程，以及代码生成、格式检查、分析与测试等提交前门禁。当需求涉及 lib/ui、lib/bloc、lib/data、lib/di、lib/misc、lib/l10n 时使用。
---

# Masiro Flutter 开发工作流

本技能把 `AGENTS.md` 的规范落到一次具体的开发任务上。**先读根目录 `AGENTS.md`**（架构、命名、风格、门禁的唯一权威），本文件只讲"怎么做"。

## 何时使用

- 在 `lib/` 下新增/修改页面、Bloc、Repository、API、Isar 实体、路由、文案。
- 修复线上问题、评审 PR、重构历史代码。
- 需要生成代码（Isar / injectable / l10n）或跑质量门禁时。

## 前置知识（本项目技术栈）

| 关注点 | 方案 | 位置 |
| --- | --- | --- |
| 状态 | `flutter_bloc`（Cubit/Bloc） | `lib/bloc` |
| 路由 | `go_router` | `lib/misc/router.dart` |
| 依赖注入 | `get_it` + `injectable` | `lib/di`、`lib/di/injectable.config.dart`(生成) |
| 网络 | `dio`（含 cookie/cache 拦截器） | `lib/data/network`、`lib/di/get_it.dart` |
| 本地库 | `isar` | `lib/data/database` |
| 刷新 | `easy_refresh` | `lib/misc/easy_refresh.dart` |
| 国际化 | `flutter gen-l10n` + ARB | `lib/l10n` |
| 平台判断 | `isDesktop` / `isMobilePhone` | `lib/misc/platform.dart` |

## 标准工作流

1. **读规则**：`AGENTS.md`（必须）→ 需要细节时读本技能 `references/`。
2. **定位分层**：确定改动属于 UI / BLoC / Repository / Network / Database / 工具 / 文案，只改对应层，遵守"依赖只能向内"。
3. **按模板实现**：见 `references/architecture.md`，其中每种任务（加页面、加接口、加实体+迁移、加路由、加文案）都有文件清单与代码骨架。
4. **遵守风格**：见 `references/code-style.md`（含正反例）。
5. **生成代码**：改动了 `@collection` 实体、`@injectable/@lazySingleton` 注解或 ARB，运行 `make watch` / `make gen-l10n`。
6. **本地验证**：见 `references/verification.md`，依次执行格式、分析、测试，并对照已知基线。
7. **自查清单**：每条都过一遍
   - [ ] 依赖方向正确，UI 未直接碰 Dio/Isar/Response。
   - [ ] state 为 sealed 三态，event/state 实现 `props`。
   - [ ] 异步页面有 loading/empty/error 三态。
   - [ ] 文案进 ARB 且三份（zh / zh_Hant_HK / zh_Hant_TW）同步。
   - [ ] 实体改动同步了 `dbCurrentVersion` 与迁移。
   - [ ] 生成物与源码一致，未手改生成文件。
   - [ ] 平台差异用 `isDesktop`/`isMobilePhone` 隔离。
   - [ ] `flutter analyze` 无新增问题，`flutter test` 通过。
   - [ ] 计划/延期项登记到 `docs/ROADMAP.md`，TODO 写成 `// TODO(user): …`。
8. **提交**：Conventional Commits（`feat/fix/refactor/chore/ci/docs/test/perf`），一个提交一件事。

## 参考文档

- `references/architecture.md`：分层职责 + 各类改动的文件清单与代码骨架。
- `references/code-style.md`：代码风格细则与正反例。
- `references/verification.md`：命令、质量门禁、已知基线、常见生成问题排查。
- `docs/ROADMAP.md`（仓库根）：后续开发项与技术债，选任务前先看这里。

## 关键红线（违反即打回）

- 在 UI 里直接 `getIt<Dio>()` / 直接查 Isar / 直接 new Repository。
- 硬编码用户可见文案；只改一份 ARB。
- 手改 `*.g.dart` / `injectable.config.dart` / `app_localizations*.dart`。
- 新增 Isar 字段却不升版本、不写迁移。
- 空 `catch` 或把 `e.toString()` 直接弹给用户。
- 提交与改动无关的生成物漂移或密钥文件。
