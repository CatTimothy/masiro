# 代码风格细则与正反例

唯一标准是仓库根目录的 `analysis_options.yaml`（`flutter_lints` + 自定义规则）。本文件是对它的工程化说明与示例。**不要靠记忆写风格，改完跑 `make format` + `flutter analyze`。**

## 1. 格式与导入

- 单引号、2 空格缩进、尾随逗号、行宽交给 `dart format`。
- 导入一律用 package 绝对路径，并按 `directives_ordering` 分组：

```dart
// dart:
import 'dart:io';

// package:
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/misc/platform.dart';

// 相对/part（本仓库几乎不用相对导入，生成文件除外）
```

- ❌ `import '../model/novel.dart';` ✅ `import 'package:masiro/data/repository/model/novel.dart';`

## 2. 命名

```dart
// ✅ 常量 lowerCamelCase
const defaultThemeColor = 0xFF6750A4;
const dbCurrentVersion = 2;

// ✅ 私有顶层
const _defaultPageSize = 10;

// ✅ 类 PascalCase；文件 snake_case
class NovelScreenBloc { /* ... */ } // novel_screen_bloc.dart

// ✅ 私有成员 _ 前缀
final _masiroRepository = getIt<MasiroRepository>();
```

## 3. 类型与不变性

- 新 model 用 `final` 字段 + `Equatable`：

```dart
final class Novel extends Equatable {
  final int id;
  final String title;

  const Novel({required this.id, required this.title});

  @override
  List<Object?> get props => [id, title];
}
```

- state/event 用 `sealed` / `final class`（见 `architecture.md`）。
- 简单枚举直接 `enum`，不要用 `int` 常量模拟：

```dart
// ✅
enum ReadingMode { page, scroll }
// ❌
const readingModePage = 0;
```

- 局部变量尽量 `final`（`prefer_final_locals`）：

```dart
// ✅
final total = firstPage.pages;
for (final v in volumes) { /* ... */ }
```

## 4. 空安全与惯用法

```dart
// ✅ 优先 ?. / ?? / is! / isEmpty / contains
final author = novel.author ?? '';
if (records is! List<Record>) return;
if (items.isEmpty) return;

// ❌ 滥用 !
final author = novel.author!;

// ✅ 集合展开而非 addAll
final all = [...first, ...second];
```

## 5. 函数

- 显式返回类型（`always_declare_return_types`）：

```dart
// ✅
Future<void> logout() async { /* ... */ }
int rank() => 0;

// ❌ 缺返回类型
logout() async {}
```

- 简单映射写顶层纯函数（adapter 风格），便于单测：

```dart
Novel novelResponseToNovel(NovelResponse n) {
  return Novel(id: n.id, title: n.title);
}
```

## 6. 日志与错误

```dart
final _logger = getIt<Logger>();

// ✅ 记录并转换
try {
  await repo.load();
} catch (e, s) {
  _logger.e('load failed', error: e, stackTrace: s);
  emit(XxxErrorState(message: e.toString()));
}

// ❌ 空 catch
try { await repo.load(); } catch (_) {}

// ❌ print
print('debug');
```

> 注意：当前代码把 `e.toString()` 放进错误态展示给用户，属于**历史写法**。新代码不要扩大这种模式；面向用户应使用本地化文案（见 `docs/ROADMAP.md` 的统一错误处理）。

## 7. TODO

必须是 `// TODO(user): 说明` 格式（`flutter_style_todos`），并在 `docs/ROADMAP.md` 登记：

```dart
// ✅
// TODO(qixiao): Implement functionality to allow user to set filter options

// ❌
// todo: filter
```

## 8. Widget 相关

- 能 `const` 就 `const`；`SizedBox` 用宽高而非 `Container`（`sized_box_shrink_expand`）。
- 字符串一律走本地化：

```dart
final localizations = context.localizations();
Text(localizations.noContentMessage);
```

- 平台差异用 `isDesktop` / `isMobilePhone` 隔离，不要在 build 里散落 `Platform.isXxx`。

## 9. 注释

- 公共 API 用 `///` 文档注释；`comment_references` 要求 `[Symbol]` 引用真实存在。
- 复杂逻辑解释**为什么**，不解释**是什么**。

## 10. 提交前自检命令

```bash
make format        # dart fix --apply && dart format .
flutter analyze    # 必须无新增问题
```
