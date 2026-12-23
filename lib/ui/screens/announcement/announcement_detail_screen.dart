import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/network/announcement_parser.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/history_repository.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/user_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/l10n/app_localizations.dart';
import 'package:masiro/misc/announcement_link.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/html_linkify.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/share.dart';
import 'package:masiro/misc/time_ago.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/web_link.dart';
import 'package:masiro/misc/zh_conversion.dart';

/// 原生公告详情。正文来自 /admin/announcementPage?ann_id=... 的 card-body。
class AnnouncementDetailScreen extends StatefulWidget {
  const AnnouncementDetailScreen({super.key, required this.announcementId});

  final int announcementId;

  @override
  State<AnnouncementDetailScreen> createState() =>
      _AnnouncementDetailScreenState();
}

class _AnnouncementDetailScreenState extends State<AnnouncementDetailScreen> {
  AnnouncementDetail? _detail;
  String? _error;
  bool _loading = true;
  int? _historyRecordedAnnouncementId;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool refresh = false}) async {
    if (mounted) {
      setState(() {
        _loading = _detail == null;
        _error = null;
      });
    }
    try {
      final detail = await getIt<MasiroRepository>().getAnnouncementDetail(
        widget.announcementId,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _detail = detail;
        _loading = false;
        _error = null;
      });
      _recordHistory(detail);
    } catch (error) {
      if (!mounted) {
        return;
      }
      final message = toFailure(error).localizedMessage(context.localizations());
      if (_detail != null) {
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
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(localizations.announcement),
        actions: [
          IconButton(
            onPressed: () => _shareAnnouncement(context),
            icon: const Icon(Icons.share_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading && _detail == null
            ? const Center(child: CircularProgressIndicator())
            : _detail == null
                ? _buildError(localizations)
                : _buildDetail(context, _detail!),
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

  Widget _buildDetail(BuildContext context, AnnouncementDetail detail) {
    final theme = Theme.of(context);
    final time = detail.publishedAt == null
        ? ''
        : timeAgo(detail.publishedAt!.toIso8601String());
    final meta = [
      if (detail.author.isNotEmpty) detail.author,
      if (time.isNotEmpty) time,
    ].join(' · ');
    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Card(
            clipBehavior: Clip.antiAlias,
            child: SelectionArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ZhConversion.convert(detail.title),
                      style: theme.textTheme.titleLarge,
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        ZhConversion.convert(meta),
                        style: theme.textTheme.labelMedium,
                      ),
                    ],
                    const Divider(height: 28),
                    if (detail.contentHtml.trim().isEmpty)
                      Text(context.localizations().announcementContentEmpty)
                    else
                      HtmlWidget(
                        linkifyHtmlUrls(
                          ZhConversion.convert(detail.contentHtml),
                        ),
                        onTapUrl: _openLink,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _recordHistory(AnnouncementDetail detail) {
    if (_historyRecordedAnnouncementId == detail.id) {
      return;
    }
    _historyRecordedAnnouncementId = detail.id;
    unawaited(_saveOpenHistory(detail));
  }

  Future<void> _saveOpenHistory(AnnouncementDetail detail) async {
    try {
      final user = await getIt<UserRepository>().getCurrentUser();
      await HistoryRepository().recordAnnouncementOpen(
        userId: user?.userId ?? defaultUserId,
        announcementId: detail.id,
        title: detail.title,
      );
    } catch (error) {
      if (getIt.isRegistered<Logger>()) {
        getIt<Logger>().w('record announcement open history failed: $error');
      }
    }
  }

  /// 分享公告：手机走系统分享，桌面复制链接。
  Future<void> _shareAnnouncement(BuildContext context) async {
    final detail = _detail;
    final text = announcementShareText(
      id: widget.announcementId,
      title: detail?.title ?? '',
    );
    final shared = await trySystemShare(text);
    if (shared || !context.mounted) {
      return;
    }
    await Clipboard.setData(
      ClipboardData(text: announcementShareLink(widget.announcementId)),
    );
    if (!context.mounted) {
      return;
    }
    context.localizations().copied.toast();
  }

  Future<bool> _openLink(String raw) async {
    final url = raw.trim();
    if (url.isEmpty) {
      return false;
    }
    final absolute = absoluteMasiroUrl(url);
    final announcementId = announcementIdFromUrl(absolute);
    if (announcementId != null && mounted) {
      await context.push(
        RoutePath.announcement,
        extra: {'announcementId': announcementId},
      );
      return true;
    }
    if (isAnnouncementListUrl(absolute) && mounted) {
      await context.push(RoutePath.announcements);
      return true;
    }
    final novelId = novelIdFromUrl(absolute);
    if (novelId != null && mounted) {
      await context.push(
        RoutePath.novel,
        extra: {'novelId': novelId},
      );
      return true;
    }
    if (isMasiroInternalUrl(absolute)) {
      if (mounted) {
        await context.push(
          RoutePath.webView,
          extra: {'url': absolute},
        );
      }
      return true;
    }
    if (mounted) {
      await openWebLink(context, absolute);
    }
    return true;
  }
}
