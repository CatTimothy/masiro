import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/misc/home_quick_menu_ids.dart';
import 'package:masiro/misc/router.dart';

export 'package:masiro/misc/home_quick_menu_ids.dart';

enum HomeQuickMenuActionType {
  navigate,
  search,
  manualSignIn,
  discover,
}

class HomeQuickMenuAction {
  const HomeQuickMenuAction({
    required this.id,
    required this.label,
    this.type = HomeQuickMenuActionType.navigate,
    this.route,
    this.filter,
  });

  final String id;
  final String label;
  final HomeQuickMenuActionType type;
  final String? route;
  final NovelFilter? filter;
}

/// 站点快捷菜单的完整入口清单，顺序与站点自定义页一致。
const List<HomeQuickMenuAction> homeQuickMenuActions = <HomeQuickMenuAction>[
  HomeQuickMenuAction(
    id: 'discover',
    label: '发现',
    type: HomeQuickMenuActionType.discover,
  ),
  HomeQuickMenuAction(
    id: 'announcements',
    label: '公告',
    route: RoutePath.announcements,
  ),
  HomeQuickMenuAction(
    id: 'allNovels',
    label: '全部小说',
    type: HomeQuickMenuActionType.search,
    route: RoutePath.search,
  ),
  HomeQuickMenuAction(
    id: 'translated',
    label: '日轻',
    type: HomeQuickMenuActionType.search,
    route: RoutePath.search,
    filter: NovelFilter(original: false),
  ),
  HomeQuickMenuAction(
    id: 'original',
    label: '原创',
    type: HomeQuickMenuActionType.search,
    route: RoutePath.search,
    filter: NovelFilter(original: true),
  ),
  HomeQuickMenuAction(id: 'forum', label: '论坛', route: RoutePath.forum),
  HomeQuickMenuAction(
    id: 'novelRanking',
    label: '小说排行',
    route: '${RoutePath.ranking}?type=novel',
  ),
  HomeQuickMenuAction(
    id: 'forumRanking',
    label: '论坛排行',
    route: '${RoutePath.ranking}?type=forum',
  ),
  HomeQuickMenuAction(
    id: 'translatorRanking',
    label: '翻译排行',
    route: '${RoutePath.ranking}?type=translator',
  ),
  HomeQuickMenuAction(
    id: 'authorRanking',
    label: '作者排行',
    route: '${RoutePath.ranking}?type=author',
  ),
  HomeQuickMenuAction(
    id: 'idolRanking',
    label: '爱抖露榜',
    route: '${RoutePath.ranking}?type=idol',
  ),
  HomeQuickMenuAction(
    id: 'tycoonRanking',
    label: '土豪榜',
    route: '${RoutePath.ranking}?type=tycoon',
  ),
  HomeQuickMenuAction(
    id: 'negativeRanking',
    label: '负豪榜',
    route: '${RoutePath.ranking}?type=negative',
  ),
  HomeQuickMenuAction(
    id: 'battleRanking',
    label: '战斗榜',
    route: '${RoutePath.ranking}?type=battle',
  ),
  HomeQuickMenuAction(
    id: 'userCenter',
    label: '个人主页',
    route: RoutePath.userCenter,
  ),
  HomeQuickMenuAction(
    id: 'novelFavorites',
    label: '小说收藏',
    route: '${RoutePath.favorites}?page=0',
  ),
  HomeQuickMenuAction(
    id: 'forumFavorites',
    label: '论坛收藏',
    route: '${RoutePath.favorites}?page=1',
  ),
  HomeQuickMenuAction(
    id: 'readerSettings',
    label: '阅读设置',
    route: RoutePath.readerSettings,
  ),
  HomeQuickMenuAction(
    id: 'myItems',
    label: '我的物品',
    route: RoutePath.myItems,
  ),
  HomeQuickMenuAction(
    id: 'myStyles',
    label: '我的样式',
    route: RoutePath.myStyles,
  ),
  HomeQuickMenuAction(
    id: 'itemAuction',
    label: '道具拍卖',
    route: RoutePath.itemAuction,
  ),
  HomeQuickMenuAction(
    id: 'styleAuction',
    label: '样式拍卖',
    route: RoutePath.styleAuction,
  ),
  HomeQuickMenuAction(id: 'gacha', label: '蛋池', route: RoutePath.gacha),
  HomeQuickMenuAction(
    id: 'gachaRecords',
    label: '扭蛋记录',
    route: RoutePath.gachaRecords,
  ),
  HomeQuickMenuAction(
    id: 'wishing',
    label: '祈愿池',
    route: RoutePath.wishing,
  ),
  HomeQuickMenuAction(
    id: 'wishingRecords',
    label: '祈愿记录',
    route: RoutePath.wishingRecords,
  ),
  HomeQuickMenuAction(
    id: 'itemShop',
    label: '道具商城',
    route: '${RoutePath.shop}?type=item',
  ),
  HomeQuickMenuAction(
    id: 'styleShop',
    label: '样式商城',
    route: '${RoutePath.shop}?type=style',
  ),
  HomeQuickMenuAction(
    id: 'authApply',
    label: '权限申请',
    route: RoutePath.authApply,
  ),
  HomeQuickMenuAction(
    id: 'novelApply',
    label: '小说申请',
    route: RoutePath.novelApply,
  ),
  HomeQuickMenuAction(
    id: 'forumApply',
    label: '论坛申请',
    route: RoutePath.forumApply,
  ),
  HomeQuickMenuAction(
    id: 'unsealApply',
    label: '解封申请',
    route: RoutePath.unsealApply,
  ),
  HomeQuickMenuAction(
    id: 'myReports',
    label: '我的举报',
    route: RoutePath.myReports,
  ),
  HomeQuickMenuAction(
    id: 'signIn',
    label: '签到',
    type: HomeQuickMenuActionType.manualSignIn,
  ),
];
