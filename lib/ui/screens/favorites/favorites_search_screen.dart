import 'package:easy_refresh/easy_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_bloc.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_event.dart';
import 'package:masiro/bloc/screen/favorites/favorites_screen_state.dart';
import 'package:masiro/data/repository/model/novel.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/ui/widgets/error_message.dart';
import 'package:masiro/ui/widgets/novel_summary_card.dart';

/// 收藏页搜索结果：直接展示筛选后的收藏，避免闪回收藏列表。
class FavoritesSearchScreen extends StatelessWidget {
  const FavoritesSearchScreen({super.key, required this.keyword});

  final String keyword;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(keyword.isEmpty ? localizations.favorites : keyword),
      ),
      body: BlocProvider<FavoritesScreenBloc>(
        create: (_) => FavoritesScreenBloc()
          ..add(FavoritesScreenSearched(keyword: keyword)),
        child: BlocBuilder<FavoritesScreenBloc, FavoritesScreenState>(
          builder: (context, state) {
            switch (state) {
              case FavoritesScreenInitialState():
                return const Center(child: CircularProgressIndicator());
              case FavoritesScreenErrorState():
                return ErrorMessage(failure: state.failure);
              case FavoritesScreenLoadedState():
                return _buildList(context, state.novels);
            }
          },
        ),
      ),
    );
  }

  Widget _buildList(BuildContext context, List<Novel> novels) {
    if (novels.isEmpty) {
      return Center(child: Text(context.localizations().noContentMessage));
    }
    return EasyRefresh(
      onRefresh: () async {},
      child: ListView.separated(
        padding: const EdgeInsets.all(10),
        itemCount: novels.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final n = novels[index];
          return NovelSummaryCard(
            title: n.title,
            coverImage: n.coverImg,
            author: n.author,
            brief: n.brief,
            meta: n.lastUpdated,
            updatedAt: n.lastUpdatedTime ?? '',
            onTap: () => context.push('/novel', extra: {'novelId': n.id}),
          );
        },
      ),
    );
  }
}
