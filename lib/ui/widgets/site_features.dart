import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/platform.dart';
import 'package:masiro/misc/responsive.dart';
import 'package:masiro/misc/router.dart';

/// 侧边导航栏放得下时，站点功能（排行榜、扭蛋）直接显示在导航栏里，
/// 「更多」页就不再重复列出。
bool railShowsSiteFeatures(BuildContext context) {
  if (!isDesktop && !isWideLayout(context)) {
    return false;
  }
  final height =
      MediaQuery.sizeOf(context).height - MediaQuery.paddingOf(context).top;
  // 头像 64，六个入口各约 80；字体放大时每个入口的文字也会变高。
  final label = MediaQuery.textScalerOf(context).scale(16);
  return height >= 64 + 6 * (64 + label);
}

Future<void> showRankingMenu(BuildContext context) async {
  const items = <_SiteFeatureItem>[
    _SiteFeatureItem('小说排行', '${RoutePath.ranking}?type=novel'),
    _SiteFeatureItem('论坛排行', '${RoutePath.ranking}?type=forum'),
    _SiteFeatureItem('翻译排行', '${RoutePath.ranking}?type=translator'),
    _SiteFeatureItem('作者排行', '${RoutePath.ranking}?type=author'),
    _SiteFeatureItem('爱抖露榜', '${RoutePath.ranking}?type=idol'),
    _SiteFeatureItem('土豪榜', '${RoutePath.ranking}?type=tycoon'),
    _SiteFeatureItem('负豪榜', '${RoutePath.ranking}?type=negative'),
    _SiteFeatureItem('战斗榜', '${RoutePath.ranking}?type=battle'),
  ];
  await _showSiteFeatureMenu(context, title: context.localizations().siteRanking, items: items);
}

Future<void> showGachaMenu(BuildContext context) async {
  const items = <_SiteFeatureItem>[
    _SiteFeatureItem('蛋池', RoutePath.gacha),
    _SiteFeatureItem('扭蛋记录', RoutePath.gachaRecords),
    _SiteFeatureItem('祈愿池', RoutePath.wishing),
    _SiteFeatureItem('祈愿记录', RoutePath.wishingRecords),
    _SiteFeatureItem('道具商城', '${RoutePath.shop}?type=item'),
    _SiteFeatureItem('样式商城', '${RoutePath.shop}?type=style'),
  ];
  await _showSiteFeatureMenu(context, title: context.localizations().siteGacha, items: items);
}

Future<void> _showSiteFeatureMenu(
  BuildContext context, {
  required String title,
  required List<_SiteFeatureItem> items,
}) async {
  final selected = await showModalBottomSheet<_SiteFeatureItem>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Text(
                title,
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
            ),
            for (final item in items)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(item.label),
                onTap: () => Navigator.of(sheetContext).pop(item),
              ),
          ],
        ),
      );
    },
  );
  if (selected != null && context.mounted) {
    await context.push(selected.target);
  }
}

class _SiteFeatureItem {
  const _SiteFeatureItem(this.label, this.target);

  final String label;
  final String target;
}
