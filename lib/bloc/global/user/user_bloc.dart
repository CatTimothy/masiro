import 'dart:async';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logger/logger.dart';
import 'package:masiro/bloc/global/user/user_event.dart';
import 'package:masiro/bloc/global/user/user_state.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/favorites_repository.dart';
import 'package:masiro/data/repository/home_widget_service.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/data/repository/model/user.dart';
import 'package:masiro/data/repository/profile_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/account_session_notifier.dart';
import 'package:masiro/misc/cookie.dart';
import 'package:masiro/misc/platform.dart';

class UserBloc extends Bloc<UserEvent, UserState> {
  final _logger = getIt<Logger>();
  final _userRepository = getIt<UserRepository>();
  final _masiroRepository = getIt<MasiroRepository>();
  final _profileRepository = getIt<ProfileRepository>();
  final _favoritesRepository = getIt<FavoritesRepository>();

  StreamSubscription<int>? _appliedSubscription;

  UserBloc() : super(const UserState()) {
    on<UserInitialized>(_onUserInitialized);
    on<UserSignedIn>(_onUserSignedIn);
    on<UserSwitched>(_onUserSwitched);
    _appliedSubscription = SyncEvents.instance.applied.listen((_) {
      add(UserInitialized());
      HomeWidgetService.instance.scheduleUpdate();
    });
  }

  @override
  Future<void> close() async {
    await _appliedSubscription?.cancel();
    return super.close();
  }

  Future<void> _onUserInitialized(
    UserInitialized event,
    Emitter<UserState> emit,
  ) async {
    final previousUserId = state.currentUser?.userId;
    final userList = await _userRepository.getUserList();
    final currentUser = await _userRepository.getCurrentUser();
    emit(
      state.copyWith(
        userList: userList,
        currentUser: currentUser,
      ),
    );
    if (previousUserId != currentUser?.userId) {
      notifyAccountSessionChanged();
    }
  }

  Future<void> _onUserSignedIn(
    UserSignedIn event,
    Emitter<UserState> emit,
  ) async {
    final currentUser = state.currentUser;
    if (currentUser == null) {
      return;
    }
    final userId = currentUser.userId;
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final nextCurrentUser = currentUser.copyWith(lastSignInTime: timestamp);
    final List<User> nextUserList = List.from(state.userList);
    final index = nextUserList.indexWhere((user) => user.userId == userId);
    if (index != -1) {
      nextUserList[index] = nextCurrentUser;
    }
    final nextState = state.copyWith(
      userList: nextUserList,
      currentUser: nextCurrentUser,
    );
    await _userRepository.setCurrentUserLastSignInTime(timestamp);
    emit(nextState);
  }

  Future<void> _onUserSwitched(
    UserSwitched event,
    Emitter<UserState> emit,
  ) async {
    final targetUser = event.user;
    emit(state.copyWith(currentUser: targetUser));
  }

  Future<String> signIn() async {
    final msg = await _masiroRepository.signIn();
    add(UserSignedIn());
    return msg;
  }

  /// Logs out the current user.
  /// Returns `true` if a redirect to the login screen is needed.
  Future<bool> logout() async {
    final currentUser = await _userRepository.getCurrentUser();
    if (currentUser == null) {
      _logger.w('''Logout failed because the current user does not exist.''');
      return true;
    }

    final userList = state.userList;
    final filteredUsers = userList.where((u) => u.userId != currentUser.userId);
    final firstUser = filteredUsers.firstOrNull;

    if (firstUser == null) {
      await _userRepository.clearCurrentCookie();
      await resetCookieManager();
      if (isMobilePhone) {
        await clearWebviewCookies();
      }
      await _userRepository.deleteUser(currentUser.userId);
      add(UserInitialized());
      HomeWidgetService.instance.scheduleUpdate();
      return true;
    } else {
      await _userRepository.switchCurrentUser(firstUser.userId);
      await _userRepository.deleteUser(currentUser.userId);
      _favoritesRepository.setNeedsRefresh(true);
      _profileRepository.setNeedsRefresh(true);
      add(UserInitialized());
      HomeWidgetService.instance.scheduleUpdate();
      return false;
    }
  }

  /// 删除某个账号（含它保存的 cookie）。
  /// 删的是当前账号时会自动切到列表里的其它账号；没有其它账号则回到未登录。
  Future<bool> deleteUser(int userId) async {
    final isCurrent = state.currentUser?.userId == userId;
    if (isCurrent) {
      return logout();
    }
    await _userRepository.deleteUser(userId);
    _favoritesRepository.setNeedsRefresh(true);
    _profileRepository.setNeedsRefresh(true);
    add(UserInitialized());
    return false;
  }

  /// 串行化账号切换：连续快速切换时排队执行，避免两个切换并发
  /// 导致 cookie 与界面状态错位（切过去仍显示上一个账号）。
  Future<void> _switchQueue = Future<void>.value();

  Future<void> switchCurrentUser(int userId) {
    final next = _switchQueue.then((_) => _doSwitchCurrentUser(userId));
    // 队列本身吞掉异常，避免一次失败阻塞后续切换。
    _switchQueue = next.catchError((Object _) {});
    return next;
  }

  Future<void> _doSwitchCurrentUser(int userId) async {
    // 注意：不要因为「已经是目标账号」就提前返回。
    // 快速切换后可能出现界面与 state 不一致（界面还显示上一个账号），
    // 此时再点当前账号会被直接忽略，看起来就是「切不回来」。
    final userList = state.userList;
    final user = userList.where((user) => user.userId == userId).firstOrNull;

    if (user == null) {
      _logger.w(
        '''The `UserState.userList` doesn't include a user with id $userId.''',
      );
      return;
    }

    await _userRepository.switchCurrentUser(user.userId);
    _favoritesRepository.setNeedsRefresh(true);
    _profileRepository.setNeedsRefresh(true);
    // 用库里的最新记录，避免 state.userList 是签到前的旧对象
    // （否则切换过去后「签到」按钮还显示未打卡）。
    final fresh = await _userRepository.getCurrentUser() ?? user;
    add(UserSwitched(user: fresh));
    HomeWidgetService.instance.scheduleUpdate();
  }

  /// 保存登录 Cookie 与用户信息。
  ///
  /// 成功返回 `null`，失败返回归一化后的 [Failure]，由调用方（登录页）
  /// 负责按当前语言提示，Bloc 层不产生用户可见文案。
  Future<Failure?> saveCurrentCookieAndUser(List<Cookie> cookies) async {
    try {
      await _userRepository.saveCurrentCookieAndUser(cookies);
      _favoritesRepository.setNeedsRefresh(true);
      _profileRepository.setNeedsRefresh(true);
      add(UserInitialized());
      HomeWidgetService.instance.scheduleUpdate();
      return null;
    } catch (e) {
      _logger.e('Failed to save cookies and user.', error: e);
      return toFailure(e);
    }
  }
}
