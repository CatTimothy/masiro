import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/screen/search/search_screen_bloc.dart';
import 'package:masiro/bloc/screen/search/search_screen_event.dart';
import 'package:masiro/bloc/screen/search/search_screen_state.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';
import 'package:masiro/ui/screens/search/novel_list.dart';
import 'package:masiro/ui/screens/search/search_top_bar.dart';
import 'package:masiro/ui/widgets/error_message.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    this.initialKeyword = '',
    this.initialFilter = NovelFilter.none,
    this.initialTagName,
  });

  final String initialKeyword;
  final NovelFilter initialFilter;

  /// 从作品详情点标签进来时的标签名；非空时按标签搜索。
  final String? initialTagName;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  @override
  Widget build(BuildContext context) {
    return Material(
      child: SafeArea(
        child: BlocProvider(
          create: (_) {
            final tagName = widget.initialTagName;
            return SearchScreenBloc()
              ..add(
                tagName != null
                    ? SearchScreenTagSearched(tagName: tagName)
                    : SearchScreenSearched(
                        keyword: widget.initialKeyword,
                        filter: widget.initialFilter,
                      ),
              );
          },
          child: Column(
            children: [
              Row(
                children: [
                  if (context.canPop())
                    IconButton(
                      onPressed: () => context.pop(),
                      icon: const Icon(Icons.arrow_back),
                    )
                  else
                    const SizedBox(width: 8),
                  Expanded(
                    child: BlocBuilder<SearchScreenBloc, SearchScreenState>(
                      builder: (context, state) => SearchTopBar(
                        keyword: state is SearchScreenLoadedState
                            ? state.keyword
                            : widget.initialKeyword,
                      ),
                    ),
                  ),
                ],
              ),
              Expanded(child: buildBody(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildBody(BuildContext context) {
    return BlocBuilder<SearchScreenBloc, SearchScreenState>(
      builder: (context, state) {
        switch (state) {
          case SearchScreenLoadingState():
            return const Center(
              child: SizedBox(
                width: 40,
                height: 40,
                child: AppLoadingIndicator(),
              ),
            );
          case SearchScreenErrorState():
            return ErrorMessage(failure: state.failure);
          case SearchScreenLoadedState():
            return NovelList(
              novels: state.novels,
              totalCount: state.totalCount,
            );
        }
      },
    );
  }
}
