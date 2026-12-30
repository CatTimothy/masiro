import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_event.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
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
      emit(
        NovelScreenLoadedState(
          novelDetail: await _withLocalProgress(novelDetail),
        ),
      );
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
          : NovelScreenLoadedState(
              novelDetail: await _withLocalProgress(detail),
              savedAt: cached?.savedAt,
            );
    } catch (error) {
      getIt<Logger>().w('load cached novel detail failed: $error');
      return null;
    }
  }

  /// 离线下载会批量打开章节页面，站点可能把服务端 last_read_cid 改成
  /// 下载过的章节；本机记录的是用户真正读到的章节，优先使用它。
  /// 没有本机记录（例如另一台设备读的）才回退服务端值。
  Future<NovelDetail> _withLocalProgress(NovelDetail detail) async {
    try {
      final user = await _userRepository.getCurrentUser();
      final localLastRead = PreferencesRepository().lastReadChapterForNovel(
        user?.userId ?? defaultUserId,
        novelId,
      );
      return localLastRead == null
          ? detail
          : detail.copyWith(lastReadChapterId: localLastRead);
    } catch (_) {
      // 本地进度读取失败不影响详情加载，回退服务端值。
      return detail;
    }
  }

  void _onNovelScreenChapterRead(
    NovelScreenChapterRead event,
    Emitter<NovelScreenState> emit,
  ) {
    if (state is! NovelScreenLoadedState) {
      return;
    }
    final loadedState = state as NovelScreenLoadedState;
    emit(
      loadedState.copyWith(
        novelDetail: loadedState.novelDetail
            .copyWith(lastReadChapterId: event.chapterId),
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
        loaded = NovelScreenLoadedState(
          novelDetail: await _withLocalProgress(fresh),
        );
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
