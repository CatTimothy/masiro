import ActivityKit
import SwiftUI
import WidgetKit

struct MasiroSyncLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MasiroSyncAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(
                        systemName: context.attributes.kind == "download"
                            ? "arrow.down.circle"
                            : "arrow.triangle.2.circlepath"
                    )
                    Text(
                        context.attributes.kind == "download"
                            ? "下载小说"
                            : "WebDAV 同步"
                    )
                    .font(.headline)
                }
                Text(context.state.message)
                    .font(.subheadline)
                if context.attributes.kind == "download" {
                    ProgressView(value: context.state.progress ?? 0)
                        .progressViewStyle(.linear)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                }
            }
            .padding()
            .activityBackgroundTint(Color.black.opacity(0.35))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(
                URL(
                    string: context.attributes.kind == "download"
                        ? "masiro://downloads"
                        : "masiro://sync-tasks"
                )
            )
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(
                        context.attributes.kind == "download" ? "下载" : "WebDAV",
                        systemImage: context.attributes.kind == "download"
                            ? "arrow.down.circle"
                            : "arrow.triangle.2.circlepath"
                    )
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.attributes.kind == "download" {
                        ProgressView(value: context.state.progress ?? 0)
                    } else {
                        ProgressView()
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.message)
                }
            } compactLeading: {
                Image(
                    systemName: context.attributes.kind == "download"
                        ? "arrow.down.circle"
                        : "arrow.triangle.2.circlepath"
                )
            } compactTrailing: {
                if context.attributes.kind == "download" {
                    ProgressView(value: context.state.progress ?? 0)
                        .controlSize(.mini)
                } else {
                    ProgressView()
                        .controlSize(.mini)
                }
            } minimal: {
                Image(
                    systemName: context.attributes.kind == "download"
                        ? "arrow.down.circle"
                        : "arrow.triangle.2.circlepath"
                )
            }
            .widgetURL(
                URL(
                    string: context.attributes.kind == "download"
                        ? "masiro://downloads"
                        : "masiro://sync-tasks"
                )
            )
        }
    }
}

@main
struct MasiroSyncWidgetBundle: WidgetBundle {
    var body: some Widget {
        MasiroSyncLiveActivity()
        MasiroReadingWidget(kind: .favorites)
        MasiroReadingWidget(kind: .updates)
        MasiroReadingWidget(kind: .reading)
        MasiroReadingWidget(kind: .forumFavorites)
        MasiroReadingWidget(kind: .postFavorites)
    }
}
