import ActivityKit
import Foundation

@available(iOS 16.1, *)
struct MasiroSyncAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var message: String
        var updatedAt: Date
    }

    var startedAt: Date
}
