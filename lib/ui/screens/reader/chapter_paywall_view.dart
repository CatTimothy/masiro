import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/router.dart';
import 'package:masiro/misc/toast.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/misc/zh_conversion.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

/// 付费章节页：普通应用背景，不铺阅读纸张。
///
/// 页面由 ReaderScreen 顶层分流进入；支付成功后用新的 ReaderScreen
/// 替换当前路由，复用详情页进入阅读页的转场。
class ChapterPaywallView extends StatefulWidget {
  const ChapterPaywallView({
    super.key,
    required this.novelId,
    required this.chapterId,
    required this.detail,
  });

  final int novelId;
  final int chapterId;
  final ChapterDetail detail;

  @override
  State<ChapterPaywallView> createState() => _ChapterPaywallViewState();
}

class _ChapterPaywallViewState extends State<ChapterPaywallView> {
  bool _paying = false;

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();
    final payment = widget.detail.paymentInfo;
    if (payment == null) {
      return const SizedBox.shrink();
    }
    final bookTitle = ZhConversion.convert(
      widget.detail.paywallNovelTitle?.trim() ?? '',
    );
    final chapterTitle = ZhConversion.convert(
      widget.detail.paywallChapterTitle?.trim().isNotEmpty == true
          ? widget.detail.paywallChapterTitle!.trim()
          : widget.detail.title,
    );
    final imageUrl = widget.detail.paywallImageUrl?.trim();
    final payImage = imageUrl == null || imageUrl.isEmpty
        ? '/images/nopay.webp'
        : imageUrl;
    final payImageUrl = payImage.startsWith('http')
        ? payImage
        : payImage.toUrl();

    return Scaffold(
      appBar: AppBar(
        title: Text(localizations.paywallTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _infoLine(
                    context,
                    label: localizations.paywallBookLabel,
                    value: bookTitle,
                    onTap: widget.novelId > 0
                        ? () => context.push(
                              RoutePath.novel,
                              extra: {'novelId': widget.novelId},
                            )
                        : null,
                  ),
                  const SizedBox(height: 10),
                  _infoLine(
                    context,
                    label: localizations.paywallChapterLabel,
                    value: chapterTitle,
                  ),
                  const SizedBox(height: 24),
                  Center(
                    child: CachedImage(
                      url: payImageUrl,
                      width: 280,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    localizations.costMessage(payment.cost),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _paying ? null : _pay,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: Text(
                      _paying ? localizations.isPaying : localizations.payNow,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoLine(
    BuildContext context, {
    required String label,
    required String value,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final text = Text(
      value,
      style: theme.textTheme.bodyLarge?.copyWith(
        color: onTap == null ? null : theme.colorScheme.primary,
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodyLarge),
        Expanded(
          child: onTap == null
              ? text
              : InkWell(onTap: onTap, child: text),
        ),
      ],
    );
  }

  Future<void> _pay() async {
    final localizations = context.localizations();
    final payment = widget.detail.paymentInfo;
    if (payment == null || _paying) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(localizations.payConfirmTitle),
        content: Text(localizations.payConfirmMessage(payment.cost)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(localizations.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(localizations.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _paying = true);
    try {
      final result = await getIt<MasiroRepository>().purchasePaidChapter(
        chapterId: payment.chapterId > 0 ? payment.chapterId : widget.chapterId,
        cost: payment.cost,
        type: payment.type,
        csrfToken: widget.detail.csrfToken,
      );
      if (!mounted) {
        return;
      }
      result.toast();
      unawaited(
        context.pushReplacement(
          RoutePath.reader,
          extra: {
            'novelId': widget.novelId,
            'chapterId': widget.chapterId,
          },
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      toFailure(error).localizedMessage(localizations).toast();
      setState(() => _paying = false);
    }
  }
}
