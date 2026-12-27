import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/search/search_screen_bloc.dart';
import 'package:masiro/bloc/screen/search/search_screen_event.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/paged_data.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/search/search_top_bar.dart';

class _FakeRepository implements MasiroRepository {
  @override
  Future<PagedData<Novel>> searchNovels({
    String? keyword,
    int? page,
    bool? isOriginal,
    String? status,
    String? order,
    String? tags,
  }) async =>
      const PagedData(data: [], page: 1, totalCount: 0, totalPages: 0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    getIt
      ..registerSingleton<Logger>(Logger(level: Level.off))
      ..registerSingleton<MasiroRepository>(_FakeRepository());
  });
  tearDown(getIt.reset);

  testWidgets('搜索完成后搜索框显示关键词和已选筛选项', (tester) async {
    final bloc = SearchScreenBloc();
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            // 与搜索页一致：const 实例也必须跟着状态更新。
            child: const SearchTopBar(),
          ),
        ),
      ),
    );
    final l = await AppLocalizations.delegate.load(const Locale('zh'));
    expect(find.text(l.originalBook), findsNothing);

    bloc.add(
      SearchScreenSearched(
        keyword: '轮回',
        filter: const NovelFilter(original: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('轮回'), findsOneWidget);
    expect(find.text(l.originalBook), findsOneWidget);
    expect(find.byIcon(Icons.filter_list_off_rounded), findsOneWidget);
  });
}
