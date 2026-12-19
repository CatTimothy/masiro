import ActivityKit
import Foundation

@available(iOS 16.1, *)
struct MasiroSyncAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var message: String
        var updatedAt: Date
        /// 下载卡片使用 0...1 的章节进度；WebDAV 同步卡片保持 nil（不确定进度）。
        var progress: Double? = nil
    }

    var startedAt: Date
    /// `sync` 或 `download`。旧版本没有该字段时按同步卡片处理。
    var kind: String? = nil
}
