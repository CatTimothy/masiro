import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_event.dart';
import 'package:masiro/bloc/screen/novel/novel_screen_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';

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
    try {
      final novelDetail = await _masiroRepository.getNovelDetail(novelId);
      // 离线下载会批量打开章节页面，站点可能把服务端 last_read_cid 改成
      // 下载过的章节；本机记录的是用户真正读到的章节，优先使用它。
      // 没有本机记录（例如另一台设备读的）才回退服务端值。
      int? localLastRead;
      try {
        final user = await _userRepository.getCurrentUser();
        final userId = user?.userId ?? defaultUserId;
        localLastRead = PreferencesRepository().lastReadChapterForNovel(
          userId,
          novelId,
        );
      } catch (_) {
        // 本地进度读取失败不影响详情加载，回退服务端值。
      }
      final detail = localLastRead == null
          ? novelDetail
          : novelDetail.copyWith(lastReadChapterId: localLastRead);
      emit(NovelScreenLoadedState(novelDetail: detail));
    } catch (e) {
      emit(NovelScreenErrorState(failure: toFailure(e)));
    }
  }

  void _onNovelScreenChapterRead(
    NovelScreenChapterRead event,
    Emitter<NovelScreenState> emit,
  ) {
    if (state is! NovelScreenLoadedState) {
      return;
    }
    final novelDetail = (state as NovelScreenLoadedState)
        .novelDetail
        .copyWith(lastReadChapterId: event.chapterId);
    emit(NovelScreenLoadedState(novelDetail: novelDetail));
  }

  Future<void> _onNovelScreenNovelFavorited(
    NovelScreenNovelFavorited event,
    Emitter<NovelScreenState> emit,
  ) async {
    if (state is! NovelScreenLoadedState) {
      return;
    }
    final loadedState = state as NovelScreenLoadedState;
    final csrfToken = loadedState.novelDetail.header.csrfToken;
    await _favoritesRepository.addToFavorites(novelId, csrfToken);
    final novelHeader = loadedState.novelDetail.header.copyWith(
      isFavorite: true,
    );
    final novelDetail = loadedState.novelDetail.copyWith(header: novelHeader);
    emit(loadedState.copyWith(novelDetail: novelDetail));
  }

  Future<void> _onNovelScreenNovelUnfavorited(
    NovelScreenNovelUnfavorited event,
    Emitter<NovelScreenState> emit,
  ) async {
    if (state is! NovelScreenLoadedState) {
      return;
    }
    final loadedState = state as NovelScreenLoadedState;
    final csrfToken = loadedState.novelDetail.header.csrfToken;
    await _favoritesRepository.removeFromFavorites(novelId, csrfToken);
    final novelHeader = loadedState.novelDetail.header.copyWith(
      isFavorite: false,
    );
    final novelDetail = loadedState.novelDetail.copyWith(header: novelHeader);
    emit(loadedState.copyWith(novelDetail: novelDetail));
  }
}
