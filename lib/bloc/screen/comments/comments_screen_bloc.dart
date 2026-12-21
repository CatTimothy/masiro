import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/screen/comments/comments_screen_event.dart';
import 'package:masiro/bloc/screen/comments/comments_screen_state.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/data/repository/model/paged_data.dart';
import 'package:masiro/di/get_it.dart';

const _defaultPageSize = 10;

typedef _CommentsScreenBloc = Bloc<CommentsScreenEvent, CommentsScreenState>;

class CommentsScreenBloc extends _CommentsScreenBloc {
  final _masiroRepository = getIt<MasiroRepository>();

  final int? novelId;
  final int? chapterId;
  final int? targetCommentId;
  final int? targetTopId;
  bool _targetLoadAttempted = false;

  CommentsScreenBloc({
    this.novelId,
    this.chapterId,
    this.targetCommentId,
    this.targetTopId,
  }) : super(const CommentsScreenState()) {
    on<CommentsScreenRefreshed>(_onCommentsScreenRefreshed);
    on<CommentsScreenPrevPageRequested>(_onCommentsScreenPrevPageRequested);
    on<CommentsScreenNextPageRequested>(_onCommentsScreenNextPageRequested);
  }

  Future<void> _onCommentsScreenRefreshed(
    CommentsScreenRefreshed event,
    Emitter<CommentsScreenState> emit,
  ) async {
    final pagedData = event.pagedData;
    emit(
      CommentsScreenState(
        pagedComments: [pagedData],
        page: pagedData.page,
        totalCount: pagedData.totalCount,
        totalPages: pagedData.totalPages,
      ),
    );
  }

  Future<void> _onCommentsScreenPrevPageRequested(
    CommentsScreenPrevPageRequested event,
    Emitter<CommentsScreenState> emit,
  ) async {
    final pagedData = event.pagedData;
    final pagedComments = List<PagedData<Comment>>.from(state.pagedComments);
    pagedComments.insert(0, pagedData);
    emit(
      CommentsScreenState(
        pagedComments: pagedComments,
        page: pagedData.page,
        totalCount: pagedData.totalCount,
        totalPages: pagedData.totalPages,
      ),
    );
  }

  Future<void> _onCommentsScreenNextPageRequested(
    CommentsScreenNextPageRequested event,
    Emitter<CommentsScreenState> emit,
  ) async {
    final pagedData = event.pagedData;
    final pagedComments = List<PagedData<Comment>>.from(state.pagedComments);
    pagedComments.add(pagedData);
    emit(
      CommentsScreenState(
        pagedComments: pagedComments,
        page: pagedData.page,
        totalCount: pagedData.totalCount,
        totalPages: pagedData.totalPages,
      ),
    );
  }

  Future<bool> loadPrevPage() async {
    if (!_targetLoadAttempted &&
        (targetCommentId != null || targetTopId != null)) {
      _targetLoadAttempted = true;
      final targetPage = await _loadTargetPage();
      if (targetPage != null) {
        add(CommentsScreenRefreshed(pagedData: targetPage));
        return true;
      }
    }
    final page = state.pagedComments.firstOrNull?.page;

    if (page == null) {
      final result = await _getPagedComment(1);
      add(CommentsScreenRefreshed(pagedData: result));
      return true;
    }

    final prevPage = page - 1;

    if (prevPage <= 0) {
      return false;
    }

    final result = await _getPagedComment(prevPage);
    add(CommentsScreenPrevPageRequested(pagedData: result));
    return result.page - 1 > 0;
  }

  Future<bool> loadNextPage() async {
    final page = state.pagedComments.lastOrNull?.page;

    if (page == null) {
      return true;
    }

    final nextPage = page + 1;
    final totalPages = state.totalPages;

    if (nextPage > totalPages) {
      return false;
    }

    final result = await _getPagedComment(nextPage);
    add(CommentsScreenNextPageRequested(pagedData: result));
    return result.page + 1 <= result.totalPages;
  }

  /// 重新拉第一页。
  Future<void> reload() async {
    final result = await _getPagedComment(1);
    add(CommentsScreenRefreshed(pagedData: result));
  }

  /// 发表评论后刷新到「最后一页」（新评论出现在最后）。
  Future<void> reloadLastPage() async {
    final first = await _getPagedComment(1);
    final last = first.totalPages;
    if (last <= 1) {
      add(CommentsScreenRefreshed(pagedData: first));
      return;
    }
    final result = await _getPagedComment(last);
    add(CommentsScreenRefreshed(pagedData: result));
  }

  Future<void> jumpToPage(int page) async {
    if (page <= 0) {
      return;
    }
    final result = await _getPagedComment(page);
    add(CommentsScreenRefreshed(pagedData: result));
    return;
  }

  bool _containsTarget(PagedData<Comment> page) {
    final target = targetCommentId;
    final top = targetTopId ?? targetCommentId;
    return page.data.any(
      (comment) =>
          (top != null && comment.id == top) ||
          (target != null &&
              comment.replies.any((reply) => reply.id == target)),
    );
  }

  /// 评论按顶层楼层分页，目标评论可能有几千楼；按顶层评论 ID 的范围
  /// 在页之间做二分查找，而不是把所有页都拉一遍。
  Future<PagedData<Comment>?> _loadTargetPage() async {
    final topId = targetTopId ?? targetCommentId;
    if (topId == null || topId <= 0) {
      return null;
    }
    final firstPage = await _getPagedComment(1);
    if (_containsTarget(firstPage)) {
      getIt<Logger>().i('comments target top=$topId on page=${firstPage.page}');
      return firstPage;
    }
    final totalPages = firstPage.totalPages;
    if (totalPages <= 1) {
      getIt<Logger>().i(
        'comments target top=$topId not found totalPages=$totalPages',
      );
      return null;
    }
    var low = 2;
    var high = totalPages;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final page = await _getPagedComment(mid);
      if (_containsTarget(page)) {
        getIt<Logger>().i(
          'comments target top=$topId found page=${page.page} '
          'of=$totalPages',
        );
        return page;
      }
      if (page.data.isEmpty) {
        high = mid - 1;
        continue;
      }
      final ids = page.data.map((comment) => comment.id).toList();
      final minId = ids.reduce((a, b) => a < b ? a : b);
      final maxId = ids.reduce((a, b) => a > b ? a : b);
      if (topId < minId) {
        high = mid - 1;
      } else if (topId > maxId) {
        low = mid + 1;
      } else {
        // ID 落在这页范围内但顶层评论不在：父评论可能已被删除。
        getIt<Logger>().i(
          'comments target top=$topId missing in page=$mid '
          'range=$minId..$maxId',
        );
        return null;
      }
    }
    getIt<Logger>().i(
      'comments target top=$topId not found in $totalPages pages',
    );
    return null;
  }

  Future<PagedData<Comment>> _getPagedComment(int page) {
    if (novelId != null) {
      return _masiroRepository.getNovelComments(
        novelId: novelId!,
        page: page,
        pageSize: _defaultPageSize,
      );
    } else {
      return _masiroRepository.getChapterComments(
        chapterId: chapterId!,
        page: page,
        pageSize: _defaultPageSize,
      );
    }
  }
}
