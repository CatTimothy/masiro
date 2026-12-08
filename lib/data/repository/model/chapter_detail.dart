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

  const ChapterDetail({
    required this.chapterId,
    required this.title,
    required this.content,
    required this.textContent,
    required this.csrfToken,
    required this.volumes,
    required this.paymentInfo,
  });

  @override
  List<Object?> get props => [
        chapterId,
        title,
        content,
        textContent,
        volumes,
        csrfToken,
      ];
}

class ChapterContent extends Equatable {
  final List<ChapterContentElement> elements;

  const ChapterContent({required this.elements});

  @override
  List<Object?> get props => [elements];
}

sealed class ChapterContentElement extends Equatable {}

/// 行内注音（ruby）：[start, end) 是 `text` 里标注文字的下标区间。
///
/// 站点把注音写成 `<ruby>同胞<rp>(</rp><rt>Friend</rt><rp>)</rp></ruby>`，
/// 解析后文本是 `同胞(Friend)`，括号内的文字按小一号字渲染。
class RubyNote extends Equatable {
  final int start;
  final int end;

  const RubyNote({required this.start, required this.end});

  @override
  List<Object?> get props => [start, end];
}

class TextContent extends ChapterContentElement {
  final String text;

  /// 行内注音标注（可以为空）。
  final List<RubyNote> notes;

  TextContent({required this.text, this.notes = const []});

  TextContent copyWith({String? text, List<RubyNote>? notes}) {
    return TextContent(text: text ?? this.text, notes: notes ?? this.notes);
  }

  @override
  List<Object?> get props => [text, notes];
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

  HeadingContent({required this.level, required this.text});

  @override
  List<Object?> get props => [level, text];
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
