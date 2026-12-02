import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/novel_filter.dart';

/// 一次搜索请求：关键词 + 筛选条件。
class SearchRequest extends Equatable {
  const SearchRequest({required this.keyword, this.filter = NovelFilter.none});

  final String keyword;
  final NovelFilter filter;

  bool get isEmpty => keyword.trim().isEmpty && filter.isEmpty;

  @override
  List<Object?> get props => [keyword, filter];
}
