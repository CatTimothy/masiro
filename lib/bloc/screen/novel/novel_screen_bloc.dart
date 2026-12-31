import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_event.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/offline_download.dart';

class NovelScreenBloc extends Bloc<NovelScreenEvent, NovelScreenState> {
  final _masiroRepository = getIt<MasiroRepository>();
  final _favoritesRepository = getIt<FavoritesRepository>();
  final _userRepository = getIt<UserRepository>();

  int novelId;

  NovelScreenBloc({required this.novelId}) : super(NovelScreenInitialState()) {
    on<NovelScreenRefreshed>(_onNovelScreenRefreshed);
    on<NovelScreenChapterRead>(_onNovelScreenChapterRead);
    on<NovelScreenNovelFavorited>(_onNovelScreenNovelFavorited);
    on<NovelScreenNovelUnfavorited>(_onNovelScreenNovelUnfavorited);
  }

  Future<void> _onNovelScreenRefreshed(
    NovelScreenEvent event,
    Emitter<NovelScreenState> emit,
  ) async {
    // 先显示本机缓存，再从网络更新；断网时就停在缓存上。
    if (state is! NovelScreenLoadedState) {
      final cached = await _loadCached();
      if (cached != null) {
        emit(cached);
      }
    }
    try {
      final novelDetail = await _masiroRepository.getNovelDetail(novelId);
      emit(await _loadedState(novelDetail));
    } catch (e) {
      final current = state;
      emit(
        current is NovelScreenLoadedState
            ? current.copyWith(refreshFailure: toFailure(e))
            : NovelScreenErrorState(failure: toFailure(e)),
      );
    }
  }

  Future<NovelScreenLoadedState?> _loadCached() async {
    try {
      final cached = await _masiroRepository.getCachedNovelDetail(novelId);
      final detail = cached?.detail ??
          await OfflineDownloadManager.instance.readNovelDetail(novelId);
      return detail == null
          ? null
          : await _loadedState(detail, savedAt: cached?.savedAt);
    } catch (error) {
      getIt<Logger>().w('load cached novel detail failed: $error');
      return null;
    }
  }

  /// 离线下载会批量打开章节页面，站点可能把服务端 last_read_cid 改成
  /// 下载过的章节；本机记录的是用户真正读到的章节，优先使用它。
  /// 没有本机记录（例如另一台设备读的）才回退服务端值。
  Future<NovelScreenLoadedState> _loadedState(
    NovelDetail detail, {
    DateTime? savedAt,
    Failure? refreshFailure,
  }) async {
    var local = detail;
    double? progress;
    try {
      final userId =
          (await _userRepository.getCurrentUser())?.userId ?? defaultUserId;
      final lastRead =
          PreferencesRepository().lastReadChapterForNovel(userId, novelId);
      if (lastRead != null) {
        local = detail.copyWith(lastReadChapterId: lastRead);
      }
      final history = await HistoryRepository().loadReadingHistory(userId);
      progress = history
          .where(
            (entry) =>
                entry.novelId == novelId &&
                entry.chapterId == local.lastReadChapterId,
          )
          .firstOrNull
          ?.progress;
    } catch (error) {
      // 本地进度读取失败不影响详情加载，回退服务端值。
      getIt<Logger>().w('load local reading progress failed: $error');
    }
    return NovelScreenLoadedState(
      novelDetail: local,
      savedAt: savedAt,
      refreshFailure: refreshFailure,
      chapterProgress: progress,
    );
  }

  /// 从阅读页回来：以本机记录为准，听书自动换章等情况也能对上。
  Future<void> _onNovelScreenChapterRead(
    NovelScreenChapterRead event,
    Emitter<NovelScreenState> emit,
  ) async {
    final current = state;
    if (current is! NovelScreenLoadedState) {
      return;
    }
    final updated = await _loadedState(
      current.novelDetail.copyWith(lastReadChapterId: event.chapterId),
    );
    // 等待期间详情可能刚刷新完，只替换进度。
    final latest = state;
    if (latest is! NovelScreenLoadedState) {
      return;
    }
    emit(
      NovelScreenLoadedState(
        novelDetail: latest.novelDetail.copyWith(
          lastReadChapterId: updated.novelDetail.lastReadChapterId,
        ),
        savedAt: latest.savedAt,
        refreshFailure: latest.refreshFailure,
        chapterProgress: updated.chapterProgress,
      ),
    );
  }

  Future<void> _onNovelScreenNovelFavorited(
    NovelScreenNovelFavorited event,
    Emitter<NovelScreenState> emit,
  ) =>
      _setFavorite(true, emit);

  Future<void> _onNovelScreenNovelUnfavorited(
    NovelScreenNovelUnfavorited event,
    Emitter<NovelScreenState> emit,
  ) =>
      _setFavorite(false, emit);

  Future<void> _setFavorite(
    bool favorite,
    Emitter<NovelScreenState> emit,
  ) async {
    final current = state;
    if (current is! NovelScreenLoadedState) {
      return;
    }
    try {
      var loaded = current;
      if (loaded.novelDetail.header.csrfToken.isEmpty) {
        // 缓存里没有会话令牌，先取最新详情。
        final fresh = await _masiroRepository.getNovelDetail(novelId);
        loaded = await _loadedState(fresh);
      }
      final header = loaded.novelDetail.header;
      if (favorite) {
        await _favoritesRepository.addToFavorites(novelId, header.csrfToken);
      } else {
        await _favoritesRepository.removeFromFavorites(
          novelId,
          header.csrfToken,
        );
      }
      final detail = loaded.novelDetail.copyWith(
        header: header.copyWith(isFavorite: favorite),
      );
      emit(loaded.copyWith(novelDetail: detail));
      await _masiroRepository.saveNovelDetailLocally(novelId, detail);
    } catch (error) {
      emit(current.copyWith(refreshFailure: toFailure(error)));
    }
  }
}
