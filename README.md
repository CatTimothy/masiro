<div align="center">
  <img src="https://raw.githubusercontent.com/qixiaoo/masiro/main/assets/icon/icon.png"  alt="icon"/>
  <h1>Masiro</h1>
</div>

一款使用 Flutter 开发的第三方真白萌客户端。

## 注意

- 这是一个纯AI维护的项目，限于作者知识水平，在使用过程中可能会出现一些问题，欢迎提 issue 和 PR
- 该项目现在还处于开发的早期阶段，特性尚未稳定，当前版本在使用时产生的用户数据可能不会被继承到后续版本，也可能会因为版本修改而导致数据无法继承

## 介绍

一款使用 Flutter 开发的第三方真白萌（masiro.me）客户端，覆盖手机竖屏 / 手机横屏 / 平板桌面三种排布。

### 已有功能

**首页**

- 最近更新：翻译 / 原创两组列表，卡片显示书名、最新章节与更新时间
- 分页：翻译、原创、公告、小说推荐、论坛推荐、随机推荐
- 刷新频率可调：不刷新 / 立刻刷新 / 5 / 10 / 30 分钟
- 首页分页记忆：应用内切走再回来保持分页；可选「启动时恢复上次分页」
- 右上角入口：阅读历史、搜索

**搜索**

- 关键字搜索 + 标签 / 状态 / 排序筛选
- 搜索历史：最多 20 条，可单条删除、全部清空
- 从结果返回输入页时保留关键字与筛选
- 收藏内搜索：只在已收藏作品中搜索，卡片样式与首页搜索结果一致
- 标题统一单行显示，超出用省略号（手机与大屏表现一致）

**收藏**

- 收藏列表，横屏两列
- 列表内直接收藏 / 取消收藏，跨页面状态同步
- 收藏页内的搜索入口
- 受限作品在卡片右侧显示感叹号，提示需要多少等级才能访问

**作品详情**

- 封面、书名、作者、翻译、状态，整列相对封面垂直居中
- 显示「上次读到：章节名」
- 简介可展开 / 收起
- 封面圆角，点击全屏查看（可缩放），支持保存与分享图片
- 分卷章节列表，高亮上次读到的章节
- 顶栏与状态栏同色，滚动时不变深

**阅读**

- 章节阅读、进度记录、字号与阅读模式设置
- 左右翻页动画：默认 / 覆盖 / 景深 / 仿真（从角掀起的 3D 纸卷）/ 平移
- 支持硬件键盘翻页：↑/← 上一页，↓/→ 下一页（Android、鸿蒙、iOS、桌面全平台）
- 非手机阅读字号按 26/21 倍率渲染：平板新版 21 号等于旧版 26 号视觉大小，手机字号不变
- 正文里的 http(s) 链接自动变可点击，按设置用系统浏览器或应用内网页打开
- 首次升级时非手机旧字号自动归一化一次（如旧 26 → 新 21），保持显示大小；滑块下限调整为 10
- 正文图片点击全屏查看（黑底、可缩放，带返回与保存）
- 顶栏 / 底栏 / 安全区配色统一，滚动不变深
- 加载为屏幕中间转圈

**账号与签到**

- 多账号登录与切换（WebView 登录，右上角对勾保存）
- 登录页左上角可随时退出，不会卡在登录界面
- 切换账号列表中可删除账号（带二次确认）
- 每天首次打开自动为所有已登录账号签到（可关闭），签到状态同步
- 手动签到按钮
- 退出登录

**阅读历史**

- 自动记录打开过的作品（书名 + 封面，最多 50 条，同书去重置顶）
- 点击回到详情，可一键清空

**更多 / 设置**

- 主题、初始页面、首页刷新频率、自动签到、连按两次返回退出、记住首页子页面、启动恢复分页、语言、日志
- 日志可导出：桌面端弹「另存为」，鸿蒙调起系统分享面板
- 关于页：检查版本更新（含自动检查）、项目主页、开源协议

**系统集成**

- 桌面长按快捷方式：历史记录 / 收藏 / 签到
- 桌面端窗口图标使用应用图标，侧边栏与平板统一对齐
- 桌面端保存图片 / 日志时可选择保存位置
- 开屏、启动占位页跟随系统深浅色，夜间模式不闪白
- 连按两次返回退出（默认开启，可关闭）
- 检查更新：读取 GitHub Releases，可直接跳转下载


> **Android 登录提示**：如果安装后登录页一直停在「正在进行安全验证」，说明该设备的 WebView 与 Flutter 3.29 引擎不兼容。
> 请改用 Release 里带 `-android-universal-flutter327.apk` 后缀的兼容包（Flutter 3.27 构建，功能一致）。

### 支持平台

- [x] Android：支持（universal / arm64-v8a / armeabi-v7a / x86_64）
- [x] Linux：支持，未测试
- [x] Windows：支持，但登录暂需要Chrome浏览器
- [x] macOS：未测试，无签名（已补网络客户端和文件读写 entitlements）
- [x] iOS：未测试，无签名（已提交 ios 工程；相册/文件保存和 iCloud 排除已接）
- [x] HarmonyOS：支持，无签名

> 离线下载四端共用同一套 Dart 存储（应用支持目录）；iOS 离线目录已从 iCloud 备份排除。
> 安卓/鸿蒙下载开始时启动前台服务/长时任务，切后台或锁屏继续；iOS 切后台后由原生
> background URLSession 继续下载原始章节和图片，回前台再整理成离线章节。安卓划掉
> 任务会停止下载。安卓第一次下载会请求忽略电池优化；iOS 回到前台或下次启动会自动
> 续跑后台交出去的任务。真机后台行为尚未验证。

### 界面预览

| 首页（竖屏） | 首页（横屏） |
| :---: | :---: |
| <img src="docs/screenshots/01-home-portrait.jpg" width="260"> | <img src="docs/screenshots/02-home-landscape.jpg" width="520"> |

| 收藏（竖屏） | 收藏（横屏） |
| :---: | :---: |
| <img src="docs/screenshots/03-favorites-portrait.jpg" width="260"> | <img src="docs/screenshots/04-favorites-landscape.jpg" width="520"> |

| 搜索（竖屏） | 搜索（横屏） |
| :---: | :---: |
| <img src="docs/screenshots/05-search-portrait.jpg" width="260"> | <img src="docs/screenshots/06-search-landscape.jpg" width="520"> |

| 更多（竖屏） | 更多（横屏） |
| :---: | :---: |
| <img src="docs/screenshots/07-more-portrait.jpg" width="260"> | <img src="docs/screenshots/08-more-landscape.jpg" width="520"> |

| 详情页（竖屏） | 详情页（横屏） |
| :---: | :---: |
| <img src="docs/screenshots/09-detail-portrait.jpg" width="260"> | <img src="docs/screenshots/10-detail-landscape.jpg" width="520"> |

| 评论区 |
| :---: |
| <img src="docs/screenshots/10-comments-portrait.jpg" width="260"> |

| 阅读页（竖屏） | 阅读页（横屏） |
| :---: | :---: |
| <img src="docs/screenshots/11-reader-portrait.jpg" width="260"> | <img src="docs/screenshots/12-reader-landscape.jpg" width="520"> |

| 上下翻页 | 自定义图片背景（带模糊） |
| :---: | :---: |
| <img src="docs/screenshots/13-reader-scroll.jpg" width="260"> | <img src="docs/screenshots/14-reader-paper.jpg" width="260"> |

## 致谢

特别感谢 [Qing-Novel](https://github.com/Qing-Novel) 大佬制作的图标。

特别感谢 [qixiaoo](https://github.com/qixiaoo/masiro) 大佬的原项目。

## License

GPL-3.0 license.
