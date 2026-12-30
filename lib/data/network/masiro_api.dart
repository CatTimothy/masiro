import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/network/gacha_parser.dart';
import 'package:masiro/data/network/response/chapter_detail_response.dart';
import 'package:masiro/data/network/response/common_response.dart';
import 'package:masiro/data/network/response/novel_detail_response.dart';
import 'package:masiro/data/network/response/paged_comment_response.dart';
import 'package:masiro/data/network/response/paged_novel_response.dart';
import 'package:masiro/data/network/response/profile_response.dart';
import 'package:masiro/data/network/response/recent_updates_response.dart';
import 'package:masiro/data/network/response/user_center_response.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/forum_comment_read.dart';
import 'package:masiro/misc/forum_like.dart';
import 'package:masiro/misc/site_user_agent.dart';
import 'package:masiro/misc/url.dart';

class MasiroApi {
  static final _dio = getIt<Dio>();

  /// 最近更新（首页数据源）。
  static Future<RecentUpdatesResponse> getRecentUpdates() async {
    final response = await _dio.get(
      MasiroUrl.recentUpdates,
      options: Options(headers: {'Referer': MasiroUrl.adminUrl}),
    );
    return RecentUpdatesResponse.fromJson(response.data);
  }

  /// 调试用：取回 recentUpdates 的原始响应，用于确认返回结构。
  static Future<String> fetchRecentUpdatesRaw() async {
    final response = await _dio.get<String>(
      MasiroUrl.recentUpdates,
      options: Options(responseType: ResponseType.plain),
    );
    return response.data ?? '';
  }

  /// 收藏 / 取消收藏。
  ///
  /// 站点详情页里是 `<span class="btn-collect" data-nid>` + 隐藏的 `_token`，
  /// 请求走 POST。这里先取 token，再依次尝试常见端点（容忍站点改名）。
  static Future<bool> setCollected(int novelId, {required bool collected}) async {
    final html = await fetchPlain('admin/novelView?novel_id=$novelId');
    final token = RegExp(r'name="_token"\s+value="([^"]+)"').firstMatch(html)?.group(1) ??
        RegExp(r'value="([^"]+)"\s+name="_token"').firstMatch(html)?.group(1) ??
        '';
    if (token.isEmpty) {
      return false;
    }

    final path = collected ? 'admin/collectNovel' : 'admin/uncollectNovel';
    final options = Options(
      headers: {
        'Referer': 'https://masiro.me/admin/novelView?novel_id=$novelId',
        'X-CSRF-TOKEN': token,
      },
      validateStatus: (status) => status != null && status < 500,
    );

    // 405 说明该路由不接受 POST，因此按「POST 表单 → GET 查询串」依次尝试。
    final attempts = <Future<Response<dynamic>> Function()>[
      () => _dio.post(path, data: {'_token': token, 'novel_id': novelId}, options: options),
      () => _dio.get(path, queryParameters: {'novel_id': novelId, '_token': token}, options: options),
    ];

    for (final attempt in attempts) {
      try {
        final response = await attempt().timeout(const Duration(seconds: 10));
        final status = response.statusCode ?? 0;
        if (status >= 200 && status < 400) {
          return true;
        }
      } catch (_) {
        // 尝试下一种方式
      }
    }
    return false;
  }

  /// 章节点赞 / 取消点赞（站点用 `/admin/doThumbUp` 与 `/admin/cancelThumbUp`）。
  ///
  /// 参数来自网页里实际的 XHR：`id=<chapterId>&type=1&_token=<csrf>`，
  /// 返回 JSON，`code=1` 表示成功。
  static Future<({bool ok, bool alreadyDone, int? num, String? msg})>
      setChapterThumbUp(
    int chapterId, {
    required bool up,
    required String csrfToken,
  }) async {
    final path = up ? 'admin/doThumbUp' : 'admin/cancelThumbUp';
    try {
      final response = await _dio
          .post<dynamic>(
            path,
            data: {
              'id': chapterId,
              'type': 1,
              '_token': csrfToken,
            },
            options: Options(
              headers: {
                'Referer':
                    'https://masiro.me/admin/novelReading?cid=$chapterId',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
              },
              validateStatus: (status) => status != null && status < 500,
            ),
          )
          .timeout(const Duration(seconds: 10));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'thumb-up path=$path status=$status body=${raw.length > 300 ? raw.substring(0, 300) : raw}',
      );
      if (status < 200 || status >= 400) {
        return (ok: false, alreadyDone: false, num: null, msg: 'HTTP $status');
      }
      final data = response.data;
      if (data is Map) {
        final code = data['code'];
        final ok = code == 1 || code == '1' || code == null;
        // code = -1：站点认为状态已经是目标状态（已点过赞 / 已取消）。
        final alreadyDone = code == -1 || code == '-1';
        final rawNum = data['num'];
        final num = rawNum is int
            ? rawNum
            : (rawNum is String ? int.tryParse(rawNum) : null);
        final msg = data['msg']?.toString();
        return (ok: ok, alreadyDone: alreadyDone, num: num, msg: msg);
      }
      return (ok: true, alreadyDone: false, num: null, msg: null);
    } catch (error) {
      return (ok: false, alreadyDone: false, num: null, msg: '$error');
    }
  }

  /// 打赏（站点 `/admin/pay`）。
  ///
  /// 表单：`pay_user=<译者uid>&cost=<金额>&type=0`，
  /// 需要 X-CSRF-TOKEN / X-Requested-With 头；返回 {code:1,msg:打赏成功！}
  static Future<({bool ok, String? msg})> rewardChapter({
    required int payUser,
    required int cost,
    required String csrfToken,
    required int chapterId,
  }) async {
    try {
      final response = await _dio
          .post<dynamic>(
            'admin/pay',
            data: {
              'pay_user': payUser,
              'cost': cost,
              'type': 0,
            },
            options: Options(
              headers: {
                'Referer':
                    'https://masiro.me/admin/novelReading?cid=$chapterId',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
              },
              validateStatus: (status) => status != null && status < 500,
            ),
          )
          .timeout(const Duration(seconds: 10));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'reward status=$status body=${raw.length > 300 ? raw.substring(0, 300) : raw}',
      );
      if (status < 200 || status >= 400) {
        return (ok: false, msg: 'HTTP $status');
      }
      final data = response.data;
      if (data is Map) {
        final code = data['code'];
        final ok = code == 1 || code == '1' || code == null;
        return (ok: ok, msg: data['msg']?.toString());
      }
      return (ok: true, msg: null);
    } catch (error) {
      return (ok: false, msg: '$error');
    }
  }

  /// 读取章节的点赞状态：数字 + 是否已点赞（从章节页 `#likeShare` 解析）。
  ///
  /// 站点在已点赞时会给 `span` 加 `cancel`/`undo`/`active` 之类的 class，
  /// 这里两种都兼容，并把原始片段写进日志便于确认。
  static Future<({int? count, bool liked})> fetchChapterLikeState(
    int chapterId,
  ) async {
    try {
      final html = await fetchPlain('admin/novelReading?cid=$chapterId');
      final likeIndex = html.indexOf('likeShare');
      final snippet = likeIndex >= 0
          ? html.substring(
              likeIndex,
              (likeIndex + 300).clamp(0, html.length),
            )
          : '';
      getIt<Logger>().i('like-state html=${snippet.replaceAll('\n', ' ')}');
      final spanMatch = RegExp(
        r'<span[^>]*class="([^"]*thumbs-up[^"]*)"[^>]*>(.*?)</span>\s*</span>',
        dotAll: true,
      ).firstMatch(snippet);
      final classes = spanMatch?.group(1) ?? '';
      final body = spanMatch?.group(2) ?? '';
      final countMatch = RegExp(r'\d+').firstMatch(body);
      final count = countMatch == null ? null : int.tryParse(countMatch.group(0)!);
      final liked = classes.contains('cancel') ||
          classes.contains('undo') ||
          classes.contains('active') ||
          classes.contains('is-thumb-up');
      return (count: count, liked: liked);
    } catch (error) {
      getIt<Logger>().i('like-state failed: $error');
      return (count: null, liked: false);
    }
  }

  /// 随机推荐（首页第六个板块）。返回 `{"code":1,"data":[{...}]}`。
  static Future<List<RecentUpdateItem>> getRandomNovels() async {
    final response = await _dio.get(
      'admin/randomNovel',
      options: Options(headers: {'Referer': MasiroUrl.adminUrl}),
    );
    final data = response.data;
    if (data is! Map<String, dynamic>) {
      return const [];
    }
    final list = data['data'];
    if (list is! List) {
      return const [];
    }
    return [
      for (final item in list)
        if (item is Map<String, dynamic>)
          RecentUpdateItem(
            novelId: item['id'] as int? ?? 0,
            title: item['title'] as String? ?? '',
            coverImage: item['cover_img'] as String? ?? '',
            chapterContent: item['new_up_content'] as String? ?? '',
            updatedAt: '',
            levelLimit: item['lv_limit'] as int? ?? 0,
          ),
    ];
  }

  /// 取回 /admin 首页 HTML（首页板块数据在这里）。
  ///
  /// 手机浏览器 / WebView 看到的是移动版页面；用桌面 Firefox UA 请求会
  /// 拿到旧版桌面推荐块（实测推荐条数、标题都不同）。这里统一使用移动端
  /// UA，并在每次请求时强制重新拉取，避免本地/中间缓存。
  static Future<String> getAdminPageHtml() async {
    final cacheBust = DateTime.now().millisecondsSinceEpoch;
    return fetchPlain(
      'https://masiro.me/admin?_=$cacheBust',
      forceRefresh: true,
      headers: {
        'User-Agent': siteMobileUserAgent,
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,'
            'image/avif,image/webp,*/*;q=0.8',
        'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
      },
    );
  }

  /// 调试用：抓取任意页面/脚本内容（带登录态）。
  static Future<String> fetchPlain(
    String path, {
    bool noCache = true,
    bool forceRefresh = false,
    Map<String, String>? headers,
  }) async {
    final response = await _dio.get<String>(
      path,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'Referer': MasiroUrl.novelsUrl,
          if (noCache) 'Cache-Control': 'no-cache, no-store, max-age=0',
          if (noCache) 'Pragma': 'no-cache',
          ...?headers,
        },
        extra: forceRefresh
            ? CacheOptions(
                policy: CachePolicy.refresh,
                store: MemCacheStore(),
              ).toExtra()
            : null,
      ),
    );
    return response.data ?? '';
  }

  /// 取回「所有小说」页 HTML，用于解析筛选表单。
  static Future<String> fetchNovelsPageHtml() async {
    final response = await _dio.get<String>(
      'admin/novels',
      options: Options(responseType: ResponseType.plain),
    );
    return response.data ?? '';
  }

  static Future<PagedNovelResponse> getPagedNovelCollection({
    required int page,
    int collection = 1,
    String? keyword,
    Dio? dio,
  }) async {
    final client = dio ?? _dio;
    final response = await client.get(
      MasiroUrl.loadMoreNovels,
      queryParameters: {
        'page': page,
        'collection': collection,
        if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
      },
      // 收藏有自己的本地缓存；断网时不能拿 HTTP 旧响应当作刷新成功。
      options: Options(
        headers: {'Referer': MasiroUrl.collectionUrl},
        extra: const CacheOptions(policy: CachePolicy.refresh, store: null)
            .toExtra(),
      ),
    );
    return PagedNovelResponse.fromJson(response.data);
  }

  static Future<NovelDetailResponse> getNovelDetail(int novelId) async {
    final response = await _dio.get(
      MasiroUrl.novelViewUrl,
      queryParameters: {'novel_id': novelId},
    );
    return NovelDetailResponse.fromHtml(response.data);
  }

  static Future<ChapterDetailResponse> getChapterDetail(
    int novelId,
    int chapterId,
  ) async {
    // 章节切换时出现过请求一直不返回：Dio 默认没有超时，界面会永远停在
    // 「正在切换」。这里给单次请求 15 秒超时并取消，再自动重试一次；
    // 两次都失败才进入可下拉重试的错误页，而不是无限等待。
    for (var attempt = 0; attempt < 2; attempt++) {
      final cancelToken = CancelToken();
      try {
        final response = await _dio.get(
          MasiroUrl.novelReadingUrl,
          queryParameters: {'cid': chapterId},
          cancelToken: cancelToken,
          options: Options(
            headers: {
              'Referer': 'https://masiro.me/admin/novelView?novel_id=$novelId',
            },
          ),
        ).timeout(
          const Duration(seconds: 15),
          onTimeout: () {
            cancelToken.cancel('chapter request timeout');
            throw TimeoutException('chapter request timeout');
          },
        );
        return ChapterDetailResponse.fromHtml(
          response.data,
          requestedChapterId: chapterId,
        );
      } on TimeoutException {
        if (attempt == 1) {
          rethrow;
        }
      } on DioException catch (error) {
        if (CancelToken.isCancel(error)) {
          if (attempt == 1) {
            throw TimeoutException('chapter request timeout');
          }
        } else {
          rethrow;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    throw TimeoutException('chapter request timeout');
  }

  static Future<void> collectNovel(int novelId, String csrfToken) async {
    await _dio.get(
      MasiroUrl.collectNovel,
      queryParameters: {'novel_id': novelId},
      options: Options(
        headers: {
          'Referer': 'https://masiro.me/admin/novelView?novel_id=$novelId',
          'X-CSRF-TOKEN': csrfToken,
          'X-Requested-With': 'XMLHttpRequest',
        },
      ),
    );
  }

  static Future<void> uncollectNovel(int novelId, String csrfToken) async {
    await _dio.get(
      MasiroUrl.uncollectNovel,
      queryParameters: {'novel_id': novelId},
      options: Options(
        headers: {
          'Referer': 'https://masiro.me/admin/novelView?novel_id=$novelId',
          'X-CSRF-TOKEN': csrfToken,
          'X-Requested-With': 'XMLHttpRequest',
        },
      ),
    );
  }

  static Future<PagedNovelResponse> searchNovels({
    String? keyword,
    int? page,
    bool? isOriginal,
    String? status,
    String? order,
    String? tags,
  }) async {
    final Map<String, dynamic> params = {};

    if (keyword != null) {
      params['keyword'] = keyword;
    }

    if (page != null) {
      params['page'] = page;
    }

    if (isOriginal != null) {
      params['ori'] = isOriginal ? 1 : 0;
    }

    // 以下三项的取值来自「所有小说」页的筛选表单（novels.js 的 search_nov）
    if (status != null && status.isNotEmpty) {
      params['status'] = status;
    }

    if (order != null && order.isNotEmpty) {
      params['order'] = order;
    }

    if (tags != null && tags.isNotEmpty) {
      params['tags'] = tags;
    }

    final response = await _dio.get(
      MasiroUrl.loadMoreNovels,
      queryParameters: params,
      options: Options(headers: {'Referer': MasiroUrl.novelsUrl}),
    );

    return PagedNovelResponse.fromJson(response.data);
  }

  static Future<CommonResponse> pay({
    required int chapterId,
    required int cost,
    required int type,
    required String csrfToken,
    String? referer,
  }) async {
    final response = await _dio.post(
      MasiroUrl.pay,
      data: {'type': '$type', 'object_id': '$chapterId', 'cost': '$cost'},
      options: Options(
        headers: {
          'Referer':
              referer ?? 'https://masiro.me/admin/novelReading?cid=$chapterId',
          'X-CSRF-TOKEN': csrfToken,
          'X-Requested-With': 'XMLHttpRequest',
        },
      ),
    );
    return CommonResponse.fromJson(response.data);
  }

  /// 蛋池抽取。站点是 jQuery form POST，成功返回 {code,html,money}。
  static Future<GachaDrawResult> drawGacha({
    required int gid,
    required int num,
    required String csrfToken,
  }) async {
    final response = await _dio.post(
      'admin/gachiya',
      data: {'gid': '$gid', 'num': '$num'},
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: {
          'Referer': 'https://masiro.me/admin/gachiyaIndex',
          'X-CSRF-TOKEN': csrfToken,
          'X-Requested-With': 'XMLHttpRequest',
        },
      ),
    );
    return GachaDrawResult.fromJson(_jsonMap(response.data));
  }

  /// 日常祈愿。cost 由站点限制在 0-10。
  static Future<WishingActionResult> drawWishing({
    required int cost,
    required String csrfToken,
  }) async {
    final response = await _dio.post(
      'admin/gachiyaWishingPond',
      data: {'cost': '$cost'},
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: {
          'Referer': 'https://masiro.me/admin/wishingPondIndex',
          'X-CSRF-TOKEN': csrfToken,
          'X-Requested-With': 'XMLHttpRequest',
        },
      ),
    );
    return WishingActionResult.fromJson(_jsonMap(response.data));
  }

  /// 道具商城 / 样式商城购买。
  static Future<ShopActionResult> buyShopItem({
    required int id,
    required int price,
    required String csrfToken,
    required String referer,
  }) async {
    final response = await _dio.post(
      'admin/shopping',
      data: {'id': '$id', 'price': '$price'},
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: {
          'Referer': referer,
          'X-CSRF-TOKEN': csrfToken,
          'X-Requested-With': 'XMLHttpRequest',
        },
      ),
    );
    return ShopActionResult.fromJson(_jsonMap(response.data));
  }

  static Map<String, dynamic> _jsonMap(Object? value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    if (value is String) {
      final decoded = jsonDecode(value);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    }
    return <String, dynamic>{};
  }

  static Future<ProfileResponse> getProfile() async {
    final response = await _dio.get(MasiroUrl.adminUrl);
    return ProfileResponse.fromHtml(response.data);
  }

  static Future<CommonResponse> dailySignIn() async {
    final response = await _dio.get(
      MasiroUrl.dailySignIn,
      options: Options(
        headers: {
          'Referer': MasiroUrl.adminUrl,
          'X-Requested-With': 'XMLHttpRequest',
        },
      ),
    );
    return CommonResponse.fromJson(response.data);
  }

  /// Invalidates all authorizations from all logged-in devices.
  /// Returns `true` when the operation succeeds.
  static Future<bool> logout() async {
    final response = await _dio.get(
      MasiroUrl.logout,
      options: Options(headers: {'Referer': MasiroUrl.adminUrl}),
    );
    final isFound = response.statusCode == 302;
    return isFound && response.headers.value('location') == MasiroUrl.adminUrl;
  }

  /// 上传评论图片：`POST /img/bathUpload?type=comment`（每张 5G）
  ///
  /// 返回图片 URL（站点两种返回格式：`{data:[url]}` 或 `{status:200,location:url}`）。
  static Future<({bool ok, String? url, String? msg})> uploadCommentImage({
    required String filePath,
    required String csrfToken,
    required String fileName,
  }) async {
    try {
      final multipart = await MultipartFile.fromFile(
        filePath,
        filename: fileName,
      );
      final form = FormData()
        ..fields.add(MapEntry('_token', csrfToken))
        ..files.add(MapEntry(Uri.encodeComponent(fileName), multipart));
      final response = await _dio
          .post<dynamic>(
            'img/bathUpload',
            queryParameters: {'type': 'comment'},
            data: form,
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin',
                'X-Requested-With': 'XMLHttpRequest',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
            ),
          )
          .timeout(const Duration(seconds: 60));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'comment-upload status=$status body=${raw.length > 400 ? raw.substring(0, 400) : raw}',
      );
      if (status < 200 || status >= 300) {
        return (ok: false, url: null, msg: 'HTTP $status');
      }
      final decoded = _tryDecodeJson(raw);
      if (decoded != null) {
        final location = decoded['location']?.toString();
        if (location != null && location.isNotEmpty) {
          return (ok: true, url: location, msg: null);
        }
        final data = decoded['data'];
        if (data is List && data.isNotEmpty) {
          return (ok: true, url: data.first.toString(), msg: null);
        }
        final url = decoded['url']?.toString();
        if (url != null && url.isNotEmpty) {
          return (ok: true, url: url, msg: null);
        }
        final msg = decoded['msg']?.toString();
        return (ok: false, url: null, msg: msg ?? '上传失败');
      }
      return (ok: false, url: null, msg: raw.isEmpty ? null : raw.substring(0, 120));
    } catch (error) {
      getIt<Logger>().i('comment-upload failed: $error');
      return (ok: false, url: null, msg: null);
    }
  }

  /// 发表评论 / 回复。
  ///
  /// 章节评论 `POST /admin/chapterComment`，作品评论 `POST /admin/novelComment`，
  /// 表单：chapter_id|novel_id、parent_id、top_id、reply_user、_token、comment。
  static Future<({bool ok, String? msg})> postComment({
    required int? chapterId,
    required int? novelId,
    required String content,
    required String csrfToken,
    int parentId = 0,
    int topId = 0,
    int replyUser = 0,
    List<int> atUserIds = const [],
  }) async {
    final isChapter = chapterId != null;
    final path = isChapter ? 'admin/chapterComment' : 'admin/novelComment';
    // 站点是从 wangEditor 取 innerHTML 提交的，这里保证一定是 HTML（块级元素 + <br>）
    final html = _commentToHtml(content);
    final referer = isChapter
        ? 'https://masiro.me/admin/novelReading?cid=$chapterId'
        : 'https://masiro.me/admin/novelView?novel_id=$novelId';
    try {
      final response = await _dio
          .post<dynamic>(
            path,
            data: {
              if (isChapter) 'chapter_id': chapterId else 'novel_id': novelId,
              'parent_id': parentId,
              'top_id': topId,
              'reply_user': replyUser,
              '_token': csrfToken,
              'page': '',
              'comment': html,
              // @ 的 uid 列表：站点会 json_decode，缺这个字段会直接 500
              'at': jsonEncode(atUserIds),
            },
            options: Options(
              headers: {
                'Referer': referer,
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              // 不按状态码抛异常：4xx/5xx 也要拿到 body 才能判断原因
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 15));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'comment-post path=$path status=$status body=${raw.length > 500 ? raw.substring(0, 500) : raw}',
      );
      if (status == 419) {
        return (ok: false, msg: 'csrf');
      }
      if (status < 200 || status >= 300) {
        final location = response.headers.value('location') ?? '';
        return (ok: false, msg: 'HTTP $status ${location.isEmpty ? '' : location}'
            .trim());
      }
      final decoded = _tryDecodeJson(raw);
      if (decoded != null) {
        final code = decoded['code'];
        return (ok: code == 1 || code == '1', msg: decoded['msg']?.toString());
      }
      if (raw.contains('登录')) {
        return (ok: false, msg: '未登录或登录已失效');
      }
      return (ok: false, msg: raw.isEmpty ? null : raw.substring(0, 120));
    } catch (error) {
      getIt<Logger>().i('comment-post failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 把输入内容包成站点期望的 HTML（已有块级标签就不重复包）。
  static String _commentToHtml(String content) {
    final trimmed = content.trim();
    final hasBlock = RegExp(
      r'<(p|div|blockquote|ul|ol|h[1-6])\b',
      caseSensitive: false,
    ).hasMatch(trimmed);
    final body = trimmed.replaceAll('\r\n', '\n').replaceAll('\n', '<br>');
    return hasBlock ? body : '<p>$body</p>';
  }

  static Map<String, dynamic>? _asJsonMap(dynamic data) {
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    return _tryDecodeJson(data?.toString() ?? '');
  }

  static Map<String, dynamic>? _tryDecodeJson(String raw) {
    if (raw.isEmpty) {
      return null;
    }
    try {
      final value = jsonDecode(raw);
      return value is Map<String, dynamic> ? value : null;
    } catch (_) {
      return null;
    }
  }

  /// 搜索用户（评论 @ 用）：`GET /admin/searchUser?keyword=…`
  static Future<List<({int id, String name, String? avatar})>> searchUsers(
    String keyword,
  ) async {
    try {
      final response = await _dio.get<dynamic>(
        'admin/searchUser',
        queryParameters: {'keyword': keyword},
        options: Options(
          headers: {
            'X-Requested-With': 'XMLHttpRequest',
            'Accept': 'application/json, text/javascript, */*; q=0.01',
          },
          validateStatus: (status) => status != null,
          responseType: ResponseType.plain,
        ),
      );
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i('user-search status=${response.statusCode} body=${raw.length > 400 ? raw.substring(0, 400) : raw}');
      final decoded = jsonDecode(raw);
      final list = decoded is List ? decoded : (decoded is Map ? decoded['data'] : null);
      if (list is! List) {
        return const [];
      }
      final users = <({int id, String name, String? avatar})>[];
      for (final item in list) {
        if (item is! Map) {
          continue;
        }
        final id = int.tryParse('${item['id'] ?? item['uid'] ?? ''}');
        final name = '${item['name'] ?? item['username'] ?? item['title'] ?? ''}';
        if (id == null || name.isEmpty) {
          continue;
        }
        users.add((id: id, name: name, avatar: item['avatar']?.toString()));
      }
      return users;
    } catch (error) {
      getIt<Logger>().i('user-search failed: $error');
      return const [];
    }
  }

  /// 举报评论：`POST /admin/tipoffComment`
  ///
  /// 表单 `comment_id`、`tip_off_user`、`comment_type`（1 作品 / 2 章节 / 3 论坛）、`reason`。
  static Future<({bool ok, String? msg})> reportComment({
    required int commentId,
    required int tipOffUser,
    required int commentType,
    required String reason,
  }) async {
    try {
      final response = await _dio
          .post<dynamic>(
            'admin/tipoffComment',
            data: {
              'comment_id': commentId,
              'tip_off_user': tipOffUser,
              'comment_type': commentType,
              'reason': reason,
            },
            options: Options(
              headers: {
                'X-Requested-With': 'XMLHttpRequest',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
            ),
          )
          .timeout(const Duration(seconds: 15));
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'comment-report status=${response.statusCode} body=$raw',
      );
      final decoded = _tryDecodeJson(raw);
      if (decoded != null) {
        final code = decoded['code'];
        return (ok: code == 1 || code == '1', msg: decoded['msg']?.toString());
      }
      return (ok: false, msg: null);
    } catch (error) {
      getIt<Logger>().i('comment-report failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 删除自己的评论。
  ///
  /// 章节评论 `POST /admin/deleteChapterComment`，作品评论 `POST /admin/deleteComment`，
  /// 表单 `id=<评论id>&page=<页码>`。
  static Future<({bool ok, String? msg})> deleteComment({
    required int? chapterId,
    required int? novelId,
    required int commentId,
    required int page,
    required String csrfToken,
  }) async {
    final isChapter = chapterId != null;
    final path = isChapter ? 'admin/deleteChapterComment' : 'admin/deleteComment';
    final referer = isChapter
        ? 'https://masiro.me/admin/novelReading?cid=$chapterId'
        : 'https://masiro.me/admin/novelView?novel_id=$novelId';
    try {
      final response = await _dio
          .post<dynamic>(
            path,
            data: {'id': commentId, 'page': page},
            options: Options(
              headers: {
                'Referer': referer,
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 15));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i('comment-delete path=$path status=$status body=$raw');
      final decoded = _tryDecodeJson(raw);
      if (decoded != null) {
        final code = decoded['code'];
        return (ok: code == 1 || code == '1', msg: decoded['msg']?.toString());
      }
      return (ok: status >= 200 && status < 300, msg: null);
    } catch (error) {
      getIt<Logger>().i('comment-delete failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 论坛详情帖子列表（首屏与后续分页）。
  static Future<Map<String, dynamic>> loadForumPosts({
    required int forumId,
    required int page,
    required int type,
    required int order,
    required String keyword,
    required String csrfToken,
  }) async {
    final response = await _dio
        .post<dynamic>(
          'admin/loadMorePost',
          data: {
            'page': '$page',
            'type': '$type',
            'order': '$order',
            'forum_id': '$forumId',
            'keyword': keyword,
            'pure_data': 'true',
            '_token': csrfToken,
          },
          options: Options(
            headers: {
              'Referer': 'https://masiro.me/admin/forum?forum_id=$forumId',
              'X-CSRF-TOKEN': csrfToken,
              'X-Requested-With': 'XMLHttpRequest',
              'Content-Type':
                  'application/x-www-form-urlencoded; charset=UTF-8',
              'Accept': 'application/json, text/javascript, */*; q=0.01',
            },
            responseType: ResponseType.plain,
          ),
        )
        .timeout(const Duration(seconds: 20));
    return _asJsonMap(response.data) ?? const <String, dynamic>{};
  }

  /// 通用站点页面抓取：用于阅读设置、个人中心列表和新增表单。
  static Future<String> fetchSitePage(String url, {Duration? timeout}) {
    final uri = Uri.tryParse(url);
    final path = uri != null && uri.hasScheme
        ? '${uri.path}${uri.hasQuery ? '?${uri.query}' : ''}'
        : url;
    final request = fetchPlain(path, forceRefresh: true);
    return timeout == null ? request : request.timeout(timeout);
  }

  /// 提交站点普通表单（`application/x-www-form-urlencoded`）。
  ///
  /// 站点表单多数提交后 302 跳转，因此把 2xx/3xx 都视为成功；
  /// 419 表示 CSRF 失效，需要重新拉页面。
  static Future<({bool ok, String? msg})> submitSiteForm({
    required String action,
    required Map<String, String> fields,
    String referer = 'https://masiro.me/admin',
  }) async {
    try {
      final response = await _dio
          .post<dynamic>(
            action,
            data: fields,
            options: Options(
              headers: {
                'Referer': referer,
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 25));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'site-form-submit action=$action status=$status body=${raw.length > 400 ? raw.substring(0, 400) : raw}',
      );
      if (status == 419) {
        return (ok: false, msg: 'csrf');
      }
      if (status < 200 || status >= 400) {
        final decoded = _tryDecodeJson(raw);
        return (
          ok: false,
          msg: decoded?['message']?.toString() ?? decoded?['msg']?.toString(),
        );
      }
      final decoded = _tryDecodeJson(raw);
      if (decoded != null && decoded['code'] != null) {
        final code = decoded['code'];
        return (
          ok: code == 1 || code == '1',
          msg: decoded['message']?.toString() ?? decoded['msg']?.toString(),
        );
      }
      return (ok: true, msg: null);
    } catch (error) {
      getIt<Logger>().i('site-form-submit failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 发新帖。站点表单：type/title/hb/split_number/rate/cost/forum_id/_token/content。
  static Future<({bool ok, int? postId, String? msg})> createForumPost({
    required int forumId,
    required int type,
    required String title,
    required String content,
    required String csrfToken,
    String hb = '',
    String splitNumber = '',
    String rate = '',
    String cost = '',
    List<int> atUserIds = const [],
  }) async {
    try {
      final response = await _dio
          .post<dynamic>(
            'admin/post',
            data: {
              'type': '$type',
              'title': title,
              'hb': hb,
              'split_number': splitNumber,
              'rate': rate,
              'cost': cost,
              'forum_id': '$forumId',
              '_token': csrfToken,
              'content': content,
              'at': jsonEncode(atUserIds),
            },
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/forum?forum_id=$forumId',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 20));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'forum-create-post status=$status body=${raw.length > 500 ? raw.substring(0, 500) : raw}',
      );
      if (status == 419) {
        return (ok: false, postId: null, msg: 'csrf');
      }
      if (status < 200 || status >= 300) {
        return (ok: false, postId: null, msg: 'HTTP $status');
      }
      final decoded = _tryDecodeJson(raw);
      if (decoded != null) {
        final code = decoded['code'];
        final id = decoded['data_id'];
        return (
          ok: code == 1 || code == '1',
          postId: id == null ? null : int.tryParse('$id'),
          msg: decoded['msg']?.toString(),
        );
      }
      return (
        ok: false,
        postId: null,
        msg: raw.isEmpty ? null : raw.substring(0, 120),
      );
    } catch (error) {
      getIt<Logger>().i('forum-create-post failed: $error');
      return (ok: false, postId: null, msg: null);
    }
  }

  /// 编辑帖子正文。
  static Future<({bool ok, String? msg})> editForumPost({
    required int postId,
    required int forumId,
    required String content,
    required String csrfToken,
  }) async {
    try {
      final response = await _dio
          .post<dynamic>(
            'admin/postEdit',
            data: {
              'post_id': '$postId',
              'forum_id': '$forumId',
              'parent_id': '0',
              'top_id': '0',
              'reply_user': '',
              'read': '1',
              'page': '1',
              '_token': csrfToken,
              'content': content,
            },
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/post?post_id=$postId',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 20));
      return _forumPostJsonResult(
        response,
        logName: 'forum-edit-post',
      );
    } catch (error) {
      getIt<Logger>().i('forum-edit-post failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 编辑帖子标题。
  static Future<({bool ok, String? msg})> editForumPostTitle({
    required int postId,
    required String title,
  }) async {
    try {
      final response = await _dio
          .post<dynamic>(
            'admin/postTitleEdit',
            data: {'post_id': '$postId', 'title': title},
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/post?post_id=$postId',
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 20));
      return _forumPostJsonResult(
        response,
        logName: 'forum-edit-post-title',
      );
    } catch (error) {
      getIt<Logger>().i('forum-edit-post-title failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 帖子设置：关闭 / 打开消息。
  static Future<({bool ok, String? msg})> setForumPostNotice({
    required int postId,
    required bool closed,
  }) {
    return _forumPostGetAction(
      closed ? 'admin/closeNotice' : 'admin/openNotice',
      {'post_id': '$postId'},
      logName: 'forum-post-notice',
    );
  }

  /// 帖子设置：设置等级限制（1~9）。
  static Future<({bool ok, String? msg})> setForumPostLevelLimit({
    required int postId,
    required int level,
  }) {
    return _forumPostGetAction(
      'admin/limitLv',
      {'post_id': '$postId', 'limit_lv': '$level'},
      logName: 'forum-post-limit-lv',
    );
  }

  static Future<({bool ok, String? msg})> unlimitForumPostLevel({
    required int postId,
  }) {
    return _forumPostGetAction(
      'admin/unlimitLv',
      {'post_id': '$postId'},
      logName: 'forum-post-unlimit-lv',
    );
  }

  /// 帖子设置：设置付费限制。
  static Future<({bool ok, String? msg})> setForumPostCost({
    required int postId,
    required int cost,
  }) {
    return _forumPostGetAction(
      'admin/cost',
      {'post_id': '$postId', 'cost': '$cost'},
      logName: 'forum-post-cost',
    );
  }

  static Future<({bool ok, String? msg})> unlimitForumPostCost({
    required int postId,
  }) {
    return _forumPostGetAction(
      'admin/uncost',
      {'post_id': '$postId'},
      logName: 'forum-post-uncost',
    );
  }

  /// 删除自己的帖子。
  static Future<({bool ok, String? msg})> deleteForumPost({
    required int postId,
  }) async {
    try {
      final response = await _dio
          .post<dynamic>(
            'admin/deletePost',
            data: {'post_id': '$postId'},
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/post?post_id=$postId',
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 20));
      return _forumPostJsonResult(
        response,
        logName: 'forum-delete-post',
      );
    } catch (error) {
      getIt<Logger>().i('forum-delete-post failed: $error');
      return (ok: false, msg: null);
    }
  }

  static Future<({bool ok, String? msg})> _forumPostGetAction(
    String path,
    Map<String, String> query, {
    required String logName,
  }) async {
    try {
      final response = await _dio
          .get<dynamic>(
            path,
            queryParameters: query,
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/post',
                'X-Requested-With': 'XMLHttpRequest',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 15));
      return _forumPostJsonResult(response, logName: logName);
    } catch (error) {
      getIt<Logger>().i('$logName failed: $error');
      return (ok: false, msg: null);
    }
  }

  static ({bool ok, String? msg}) _forumPostJsonResult(
    Response<dynamic> response, {
    required String logName,
  }) {
    final status = response.statusCode ?? 0;
    final raw = response.data?.toString() ?? '';
    getIt<Logger>().i(
      '$logName status=$status body=${raw.length > 300 ? raw.substring(0, 300) : raw}',
    );
    if (status < 200 || status >= 300) {
      return (ok: false, msg: 'HTTP $status');
    }
    final decoded = _tryDecodeJson(raw);
    if (decoded != null) {
      final code = decoded['code'];
      return (ok: code == 1 || code == '1', msg: decoded['msg']?.toString());
    }
    return (ok: false, msg: raw.isEmpty ? null : raw.substring(0, 120));
  }

  /// 使用背包道具。返回值保留站点返回的 num/result/html 供界面更新。
  static Future<
      ({
        bool ok,
        String? msg,
        int? num,
        int? result,
        String? html,
      })> useItem({
    required int id,
    required int type,
    required String csrfToken,
    String name = '',
    String objId = '',
    String notice = '',
  }) async {
    try {
      final data = <String, String>{
        'id': '$id',
        'type': '$type',
      };
      if (name.isNotEmpty) {
        data['name'] = name;
      }
      if (objId.isNotEmpty) {
        data['obj_id'] = objId;
      }
      if (notice.isNotEmpty) {
        data['notice'] = notice;
      }
      final response = await _dio
          .post<dynamic>(
            'admin/useItem',
            data: data,
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/myItemBox',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 20));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      final decoded = _tryDecodeJson(raw);
      if (status < 200 || status >= 300 || decoded == null) {
        return (
          ok: false,
          msg: decoded?['msg']?.toString(),
          num: null,
          result: null,
          html: null,
        );
      }
      return (
        ok: decoded['code'] == 1 || decoded['code'] == '1',
        msg: decoded['msg']?.toString(),
        num: int.tryParse('${decoded['num'] ?? ''}'),
        result: int.tryParse('${decoded['result'] ?? ''}'),
        html: decoded['html']?.toString(),
      );
    } catch (error) {
      getIt<Logger>().i('use-item failed: $error');
      return (
        ok: false,
        msg: null,
        num: null,
        result: null,
        html: null,
      );
    }
  }

  /// 修改拍卖价格。
  static Future<({bool ok, String? msg})> editAuctionPrice({
    required int id,
    required int price,
    required String csrfToken,
  }) async {
    try {
      final response = await _dio
          .post<dynamic>(
            'admin/editPrice',
            data: {
              'id': '$id',
              'price': '$price',
              '_token': csrfToken,
            },
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/shop',
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 20));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      final decoded = _tryDecodeJson(raw);
      if (status < 200 || status >= 300 || decoded == null) {
        return (ok: false, msg: decoded?['msg']?.toString());
      }
      return (
        ok: decoded['code'] == 1 || decoded['code'] == '1',
        msg: decoded['msg']?.toString(),
      );
    } catch (error) {
      getIt<Logger>().i('edit-auction-price failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 启用 / 停用自己的样式。type=1 启用，type=2 停用。
  static Future<bool> chooseStyle({
    required int id,
    required int type,
  }) async {
    try {
      final response = await _dio
          .get<dynamic>(
            'admin/chooseStyle',
            queryParameters: {'id': '$id', 'type': '$type'},
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/myStyle',
                'X-Requested-With': 'XMLHttpRequest',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
            ),
          )
          .timeout(const Duration(seconds: 15));
      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        return false;
      }
      final decoded = _tryDecodeJson(response.data?.toString() ?? '');
      if (decoded != null && decoded['code'] != null) {
        return decoded['code'] == 1 || decoded['code'] == '1';
      }
      return true;
    } catch (error) {
      getIt<Logger>().i('choose-style failed: $error');
      return false;
    }
  }

  /// 帖子评论分页；`read=1` 只看楼主，`read=2` 全部。
  static Future<PagedCommentResponse> getPostComments({
    required int postId,
    required int page,
    required int pageSize,
    required bool onlyAuthor,
  }) async {
    final response = await _dio.get<dynamic>(
      'admin/getPostComments',
      queryParameters: {
        'page': '$page',
        'perPage': '$pageSize',
        'post_id': '$postId',
        'read': '${postCommentReadParam(onlyAuthor: onlyAuthor)}',
      },
      options: Options(
        headers: {
          'Referer': 'https://masiro.me/admin/post?post_id=$postId',
          'X-Requested-With': 'XMLHttpRequest',
          'Accept': 'application/json, text/javascript, */*; q=0.01',
        },
        responseType: ResponseType.plain,
      ),
    );
    return PagedCommentResponse.fromJson(
      _asJsonMap(response.data) ?? const <String, dynamic>{},
    );
  }

  /// 发表论坛帖子评论/回复。
  static Future<({bool ok, String? msg})> postPostComment({
    required int postId,
    required int forumId,
    required String content,
    required String csrfToken,
    int parentId = 0,
    int topId = 0,
    int replyUser = 0,
    int read = 1,
    int page = 1,
    List<int> atUserIds = const [],
  }) async {
    final html = _commentToHtml(content);
    try {
      final response = await _dio
          .post<dynamic>(
            'admin/postComment',
            data: {
              'post_id': postId,
              'forum_id': forumId,
              'parent_id': parentId,
              'top_id': topId,
              'reply_user': replyUser,
              'read': read,
              'page': page,
              '_token': csrfToken,
              'comment': html,
              'at': jsonEncode(atUserIds),
            },
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/post?post_id=$postId',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 15));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'post-comment status=$status body=${raw.length > 500 ? raw.substring(0, 500) : raw}',
      );
      if (status == 419) {
        return (ok: false, msg: 'csrf');
      }
      if (status < 200 || status >= 300) {
        return (ok: false, msg: 'HTTP $status');
      }
      final decoded = _tryDecodeJson(raw);
      if (decoded != null) {
        final code = decoded['code'];
        return (ok: code == 1 || code == '1', msg: decoded['msg']?.toString());
      }
      if (raw.contains('登录')) {
        return (ok: false, msg: '未登录或登录已失效');
      }
      return (ok: false, msg: raw.isEmpty ? null : raw.substring(0, 120));
    } catch (error) {
      getIt<Logger>().i('post-comment failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 删除自己的论坛帖子评论。
  static Future<({bool ok, String? msg})> deletePostComment({
    required int postId,
    required int commentId,
    required int page,
    required String csrfToken,
  }) async {
    try {
      final response = await _dio
          .post<dynamic>(
            'admin/deletePostComment',
            data: {'id': commentId, 'page': page},
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/post?post_id=$postId',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 15));
      final raw = response.data?.toString() ?? '';
      final decoded = _tryDecodeJson(raw);
      if (decoded != null) {
        final code = decoded['code'];
        return (ok: code == 1 || code == '1', msg: decoded['msg']?.toString());
      }
      return (
        ok: (response.statusCode ?? 0) >= 200 && (response.statusCode ?? 0) < 300,
        msg: null,
      );
    } catch (error) {
      getIt<Logger>().i('post-comment-delete failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 关注/取消关注论坛。
  static Future<({bool ok, String? msg})> setForumFollow({
    required int forumId,
    required bool follow,
    String? csrfToken,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        follow ? 'admin/follow' : 'admin/unfollow',
        queryParameters: {'forum_id': '$forumId'},
        options: Options(
          headers: {
            'Referer': 'https://masiro.me/admin/forum?forum_id=$forumId',
            if (csrfToken != null && csrfToken.isNotEmpty)
              'X-CSRF-TOKEN': csrfToken,
            'X-Requested-With': 'XMLHttpRequest',
            'Accept': 'application/json, text/javascript, */*; q=0.01',
          },
          responseType: ResponseType.plain,
        ),
      );
      final decoded = _tryDecodeJson(response.data?.toString() ?? '');
      if (decoded != null) {
        final code = decoded['code'];
        return (ok: code == 1 || code == '1', msg: decoded['msg']?.toString());
      }
      return (ok: false, msg: null);
    } catch (error) {
      getIt<Logger>().i('forum-follow failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 论坛帖子点赞/取消点赞（论坛帖子 type=3）。
  ///
  /// [liked] 表示目标状态：true 点赞，false 取消点赞。
  static Future<({bool ok, bool alreadyDone, int? num, String? msg})>
      setPostThumbUp({
    required int postId,
    required bool liked,
    required String csrfToken,
  }) async {
    final endpoint = forumPostThumbUpPath(like: liked);
    try {
      final response = await _dio
          .post<dynamic>(
            endpoint,
            data: {'id': postId, 'type': 3, '_token': csrfToken},
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/post?post_id=$postId',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
                'Content-Type':
                    'application/x-www-form-urlencoded; charset=UTF-8',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 15));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'post-thumb path=$endpoint status=$status body=${raw.length > 300 ? raw.substring(0, 300) : raw}',
      );
      final decoded = _tryDecodeJson(raw);
      if (decoded != null) {
        final code = decoded['code'];
        final rawNum = decoded['num'];
        final int? count = rawNum is num
            ? rawNum.toInt()
            : int.tryParse('${rawNum ?? ''}');
        return (
          ok: code == 1 || code == '1',
          alreadyDone: code == -1 || code == '-1',
          num: count,
          msg: decoded['msg']?.toString(),
        );
      }
      return (
        ok: status >= 200 && status < 300,
        alreadyDone: false,
        num: null,
        msg: null,
      );
    } catch (error) {
      getIt<Logger>().i('post-thumb failed: $error');
      return (ok: false, alreadyDone: false, num: null, msg: null);
    }
  }

  /// 收藏/取消收藏帖子。
  static Future<({bool ok, String? msg})> setPostCollected({
    required int postId,
    required bool collected,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        collected ? 'admin/collectPost' : 'admin/uncollectPost',
        queryParameters: {'post_id': '$postId'},
        options: Options(
          headers: {
            'Referer': 'https://masiro.me/admin/post?post_id=$postId',
            'X-Requested-With': 'XMLHttpRequest',
            'Accept': 'application/json, text/javascript, */*; q=0.01',
          },
          responseType: ResponseType.plain,
        ),
      );
      final decoded = _tryDecodeJson(response.data?.toString() ?? '');
      if (decoded != null) {
        final code = decoded['code'];
        return (
          ok: code == 1 || code == '1',
          msg: decoded['msg']?.toString(),
        );
      }
      return (ok: false, msg: null);
    } catch (error) {
      getIt<Logger>().i('post-collect failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 帖子评分。站点接口 POST /admin/aeTatakae（JSON body）。
  static Future<({bool ok, int? remainingPoint, String? msg})> ratePost({
    required int postId,
    required int point,
    required String memo,
    required bool sendNotice,
    required String csrfToken,
  }) async {
    try {
      final response = await _dio
          .post<dynamic>(
            'admin/aeTatakae',
            data: jsonEncode({
              'type': 3,
              'obj_id': postId,
              'point': point,
              'memo': memo,
              'notice': sendNotice ? 1 : 0,
              '_token': csrfToken,
            }),
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/post?post_id=$postId',
                'Accept': 'application/json',
                'Content-Type': 'application/json',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
              },
              responseType: ResponseType.plain,
              validateStatus: (status) => status != null,
              followRedirects: false,
            ),
          )
          .timeout(const Duration(seconds: 15));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      final decoded = _tryDecodeJson(raw);
      if (decoded == null) {
        return (ok: false, remainingPoint: null, msg: 'HTTP $status');
      }
      final code = decoded['code'];
      final body = decoded['msg'];
      if (code != 1 && code != '1') {
        return (
          ok: false,
          remainingPoint: null,
          msg: body?.toString(),
        );
      }
      if (body is Map) {
        final innerCode = body['code'];
        if (innerCode == 1 || innerCode == '1') {
          final rawRemaining = body['remaining_point'] ?? body['remaining'];
          final remaining = rawRemaining is num
              ? rawRemaining.toInt()
              : int.tryParse('${rawRemaining ?? ''}');
          return (ok: true, remainingPoint: remaining, msg: null);
        }
        final messages = <String, String>{
          '2': '字数太多',
          '3': '权限不足',
          '4': '余额不足',
          '5': '数额太大',
          '6': '超过每日上限',
          '7': '未知错误',
        };
        return (
          ok: false,
          remainingPoint: null,
          msg: messages['$innerCode'] ?? '评分失败',
        );
      }
      return (ok: false, remainingPoint: null, msg: body?.toString());
    } catch (error) {
      getIt<Logger>().i('post-rate failed: $error');
      return (ok: false, remainingPoint: null, msg: null);
    }
  }

  /// 个人主页资料头（当前账号或指定 user_id）。
  static Future<UserCenterResponse> getUserCenter({int? userId}) async {
    final response = await _dio.get<dynamic>(
      'admin/userCenterShow',
      queryParameters: userId == null ? null : {'user_id': '$userId'},
      options: Options(
        headers: {
          'Referer': MasiroUrl.adminUrl,
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
        responseType: ResponseType.plain,
        validateStatus: (status) => status != null,
      ),
    );
    final html = response.data?.toString() ?? '';
    final parsed = UserCenterResponse.fromHtml(html);
    if (parsed.id <= 0) {
      throw StateError('无法读取个人主页，可能登录已失效');
    }
    return parsed;
  }

  /// 个人主页「帖子」分页，站点用 JSON 请求。
  static Future<UserPostPageResponse> loadMoreUserPosts({
    required int userId,
    required int page,
    required String csrfToken,
  }) async {
    final response = await _dio
        .post<dynamic>(
          'admin/loadMoreUserPost',
          data: {
            'page': page,
            'type': 1,
            'user_id': userId,
            '_token': csrfToken,
          },
          options: Options(
            headers: {
              'Referer':
                  'https://masiro.me/admin/userCenterShow?user_id=$userId',
              'X-CSRF-TOKEN': csrfToken,
              'X-Requested-With': 'XMLHttpRequest',
              'Accept': 'application/json, text/javascript, */*; q=0.01',
            },
            responseType: ResponseType.plain,
            validateStatus: (status) => status != null,
          ),
        )
        .timeout(const Duration(seconds: 20));
    final raw = response.data?.toString() ?? '';
    final decoded = _tryDecodeJson(raw) ?? <String, dynamic>{};
    return UserPostPageResponse.fromJson(decoded);
  }

  static Future<List<UserCenterUserResponse>> getUserCenterFollows(
    int userId,
  ) {
    return _getUserCenterUsers('admin/userCenterFollows', userId);
  }

  static Future<List<UserCenterUserResponse>> getUserCenterFans(int userId) {
    return _getUserCenterUsers('admin/userCenterFans', userId);
  }

  static Future<List<UserCenterUserResponse>> _getUserCenterUsers(
    String path,
    int userId,
  ) async {
    final response = await _dio
        .get<dynamic>(
          path,
          queryParameters: {'user_id': '$userId'},
          options: Options(
            headers: {
              'Referer': 'https://masiro.me/admin/userCenterShow?user_id=$userId',
              'X-Requested-With': 'XMLHttpRequest',
              'Accept': 'application/json, text/javascript, */*; q=0.01',
            },
            responseType: ResponseType.plain,
            validateStatus: (status) => status != null,
          ),
        )
        .timeout(const Duration(seconds: 20));
    final decoded = _tryDecodeJson(response.data?.toString() ?? '');
    if (decoded == null || decoded['code']?.toString() != '1') {
      throw StateError(decoded?['msg']?.toString() ?? '加载用户列表失败');
    }
    final res = decoded['res'];
    final items = res is List
        ? res
        : res is Map
            ? res.values.toList()
            : const <dynamic>[];
    return items
        .whereType<Map>()
        .map(
          (item) => UserCenterUserResponse.fromJson(
            Map<String, dynamic>.from(item),
          ),
        )
        .where((user) => user.id > 0)
        .toList();
  }

  static Future<UserCenterBooksResponse> getUserCenterBooks(int userId) async {
    final response = await _dio
        .get<dynamic>(
          'admin/userCenterBooks',
          queryParameters: {'user_id': '$userId'},
          options: Options(
            headers: {
              'Referer': 'https://masiro.me/admin/userCenterShow?user_id=$userId',
              'X-Requested-With': 'XMLHttpRequest',
              'Accept': 'application/json, text/javascript, */*; q=0.01',
            },
            responseType: ResponseType.plain,
            validateStatus: (status) => status != null,
          ),
        )
        .timeout(const Duration(seconds: 20));
    final decoded = _tryDecodeJson(response.data?.toString() ?? '');
    if (decoded == null || decoded['code']?.toString() != '1') {
      throw StateError(decoded?['msg']?.toString() ?? '加载资历失败');
    }
    return UserCenterBooksResponse.fromJson(decoded);
  }

  /// 关注 / 取消关注其他用户。站点用 GET，不需要 CSRF。
  static Future<({bool ok, String? msg})> setUserFollow({
    required int userId,
    required bool follow,
  }) async {
    final path = follow ? 'admin/followUser' : 'admin/unfollowUser';
    try {
      final response = await _dio
          .get<dynamic>(
            path,
            queryParameters: {'user_id': '$userId'},
            options: Options(
              headers: {
                'Referer':
                    'https://masiro.me/admin/userCenterShow?user_id=$userId',
                'X-Requested-With': 'XMLHttpRequest',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              responseType: ResponseType.plain,
              validateStatus: (status) => status != null,
            ),
          )
          .timeout(const Duration(seconds: 15));
      final decoded = _tryDecodeJson(response.data?.toString() ?? '');
      final code = decoded?['code'];
      return (
        ok: code == 1 || code == '1',
        msg: decoded?['msg']?.toString(),
      );
    } catch (error) {
      getIt<Logger>().i('user-follow failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 给其他用户打钱：站点接口 POST /admin/pay，type=0，pay_user=<uid>。
  static Future<({bool ok, String? msg})> payUser({
    required int userId,
    required int cost,
    required String csrfToken,
  }) async {
    try {
      final response = await _dio
          .post<dynamic>(
            'admin/pay',
            data: {
              'pay_user': '$userId',
              'cost': '$cost',
              'type': 0,
            },
            options: Options(
              headers: {
                'Referer':
                    'https://masiro.me/admin/userCenterShow?user_id=$userId',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              responseType: ResponseType.plain,
              validateStatus: (status) => status != null,
            ),
          )
          .timeout(const Duration(seconds: 20));
      final decoded = _tryDecodeJson(response.data?.toString() ?? '');
      final code = decoded?['code'];
      return (
        ok: code == 1 || code == '1',
        msg: decoded?['msg']?.toString(),
      );
    } catch (error) {
      getIt<Logger>().i('user-tip failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 取徽章定义（站点静态 user-badge.js）。
  static Future<String> fetchBadgeScript(String url) async {
    final response = await _dio.get<String>(
      url,
      options: Options(
        headers: {'Referer': MasiroUrl.adminUrl},
        responseType: ResponseType.plain,
        validateStatus: (status) => status != null,
      ),
    );
    return response.data ?? '';
  }

  /// 消息中心页面 HTML（用来取 CSRF，也用于小说更新兜底解析）。
  static Future<String> fetchNoticeCenterHtml({int? isSys, Dio? dio}) async {
    final suffix = isSys == null ? '' : '?is_sys=$isSys';
    final client = dio ?? _dio;
    final response = await client.get<String>(
      'admin/noticeCenter$suffix',
      options: Options(
        headers: {
          'Referer': 'https://masiro.me/admin/noticeCenter',
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
        responseType: ResponseType.plain,
      ),
    );
    return response.data ?? '';
  }

  /// 回复通知的中间页（站点点回复通知时打开的页面）。
  static Future<String> fetchNoticeMiddlePage(int noticeId, {Dio? dio}) async {
    final client = dio ?? _dio;
    final response = await client.get<String>(
      'admin/noticeMiddlePage',
      queryParameters: {'notice_id': '$noticeId'},
      options: Options(
        headers: {
          'Referer': 'https://masiro.me/admin/noticeCenter',
        },
        responseType: ResponseType.plain,
      ),
    );
    return response.data ?? '';
  }

  /// 关注小说更新列表。表格：[chapter_id, novel_id, chapter_title, chapter_desc, created_at]。
  static Future<Map<String, dynamic>> getNovelUpdateList({
    int collect = 1,
    int num = 0,
    Dio? dio,
  }) async {
    final client = dio ?? _dio;
    final response = await client.get<dynamic>(
      'admin/novelUpdateList',
      queryParameters: {'collect': '$collect', 'num': '$num'},
      options: Options(
        headers: {
          'Referer': 'https://masiro.me/admin/noticeCenter?is_sys=2',
          'X-Requested-With': 'XMLHttpRequest',
          'Accept': 'application/json, text/javascript, */*; q=0.01',
        },
      ),
    );
    return _asJsonMap(response.data) ?? const {};
  }

  /// 系统消息分页，返回 {code,msg,html,page,total,pages}。
  static Future<Map<String, dynamic>> loadMoreSystemNotices({
    required int page,
    required String csrfToken,
    Dio? dio,
  }) async {
    final client = dio ?? _dio;
    final response = await client.post<dynamic>(
      'admin/loadMoreSystemNotice',
      data: {'page': '$page', '_token': csrfToken},
      options: Options(
        headers: {
          'Referer': 'https://masiro.me/admin/noticeCenter?is_sys=1',
          'X-CSRF-TOKEN': csrfToken,
          'X-Requested-With': 'XMLHttpRequest',
          'Accept': 'application/json, text/javascript, */*; q=0.01',
        },
      ),
    );
    return _asJsonMap(response.data) ?? const {};
  }

  /// 回复消息分页。
  static Future<Map<String, dynamic>> loadMoreUserNotices({
    required int page,
    required String csrfToken,
    Dio? dio,
  }) async {
    final client = dio ?? _dio;
    final response = await client.post<dynamic>(
      'admin/loadMoreUserNotice',
      data: {'page': '$page', '_token': csrfToken},
      options: Options(
        headers: {
          'Referer': 'https://masiro.me/admin/noticeCenter',
          'X-CSRF-TOKEN': csrfToken,
          'X-Requested-With': 'XMLHttpRequest',
          'Accept': 'application/json, text/javascript, */*; q=0.01',
        },
      ),
    );
    return _asJsonMap(response.data) ?? const {};
  }

  /// 顶部未读数量（系统消息 + 回复）。
  static Future<Map<String, dynamic>> getMyNotices({Dio? dio}) async {
    final client = dio ?? _dio;
    final response = await client.get<dynamic>(
      'admin/myNotice',
      options: Options(
        headers: {
          'Referer': 'https://masiro.me/admin',
          'X-Requested-With': 'XMLHttpRequest',
          'Accept': 'application/json, text/javascript, */*; q=0.01',
          'Cache-Control': 'no-cache',
        },
      ),
    );
    return _asJsonMap(response.data) ?? const {};
  }

  /// 用户设置页（用户名/名称只读，头像可改）。
  static Future<UserSettingsResponse> getUserSettings() async {
    final response = await _dio.get<dynamic>(
      'admin/auth/setting',
      options: Options(
        headers: {
          'Referer': MasiroUrl.adminUrl,
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
        responseType: ResponseType.plain,
        validateStatus: (status) => status != null,
      ),
    );
    return UserSettingsResponse.fromHtml(response.data?.toString() ?? '');
  }

  /// 上传站点表单图片（如小说申请的搬运截图），使用 /img/croper。
  static Future<({bool ok, String? url, String? msg})> uploadSiteImage({
    required List<int> bytes,
    required int width,
    required int height,
    required String csrfToken,
    String type = 'apply',
    String referer = 'https://masiro.me/admin/novelApply/create',
  }) async {
    try {
      final form = FormData()
        ..fields.add(MapEntry('_token', csrfToken))
        ..fields.add(MapEntry('type', type))
        ..fields.add(const MapEntry('cropper_src', ''))
        ..fields.add(
          MapEntry(
            'cropper_data',
            jsonEncode({
              'x': 0,
              'y': 0,
              'width': width,
              'height': height,
              'rotate': 0,
            }),
          ),
        )
        ..files.add(
          MapEntry(
            'cropper_file',
            MultipartFile.fromBytes(bytes, filename: 'up.png'),
          ),
        );
      final response = await _dio
          .post<dynamic>(
            'img/croper',
            data: form,
            options: Options(
              headers: {
                'Referer': referer,
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
            ),
          )
          .timeout(const Duration(seconds: 60));
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'site-image-upload type=$type status=${response.statusCode} body=${raw.length > 400 ? raw.substring(0, 400) : raw}',
      );
      final decoded = _tryDecodeJson(raw);
      final state = decoded?['state'];
      final result = decoded?['result']?.toString();
      if (state?.toString() == '200' && result != null && result.isNotEmpty) {
        return (ok: true, url: result, msg: null);
      }
      return (
        ok: false,
        url: null,
        msg: decoded?['message']?.toString() ?? decoded?['msg']?.toString(),
      );
    } catch (error) {
      getIt<Logger>().i('site-image-upload failed: $error');
      return (ok: false, url: null, msg: null);
    }
  }

  /// 上传已裁剪的头像（站点接口 /img/croper）。
  ///
  /// 站点原生流程是用 Cropper.js 得到 cropper_data，再把图片发给服务端裁剪。
  /// 这里已经在本地完成旋转/裁剪，所以发送裁剪后的 PNG，并把 cropper_data
  /// 设为整张图（x=0,y=0,rotate=0），服务端处理结果等同于原流程。
  static Future<({bool ok, String? url, String? msg})> uploadUserAvatar({
    required List<int> bytes,
    required int width,
    required int height,
    required String csrfToken,
    String sourceUrl = '',
    String previousUrl = '',
  }) async {
    try {
      final form = FormData()
        ..fields.add(MapEntry('_token', csrfToken))
        ..fields.add(const MapEntry('type', 'headpic'))
        ..fields.add(MapEntry('cropper_src', sourceUrl))
        ..fields.add(
          MapEntry(
            'cropper_data',
            jsonEncode({
              'x': 0,
              'y': 0,
              'width': width,
              'height': height,
              'rotate': 0,
            }),
          ),
        )
        ..files.add(
          MapEntry(
            'cropper_file',
            MultipartFile.fromBytes(bytes, filename: 'up.png'),
          ),
        );
      final response = await _dio
          .post<dynamic>(
            'img/croper',
            data: form,
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/auth/setting',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
                'Accept': 'application/json, text/javascript, */*; q=0.01',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
            ),
          )
          .timeout(const Duration(seconds: 60));
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'user-avatar-upload status=${response.statusCode} body=${raw.length > 400 ? raw.substring(0, 400) : raw}',
      );
      final decoded = _tryDecodeJson(raw);
      final state = decoded?['state'];
      final result = decoded?['result']?.toString();
      if (state?.toString() == '200' && result != null && result.isNotEmpty) {
        return (ok: true, url: result, msg: null);
      }
      return (
        ok: false,
        url: null,
        msg: decoded?['message']?.toString() ?? decoded?['msg']?.toString(),
      );
    } catch (error) {
      getIt<Logger>().i('user-avatar-upload failed: $error');
      return (ok: false, url: null, msg: null);
    }
  }

  /// 提交头像修改。站点 form 用 POST + `_method=PUT` 提交到 /admin/auth/setting。
  static Future<({bool ok, String? msg})> updateUserAvatar({
    required String avatar,
    required String csrfToken,
    required String previousUrl,
  }) async {
    try {
      final form = FormData()
        ..fields.add(const MapEntry('_method', 'PUT'))
        ..fields.add(MapEntry('_token', csrfToken))
        ..fields.add(MapEntry('avatar', avatar));
      if (previousUrl.isNotEmpty) {
        form.fields.add(MapEntry('_previous_', previousUrl));
      }
      final response = await _dio
          .post<dynamic>(
            'admin/auth/setting',
            data: form,
            options: Options(
              headers: {
                'Referer': 'https://masiro.me/admin/auth/setting',
                'X-CSRF-TOKEN': csrfToken,
                'X-Requested-With': 'XMLHttpRequest',
              },
              validateStatus: (status) => status != null,
              responseType: ResponseType.plain,
            ),
          )
          .timeout(const Duration(seconds: 30));
      final status = response.statusCode ?? 0;
      final raw = response.data?.toString() ?? '';
      getIt<Logger>().i(
        'user-avatar-update status=$status body=${raw.length > 300 ? raw.substring(0, 300) : raw}',
      );
      final decoded = _tryDecodeJson(raw);
      final code = decoded?['code'];
      if (status >= 200 && status < 400) {
        return (ok: true, msg: decoded?['msg']?.toString());
      }
      if (code == 1 || code == '1') {
        return (ok: true, msg: decoded?['msg']?.toString());
      }
      return (
        ok: false,
        msg: decoded?['msg']?.toString() ?? decoded?['message']?.toString(),
      );
    } catch (error) {
      getIt<Logger>().i('user-avatar-update failed: $error');
      return (ok: false, msg: null);
    }
  }

  /// 取页面里的 CSRF token（评论表单的 `_token`）。
  static Future<String> fetchCsrfToken({
    int? chapterId,
    int? novelId,
  }) async {
    final html = await fetchPlain(
      chapterId != null
          ? 'admin/novelReading?cid=$chapterId'
          : 'admin/novelView?novel_id=$novelId',
    );
    return RegExp(r'name="_token"\s+value="([^"]+)"').firstMatch(html)?.group(1) ??
        RegExp(r'value="([^"]+)"\s+name="_token"').firstMatch(html)?.group(1) ??
        '';
  }

  static Future<PagedCommentResponse> getChapterComments({
    required int chapterId,
    required int page,
    required int pageSize,
  }) async {
    final response = await _dio.get(
      MasiroUrl.getChapterComments,
      queryParameters: {
        'page': '$page',
        'perPage': '$pageSize',
        'chapter_id': '$chapterId',
      },
      options: Options(
        headers: {
          'Referer': 'https://masiro.me/admin/novelReading?cid=$chapterId',
        },
      ),
    );
    return PagedCommentResponse.fromJson(response.data);
  }

  static Future<PagedCommentResponse> getNovelComments({
    required int novelId,
    required int page,
    required int pageSize,
  }) async {
    final response = await _dio.get(
      MasiroUrl.getNovelComments,
      queryParameters: {
        'page': '$page',
        'perPage': '$pageSize',
        'novel_id': '$novelId',
      },
      options: Options(
        headers: {
          'Referer': 'https://masiro.me/admin/novelView?novel_id=$novelId',
        },
      ),
    );
    return PagedCommentResponse.fromJson(response.data);
  }
}
