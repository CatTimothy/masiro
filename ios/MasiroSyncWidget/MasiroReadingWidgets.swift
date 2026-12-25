import SwiftUI
import UIKit
import WidgetKit

struct MasiroReadingWidget: Widget {
    let kind: MasiroWidgetKind

    init() {
        self.init(kind: .favorites)
    }

    init(kind: MasiroWidgetKind) {
        self.kind = kind
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind.rawValue, provider: MasiroWidgetProvider(kind: kind)) { entry in
            MasiroWidgetView(entry: entry)
        }
        .configurationDisplayName(Text(kind.displayName))
        .description(Text(kind.widgetDescription))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct MasiroWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: MasiroWidgetSnapshot
    var isPreview: Bool = false
}

private struct MasiroWidgetProvider: TimelineProvider {
    let kind: MasiroWidgetKind

    func placeholder(in context: Context) -> MasiroWidgetEntry {
        MasiroWidgetEntry(date: Date(), snapshot: .preview(kind), isPreview: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (MasiroWidgetEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MasiroWidgetEntry>) -> Void) {
        completion(Timeline(entries: [currentEntry()], policy: .never))
    }

    private func currentEntry() -> MasiroWidgetEntry {
        guard let store = try? MasiroWidgetStore() else {
            return MasiroWidgetEntry(date: Date(), snapshot: .empty(kind))
        }
        return MasiroWidgetEntry(date: Date(), snapshot: store.load(kind))
    }
}

private struct MasiroWidgetView: View {
    let entry: MasiroWidgetEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    private var accent: Color {
        colorScheme == .dark
            ? Color(red: 0.69, green: 0.77, blue: 1)
            : Color(red: 0.36, green: 0.49, blue: 0.84)
    }

    private var snapshot: MasiroWidgetSnapshot {
        if entry.isPreview { return .preview(entry.snapshot.kind) }
        guard let store = try? MasiroWidgetStore(), !store.isLocked else {
            return .empty(entry.snapshot.kind)
        }
        return entry.snapshot.locked ? .empty(entry.snapshot.kind) : entry.snapshot
    }

    var body: some View {
        if #available(iOS 17.0, *) {
            content.containerBackground(for: .widget) { background }
        } else {
            content.padding(12).background(background)
        }
    }

    private var content: some View {
        let data = snapshot
        let destination = family == .systemSmall
            ? data.items.first.flatMap { data.kind.itemURL($0) } ?? data.kind.headerURL
            : data.kind.headerURL
        return VStack(alignment: .leading, spacing: 10) {
            if family == .systemSmall {
                header(data)
            } else {
                Link(destination: data.kind.headerURL) { header(data) }
                    .buttonStyle(.plain)
            }
            if data.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: data.locked ? "lock" : data.kind.symbol)
                        .font(.title2).foregroundStyle(accent).accessibilityHidden(true)
                    Text(emptyMessage(data))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(3)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else if family == .systemSmall {
                item(data.items[0], large: false)
                    .frame(maxHeight: .infinity, alignment: .center)
            } else if family == .systemMedium {
                GeometryReader { geometry in
                    let coverHeight = max(24, geometry.size.height - 44)
                    HStack(alignment: .top, spacing: 12) {
                        // Always reserve three equal columns so one or two books
                        // keep a portrait cover instead of stretching across the card.
                        ForEach(0..<3, id: \.self) { index in
                            if index < data.items.count {
                                let book = data.items[index]
                                Link(destination: data.kind.itemURL(book) ?? data.kind.headerURL) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        MasiroWidgetCover(
                                            path: book.coverPath,
                                            preview: entry.isPreview
                                        )
                                        .frame(height: coverHeight)
                                        .aspectRatio(0.72, contentMode: .fit)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                        Text(book.title)
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                        progress(book)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Color.clear.frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                GeometryReader { geometry in
                    let count = max(
                        1,
                        min(6, data.items.count, Int((geometry.size.height + 8) / 60))
                    )
                    VStack(spacing: 8) {
                        ForEach(Array(data.items.prefix(count).enumerated()), id: \.offset) { _, book in
                            bookLink(book, kind: data.kind, large: true)
                                .frame(height: 52)
                        }
                    }
                }
            }
            if !data.subtitle.isEmpty && family != .systemSmall {
                Text(data.subtitle)
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .widgetURL(destination)
        .tint(accent)
        .privacySensitive(!entry.isPreview)
    }

    private func emptyMessage(_ data: MasiroWidgetSnapshot) -> String {
        if !data.emptyText.isEmpty { return data.emptyText }
        if entry.isPreview || !data.locked {
            return localizedText("打开真白萌更新小组件", "Open Masiro to update this widget")
        }
        return localizedText("打开真白萌查看", "Open Masiro to view this widget")
    }

    private func header(_ data: MasiroWidgetSnapshot) -> some View {
        HStack(spacing: 6) {
            Image(systemName: data.kind.symbol).foregroundStyle(accent)
            Text(data.title.isEmpty ? data.kind.displayName : data.title)
                .font(.caption.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .foregroundStyle(.primary)
    }

    private func bookLink(
        _ book: MasiroWidgetItem,
        kind: MasiroWidgetKind,
        large: Bool
    ) -> some View {
        Link(destination: kind.itemURL(book) ?? kind.headerURL) {
            item(book, large: large)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func item(_ book: MasiroWidgetItem, large: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 9) {
                MasiroWidgetCover(path: book.coverPath, preview: entry.isPreview)
                    .frame(width: large ? 36 : 44, height: large ? 52 : 64)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(large ? 1 : 2)
                    if let badge = book.badge, !badge.isEmpty, !large {
                        Text(badge)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(
                                colorScheme == .dark
                                    ? Color.orange
                                    : Color(red: 0.60, green: 0.35, blue: 0)
                            )
                            .lineLimit(1)
                    } else if let source = book.sourceName, !source.isEmpty, !large {
                        Text(source)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if large {
                        progress(book)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !large {
                progress(book)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func progress(_ book: MasiroWidgetItem) -> some View {
        if !book.progress.isEmpty {
            Text(book.progress)
                .font(.caption2).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.85)
        }
        if let percent = book.pageProgress, percent >= 0 {
            ProgressView(value: Double(min(percent, 100)), total: 100)
                .progressViewStyle(.linear)
                .tint(accent)
                .accessibilityHidden(true)
        }
    }

    private var background: Color {
        Color(uiColor: .secondarySystemBackground)
    }
}

private struct MasiroWidgetCover: View {
    let path: String
    var preview: Bool = false

    private var image: Image? {
        guard let store = try? MasiroWidgetStore(),
              !store.isLocked,
              let url = store.coverURL(path),
              let image = UIImage(contentsOfFile: url.path) else {
            return nil
        }
        return Image(uiImage: image)
    }

    var body: some View {
        if preview {
            ZStack {
                Color(red: 0.36, green: 0.49, blue: 0.84)
                Image(systemName: "book.closed.fill")
                    .font(.title2)
                    .foregroundStyle(Color(red: 0.96, green: 0.97, blue: 1.0))
            }
            .accessibilityHidden(true)
        } else if let image = image {
            image.resizable().scaledToFill()
        } else {
            ZStack {
                Color.secondary.opacity(0.12)
                Image(systemName: "book.closed").foregroundStyle(.secondary)
            }
        }
    }
}

private extension MasiroWidgetKind {
    var displayName: String {
        switch self {
        case .favorites:
            return localizedText("小说收藏", "Novel favorites")
        case .updates:
            return localizedText("最近更新", "Updates")
        case .reading:
            return localizedText("最近阅读", "Reading")
        case .forumFavorites:
            return localizedText("论坛收藏 · 论坛", "Forum favorites · Forums")
        case .postFavorites:
            return localizedText("论坛收藏 · 帖子", "Forum favorites · Posts")
        }
    }

    var widgetDescription: String {
        switch self {
        case .favorites:
            return localizedText(
                "查看当前账号的收藏，点击小说继续阅读。",
                "Open novels from your current account’s favorites."
            )
        case .updates:
            return localizedText(
                "每部小说的最新章节更新。",
                "Latest chapter updates for your novels."
            )
        case .reading:
            return localizedText(
                "从阅读记录继续上次的阅读。",
                "Continue from your reading history."
            )
        case .forumFavorites:
            return localizedText(
                "查看当前账号收藏的论坛。",
                "Open forums from your current account’s favorites."
            )
        case .postFavorites:
            return localizedText(
                "查看当前账号收藏的帖子。",
                "Open posts from your current account’s favorites."
            )
        }
    }

    var symbol: String {
        switch self {
        case .favorites:
            return "heart"
        case .updates:
            return "sparkles"
        case .reading:
            return "book"
        case .forumFavorites:
            return "bubble.left.and.bubble.right"
        case .postFavorites:
            return "doc.text"
        }
    }
}

private func localizedText(_ chinese: String, _ english: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("zh") == true ? chinese : english
}
