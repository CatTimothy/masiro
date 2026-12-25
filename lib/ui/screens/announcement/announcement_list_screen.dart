import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/network/announcement_parser.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/time_ago.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

/// 原生公告列表。数据来自 /admin/announcementListShow 的 HTML。
class AnnouncementListScreen extends StatefulWidget {
  const AnnouncementListScreen({super.key});

  @override
  State<AnnouncementListScreen> createState() => _AnnouncementListScreenState();
}

class _AnnouncementListScreenState extends State<AnnouncementListScreen> {
  List<AnnouncementListItem>? _items;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool refresh = false}) async {
    if (mounted) {
      setState(() {
        _loading = _items == null;
        _error = null;
      });
    }
    try {
      final items = await getIt<MasiroRepository>().getAnnouncementList();
      if (!mounted) {
        return;
      }
      setState(() {
        _items = items;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      final message = toFailure(error).localizedMessage(context.localizations());
      if (_items != null) {
        setState(() {
          _loading = false;
          _error = null;
        });
        if (refresh) {
          message.toast();
        }
        return;
      }
      setState(() {
        _loading = false;
        _error = message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(localizations.announcement),
      ),
      body: SafeArea(
        child: _loading && items == null
            ? const Center(child: AppLoadingIndicator())
            : items == null
                ? _buildError(localizations)
                : RefreshIndicator(
                    onRefresh: () => _load(refresh: true),
                    child: items.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height: 280,
                                child: Center(
                                  child: Text(localizations.announcementEmpty),
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            itemCount: items.length,
                            itemBuilder: (context, index) =>
                                _buildCard(context, items[index]),
                          ),
                  ),
      ),
    );
  }

  Widget _buildError(AppLocalizations localizations) {
    return SizedBox(
      height: 320,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _error ?? '',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => unawaited(_load()),
              child: Text(localizations.retry),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context, AnnouncementListItem item) {
    final theme = Theme.of(context);
    final time = item.publishedAt == null
        ? ''
        : timeAgo(item.publishedAt!.toIso8601String());
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(
          RoutePath.announcement,
          extra: {'announcementId': item.id},
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ZhConversion.convert(item.title),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
              if (time.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(time, style: theme.textTheme.labelSmall),
              ],
              if (item.summary.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  ZhConversion.convert(item.summary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
