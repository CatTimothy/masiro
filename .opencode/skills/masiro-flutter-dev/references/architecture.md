# 架构与代码骨架

本文件给出各层职责、依赖方向，以及常见改动类型的**文件清单 + 可复制骨架**。骨架与仓库现有代码（`novel`、`favorites` 等）保持一致。

## 分层总览

```
lib/
├── main.dart                  # 入口：windowManager 初始化 → setupGetIt() → performMigrationIfNeeded() → runApp
├── ui/
│   ├── app.dart               # MaterialApp.router + 全局 MultiBlocProvider
│   ├── screens/<feature>/      # 页面与其局部组件
│   └── widgets/               # 跨页面通用组件
├── bloc/
│   ├── global/                # 全局状态（用户、主题）
│   ├── screen/<feature>/       # 页面级 bloc/event/state
│   └── util/event_transformer.dart
├── data/
│   ├── network/               # masiro_api.dart + response/
│   ├── database/              # core.dart + dao/ + entity/ + migration/
│   └── repository/            # repository + adapter/ + model/
├── di/                        # get_it.dart, injectable.dart, injectable.config.dart(生成)
├── l10n/                      # ARB + 生成代码
└── misc/                      # 工具函数、常量、扩展
```

依赖方向：`ui → bloc → repository → (network | database)`。逆依赖（下层引用上层）一律不允许。

## 任务 A：新增一个页面（含 Bloc）

以 `reader` 页面为范例。需要 4 个文件 + 2 处接线：

1. `lib/bloc/screen/<feature>/<feature>_screen_state.dart`
2. `lib/bloc/screen/<feature>/<feature>_screen_event.dart`
3. `lib/bloc/screen/<feature>/<feature>_screen_bloc.dart`
4. `lib/ui/screens/<feature>/<feature>_screen.dart`
5. `lib/misc/router.dart` 登记 `RoutePath` 与 `GoRoute`
6. 若需本地化文案，改 `lib/l10n/*.arb`

### State（sealed + Equatable + copyWith）

```dart
// lib/bloc/screen/novel/novel_screen_state.dart
sealed class XxxScreenState extends Equatable {
  const XxxScreenState();

  @override
  List<Object?> get props => [];
}

final class XxxScreenInitialState extends XxxScreenState {
  const XxxScreenInitialState();
}

final class XxxScreenErrorState extends XxxScreenState {
  final String? message;

  const XxxScreenErrorState({this.message});

  @override
  List<Object?> get props => [message];
}

final class XxxScreenLoadedState extends XxxScreenState {
  final XxxData data;

  const XxxScreenLoadedState({required this.data});

  XxxScreenLoadedState copyWith({XxxData? data}) {
    return XxxScreenLoadedState(data: data ?? this.data);
  }

  @override
  List<Object?> get props => [data];
}
```

> 注意：仅用于数据容器、且**模型**需要可变时（如 `LoadingStatus` 混在已加载态里）可参考 `reader_screen_state.dart` 用可变 `LoadedState`，但新代码优先 `final` + `copyWith`。

### Event（sealed + Equatable）

```dart
sealed class XxxScreenEvent extends Equatable {
  const XxxScreenEvent();

  @override
  List<Object?> get props => [];
}

final class XxxScreenRequested extends XxxScreenEvent {
  const XxxScreenRequested();
}

final class XxxScreenRefreshed extends XxxScreenEvent {
  const XxxScreenRefreshed();
}
```

### Bloc

```dart
class XxxScreenBloc extends Bloc<XxxScreenEvent, XxxScreenState> {
  final _repository = getIt<XxxRepository>();

  XxxScreenBloc() : super(const XxxScreenInitialState()) {
    on<XxxScreenRequested>(_onRequested);
    on<XxxScreenRefreshed>(_onRefreshed);
  }

  Future<void> _onRequested(
    XxxScreenRequested event,
    Emitter<XxxScreenState> emit,
  ) async {
    try {
      final data = await _repository.getData();
      emit(XxxScreenLoadedState(data: data));
    } catch (e, s) {
      _logger.e('Failed to load xxx', error: e, stackTrace: s);
      emit(XxxScreenErrorState(message: e.toString()));
    }
  }
}
```

### Screen（BlocProvider + switch 三态）

```dart
class XxxScreen extends StatefulWidget {
  const XxxScreen({super.key});

  @override
  State<XxxScreen> createState() => _XxxScreenState();
}

class _XxxScreenState extends State<XxxScreen> {
  @override
  Widget build(BuildContext context) {
    return Material(
      child: SafeArea(
        child: BlocProvider(
          create: (_) => XxxScreenBloc()..add(const XxxScreenRequested()),
          child: BlocBuilder<XxxScreenBloc, XxxScreenState>(
            builder: (context, state) {
              switch (state) {
                case XxxScreenInitialState():
                  return const Column(children: [LinearProgressIndicator()]);
                case XxxScreenErrorState():
                  return ErrorMessage(message: state.message);
                case XxxScreenLoadedState():
                  return buildBody(context, state);
              }
            },
          ),
        ),
      ),
    );
  }
}
```

### 路由接线（`lib/misc/router.dart`）

```dart
class RoutePath {
  // ...
  static const String xxx = '/xxx';
}

// 顶层路由（全屏页）或放进 _applicationShellRoutes（带底部导航）
GoRoute(
  path: RoutePath.xxx,
  builder: (context, state) {
    final params = state.extra as Map;
    final id = params['id']!;
    return XxxScreen(id: id);
  },
),
```

> 现状：路由参数通过 `state.extra as Map` 传递（弱类型）。新增页面请**至少**在 builder 内做判空/类型收敛，避免强转崩溃；后续见 `docs/ROADMAP.md` 的类型安全路由改造。

## 任务 B：新增一个网络接口 + 仓库方法

1. `lib/misc/url.dart`：新增接口路径常量。
2. `lib/data/network/response/xxx_response.dart`：定义响应模型，提供 `fromJson` 或 `fromHtml`。
3. `lib/data/network/masiro_api.dart`：新增静态方法，发请求并构造 Response。
4. `lib/data/repository/model/xxx.dart`：领域模型（`final` 字段 + Equatable）。
5. `lib/data/repository/adapter/xxx_response_adapter.dart`：`xxxResponseToXxx(...)`。
6. `lib/data/repository/<name>_repository.dart`：组合、缓存、转换为领域模型。

```dart
// response
class XxxResponse {
  final int id;
  final String title;

  const XxxResponse({required this.id, required this.title});

  factory XxxResponse.fromJson(Map<String, dynamic> json) {
    return XxxResponse(id: json['id'] as int, title: json['title'] as String);
  }
}
```

```dart
// api（始终用 getIt<Dio>()，带必要 headers/Referer）
static Future<XxxResponse> getXxx(int id) async {
  final response = await _dio.get(
    MasiroUrl.xxx,
    queryParameters: {'id': id},
  );
  return XxxResponse.fromJson(response.data);
}
```

```dart
// adapter（纯函数，便于单测）
Xxx xxxResponseToXxx(XxxResponse r) => Xxx(id: r.id, title: r.title);
```

仓库注解：`@lazySingleton`（跨页面共享/有缓存）或 `@injectable`（无状态、每次新建）。改完运行 `make watch`。

## 任务 C：新增 / 修改 Isar 实体（含迁移）

1. 在 `lib/data/database/entity/` 新增/修改 `xxx_entity.dart`（带 `part 'xxx_entity.g.dart';`）。
2. 若是新集合：在 `lib/data/database/core.dart` 的 `dbSchemas` 注册 `XxxEntitySchema`。
3. **必须**：`lib/data/database/core.dart` 中 `dbCurrentVersion` 自增。
4. **必须**：在 `lib/data/database/migration/` 新增 `migration_<from>_to_<to>.dart`，并加入 `migration.dart` 的 `migrations` 列表（顺序敏感）。
5. `make watch` 生成 `*.g.dart`。
6. DAO 的写操作用 `writeTxn`。

```dart
// core.dart
const dbCurrentVersion = 3;

List<CollectionSchema<dynamic>> dbSchemas = [
  // ...
  XxxEntitySchema,
];
```

```dart
// migration_2_to_3.dart
final migration2To3 = Migration(
  startVersion: 2,
  endVersion: 3,
  migrate: (Isar isar) async {
    // 读旧数据 → 转换 → 写回；使用 dao / isar，不要绕过事务
    final dao = getIt<XxxDao>();
    // ...
  },
);
```

## 任务 D：新增/修改文案

1. 在 `lib/l10n/app_zh.arb` 增加键；**同步** `app_zh_hant_hk.arb`、`app_zh_hant_tw.arb`。
2. `make gen-l10n`。
3. Widget 中通过 `context.localizations().xxxKey` 使用。

## 全局状态（`lib/bloc/global/`）

只有跨页面、生命周期与 App 一致的状态才放全局（`UserBloc`、`AppThemeCubit`），并在 `ui/app.dart` 的 `MultiBlocProvider` 注册。页面私有状态一律放页面级 Bloc。

## 常见反例

- ❌ 在 Widget 里 `final novels = await getIt<MasiroRepository>().getFavorites();`。
- ❌ 在 `Bloc` 里 `Navigator.push(...)`；导航应由 UI 层（`go_router`）根据结果触发。
- ❌ UI 直接使用 `NovelResponse`；应经 adapter 转成 `Novel`。
- ❌ 新增字段后只跑 `make watch`、忘了升 `dbCurrentVersion`/写迁移。
