import ActivityKit
import SwiftUI
import WidgetKit

struct MasiroSyncLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MasiroSyncAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                    Text("WebDAV 同步")
                        .font(.headline)
                }
                Text(context.state.message)
                    .font(.subheadline)
                ProgressView()
                    .progressViewStyle(.linear)
            }
            .padding()
            .activityBackgroundTint(Color.black.opacity(0.35))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("WebDAV", systemImage: "arrow.triangle.2.circlepath")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ProgressView()
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.message)
                }
            } compactLeading: {
                Image(systemName: "arrow.triangle.2.circlepath")
            } compactTrailing: {
                ProgressView()
                    .controlSize(.mini)
            } minimal: {
                Image(systemName: "arrow.triangle.2.circlepath")
            }
        }
    }
}

@main
struct MasiroSyncWidgetBundle: WidgetBundle {
    var body: some Widget {
        MasiroSyncLiveActivity()
    }
}
