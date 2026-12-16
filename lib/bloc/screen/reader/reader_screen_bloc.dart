import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:isar/isar.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_event.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_state.dart';
import 'package:masiro/bloc/util/event_transformer.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/app_configuration_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/chapter_record.dart';
import 'package:masiro/data/repository/model/loading_status.dart';
import 'package:masiro/data/repository/model/read_position.dart';
import 'package:masiro/data/repository/model/reader_direction.dart';
import 'package:masiro/data/repository/model/reading_mode.dart';
import 'package:masiro/data/repository/novel_record_repository.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/debug_tools.dart';
import 'package:masiro/misc/offline_download.dart';

class ReaderScreenBloc extends Bloc<ReaderScreenEvent, ReaderScreenState> {
  final masiroRepository = getIt<MasiroRepository>();
  final novelRecordRepository = getIt<NovelRecordRepository>();
  final appConfigurationRepository = getIt<AppConfigurationRepository>();
  final userRepository = getIt<UserRepository>();

  final int novelId;

  /// 本次加载章节后要落到的位置（由自动翻章事件决定）。
  bool _startAtBeginning = false;
  bool _startAtEnd = false;

  /// 最近一次请求的章节。阅读页失败页重试时必须用它，不能用 ReaderScreen
  /// 初始的 widget.chapterId；否则翻到下一章超时后重试会回到最早的章节。
  int _lastRequestedChapterId = 0;
  int get lastRequestedChapterId => _lastRequestedChapterId;

  ReaderScreenBloc({
    required this.novelId,
  }) : super(ReaderScreenInitialState()) {
    on<ReaderScreenChapterDetailRequested>(_onRequestReaderScreenChapterDetail);
    on<ReaderScreenHudToggled>(_onToggleReaderScreenHud);
    on<ReaderScreenPositionChanged>(
      _onChangeReaderScreenPosition,
      transformer: debounce(const Duration(milliseconds: 500)),
    );
    on<ReaderScreenChapterNavigated>(_onReaderScreenChapterNavigated);
    on<ReaderScreenFontSizeChanged>(_onReaderScreenFontSizeChanged);
    on<ReaderScreenDirectionChanged>(_onReaderScreenDirectionChanged);
    on<ReaderScreenAutoNextChapterChanged>(
      _onReaderScreenAutoNextChapterChanged,
    );
    on<ReaderScreenMarginsChanged>(_onReaderScreenMarginsChanged);
    on<ReaderScreenVolumeKeysChanged>(_onReaderScreenVolumeKeysChanged);
    on<ReaderScreenShowOriginalBlankChanged>(
      _onReaderScreenShowOriginalBlankChanged,
    );
    on<ReaderScreenPageTurnChanged>(_onReaderScreenPageTurnChanged);
    on<ReaderScreenFirstLineIndentChanged>(
      _onReaderScreenFirstLineIndentChanged,
    );
    on<ReaderScreenChapterActionsChanged>(
      _onReaderScreenChapterActionsChanged,
    );
    on<ReaderScreenTextSelectionChanged>(
      _onReaderScreenTextSelectionChanged,
    );
  }

  Future<void> _onRequestReaderScreenChapterDetail(
    ReaderScreenChapterDetailRequested event,
    Emitter<ReaderScreenState> emit,
  ) async {
    _lastRequestedChapterId = event.chapterId;
    try {
      final chapterId = event.chapterId;
      // 本地有离线章节就优先读本地，没有才走网络。
      final offlineDetail =
          await OfflineDownloadManager.instance.readChapter(novelId, chapterId);
      final chapterDetail =
          offlineDetail ?? await masiroRepository.getChapterDetail(
            novelId,
            chapterId,
          );
      final currentUser = await userRepository.getCurrentUser();
      // 只有阅读页真正加载章节时才更新「本机上次读到」；
      // 离线下载走仓库/下载队列，不经过这里，不会误改进度。
      final userId = currentUser?.userId ?? defaultUserId;
      await PreferencesRepository().setLastReadChapter(
        userId,
        novelId,
        chapterDetail.chapterId,
      );
      // 鸿蒙上 currentUser 可能还没写入（JSON 存储首次启动），
      // 用默认用户兜底，避免整页报「发生未知错误」。
      final chapterRecord = await novelRecordRepository.findChapterRecord(
        currentUser?.userId ?? defaultUserId,
        chapterId,
        ReadingMode.scroll,
      );
      final elements = chapterDetail.content.elements;
      final openAtEnd = _startAtEnd;
      final ReadPosition initialPosition;
      if (_startAtBeginning || elements.isEmpty) {
        initialPosition = startPosition;
      } else if (_startAtEnd) {
        initialPosition = ReadPosition(
          elementIndex: elements.length - 1,
          elementTopOffset: 0,
        );
      } else {
        initialPosition = chapterRecord?.position ?? startPosition;
      }
      _startAtBeginning = false;
      _startAtEnd = false;
      final appConfig = await appConfigurationRepository.getAppConfiguration();
      final preferences = PreferencesRepository();
      final perNovelDirection = preferences.readerDirectionForNovel(novelId);
      final settings = ReaderSettings(
        direction: perNovelDirection == null
            ? ReaderDirection.fromName(preferences.readerDirection)
            : ReaderDirection.fromName(perNovelDirection),
        perNovel: perNovelDirection != null,
        autoNextChapter: preferences.autoNextChapter,
        horizontalMargin: preferences.readerMarginH,
        verticalMargin: preferences.readerMarginV,
        volumeKeysPageTurn: preferences.volumeKeysPageTurn,
        showOriginalBlank: preferences.showOriginalBlank,
        firstLineIndent: preferences.firstLineIndent,
        showChapterActions: preferences.showChapterActions,
        allowTextSelection: preferences.allowTextSelection,
        pageTurn: ReaderPageTurn.fromName(preferences.readerPageTurn),
      );
      readerPageTurnNotifier.value = settings.pageTurn;
      readerFontSizeNotifier.value = appConfig.fontSize;
      emit(
        ReaderScreenLoadedState(
          chapterDetail: chapterDetail,
          position: initialPosition,
          fontSize: appConfig.fontSize,
          readerSettings: settings,
          openAtEnd: openAtEnd,
        ),
      );
    } catch (e, stackTrace) {
      // 阅读页失败时把真实原因写进日志，便于定位（之前只看得到「未知错误」）。
      getIt<Logger>().e('阅读页加载失败', error: e, stackTrace: stackTrace);
      emit(ReaderScreenErrorState(failure: toFailure(e)));
    }
  }

  void _onToggleReaderScreenHud(
    ReaderScreenHudToggled event,
    Emitter<ReaderScreenState> emit,
  ) {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    final loadedState = state as ReaderScreenLoadedState;
    final isHudVisible = loadedState.isHudVisible;
    emit(loadedState.copyWith(isHudVisible: !isHudVisible));
  }

  Future<void> _onChangeReaderScreenPosition(
    ReaderScreenPositionChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    final loadedState = state as ReaderScreenLoadedState;
    final chapterId = loadedState.chapterDetail.chapterId;
    final readingMode = loadedState.readingMode;
    final currentUser = await userRepository.getCurrentUser();
    final chapterRecord = await novelRecordRepository.findChapterRecord(
      currentUser!.userId,
      chapterId,
      readingMode,
    );
    await novelRecordRepository.putChapterRecord(
      ChapterRecord(
        id: chapterRecord?.id ?? Isar.autoIncrement,
        chapterId: chapterId,
        novelId: novelId,
        position: event.position,
        readingMode: readingMode,
        userId: currentUser.userId,
      ),
    );
  }

  Future<void> _onReaderScreenChapterNavigated(
    ReaderScreenChapterNavigated event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    final loadedState = state as ReaderScreenLoadedState;
    _startAtBeginning = event.startAtBeginning;
    _startAtEnd = event.startAtEnd;
    emit(loadedState.copyWith(loadingStatus: LoadingStatus.loading));
    add(ReaderScreenChapterDetailRequested(chapterId: event.chapterId));
  }

  Future<void> _onReaderScreenFontSizeChanged(
    ReaderScreenFontSizeChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    final appConfig = await appConfigurationRepository.getAppConfiguration();
    final nextAppConfig = appConfig.copyWith(fontSize: event.fontSize);
    await appConfigurationRepository.putAppConfiguration(nextAppConfig);
    readerFontSizeNotifier.value = event.fontSize;
    final loadedState = state as ReaderScreenLoadedState;
    emit(loadedState.copyWith(fontSize: event.fontSize));
  }

  Future<void> _onReaderScreenDirectionChanged(
    ReaderScreenDirectionChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    final loadedState = state as ReaderScreenLoadedState;
    final preferences = PreferencesRepository();
    if (event.perNovel) {
      await preferences.setReaderDirectionForNovel(
        novelId,
        event.direction.name,
      );
    } else {
      await preferences.setReaderDirectionForNovel(novelId, null);
      await preferences.setReaderDirection(event.direction.name);
    }
    emit(
      loadedState.copyWith(
        readerSettings: loadedState.readerSettings.copyWith(
          direction: event.direction,
          perNovel: event.perNovel,
        ),
      ),
    );
  }

  Future<void> _onReaderScreenAutoNextChapterChanged(
    ReaderScreenAutoNextChapterChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    final preferences = PreferencesRepository();
    try {
      await preferences.setAutoNextChapter(event.enabled);
    } catch (error) {
      // 写入失败也要更新界面，避免开关「看起来被关上」。
      getIt<Logger>().e('保存连续翻章设置失败', error: error);
    }
    final loadedState = state as ReaderScreenLoadedState;
    emit(
      loadedState.copyWith(
        readerSettings: loadedState.readerSettings.copyWith(
          autoNextChapter: event.enabled,
        ),
      ),
    );
  }

  Future<void> _onReaderScreenMarginsChanged(
    ReaderScreenMarginsChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    final preferences = PreferencesRepository();
    try {
      await preferences.setReaderMarginH(event.horizontal);
      await preferences.setReaderMarginV(event.vertical);
    } catch (error) {
      getIt<Logger>().e('保存阅读留白失败', error: error);
    }
    final loadedState = state as ReaderScreenLoadedState;
    emit(
      loadedState.copyWith(
        readerSettings: loadedState.readerSettings.copyWith(
          horizontalMargin: event.horizontal,
          verticalMargin: event.vertical,
        ),
      ),
    );
  }

  Future<void> _onReaderScreenVolumeKeysChanged(
    ReaderScreenVolumeKeysChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    try {
      await PreferencesRepository().setVolumeKeysPageTurn(event.enabled);
    } catch (_) {
      // 持久化失败也不影响本次会话的开关状态。
    }
    final loadedState = state as ReaderScreenLoadedState;
    emit(
      loadedState.copyWith(
        readerSettings: loadedState.readerSettings.copyWith(
          volumeKeysPageTurn: event.enabled,
        ),
      ),
    );
  }

  Future<void> _onReaderScreenShowOriginalBlankChanged(
    ReaderScreenShowOriginalBlankChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    try {
      await PreferencesRepository().setShowOriginalBlank(event.enabled);
    } catch (_) {
      // 持久化失败也不影响本次会话的开关状态。
    }
    final loadedState = state as ReaderScreenLoadedState;
    emit(
      loadedState.copyWith(
        readerSettings: loadedState.readerSettings.copyWith(
          showOriginalBlank: event.enabled,
        ),
      ),
    );
  }

  Future<void> _onReaderScreenPageTurnChanged(
    ReaderScreenPageTurnChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    if (showDebugTools && getIt.isRegistered<Logger>()) {
      getIt<Logger>().i('page-turn: event ${event.pageTurn.name}');
    }
    try {
      await PreferencesRepository().setReaderPageTurn(event.pageTurn.name);
    } catch (_) {
      // 持久化失败不影响本次会话。
    }
    readerPageTurnNotifier.value = event.pageTurn;
    final loadedState = state as ReaderScreenLoadedState;
    emit(
      loadedState.copyWith(
        readerSettings: loadedState.readerSettings.copyWith(
          pageTurn: event.pageTurn,
        ),
      ),
    );
  }

  Future<void> _onReaderScreenFirstLineIndentChanged(
    ReaderScreenFirstLineIndentChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    try {
      await PreferencesRepository().setFirstLineIndent(event.enabled);
    } catch (_) {
      // 持久化失败不影响本次会话。
    }
    final loadedState = state as ReaderScreenLoadedState;
    emit(
      loadedState.copyWith(
        readerSettings: loadedState.readerSettings.copyWith(
          firstLineIndent: event.enabled,
        ),
      ),
    );
  }

  Future<void> _onReaderScreenChapterActionsChanged(
    ReaderScreenChapterActionsChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    try {
      await PreferencesRepository().setShowChapterActions(event.enabled);
    } catch (_) {
      // 持久化失败不影响本次会话。
    }
    final loadedState = state as ReaderScreenLoadedState;
    emit(
      loadedState.copyWith(
        readerSettings: loadedState.readerSettings.copyWith(
          showChapterActions: event.enabled,
        ),
      ),
    );
  }

  Future<void> _onReaderScreenTextSelectionChanged(
    ReaderScreenTextSelectionChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    if (state is! ReaderScreenLoadedState) {
      return;
    }
    try {
      await PreferencesRepository().setAllowTextSelection(event.enabled);
    } catch (_) {
      // 持久化失败不影响本次会话。
    }
    final loadedState = state as ReaderScreenLoadedState;
    emit(
      loadedState.copyWith(
        readerSettings: loadedState.readerSettings.copyWith(
          allowTextSelection: event.enabled,
        ),
      ),
    );
  }

  Future<String> purchasePaidChapter(PaymentInfo paymentInfo) async {
    if (state is! ReaderScreenLoadedState) {
      throw Exception(
        '''Current state isn't an instance of the `ReaderScreenLoadedState`.''',
      );
    }
    final loadedState = state as ReaderScreenLoadedState;
    final csrfToken = loadedState.chapterDetail.csrfToken;
    final msg = await masiroRepository.purchasePaidChapter(
      chapterId: paymentInfo.chapterId,
      cost: paymentInfo.cost,
      type: paymentInfo.type,
      csrfToken: csrfToken,
    );
    add(ReaderScreenChapterNavigated(chapterId: paymentInfo.chapterId));
    return msg;
  }
}
