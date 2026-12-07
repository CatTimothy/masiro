import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:masiro/data/network/response/chapter_detail_response.dart';
import 'package:masiro/data/repository/adapter/volume_response_adapter.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/volume.dart';

ChapterDetail chapterDetailResponseToChapterDetail(ChapterDetailResponse d) {
  final volumes = volumeResponseToVolumeList(d.volumes, d.chapters);
  final chapterContent = _htmlToChapterContent(d.rawHtml);
  final elements = applyChapterHeading(
    elements: chapterContent.elements,
    chapterTitle: d.title,
    volumeTitle: _volumeTitleFor(volumes, d.chapterId),
  );
  final paymentInfo = d.paymentInfo == null
      ? null
      : _paymentInfoResponseToPaymentInfo(d.paymentInfo!);
  return ChapterDetail(
    chapterId: d.chapterId,
    title: d.title,
    content: ChapterContent(elements: elements),
    textContent: d.textContent,
    csrfToken: d.csrfToken,
    volumes: volumes,
    paymentInfo: paymentInfo,
  );
}

/// 当前章节所属的「大章节」（卷）标题，例如「第二章 旅行的狼啊、胸怀大志吧」。
String? _volumeTitleFor(List<Volume> volumes, int chapterId) {
  for (final volume in volumes) {
    if (volume.chapters.any((chapter) => chapter.id == chapterId)) {
      final title = volume.title.trim();
      if (title.isNotEmpty) {
        return title;
      }
    }
  }
  return null;
}

/// 把正文首行里重复的「大章节 + 小节」换成两行标题块。
///
/// 站点正文第一行形如 `旅行的狼啊、胸怀大志吧篇.7◆稀有道具重于性命`，
/// 大章节和小节挤在同一行；这里拆成两行（大章节、小节），并丢掉这行重复文本。
/// 作品名（小说标题）不显示。
List<ChapterContentElement> applyChapterHeading({
  required List<ChapterContentElement> elements,
  required String chapterTitle,
  String? volumeTitle,
}) {
  final title = chapterTitle.trim();
  if (title.isEmpty) {
    return elements;
  }
  final headings = <ChapterContentElement>[];
  final volume = volumeTitle?.trim() ?? '';
  if (volume.isNotEmpty && volume != title) {
    headings.add(HeadingContent(level: 1, text: volume));
  }
  headings.add(HeadingContent(level: 2, text: title));
  if (headings.isEmpty) {
    return elements;
  }

  // 首行是「卷名篇.小节」这类重复标题时去掉（前缀只有标题本身那么长）。
  var rest = elements;
  if (elements.isNotEmpty) {
    final first = elements.first;
    if (first is TextContent) {
      final text = first.text.trim();
      if (text.endsWith(title) && text.length <= title.length + 40) {
        rest = elements.sublist(1);
      }
    }
  }
  return [...headings, ...rest];
}

PaymentInfo _paymentInfoResponseToPaymentInfo(PaymentInfoResponse response) {
  return PaymentInfo(
    cost: response.cost,
    type: response.type,
    chapterId: response.chapterId,
  );
}

ChapterContent _htmlToChapterContent(String html) {
  final document = parse(html);
  final contentNode = document.querySelector('.nvl-content');
  final List<ChapterContentElement> elements = [];

  // Extract all text and images from the `contentNode`
  for (final node in contentNode?.nodes ?? []) {
    // Ignore blank text nodes that are children of `contentNode`
    if (node.nodeType == Node.TEXT_NODE &&
        (node.text?.trim().isEmpty ?? true)) {
      continue;
    }

    // Extract text from a text node child
    if (node.nodeType == Node.TEXT_NODE) {
      final text = node.text ?? '';
      elements.add(TextContent(text: text));
      continue;
    }

    // Extract image from an image node child
    if (node.nodeType == Node.ELEMENT_NODE &&
        (node as Element).localName == 'img') {
      final src = node.attributes['src'] ?? '';
      elements.add(ImageContent(src: src));
      continue;
    }

    // For non-text and non-image element nodes, traverse the node to extract its text and images
    if (node.nodeType == Node.ELEMENT_NODE &&
        (node as Element).localName != 'img') {
      final List<ChapterContentElement> elementsOfNode = [];
      _traverseNodeToExtractContent(node, elementsOfNode);
      elements.addAll(elementsOfNode);
    }
  }

  return ChapterContent(elements: elements);
}

/// Recursively traverses the given [node] to extract all text and image content.
/// Text nodes are combined with the previous text node if it exists to form a single `TextContent`.
/// Image nodes are extracted as `ImageContent`.
/// The extracted content is added to [contentElementList].
///
/// Example:
/// ```
/// input: '<p>he<span>llo</span> <img src="123"> <span>world</span></p>'
/// output: [TextContent(text: 'hello '), ImageContent(src: '123'), TextContent(text: ' world')]
/// ```
///
/// Parameters:
/// - [node]: The root node from which the content extraction begins.
/// - [contentElementList]: A list that will store the extracted `ChapterContentElement` objects.
void _traverseNodeToExtractContent(
  Node node,
  List<ChapterContentElement> contentElementList,
) {
  final nodeType = node.nodeType;

  if (nodeType == Node.TEXT_NODE) {
    final text = node.text ?? '';
    if (contentElementList.isNotEmpty &&
        contentElementList.last is TextContent) {
      final last = contentElementList.removeLast() as TextContent;
      contentElementList.add(last.copyWith(text: last.text + text));
    } else {
      contentElementList.add(TextContent(text: text));
    }
    return;
  }

  // If the current leaf node is <br>, then create an empty `TextContent` instance immediately,
  // so that the following text content will be displayed in a new line.
  if (nodeType == Node.ELEMENT_NODE && (node as Element).localName == 'br') {
    contentElementList.add(TextContent(text: ''));
    return;
  }

  if (nodeType == Node.ELEMENT_NODE && (node as Element).localName == 'img') {
    final src = node.attributes['src'] ?? '';
    contentElementList.add(ImageContent(src: src));
    return;
  }

  for (final e in node.nodes) {
    _traverseNodeToExtractContent(e, contentElementList);
  }
}
