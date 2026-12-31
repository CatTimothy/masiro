import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:logger/logger.dart';
import 'package:masiro/data/network/response/chapter_detail_response.dart';
import 'package:masiro/data/repository/adapter/volume_response_adapter.dart';
import 'package:masiro/data/repository/model/chapter_detail.dart';
import 'package:masiro/data/repository/model/volume.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/debug_tools.dart';

ChapterDetail chapterDetailResponseToChapterDetail(ChapterDetailResponse d) {
  final volumes = volumeResponseToVolumeList(d.volumes, d.chapters);
  final chapterContent = _htmlToChapterContent(d.rawHtml);
  final elements = applyChapterHeading(
    elements: chapterContent.elements,
    chapterTitle: d.title,
    volumeTitle: _volumeTitleFor(volumes, d.chapterId),
  );
  if (showDebugTools) {
    _dumpElements(d.chapterId, elements);
  }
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
    paywallNovelTitle: d.paywallNovelTitle,
    paywallChapterTitle: d.paywallChapterTitle,
    paywallImageUrl: d.paywallImageUrl,
    levelLimited: d.levelLimited,
    requiredLevel: d.requiredLevel,
    createdAt: d.createdAt,
    updatedAt: d.updatedAt,
    likeCount: d.likeCount,
    shareUrl: d.shareUrl,
    liked: d.liked,
    rewardUserId: d.rewardUserId,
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
  // 标题后面紧跟的空行元素去掉：标题与正文之间统一用固定的一行间距，
  // 否则「显示原文空白」打开时会再多出一个空行（变成两行）。
  while (rest.isNotEmpty) {
    final head = rest.first;
    if (head is TextContent && head.text.trim().isEmpty) {
      rest = rest.sublist(1);
      continue;
    }
    break;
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
      _appendText(elements, node.text ?? '', const []);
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
  List<ChapterContentElement> contentElementList, {
  String? link,
}) {
  final nodeType = node.nodeType;

  if (nodeType == Node.TEXT_NODE) {
    _appendText(contentElementList, node.text ?? '', const [], link: link);
    return;
  }

  // <ruby>同胞<rp>(</rp><rt>Friend</rt><rp>)</rp></ruby>：保留「同胞(Friend)」，
  // 括号内的标注文字用小一号字渲染（见 misc/render.dart 的 chapterTextSpan）。
  if (nodeType == Node.ELEMENT_NODE && (node as Element).localName == 'ruby') {
    _appendRuby(node, contentElementList, link: link);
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

  final href = nodeType == Node.ELEMENT_NODE &&
          (node as Element).localName == 'a'
      ? _webHref(node)
      : null;
  for (final e in node.nodes) {
    _traverseNodeToExtractContent(e, contentElementList, link: href ?? link);
  }
}

/// `<a>` 指向的网页地址；页内锚点、脚本等打不开的返回 null。
String? _webHref(Element node) {
  final href = node.attributes['href']?.trim() ?? '';
  if (href.isEmpty || href.startsWith('#')) {
    return null;
  }
  final scheme = Uri.tryParse(href)?.scheme;
  return const {'', 'http', 'https'}.contains(scheme) ? href : null;
}

/// 追加一段文字（含注音区间），并合并到上一个 [TextContent] 上。
void _appendText(
  List<ChapterContentElement> list,
  String text,
  List<RubyNote> notes, {
  String? link,
}) {
  final links = [
    if (link != null && text.trim().isNotEmpty)
      TextLink(start: 0, end: text.length, url: link),
  ];
  if (list.isNotEmpty && list.last is TextContent) {
    final last = list.removeLast() as TextContent;
    final offset = last.text.length;
    list.add(
      TextContent(
        text: last.text + text,
        notes: <RubyNote>[
          ...last.notes,
          for (final note in notes)
            RubyNote(
              start: note.start + offset,
              end: note.end + offset,
              note: note.note,
            ),
        ],
        links: [
          ...last.links,
          for (final link in links)
            TextLink(
              start: link.start + offset,
              end: link.end + offset,
              url: link.url,
            ),
        ],
      ),
    );
    return;
  }
  list.add(TextContent(text: text, notes: notes, links: links));
}

/// 解析 `<ruby>`：正文取 `<ruby>` 的文字，标注取 `<rt>` 的文字，忽略 `<rp>` 括号。
void _appendRuby(
  Element node,
  List<ChapterContentElement> list, {
  String? link,
}) {
  final base = StringBuffer();
  final note = StringBuffer();
  for (final child in node.nodes) {
    if (child.nodeType == Node.TEXT_NODE) {
      base.write(child.text ?? '');
      continue;
    }
    if (child.nodeType != Node.ELEMENT_NODE) {
      continue;
    }
    final element = child as Element;
    if (element.localName == 'rt') {
      note.write(element.text);
    } else if (element.localName != 'rp') {
      base.write(element.text);
    }
  }
  final baseText = base.toString();
  final noteText = note.toString().trim();
  if (noteText.isEmpty) {
    _appendText(list, baseText, const [], link: link);
    return;
  }
  // 正文只保留被注音的文字，标注单独存起来（渲染时画在文字上方）。
  _appendText(
    list,
    baseText,
    [RubyNote(start: 0, end: baseText.length, note: noteText)],
    link: link,
  );
}


/// 调试用：只记一个总数。逐条 dump 600+ 个元素在进章/进阅读页时会同步写很多日志，
/// 明显拖慢首帧；需要定位段落丢失时再临时打开逐条输出。
void _dumpElements(int chapterId, List<ChapterContentElement> elements) {
  // 单元测试里没有注入 Logger，这里不能让它抛异常
  if (!getIt.isRegistered<Logger>()) {
    return;
  }
  getIt<Logger>().i('reader-dump cid=$chapterId count=${elements.length}');
}
