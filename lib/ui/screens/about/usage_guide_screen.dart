import 'package:flutter/material.dart';

/// 关于页里的软件使用说明。按功能分区，全部内容随应用离线提供。
class UsageGuideScreen extends StatelessWidget {
  const UsageGuideScreen({super.key});

  static const _sections = <_GuideSection>[
    _GuideSection(
      icon: Icons.play_circle_outline_rounded,
      title: '快速开始',
      bullets: <String>[
        '首次使用：在首页右上角进入登录，支持原生登录、纯 WebView 登录兜底，也可从本地备份导入账号；无 WebView 构建会使用系统浏览器完成登录。',
        '登录后会自动保存 Cookie，多账号可在“更多 → 切换账号”管理；收藏、历史、通知和桌面组件按账号隔离。',
        '底部导航为：首页 / 论坛 / 收藏 / 更多；横屏和大屏会改为左侧或顶部导航。',
        '首页分页、论坛、收藏、更多底部导航双击：不在顶部先回到顶部，已在顶部则刷新。',
        '首页「发现」在最左侧；未开启「启动时恢复上次分页」时默认仍进入「翻译」。',
      ],
    ),
    _GuideSection(
      icon: Icons.home_outlined,
      title: '首页与发现',
      bullets: <String>[
        '首页分页：翻译、原创、公告、小说推荐、论坛推荐、随机推荐；支持分页记忆和启动时恢复上次分页。',
        '发现页：上方为站点轮播图，下方为本地快捷菜单；竖屏上下排列，横屏左侧轮播、右侧快捷菜单双栏。',
        '快捷菜单：点「自定义」可增删入口；默认全部小说、论坛、小说排行；点击「签到」会执行一次手动签到。',
        '发现页横屏刷新：从右侧快捷菜单区域向下拉，整个页面（左轮播 + 右菜单）一起下拉；刷新头与翻译页一致，左轮播不触发刷新。',
        '轮播短链：像 `https://masi.ro/n83` 这样的小说短链会直接进入原生小说详情，不再打开 WebView。',
        '首页刷新：底部导航双击刷新，或在设置里设置首页刷新频率（不刷新 / 立刻 / 5 / 10 / 30 分钟）。',
        '隐藏 R17：默认开启，首页最近更新、随机推荐、搜索和收藏统一过滤。',
      ],
    ),
    _GuideSection(
      icon: Icons.search_rounded,
      title: '搜索',
      bullets: <String>[
        '关键字搜索，可按标签、状态、排序筛选；支持空关键词搜索，修改筛选条件会在当前页重新搜索；搜索历史最多 20 条，可单条删除或全部清空。',
        '已选筛选条件会在搜索框内显示并可移除；点击作品标签可直接按该标签搜索。',
        '从搜索结果返回输入页会保留关键字和筛选条件；收藏页有独立的“收藏内搜索”。',
        '搜索结果卡片右侧书签反映收藏状态：已收藏为实心，未收藏为空心；状态先用本地缓存显示，再后台校正，收藏/取消收藏后跨页面同步。',
        '搜索结果和“查看更多”等小说卡片长按可收藏/取消收藏或屏蔽；屏蔽后当前列表立即移除。',
        '搜索结果受隐藏 R17 设置过滤；搜索栏可直接粘贴站内链接或小说短链。',
      ],
    ),
    _GuideSection(
      icon: Icons.bookmark_border_rounded,
      title: '收藏',
      bullets: <String>[
        '收藏页分「小说收藏 / 论坛收藏」；论坛收藏下再分「论坛 / 帖子」。',
        '支持整页左右滑动切换：小说收藏 ↔ 论坛收藏·论坛 ↔ 论坛收藏·帖子。',
        '小说收藏卡片可取消收藏；论坛收藏可取消关注论坛或取消收藏帖子，操作前会确认。',
        '小说收藏右上角支持排序（按阅读记录 / 更新时间 / 书名 / 站点顺序）和筛选（全部 / 读过 / 没读过），选择结果保存在本机设置。',
        '小说收藏、论坛收藏都按账号保存本地快照，先显示缓存再后台校验；未变化不重绘。',
        '受限作品卡片右侧会显示所需等级；卡片列数按手机竖屏、横屏、平板宽度自适应。',
      ],
    ),
    _GuideSection(
      icon: Icons.forum_outlined,
      title: '论坛',
      bullets: <String>[
        '论坛列表：封面、标题、简介、搜索、下拉刷新、滚到底部自动加载下一页；卡片列数随屏幕自适应。',
        '论坛卡片长按可收藏/取消收藏论坛；论坛长按菜单不提供小说屏蔽，小说长按菜单才提供屏蔽。',
        '论坛详情：显示背景图、标题、关注数、帖子数、阅读数，可关注/取消关注、分享、置顶帖子。',
        '发帖：右上角进入原生发帖页，可选择分类、填写标题和正文、插入图片/表情/@ 用户；撒币帖可设置总额、人数、获得率和门票。',
        '帖子列表支持「全部 / 精华」、按回复或发布排序、帖内搜索；帖子详情支持只看楼主、评论区、分页、评论/回复。',
        '帖子详情右上角菜单：点赞/取消点赞、评分、打赏、分享、收藏/取消收藏；自己的帖子可编辑、设置限制或删除。',
        '发帖、编辑和评论支持本地草稿；输入会自动保存，点「缓存救我」恢复，提交成功后清除草稿。',
        '付费帖未支付时会显示付费墙；支付完成后自动刷新正文和评论。',
        '帖子图片可点击全屏查看、缩放、分享或下载。',
      ],
    ),
    _GuideSection(
      icon: Icons.menu_book_rounded,
      title: '作品详情与阅读',
      bullets: <String>[
        '详情页显示封面、书名、作者、翻译、状态、标签、简介、章节列表、评论和点赞；点击封面可全屏查看。',
        '章节列表按分卷显示；付费章节有金币标记，点击后先进入付费页，支付成功再进入阅读。',
        '阅读设置：字号、行高、字体（系统/自定义字体）、背景（纯色/内置/图片）、阅读方向、左右/上下留白、首行缩进、原文空白、连续翻章、自动下一章；设置项按分类折叠。',
        '翻页方向支持上下滚动和左右翻页；左右翻页支持默认/无动画/覆盖/景深/仿真/平移等动画，可设置音量键翻页和硬件键盘翻页。',
        '“长按图片全屏查看”可单独开关：开启时长按图片全屏，关闭后单击图片即可全屏；长按复制文字是独立开关。',
        '左右翻页模式下，第一章 / 最后一章的边界提示改为竖排显示，不再被侧边窄条裁切。',
        '阅读页右下角悬浮按钮可开关：文内搜索、章节点赞、分享章节、打赏；按钮位置可拖动并保存。',
        '正文出现网络错误、空白或解析失败时，下拉刷新会重新请求当前章节；账号等级不足会显示等级提示而不是解析失败。',
        '阅读页支持长按选择文字（默认关闭）、点击链接、图片查看开关（默认长按）、文内搜索、上一章/下一章和章节列表。',
        '已下载章节会优先读取离线内容；未下载章节仍会联网读取。',
        '自动下载读过的章节默认关闭；开启后有网络时仍读最新内容，断网时读本地；可在阅读设置中调整。',
      ],
    ),
    _GuideSection(
      icon: Icons.comment_outlined,
      title: '评论区',
      bullets: <String>[
        '作品和章节都有评论区，支持分页、下拉刷新和上拉加载更多。',
        '可回复评论、展开楼中楼；从消息或通知进入会定位到目标评论和楼层。',
        '评论编辑支持加粗、删除线、引用、链接、表情、@ 用户、网络图片和上传图片；可预览后发送。',
        '自己的评论可删除，他人的评论可举报；评论页码可跳转；评论内容可长按复制。',
        '评论里的站内链接会进入原生页面，外部链接跟随设置。',
      ],
    ),
    _GuideSection(
      icon: Icons.notifications_none_rounded,
      title: '消息中心与通知',
      bullets: <String>[
        '消息中心分小说更新、系统消息、回复三类，右上角可开启「只看未读」。',
        '打开消息后会标记已读；未读数、已读种子和本机已读记录按账号保存。',
        '在“设置 → 消息推送”可设置总开关、推送所有账号、分类开关、检查间隔和隐藏通知正文。',
        'Android 提供后台保活服务和忽略电池优化；鸿蒙提供后台保护；iOS 使用本地通知。',
        '通知按账号和类型合并，点击可进入对应消息或账号；鸿蒙 WebDAV 同步只保留系统长时任务卡片。',
      ],
    ),
    _GuideSection(
      icon: Icons.download_outlined,
      title: '离线下载',
      bullets: <String>[
        '作品详情页点下载，按卷或逐章选择章节，支持全选/取消全选。',
        '下载模式可选「文字 + 图片」或「仅文字」；已下载章节改变模式时会重新下载对应章节。',
        '下载管理页分「正在下载 / 已下载」；任务支持暂停、继续、删除，同一小说再次下载会合并章节。',
        'Android / HarmonyOS 后台下载使用前台服务/长时任务，切后台或锁屏继续；系统卡片显示书名和进度。',
        '清理缓存时可以清理离线小说，清理时会停止下载并移除任务。',
        '下载章节不会改变当前阅读进度。',
      ],
    ),
    _GuideSection(
      icon: Icons.account_circle_outlined,
      title: '账号、签到与个人主页',
      bullets: <String>[
        '更多 → 切换账号：可切换已登录账号或删除账号；退出登录会清除本地登录信息。',
        '设置里可开启每天首次打开自动为所有已登录账号签到；更多 → 签到可手动签到。',
        '个人主页显示徽章、帖子、关注、粉丝、作品；他人主页可关注/取消关注。',
        '本人主页右上角有“我的物品 / 我的样式 / 道具拍卖 / 样式拍卖 / 我的申请”等入口。',
        '我的申请里可查看和提交权限、小说、论坛、解封等申请，以及查看我的举报。',
      ],
    ),
    _GuideSection(
      icon: Icons.block_rounded,
      title: '屏蔽与阅读历史',
      bullets: <String>[
        '在首页、搜索结果、收藏等小说卡片上长按，可选择收藏/取消收藏或屏蔽该小说。',
        '屏蔽后该小说会从首页、搜索、收藏、历史、下载、组件、通知、个人主页和排行榜小说榜隐藏；操作会立即生效。',
        '屏蔽不删除数据；设置 → 屏蔽列表可单条取消、多选、全选和批量取消。',
        '阅读历史最多 50 条，同书去重置顶；可单条删除或一键清空；历史按账号隔离。',
      ],
    ),
    _GuideSection(
      icon: Icons.widgets_outlined,
      title: '桌面组件与快捷方式',
      bullets: <String>[
        'Android / HarmonyOS / iOS 提供收藏、最近更新、最近阅读桌面卡片，卡片按当前账号展示。',
        '长按小说、论坛或帖子详情右上角的分享按钮，可添加桌面快捷方式；快捷方式使用对应封面或头像作为图标。',
        '系统分享、首页搜索栏粘贴、外部链接打开都会走站内路由；站内小说/章节/论坛/公告/个人主页/排行榜/扭蛋/商城/记录等会进入原生页。',
        'Android App Links 和鸿蒙 App Linking 需要站点部署验证文件后，外部 https 才能直接打开应用；未部署时由浏览器打开。',
      ],
    ),
    _GuideSection(
      icon: Icons.emoji_events_outlined,
      title: '排行榜与扭蛋',
      bullets: <String>[
        '更多 → 站点功能：手机竖屏是可展开的站点功能卡片，展开后包含排行榜和扭蛋；横屏为两张独立卡片。',
        '排行榜包含小说、论坛、翻译、作者、爱抖露、土豪、负豪、战斗榜；可按总榜/月榜查看。',
        '扭蛋包含蛋池、扭蛋记录、祈愿池、祈愿记录、道具商城和样式商城。',
        '抽卡、祈愿和购买前会确认消耗；失败不会伪造成功。',
        '道具商城/样式商城支持搜索、排序、分页和样式图片全屏预览。',
      ],
    ),
    _GuideSection(
      icon: Icons.cloud_sync_outlined,
      title: 'WebDAV 同步',
      bullets: <String>[
        '在 WebDAV 设置中填写地址、用户名、密码和同步密码；可导出加密二维码，另一台设备扫码后输入 PIN 导入。',
        '同步模式：实时（约 15 秒防抖，最长 30 秒）、省流（最长 30 分钟合并）或仅手动。',
        '同步范围可选择应用设置、阅读设置、阅读进度、历史、搜索历史、账号 Cookie、自定义字体、自定义背景图片；默认仅基础设置和进度。',
        '同步范围各开关和“还原登录 Cookie”修改后立即保存生效，不需要再点上方保存按钮；地址、账号、密码等连接配置仍由保存按钮保存。',
        '还原登录 Cookie：还原前会校验本机登录是否可用；本机已有可用登录时不会被覆盖，也可关闭“还原登录 Cookie”。',
        '同步保留策略可按所有平台统一数量或按平台分别设置；旧备份在成功上传后清理。',
        '点“立即同步”会先保存当前表单修改，再执行同步；“强制上传本机”覆盖云端，“从云端恢复”可手动选择备份。',
        '同步任务/日志可查看进度和错误；任何阶段可取消，任务支持长按查看；失败会显示错误摘要。',
        '大字体/自定义背景会在后台 isolate 中读取、压缩、组装和加密，不阻塞界面。若旧版本上传过快照资源损坏，请用修复后的客户端重新强制上传再跨端下载。',
      ],
    ),
    _GuideSection(
      icon: Icons.backup_outlined,
      title: '本地备份与恢复',
      bullets: <String>[
        '设置 → 备份与恢复：可导出/导入带口令的 `.zip` 备份，包含账号 Cookie、设置、阅读进度、自定义背景图、WebDAV 配置等。',
        '导出时可选是否包含阅读字体/界面字体；「分享当前账号」只导出当前账号。',
        '支持粘贴备份内容或选择文件导入；导入后激活账号并刷新本地数据。',
        '备份包含敏感信息，请使用强口令并妥善保管；导入后建议重启应用。',
      ],
    ),
    _GuideSection(
      icon: Icons.settings_outlined,
      title: '设置',
      bullets: <String>[
        '主题：浅色 / 深色 / 跟随系统，支持主题色和自定义十六进制颜色。',
        '界面字体：系统默认、使用阅读自定义字体或导入字体；语言支持跟随系统 / 简体中文 / 繁體中文 / English。',
        '初始页面：首页 / 收藏 / 更多；支持首页刷新频率、自动签到、连按两次返回退出。',
        '简介/正文链接可选择应用内网页或系统浏览器；可设置简繁转换：不转换 / 一律简体 / 一律繁体。',
        '消息推送、后台保护（鸿蒙四模式 / Android 前台服务 / iOS 本地通知）。',
        '设置项按分类分组；收藏排序、收藏筛选、主题等本机设置都从同一个设置入口维护。',
        '缓存清理：图片缓存、背景图片、离线小说缓存；图片缓存分“其他图片缓存”和“头像缓存”，可单独清理。',
        '图片缓存可开启自动清理（6 小时到 30 天可选）；头像缓存默认不受自动清理影响。',
        '关于：版本号、项目主页、站点主页、更新日志、开源许可、使用说明和检查更新。',
      ],
    ),
    _GuideSection(
      icon: Icons.devices_rounded,
      title: '平台与注意事项',
      bullets: <String>[
        '支持 Android、HarmonyOS、Windows、Linux、macOS、iOS；不同平台的后台下载、通知和桌面卡片能力不同。',
        '桌面端阅读页底部四个操作按钮紧凑排列在右下角；Windows 托盘图标支持左键显示/恢复窗口、右键菜单。',
        'Android 如遇 WebView 安全验证一直不通过，可尝试 Flutter 3.27 兼容包；iOS 和 macOS 未签名的安装包需要自行处理签名。',
        '本应用是第三方客户端，与真白萌网站运营方没有隶属或授权关系；请遵守站点规则，妥善保管账号和备份文件。',
        '阅读页、公告、论坛、收藏等页面的数据来自站点；请勿将备份文件或账号 Cookie 分享给他人。',
      ],
    ),
  ];

  String _title(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    return language == 'zh' ? '使用说明' : 'User Guide';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(_title(context)),
      ),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: _sections.length,
          itemBuilder: (context, index) {
            final section = _sections[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                leading: Icon(section.icon),
                title: Text(section.title),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final bullet in section.bullets)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('• '),
                                Expanded(child: Text(bullet)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _GuideSection {
  const _GuideSection({
    required this.icon,
    required this.title,
    required this.bullets,
  });

  final IconData icon;
  final String title;
  final List<String> bullets;
}
