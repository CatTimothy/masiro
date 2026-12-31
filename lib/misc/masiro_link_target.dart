import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/router.dart';

/// 站内链接对应的原生路由。
class MasiroLinkTarget {
  const MasiroLinkTarget(this.location, {this.extra});

  final String location;
  final Map<String, Object?>? extra;
}

/// 把站内链接解析成原生页面。
///
/// 只处理已经由原生页面支持的站点路径；返回 null 时调用方可以继续按
/// 章节链接处理，或作为未知站内页回落到 WebView。
MasiroLinkTarget? masiroLinkTargetFromUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || !isMasiroInternalUrl(raw)) {
    return null;
  }
  var path = uri.path.replaceAll(RegExp(r'/+$'), '');
  if (path.isEmpty) {
    path = '/';
  }
  // masi.ro/n83 等小说短链
  final shortNovelId = novelIdFromUrl(raw);
  if (shortNovelId != null) {
    return MasiroLinkTarget(
      RoutePath.novel,
      extra: {'novelId': shortNovelId},
    );
  }
  if (path == '/' || path == '/admin') {
    return const MasiroLinkTarget(RoutePath.home);
  }
  // 短链：/fN 论坛、/pN 帖子（/cN 章节由调用方反查作品后打开）。
  final short = RegExp(r'^(?:/shareLinks)?/([fp])(\d+)$').firstMatch(path);
  if (short != null) {
    final id = int.tryParse(short.group(2)!);
    if (id == null || id <= 0) {
      return null;
    }
    return switch (short.group(1)) {
      'f' => MasiroLinkTarget(RoutePath.forumDetail, extra: {'forumId': id}),
      _ => MasiroLinkTarget(RoutePath.forumPost, extra: {'postId': id}),
    };
  }
  if (path == '/admin/announcementListShow') {
    return const MasiroLinkTarget(RoutePath.announcements);
  }
  if (path == '/admin/announcementPage') {
    final id = int.tryParse(uri.queryParameters['ann_id'] ?? '');
    return id != null && id > 0
        ? MasiroLinkTarget(
            RoutePath.announcement,
            extra: {'announcementId': id},
          )
        : null;
  }
  if (path == '/admin/forum') {
    final id = int.tryParse(uri.queryParameters['forum_id'] ?? '');
    return id != null && id > 0
        ? MasiroLinkTarget(RoutePath.forumDetail, extra: {'forumId': id})
        : const MasiroLinkTarget(RoutePath.forum);
  }
  if (path == '/admin/forumList') {
    return const MasiroLinkTarget(RoutePath.forum);
  }
  if (path == '/admin/post') {
    final id = int.tryParse(uri.queryParameters['post_id'] ?? '');
    return id != null && id > 0
        ? MasiroLinkTarget(RoutePath.forumPost, extra: {'postId': id})
        : null;
  }
  if (path == '/admin/novelView') {
    final id = int.tryParse(uri.queryParameters['novel_id'] ?? '');
    return id != null && id > 0
        ? MasiroLinkTarget(RoutePath.novel, extra: {'novelId': id})
        : null;
  }
  if (path == '/admin/userCenterShow') {
    final id = int.tryParse(
      uri.queryParameters['user_id'] ?? uri.queryParameters['id'] ?? '',
    );
    return MasiroLinkTarget(
      id != null && id > 0
          ? '${RoutePath.userCenter}?user_id=$id'
          : RoutePath.userCenter,
    );
  }
  if (path == '/admin/noticeCenter') {
    final isSys = uri.queryParameters['is_sys'];
    final tab = switch (isSys) {
      '1' => 'system',
      '2' => 'novelUpdate',
      _ => 'novelUpdate',
    };
    return MasiroLinkTarget(RoutePath.notices, extra: {'initialTab': tab});
  }
  if (path == '/admin/novels') {
    final collection = uri.queryParameters['collection'];
    return collection == '1'
        ? const MasiroLinkTarget('${RoutePath.favorites}?page=0')
        : const MasiroLinkTarget(RoutePath.home);
  }
  const rankingPaths = <String, String>{
    '/admin/novelRank': 'novel',
    '/admin/forumRank': 'forum',
    '/admin/translatorRank': 'translator',
    '/admin/authorRank': 'author',
    '/admin/aidoruRank': 'idol',
    '/admin/tuhaoRank': 'tycoon',
    '/admin/fuhaoRank': 'negative',
    '/admin/guguRank': 'battle',
  };
  final rankingType = rankingPaths[path];
  if (rankingType != null) {
    return MasiroLinkTarget('${RoutePath.ranking}?type=$rankingType');
  }
  const gachaPaths = <String, String>{
    '/admin/gachiyaIndex': RoutePath.gacha,
    '/admin/gachiyaRecords': RoutePath.gachaRecords,
    '/admin/wishingPondIndex': RoutePath.wishing,
    '/admin/wishingPondRecords': RoutePath.wishingRecords,
    '/admin/itemShopIndex': '${RoutePath.shop}?type=item',
    '/admin/styleShopIndex': '${RoutePath.shop}?type=style',
  };
  final gachaTarget = gachaPaths[path];
  if (gachaTarget != null) {
    return MasiroLinkTarget(gachaTarget);
  }
  if (path == '/admin/postCollection') {
    return const MasiroLinkTarget('${RoutePath.favorites}?page=1');
  }
  if (path == '/admin/myItemBox') {
    return const MasiroLinkTarget(RoutePath.myItems);
  }
  if (path == '/admin/myStyle') {
    return const MasiroLinkTarget(RoutePath.myStyles);
  }
  if (path == '/admin/shop') {
    return const MasiroLinkTarget(RoutePath.itemAuction);
  }
  if (path == '/admin/styleShop') {
    return const MasiroLinkTarget(RoutePath.styleAuction);
  }
  if (path == '/admin/authApply') {
    return const MasiroLinkTarget(RoutePath.authApply);
  }
  if (path == '/admin/novelApply') {
    return const MasiroLinkTarget(RoutePath.novelApply);
  }
  if (path == '/admin/forumApply') {
    return const MasiroLinkTarget(RoutePath.forumApply);
  }
  if (path == '/admin/unsealApply') {
    return const MasiroLinkTarget(RoutePath.unsealApply);
  }
  if (path == '/admin/tipOff') {
    return const MasiroLinkTarget(RoutePath.myReports);
  }
  if (path == '/admin/auth/setting') {
    return const MasiroLinkTarget(RoutePath.userSettings);
  }
  if (path.startsWith('/admin/readingConfig/')) {
    return const MasiroLinkTarget(RoutePath.readerSettings);
  }
  if (path == '/admin/auth/login') {
    return const MasiroLinkTarget(RoutePath.login);
  }
  return null;
}
