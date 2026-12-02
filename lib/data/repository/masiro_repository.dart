import 'package:injectable/injectable.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/network/masiro_api.dart';
import 'package:masiro/data/repository/adapter/chapter_detail_response_adapter.dart';
import 'package:masiro/data/repository/adapter/comment_response_adapter.dart';
import 'package:masiro/data/repository/adapter/novel_detail_response_adapter.dart';
import 'package:masiro/data/repository/adapter/novel_response_adapter.dart';
import 'package:masiro/data/repository/adapter/profile_response_adapter.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/comment.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/data/network/novel_filter_parser.dart';
import 'package:masiro/data/repository/model/novel_detail.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/data/repository/model/paged_data.dart';
import 'package:masiro/data/repository/model/profile.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/filter_form_dump.dart';

// TODO(qixiao): Create error handlers or interceptors to globally handle errors.

@lazySingleton
class MasiroRepository {
  Future<List<Novel>> getFavorites() async {
    final firstPage = await MasiroApi.getPagedNovelCollection(page: 1);
    final total = firstPage.pages;
    if (total == 1) {
      return firstPage.novels.map(novelResponseToNovel).toList();
    }

    // Fetch all pages if the total number is more than one.
    final List<Novel> allNovels = [];
    for (var number = 2; number <= total; number++) {
      final nextPage = await MasiroApi.getPagedNovelCollection(page: number);
      allNovels.addAll(nextPage.novels.map(novelResponseToNovel));
    }

    return allNovels;
  }

  Future<NovelDetail> getNovelDetail(int novelId) async {
    final response = await MasiroApi.getNovelDetail(novelId);
    return novelDetailResponseToNovelDetail(response);
  }

  Future<ChapterDetail> getChapterDetail(int novelId, int chapterId) async {
    final response = await MasiroApi.getChapterDetail(novelId, chapterId);
    return chapterDetailResponseToChapterDetail(response);
  }

  Future<void> addNovelToFavorites(int novelId, String csrfToken) async {
    await MasiroApi.collectNovel(novelId, csrfToken);
  }

  Future<void> removeNovelFromFavorites(int novelId, String csrfToken) async {
    await MasiroApi.uncollectNovel(novelId, csrfToken);
  }

  NovelFilterOptions? _filterOptionsCache;

  /// 拉取「所有小说」页并解析出筛选表单（状态 / 排序 / 标签）。
  ///
  /// 结果会缓存：站点表单很少变，没必要每次开面板都重新抓一次页面。
  Future<NovelFilterOptions> getFilterOptions({bool refresh = false}) async {
    final cached = _filterOptionsCache;
    if (cached != null && !refresh) {
      return cached;
    }
    final html = await MasiroApi.fetchNovelsPageHtml();
    final options = parseNovelFilterOptions(html);
    if (!options.isEmpty) {
      _filterOptionsCache = options;
    }
    return _filterOptionsCache ?? options;
  }

  Future<PagedData<Novel>> searchNovels({
    String? keyword,
    int? page,
    bool? isOriginal,
    String? status,
    String? order,
    String? tags,
  }) async {
    final response = await MasiroApi.searchNovels(
      page: page ?? 1,
      keyword: keyword,
      isOriginal: isOriginal,
      status: status,
      order: order,
      tags: tags,
    );
    final novels = response.novels.map(novelResponseToNovel).toList();
    return PagedData<Novel>(
      data: novels,
      page: int.parse(response.page),
      totalCount: response.total,
      totalPages: response.pages,
    );
  }

  Future<String> purchasePaidChapter({
    required int chapterId,
    required int cost,
    required int type,
    required String csrfToken,
  }) async {
    final response = await MasiroApi.pay(
      chapterId: chapterId,
      cost: cost,
      type: type,
      csrfToken: csrfToken,
    );
    return response.code == 1 ? response.msg : throw Exception(response.msg);
  }

  /// 临时调试：抓页面 + 页面引用的 JS，把筛选相关线索写进日志。
  Future<int> dumpFilterForm() async {
    final logger = getIt<Logger>();
    final html = await MasiroApi.fetchNovelsPageHtml();
    final lines = summarizeFilterForm(html);
    logger.i('===== FILTER FORM DUMP (${lines.length} fields, html=${html.length} bytes) =====');
    for (final line in lines) {
      logger.i(line);
    }
    logger.i('===== END FILTER FORM DUMP =====');

    var hitCount = 0;
    // 只抓站点自己的业务脚本（novels.js 最关键），跳过 jQuery/bootstrap/layui 等噪音
    final sources = <String>{
      for (final line in lines)
        if (line.startsWith('SCRIPT_SRC '))
          line.substring('SCRIPT_SRC '.length),
    }.where((src) {
      if (!src.contains('masiro.me/')) {
        return false;
      }
      final path = Uri.parse(src).path;
      if (!path.startsWith('/js/')) {
        return false;
      }
      return !path.contains('/public/');
    }).toList()
      ..sort((a, b) {
        // novels.js 排最前
        int rank(String s) => s.contains('novels.js') ? 0 : 1;
        return rank(a).compareTo(rank(b));
      });

    logger.i('===== SCRIPT HITS (${sources.length} scripts) =====');
    for (final src in sources) {
      // 原样使用页面里写的 URL（含 ?timestamp），否则站点会 404
      final url = src.startsWith('http')
          ? src
          : 'https://masiro.me${src.startsWith('/') ? '' : '/'}$src';
      try {
        final js = await MasiroApi.fetchPlain(url);
        logger.i('--- $url (${js.length} bytes) ---');
        final hits = summarizeScriptHits(url, js);
        for (final hit in hits) {
          logger.i(hit);
          hitCount++;
        }
        // novels.js 只有 10KB，整份打出来，避免关键字过滤漏掉参数拼接行
        if (url.contains('novels.js')) {
          logger.i('===== NOVELS.JS FULL DUMP =====');
          final all = js.split('\n');
          for (var i = 0; i < all.length && i < 400; i++) {
            final line = all[i].trim();
            if (line.isNotEmpty) {
              logger.i('NJ${i + 1}: $line');
            }
          }
          logger.i('===== END NOVELS.JS (${all.length} lines) =====');
        }
      } catch (e) {
        logger.w('script fetch failed: $url ($e)');
      }
    }
    logger.i('===== END SCRIPT HITS ($hitCount) =====');
    return hitCount;
  }

  Future<Profile> getProfile() async {
    final response = await MasiroApi.getProfile();
    return profileResponseToProfile(response);
  }

  Future<String> signIn() async {
    final response = await MasiroApi.dailySignIn();
    return response.msg;
  }

  Future<PagedData<Comment>> getChapterComments({
    required int chapterId,
    required int page,
    required int pageSize,
  }) async {
    final response = await MasiroApi.getChapterComments(
      chapterId: chapterId,
      page: page,
      pageSize: pageSize,
    );
    return pagedCommentResponseToModel(response, page, pageSize);
  }

  Future<PagedData<Comment>> getNovelComments({
    required int novelId,
    required int page,
    required int pageSize,
  }) async {
    final response = await MasiroApi.getNovelComments(
      novelId: novelId,
      page: page,
      pageSize: pageSize,
    );
    return pagedCommentResponseToModel(response, page, pageSize);
  }
}
