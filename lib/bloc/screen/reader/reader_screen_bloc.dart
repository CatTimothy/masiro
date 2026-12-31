import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:isar/isar.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_event.dart';
import 'package:masiro/bloc/screen/reader/reader_screen_state.dart';
import 'package:masiro/bloc/util/event_transformer.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/app_configuration_repository.dart';
import 'package:masiro/data/repository/history_repository.dart';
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
    on<ReaderScreenSettingsChanged>(_onReaderScreenSettingsChanged);
  }

  Future<void> _onRequestReaderScreenChapterDetail(
    ReaderScreenChapterDetailRequested event,
    Emitter<ReaderScreenState> emit,
  ) async {
    _lastRequestedChapterId = event.chapterId;
    try {
      final chapterId = event.chapterId;
      final (chapterDetail, fromNetwork) = await _loadChapter(chapterId);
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
      final settings =
          PreferencesRepository().loadReaderSettings(novelId: novelId);
      if (fromNetwork && settings.autoDownloadRead) {
        unawaited(_saveForOffline(userId, chapterDetail));
      }
      readerPageTurnNotifier.value = settings.pageTurn;
      readerLongPressImageNotifier.value = settings.longPressImage;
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

  /// 手动下载的章节优先读本地；阅读时自动存下的章节先走网络（保证看到
  /// 作者的最新修订），加载失败才用本地。返回值第二项表示是否来自网络。
  Future<(ChapterDetail, bool)> _loadChapter(int chapterId) async {
    final manager = OfflineDownloadManager.instance;
    // 任务清单没载入时分不清手动下载和自动存下的，会一直读旧内容。
    await manager.ensureLoaded();
    final offline = await manager.readChapter(novelId, chapterId);
    if (offline != null && !manager.isAutoSaved(novelId, chapterId)) {
      return (offline, false);
    }
    try {
      final online =
          await masiroRepository.getChapterDetail(novelId, chapterId);
      return (online, true);
    } catch (error) {
      if (offline == null) {
        rethrow;
      }
      getIt<Logger>().w('章节加载失败，改用离线内容: $error');
      return (offline, false);
    }
  }

  Future<void> _saveForOffline(int userId, ChapterDetail detail) {
    return OfflineDownloadManager.instance.saveReadChapter(
      novelId: novelId,
      detail: detail,
      loadMeta: () async {
        final meta = await HistoryRepository().loadNovelMeta(userId, novelId);
        if (meta != null && meta.title.isNotEmpty) {
          return (title: meta.title, coverUrl: meta.coverUrl);
        }
        final novel = await masiroRepository.getNovelDetail(novelId);
        return (title: novel.header.title, coverUrl: novel.header.coverImg);
      },
    );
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

  /// 先更新界面再保存：拖动滑块时不用等写入，保存失败也不影响本次会话。
  Future<void> _onReaderScreenSettingsChanged(
    ReaderScreenSettingsChanged event,
    Emitter<ReaderScreenState> emit,
  ) async {
    final current = state;
    if (current is! ReaderScreenLoadedState) {
      return;
    }
    final previous = current.readerSettings;
    final next = event.settings;
    readerPageTurnNotifier.value = next.pageTurn;
    readerLongPressImageNotifier.value = next.longPressImage;
    emit(current.copyWith(readerSettings: next));
    try {
      await PreferencesRepository().saveReaderSettings(
        next,
        previous: previous,
        novelId: novelId,
      );
    } catch (error) {
      getIt<Logger>().e('保存阅读设置失败', error: error);
    }
    // 在阅读页打开「自动下载」时，正在读的这一章也要存，不用重新进来一次。
    if (next.autoDownloadRead && !previous.autoDownloadRead) {
      final user = await userRepository.getCurrentUser();
      unawaited(
        _saveForOffline(user?.userId ?? defaultUserId, current.chapterDetail),
      );
    }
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
