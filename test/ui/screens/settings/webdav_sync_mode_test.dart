import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/bloc/global/sync_cubit.dart';
import 'package:masiro/data/sync/sync_config.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/ui/screens/settings/webdav_sync_screen.dart';

class _FakeSyncCubit extends Cubit<SyncViewState> implements SyncCubit {
  _FakeSyncCubit()
      : super(
          SyncViewState.initial().copyWith(
            initialized: true,
            config: const SyncConfig(url: 'https://a/', syncPassword: 'x'),
          ),
        );

  @override
  Future<void> saveConfig(SyncConfig config) async =>
      emit(state.copyWith(config: config));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('选了同步模式就保存，离开再进来不会变回实时', (tester) async {
    tester.view.physicalSize = const Size(600, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cubit = _FakeSyncCubit();
    addTearDown(cubit.close);
    Widget screen() => MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BlocProvider<SyncCubit>.value(
            value: cubit,
            child: const WebDavSyncScreen(),
          ),
        );
    SegmentedButton<WebDavSyncMode> button() =>
        tester.widget(find.byType(SegmentedButton<WebDavSyncMode>));

    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(button().selected, {WebDavSyncMode.realtime});
    final l10n = AppLocalizations.of(
      tester.element(find.byType(WebDavSyncScreen)),
    )!;
    await tester.tap(find.text(l10n.webDavModeDataSaver));
    await tester.pumpAndSettle();
    expect(cubit.state.config.mode, WebDavSyncMode.dataSaver);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(button().selected, {WebDavSyncMode.dataSaver});
  });
}
