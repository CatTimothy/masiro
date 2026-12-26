import 'package:dio/dio.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/database/dao/user_dao.dart';
import 'package:masiro/data/database/entity/user_entity.dart';
import 'package:masiro/data/network/account_http_client.dart';
import 'package:masiro/data/network/masiro_api.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/notice_center.dart';
import 'package:masiro/data/repository/notice_push_store.dart';
import 'package:masiro/data/repository/novel_blacklist_store.dart';
import 'package:masiro/di/get_it.dart';

/// 一条准备弹出系统通知的消息。内容只存在于进程内，通知 payload 只带目标。
class NoticePushEvent {
  const NoticePushEvent({
    required this.tab,
    required this.itemId,
    required this.title,
    required this.content,
    required this.targetUrl,
    required this.novelId,
    required this.chapterId,
    required this.noticeId,
    required this.userName,
    this.createdAt,
  });

  final NoticeTab tab;
  final String itemId;
  final String title;
  final String content;
  final String targetUrl;
  final int novelId;
  final int chapterId;
  final String noticeId;
  final String userName;
  final DateTime? createdAt;

  factory NoticePushEvent.fromItem(NoticeItem item, String itemId) {
    final chapterId = int.tryParse(item.id) ?? 0;
    final target = Uri.tryParse(item.targetUrl);
    final targetChapter = int.tryParse(target?.queryParameters['cid'] ?? '');
    return NoticePushEvent(
      tab: item.tab,
      itemId: itemId,
      title: item.title,
      content: item.content,
      targetUrl: item.targetUrl,
      novelId: item.novelId,
      chapterId: targetChapter ?? chapterId,
      noticeId: item.tab == NoticeTab.reply ? item.id : '',
      userName: item.userName,
      createdAt: item.createdAt,
    );
  }
}

/// 一个账号、一个消息类型的通知批次。
class NoticePushBatch {
  const NoticePushBatch({
    required this.accountId,
    required this.accountName,
    required this.tab,
    required this.events,
  });

  final int accountId;
  final String accountName;
  final NoticeTab tab;
  final List<NoticePushEvent> events;
}

class NoticePushPollResult {
  const NoticePushPollResult({
    this.batches = const <NoticePushBatch>[],
    this.accountsChecked = 0,
    this.error,
  });

  final List<NoticePushBatch> batches;
  final int accountsChecked;
  final Object? error;
}

/// 按账号扫描消息并生成通知批次。
///
/// 不读取/切换当前账号；每个账号用独立 Dio 和 CookieJar。通知开关、消息
/// ID 基线和系统/回复未读数都保存在本机，两个 Isolate 可以共同读写。
class NoticePushEngine {
  NoticePushEngine({
    NoticePushSettingsStore settingsStore = const NoticePushSettingsStore(),
    NoticePushStateStore stateStore = const NoticePushStateStore(),
  })  : _settingsStore = settingsStore,
        _stateStore = stateStore;

  final NoticePushSettingsStore _settingsStore;
  final NoticePushStateStore _stateStore;

  static const int _maxNovelIds = 1500;
  static const int _maxServerIds = 300;

  Future<NoticePushPollResult> poll() async {
    final settings = await _settingsStore.load();
    if (!settings.enabled || !settings.anyTypeEnabled) {
      return const NoticePushPollResult();
    }
    final userDao = getIt<UserDao>();
    final users = await _accounts(userDao, settings);
    if (users.isEmpty) {
      return const NoticePushPollResult();
    }
    final batches = <NoticePushBatch>[];
    Object? lastError;
    for (final user in users) {
      try {
        final created = await _pollAccount(user, settings);
        batches.addAll(created);
      } catch (error, stack) {
        lastError = error;
        if (getIt.isRegistered<Logger>()) {
          getIt<Logger>().w(
            'notice push account failed user=${user.userId}: $error',
          );
          getIt<Logger>().d(stack);
        }
      }
    }
    return NoticePushPollResult(
      batches: batches,
      accountsChecked: users.length,
      error: lastError,
    );
  }

  Future<List<UserEntity>> _accounts(
    UserDao userDao,
    NoticePushSettings settings,
  ) async {
    if (settings.allAccounts) {
      return userDao.getUserList();
    }
    final current = await userDao.getCurrentUser();
    return current == null ? <UserEntity>[] : <UserEntity>[current];
  }

  Future<List<NoticePushBatch>> _pollAccount(
    UserEntity user,
    NoticePushSettings settings,
  ) async {
    final dio = await createAccountDio(user.userId);
    final repository = getIt<MasiroRepository>();
    var state = await _stateStore.load(user.userId);
    final batches = <NoticePushBatch>[];

    state = await _pollNovel(
      user: user,
      settings: settings,
      dio: dio,
      repository: repository,
      state: state,
      batches: batches,
    );
    await _stateStore.save(user.userId, state);
    state = await _pollServerNotices(
      user: user,
      settings: settings,
      dio: dio,
      repository: repository,
      state: state,
      batches: batches,
    );
    await _stateStore.save(user.userId, state);
    return batches;
  }

  Future<NoticePushAccountState> _pollNovel({
    required UserEntity user,
    required NoticePushSettings settings,
    required Dio dio,
    required MasiroRepository repository,
    required NoticePushAccountState state,
    required List<NoticePushBatch> batches,
  }) async {
    if (!settings.novelEnabled && state.novelInitialized) {
      return state;
    }
    final items = await repository.getNovelNotices(
      userId: user.userId,
      dio: dio,
    );
    final seen = state.novelIds.toSet();
    final previousInitialized = state.novelInitialized;
    final blockedIds = await NovelBlacklistStore.blockedIdsForUser(
      user.userId,
    );
    final events = <NoticePushEvent>[];
    if (previousInitialized && settings.novelEnabled) {
      for (final item in items) {
        if (item.isRead ||
            seen.contains(item.id) ||
            blockedIds.contains(item.novelId)) {
          continue;
        }
        events.add(NoticePushEvent.fromItem(item, item.id));
      }
    }
    final nextIds = <String>[
      for (final item in items) item.id,
      ...state.novelIds,
    ];
    state = state.copyWith(
      novelIds: _dedupeLimit(nextIds, _maxNovelIds),
      novelInitialized: true,
    );
    if (events.isNotEmpty) {
      batches.add(
        NoticePushBatch(
          accountId: user.userId,
          accountName: user.userName,
          tab: NoticeTab.novelUpdate,
          events: events,
        ),
      );
    }
    return state;
  }

  Future<NoticePushAccountState> _pollServerNotices({
    required UserEntity user,
    required NoticePushSettings settings,
    required Dio dio,
    required MasiroRepository repository,
    required NoticePushAccountState state,
    required List<NoticePushBatch> batches,
  }) async {
    final needSystem = settings.systemEnabled || !state.systemInitialized;
    final needReply = settings.replyEnabled || !state.replyInitialized;
    if (!needSystem && !needReply) {
      return state;
    }
    final json = await MasiroApi.getMyNotices(dio: dio);
    final systemUnread = _intValue(json['sys_unread_num']);
    final replyUnread = _intValue(json['notice_unread_num']);
    final csrfToken = await repository.getNoticeCsrfToken(dio: dio);

    if (needSystem) {
      final page = await repository.loadSystemNotices(
        page: 1,
        csrfToken: csrfToken,
        dio: dio,
      );
      state = _mergeSystem(
        user: user,
        state: state,
        events: settings.systemEnabled && systemUnread > 0
            ? page.items
            : const <NoticeItem>[],
        markItems: page.items,
        unread: systemUnread,
        batches: batches,
      );
      await _stateStore.save(user.userId, state);
    } else {
      state = state.copyWith(systemUnread: systemUnread);
    }

    if (needReply) {
      final page = await repository.loadReplyNotices(
        page: 1,
        csrfToken: csrfToken,
        dio: dio,
      );
      state = _mergeReply(
        user: user,
        state: state,
        events: settings.replyEnabled && replyUnread > 0
            ? page.items
            : const <NoticeItem>[],
        markItems: page.items,
        unread: replyUnread,
        batches: batches,
      );
      await _stateStore.save(user.userId, state);
    } else {
      state = state.copyWith(replyUnread: replyUnread);
    }
    return state;
  }

  NoticePushAccountState _mergeSystem({
    required UserEntity user,
    required NoticePushAccountState state,
    required List<NoticeItem> events,
    required List<NoticeItem> markItems,
    required int unread,
    required List<NoticePushBatch> batches,
  }) {
    final seen = state.systemIds.toSet();
    final created = <NoticePushEvent>[];
    if (state.systemInitialized) {
      for (final item in events) {
        final key = _systemKey(item);
        if (seen.contains(key)) {
          continue;
        }
        created.add(NoticePushEvent.fromItem(item, key));
      }
    }
    final ids = <String>[
      for (final item in markItems) _systemKey(item),
      ...state.systemIds,
    ];
    final next = state.copyWith(
      systemIds: _dedupeLimit(ids, _maxServerIds),
      systemInitialized: true,
      systemUnread: unread,
    );
    if (created.isNotEmpty) {
      batches.add(
        NoticePushBatch(
          accountId: user.userId,
          accountName: user.userName,
          tab: NoticeTab.system,
          events: created,
        ),
      );
    }
    return next;
  }

  NoticePushAccountState _mergeReply({
    required UserEntity user,
    required NoticePushAccountState state,
    required List<NoticeItem> events,
    required List<NoticeItem> markItems,
    required int unread,
    required List<NoticePushBatch> batches,
  }) {
    final seen = state.replyIds.toSet();
    final created = <NoticePushEvent>[];
    if (state.replyInitialized) {
      for (final item in events) {
        if (seen.contains(item.id)) {
          continue;
        }
        created.add(NoticePushEvent.fromItem(item, item.id));
      }
    }
    final ids = <String>[
      for (final item in markItems) item.id,
      ...state.replyIds,
    ];
    final next = state.copyWith(
      replyIds: _dedupeLimit(ids, _maxServerIds),
      replyInitialized: true,
      replyUnread: unread,
    );
    if (created.isNotEmpty) {
      batches.add(
        NoticePushBatch(
          accountId: user.userId,
          accountName: user.userName,
          tab: NoticeTab.reply,
          events: created,
        ),
      );
    }
    return next;
  }

  String _systemKey(NoticeItem item) {
    final created = item.createdAt?.millisecondsSinceEpoch ?? 0;
    return '${item.title}|$created|${item.targetUrl}';
  }

  static int _intValue(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse('$value') ?? 0;
  }

  static List<String> _dedupeLimit(Iterable<String> values, int limit) {
    final seen = <String>{};
    final result = <String>[];
    for (final value in values) {
      if (value.isEmpty || !seen.add(value)) {
        continue;
      }
      result.add(value);
      if (result.length >= limit) {
        break;
      }
    }
    return result;
  }
}
