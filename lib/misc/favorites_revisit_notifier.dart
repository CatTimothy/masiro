import 'package:flutter/foundation.dart';

/// 进入收藏页时自增；收藏页据此后台核对收藏列表。
final ValueNotifier<int> favoritesRevisit = ValueNotifier<int>(0);

void notifyFavoritesRevisited() {
  favoritesRevisit.value++;
}
