/// 从第 1 页开始拉取分页数据的全部页面，并按页码顺序合并。
///
/// [fetchPage] 请求指定页码，返回该页数据与接口给出的总页数；
/// 总页数以第 1 页的返回为准。
Future<List<T>> collectAllPages<T>(
  Future<(List<T> items, int totalPages)> Function(int page) fetchPage,
) async {
  final (items, totalPages) = await fetchPage(1);
  final all = [...items];
  for (var page = 2; page <= totalPages; page++) {
    all.addAll((await fetchPage(page)).$1);
  }
  return all;
}
