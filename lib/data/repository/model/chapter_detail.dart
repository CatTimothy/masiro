import 'package:equatable/equatable.dart';
import 'package:masiro/data/repository/model/volume.dart';

class ChapterDetail extends Equatable {
  final int chapterId;
  final String title;
  final ChapterContent content;
  final String textContent;
  final List<Volume> volumes;
  final String csrfToken;

  final PaymentInfo? paymentInfo;

  /// 付费页展示用：书名、章节名、打钱图。
  final String? paywallNovelTitle;
  final String? paywallChapterTitle;
  final String? paywallImageUrl;

  /// 站点等级限制页：章节内容不是普通正文。
  final bool levelLimited;

  /// 等级限制要求的最低等级，可能为空。
  final int? requiredLevel;

  /// 创建 / 更新时间（站点展示的原文，例如 `2021-05-23 10:17:42`）。
  final String? createdAt;
  final String? updatedAt;

  /// 点赞数。
  final int? likeCount;

  /// 分享链接（例如 `https://masi.ro/c2529`）。
  final String? shareUrl;

  /// 当前账号是否已点赞本章。
  final bool liked;

  /// 打赏收款人 uid（站点章节页 data-uid）。
  final int? rewardUserId;

  const ChapterDetail({
    required this.chapterId,
    required this.title,
    required this.content,
    required this.textContent,
    required this.csrfToken,
    required this.volumes,
    required this.paymentInfo,
    this.paywallNovelTitle,
    this.paywallChapterTitle,
    this.paywallImageUrl,
    this.levelLimited = false,
    this.requiredLevel,
    this.createdAt,
    this.updatedAt,
    this.likeCount,
    this.shareUrl,
    this.liked = false,
    this.rewardUserId,
  });

  @override
  List<Object?> get props => [
        chapterId,
        title,
        content,
        textContent,
        volumes,
        csrfToken,
        rewardUserId,
        paywallNovelTitle,
        paywallChapterTitle,
        paywallImageUrl,
        levelLimited,
        requiredLevel,
      ];
}

class ChapterContent extends Equatable {
  final List<ChapterContentElement> elements;

  const ChapterContent({required this.elements});

  @override
  List<Object?> get props => [elements];
}

sealed class ChapterContentElement extends Equatable {}

/// 行内注音（ruby）：`text` 的 [start, end) 是被注音的文字，[note] 是标注。
///
/// 站点把注音写成 `<ruby>同胞<rp>(</rp><rt>Friend</rt><rp>)</rp></ruby>`，
/// 解析后正文仍是「同胞」，标注「Friend」单独保存，渲染时画在文字上方。
class RubyNote extends Equatable {
  final int start;
  final int end;
  final String note;

  const RubyNote({
    required this.start,
    required this.end,
    required this.note,
  });

  @override
  List<Object?> get props => [start, end, note];
}

/// 正文里的链接：`text` 的 [start, end) 点击后打开 [url]。
class TextLink extends Equatable {
  final int start;
  final int end;
  final String url;

  const TextLink({required this.start, required this.end, required this.url});

  @override
  List<Object?> get props => [start, end, url];
}

class TextContent extends ChapterContentElement {
  final String text;

  /// 行内注音标注（可以为空）。
  final List<RubyNote> notes;

  /// 站点用 `<a href>` 写的链接（可以为空）；直接写在正文里的网址不在这里。
  final List<TextLink> links;

  TextContent({
    required this.text,
    this.notes = const [],
    this.links = const [],
  });

  TextContent copyWith({
    String? text,
    List<RubyNote>? notes,
    List<TextLink>? links,
  }) {
    return TextContent(
      text: text ?? this.text,
      notes: notes ?? this.notes,
      links: links ?? this.links,
    );
  }

  @override
  List<Object?> get props => [text, notes, links];
}

class ImageContent extends ChapterContentElement {
  final String src;

  ImageContent({required this.src});

  @override
  List<Object?> get props => [src];
}

/// 章节标题块：`level` 1 是「第几章」（卷），2 是具体小节。
///
/// 站点正文第一行会把「大章节篇.小节」挤在同一行，解析时替换成两行标题，
/// 阅读器按 h1 / h2 的字号层级渲染。
class HeadingContent extends ChapterContentElement {
  final int level;
  final String text;

  /// 单独占一页（每卷第一章前的卷名页）。只影响显示，不保存。
  final bool ownPage;

  HeadingContent({
    required this.level,
    required this.text,
    this.ownPage = false,
  });

  @override
  List<Object?> get props => [level, text, ownPage];
}

class PaymentInfo extends Equatable {
  final int cost;
  final int type;
  final int chapterId;

  const PaymentInfo({
    required this.cost,
    required this.type,
    required this.chapterId,
  });

  @override
  List<Object?> get props => [
        cost,
        type,
        chapterId,
      ];
}
