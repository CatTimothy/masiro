import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:masiro/data/network/response/volume_response.dart';

class ChapterDetailResponse {
  int chapterId;
  String title;
  String textContent;
  String csrfToken;
  List<VolumeResponse> volumes;
  List<ChapterResponse> chapters;
  String rawHtml;

  PaymentInfoResponse? paymentInfo;

  /// 付费页展示用：书名、章节名、打钱图。
  String? paywallNovelTitle;
  String? paywallChapterTitle;
  String? paywallImageUrl;

  /// 章节创建 / 更新时间（站点 `#modify-time-box` 里的原文）。
  String? createdAt;
  String? updatedAt;

  /// 点赞数（`#likeShare .thumbs-up` 里的数字）。
  int? likeCount;

  /// 分享链接（`input.share-hide` 的值）。
  String? shareUrl;

  /// 当前账号是否已点赞（`#likeShare .thumbs-up` 的 class 里带 cancel/undo/active）。
  bool liked = false;

  /// 打赏收款人（章节译者/上传者）的 uid，来自 `#likeShare i.btn-heart` 的 data-uid。
  int? rewardUserId;

  ChapterDetailResponse({
    required this.chapterId,
    required this.title,
    required this.textContent,
    required this.csrfToken,
    required this.volumes,
    required this.chapters,
    required this.rawHtml,
    required this.paymentInfo,
    this.paywallNovelTitle,
    this.paywallChapterTitle,
    this.paywallImageUrl,
    this.createdAt,
    this.updatedAt,
    this.likeCount,
    this.shareUrl,
  });

  factory ChapterDetailResponse.fromHtml(String html) {
    final document = parse(html);
    final querySelector = document.querySelector;
    final querySelectorAll = document.querySelectorAll;
    final chapterId = querySelector('#chapter_id')?.attributes['value'] ?? '0';
    final title = querySelector('.novel-title')?.text.trim();
    final textContent = querySelector('.nvl-content')?.text.trim() ?? '';
    final csrfToken = querySelector('input.csrf')?.attributes['value'] ?? '';
    final volumesJson = document.getElementById('f-chapters-json')?.text;
    final List<VolumeResponse> volumes =
        volumesJson != null ? volumeResponseFromJson(volumesJson) : [];
    final modifySpans = querySelectorAll('#modify-time-box span')
        .map((e) => e.text.trim())
        .toList();
    String? createdAt;
    String? updatedAt;
    for (final text in modifySpans) {
      if (text.startsWith('创建')) {
        createdAt = text.replaceFirst(RegExp(r'^创建[:：]\s*'), '');
      } else if (text.startsWith('更新')) {
        updatedAt = text.replaceFirst(RegExp(r'^更新[:：]\s*'), '');
      }
    }
    final likeText =
        querySelector('#likeShare .thumbs-up span')?.text.trim() ?? '';
    final likeCount = int.tryParse(likeText);
    final likeClasses =
        querySelector('#likeShare .thumbs-up')?.classes.join(' ') ?? '';
    final rewardUid =
        int.tryParse(querySelector('.btn-heart')?.attributes['data-uid'] ?? '');
    final liked = likeClasses.contains('cancel') ||
        likeClasses.contains('undo') ||
        likeClasses.contains('active') ||
        likeClasses.contains('is-thumb-up');
    final shareUrl = querySelector('input.share-hide')?.attributes['value'];
    final chaptersJson = document.getElementById('chapters-json')?.text;
    final List<ChapterResponse> chapters =
        chaptersJson != null ? chapterResponseFromJson(chaptersJson) : [];

    final didPay = querySelector('p.pay') == null;
    final paymentInfo =
        didPay ? null : PaymentInfoResponse.fromDocument(document);
    final errorBox = querySelector('.error-box');
    final paywallNovelTitle = errorBox
        ?.querySelector('.hint a[href*="/admin/novelView?novel_id="]')
        ?.text
        .trim();
    final paywallChapterTitle = errorBox
        ?.querySelectorAll('.hint p a')
        .lastOrNull
        ?.text
        .trim();
    final paywallImageUrl =
        errorBox?.querySelector('img')?.attributes['src']?.trim();
    final titleHint = querySelectorAll('div.hint p a').lastOrNull?.text;

    return ChapterDetailResponse(
      chapterId: int.parse(chapterId),
      title: title ?? titleHint ?? '',
      textContent: textContent,
      csrfToken: csrfToken,
      volumes: volumes,
      chapters: chapters,
      rawHtml: html,
      paymentInfo: paymentInfo,
      paywallNovelTitle: paywallNovelTitle,
      paywallChapterTitle: paywallChapterTitle,
      paywallImageUrl: paywallImageUrl,
      createdAt: createdAt,
      updatedAt: updatedAt,
      likeCount: likeCount,
      shareUrl: shareUrl,
    )
      ..liked = liked
      ..rewardUserId = rewardUid;
  }
}

class PaymentInfoResponse {
  int cost;
  int type;
  int chapterId;

  PaymentInfoResponse({
    required this.cost,
    required this.type,
    required this.chapterId,
  });

  factory PaymentInfoResponse.fromDocument(Document document) {
    final querySelector = document.querySelector;
    final cost = querySelector('input.cost')?.attributes['value'] ?? '0';
    final type = querySelector('input.type')?.attributes['value'] ?? '0';
    final objectId =
        querySelector('input.object_id')?.attributes['value'] ?? '0';
    return PaymentInfoResponse(
      cost: int.parse(cost),
      type: int.parse(type),
      chapterId: int.parse(objectId),
    );
  }
}
