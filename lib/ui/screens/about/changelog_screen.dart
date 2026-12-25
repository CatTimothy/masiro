import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 更新日志：直接读 GitHub Releases（版本号 / 发布日期 / 说明）。
class ChangelogScreen extends StatefulWidget {
  const ChangelogScreen({super.key});

  @override
  State<ChangelogScreen> createState() => _ChangelogScreenState();
}

class _ChangelogScreenState extends State<ChangelogScreen> {
  late final Future<List<_Release>> _future = _load();

  static final _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'masiro-app',
      },
    ),
  );

  Future<List<_Release>> _load() async {
    final response = await _dio.get<List<dynamic>>(
      'https://api.github.com/repos/Qing-Novel/masiro/releases',
      queryParameters: {'per_page': 30},
      options: Options(validateStatus: (s) => s == 200),
    );
    final list = response.data ?? const [];
    final result = <_Release>[];
    for (final item in list) {
      if (item is! Map) {
        continue;
      }
      final tag = (item['tag_name'] as String? ?? '').trim();
      final body = (item['body'] as String? ?? '').trim();
      final published =
          (item['published_at'] as String?) ?? (item['created_at'] as String?);
      if (tag.isEmpty) {
        continue;
      }
      result.add(
        _Release(
          version: tag,
          date: published == null ? '' : published.split('T').first,
          notes: _stripInstallSection(body),
        ),
      );
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(zh ? '更新日志' : 'Changelog'),
      ),
      body: SafeArea(
        child: FutureBuilder<List<_Release>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: AppLoadingIndicator());
            }
            if (snapshot.hasError || snapshot.data == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    zh ? '获取更新日志失败，请检查网络' : 'Failed to load changelog',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            final releases = snapshot.data!;
            if (releases.isEmpty) {
              return Center(child: Text(zh ? '暂无更新日志' : 'No changelog yet'));
            }
            return ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: releases.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final r = releases[index];
                return ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(
                    r.version,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(r.date),
                  childrenPadding:
                      const EdgeInsets.only(left: 12, right: 12, bottom: 16),
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: SelectableText(
                        r.notes.isEmpty
                            ? (zh ? '（无说明）' : '(no notes)')
                            : r.notes,
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// 去掉 release 说明里的「安装包」章节（各平台包名列表，App 内看没意义）。
String _stripInstallSection(String body) {
  if (body.isEmpty) {
    return body;
  }
  final lines = body.split('\n');
  final out = <String>[];
  var skipping = false;
  for (final line in lines) {
    final isHeading = line.trimLeft().startsWith('#');
    if (isHeading) {
      final title = line.replaceAll('#', '').trim();
      skipping = title.contains('安装包') || title.contains('兼容包');
    }
    if (!skipping) {
      out.add(line);
    }
  }
  return out.join('\n').trim();
}

class _Release {
  const _Release({
    required this.version,
    required this.date,
    required this.notes,
  });

  final String version;
  final String date;
  final String notes;
}
