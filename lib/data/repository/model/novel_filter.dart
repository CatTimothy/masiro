import 'package:equatable/equatable.dart';

/// 筛选表单里的一个选项（状态、排序等）。
class FilterOption extends Equatable {
  const FilterOption({required this.value, required this.label});

  final String value;
  final String label;

  @override
  List<Object?> get props => [value, label];
}

/// 一个标签选项，带所属分组（世界观 / 主题题材 / …）。
class FilterTag extends Equatable {
  const FilterTag({
    required this.id,
    required this.name,
    this.group = '',
  });

  final String id;
  final String name;
  final String group;

  @override
  List<Object?> get props => [id, name, group];
}

/// 从「所有小说」页解析出来的全部筛选项。
class NovelFilterOptions extends Equatable {
  const NovelFilterOptions({
    this.statuses = const [],
    this.orders = const [],
    this.tags = const [],
    this.hasReadState = false,
  });

  final List<FilterOption> statuses;
  final List<FilterOption> orders;
  final List<FilterTag> tags;

  /// 是否提供「读过 / 没读过」（只有收藏能按本机记录判断）。
  final bool hasReadState;

  static const empty = NovelFilterOptions();

  bool get isEmpty => statuses.isEmpty && orders.isEmpty && tags.isEmpty;

  /// 标签按分组归类，保持出现顺序。
  Map<String, List<FilterTag>> get groupedTags {
    final groups = <String, List<FilterTag>>{};
    for (final tag in tags) {
      groups.putIfAbsent(tag.group, () => []).add(tag);
    }
    return groups;
  }

  @override
  List<Object?> get props => [statuses, orders, tags, hasReadState];
}

/// 当前生效的筛选条件。
class NovelFilter extends Equatable {
  const NovelFilter({
    this.status,
    this.order,
    this.original,
    this.read,
    this.tags = const {},
  });

  /// 连载状态（取值来自站点表单）。
  final String? status;

  /// 排序方式（取值来自站点表单）。
  final String? order;

  /// null = 不限；true = 原创；false = 翻译。
  final bool? original;

  /// null = 不限；true = 读过；false = 没读过。只用于收藏，不会发给站点。
  final bool? read;

  /// 勾选的标签 id。
  final Set<String> tags;

  static const none = NovelFilter();

  /// 站点的排序取值，都是从大到小 / 从新到旧。
  static const orderUpdated = '1';
  static const orderCollections = '2';
  static const orderWords = '3';

  /// 站点的连载状态取值。
  static const statusOngoing = '0';
  static const statusCompleted = '1';

  bool get isEmpty =>
      status == null &&
      order == null &&
      original == null &&
      read == null &&
      tags.isEmpty;

  int get activeCount =>
      (status == null ? 0 : 1) +
      (order == null ? 0 : 1) +
      (original == null ? 0 : 1) +
      (read == null ? 0 : 1) +
      tags.length;

  /// 拼到 `loadMoreNovels` 上的查询参数。
  Map<String, dynamic> toQueryParameters() {
    return {
      if (status != null) 'status': status,
      if (order != null) 'order': order,
      if (original != null) 'ori': original! ? 1 : 0,
      if (tags.isNotEmpty) 'tags': tags.join(','),
    };
  }

  NovelFilter copyWith({
    String? status,
    String? order,
    bool? original,
    bool? read,
    Set<String>? tags,
    bool clearStatus = false,
    bool clearOrder = false,
    bool clearOriginal = false,
    bool clearRead = false,
  }) {
    return NovelFilter(
      status: clearStatus ? null : (status ?? this.status),
      order: clearOrder ? null : (order ?? this.order),
      original: clearOriginal ? null : (original ?? this.original),
      read: clearRead ? null : (read ?? this.read),
      tags: tags ?? this.tags,
    );
  }

  @override
  List<Object?> get props => [status, order, original, read, tags];
}
