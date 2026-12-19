import ActivityKit
import Flutter
import UIKit
import UserNotifications

/// iOS 侧的 WebDAV 同步卡片桥接。
///
/// iOS 16.1 及以上使用 Live Activity；旧系统退化为普通本地通知。
/// 只有 App 在前台时才创建 Live Activity，后台自动同步只更新任务状态。
final class MasiroSyncCardBridge: NSObject, UNUserNotificationCenterDelegate {
    private let notificationIdentifier = "masiro_webdav_sync"
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var active = false
    private var currentMessage = "WebDAV 同步中"

    /// 通知点击后交给 AppDelegate 再转发给 Flutter 路由。
    var onOpenTarget: ((String) -> Void)?

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func start(result: @escaping FlutterResult) {
        active = true
        currentMessage = "WebDAV 同步中"
        beginBackgroundTask()
        removeLocalNotification()
        guard UIApplication.shared.applicationState == .active else {
            result(true)
            return
        }
        if #available(iOS 16.1, *), ActivityAuthorizationInfo().areActivitiesEnabled {
            let attributes = MasiroSyncAttributes(startedAt: Date(), kind: "sync")
            let state = MasiroSyncAttributes.ContentState(
                message: "WebDAV 同步中",
                updatedAt: Date()
            )
            do {
                let syncActivities = Activity<MasiroSyncAttributes>.activities.filter {
                    $0.attributes.kind != "download"
                }
                if syncActivities.isEmpty {
                    _ = try Activity<MasiroSyncAttributes>.request(
                        attributes: attributes,
                        contentState: state,
                        pushType: nil
                    )
                }
                result(true)
                return
            } catch {
                // 用户关闭了实时活动或系统不允许，退化为本地通知卡片。
            }
        }
        scheduleLocalNotification(message: currentMessage)
        result(true)
    }

    /// 根据同步方向更新卡片文案，不重建 Live Activity/长时保活。
    func update(direction: String, result: @escaping FlutterResult) {
        guard active else {
            result(true)
            return
        }
        let message: String
        switch direction {
        case "upload":
            message = "WebDAV 同步中：上传"
        case "download":
            message = "WebDAV 同步中：下载"
        default:
            message = "WebDAV 同步中"
        }
        currentMessage = message
        if #available(iOS 16.1, *),
           ActivityAuthorizationInfo().areActivitiesEnabled,
           !Activity<MasiroSyncAttributes>.activities.isEmpty {
            let state = MasiroSyncAttributes.ContentState(
                message: message,
                updatedAt: Date()
            )
            Task { @MainActor in
                for activity in Activity<MasiroSyncAttributes>.activities
                    where activity.attributes.kind != "download" {
                    if #available(iOS 16.2, *) {
                        await activity.update(
                            ActivityContent(state: state, staleDate: nil)
                        )
                    } else {
                        await activity.update(using: state)
                    }
                }
                result(true)
            }
            return
        }
        removeLocalNotification()
        scheduleLocalNotification(message: message)
        result(true)
    }

    func stop(result: @escaping FlutterResult) {
        active = false
        removeLocalNotification()
        if #available(iOS 16.1, *) {
            Task { @MainActor in
                for activity in Activity<MasiroSyncAttributes>.activities
                    where activity.attributes.kind != "download" {
                    if #available(iOS 16.2, *) {
                        await activity.end(nil, dismissalPolicy: .immediate)
                    } else {
                        await activity.end(using: nil, dismissalPolicy: .immediate)
                    }
                }
                self.endBackgroundTask()
                result(true)
            }
            return
        }
        endBackgroundTask()
        result(true)
    }

    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else {
            return
        }
        backgroundTask = UIApplication.shared.beginBackgroundTask(
            withName: "MasiroWebDavSync"
        ) { [weak self] in
            self?.endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else {
            return
        }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    private func scheduleLocalNotification(message: String) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted, self.active else {
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "WebDAV 同步"
            content.body = message
            content.userInfo = ["masiroTarget": "sync-tasks"]
            let request = UNNotificationRequest(
                identifier: self.notificationIdentifier,
                content: content,
                trigger: nil
            )
            center.add(request)
        }
    }

    private func removeLocalNotification() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [notificationIdentifier])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let target = response.notification.request.content.userInfo["masiroTarget"] as? String {
            onOpenTarget?(target)
        }
        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if #available(iOS 14.0, *) {
            completionHandler([.banner, .list])
        } else {
            completionHandler([.alert])
        }
    }
}


/// iOS 侧的离线下载进度卡片。
///
/// 与 WebDAV 同步卡片共用同一个 ActivityAttributes 类型，用 `kind` 区分；
/// 这样不需要在 Widget 扩展里增加第二个 ActivityConfiguration。后台由
/// BackgroundOfflineTransfer 在章节完成时推进进度，前台由 Dart 校准。
final class MasiroDownloadCardBridge {
    private let notificationIdentifier = "masiro_offline_download"
    private var active = false

    func start(text: String, progressPercent: Int) {
        active = true
        publish(text: text, progressPercent: progressPercent)
    }

    func update(text: String, progressPercent: Int) {
        active = true
        publish(text: text, progressPercent: progressPercent)
    }

    func stop() {
        active = false
        removeLocalNotification()
        if #available(iOS 16.1, *) {
            Task { @MainActor in
                for activity in Activity<MasiroSyncAttributes>.activities
                    where activity.attributes.kind == "download" {
                    if #available(iOS 16.2, *) {
                        await activity.end(nil, dismissalPolicy: .immediate)
                    } else {
                        await activity.end(using: nil, dismissalPolicy: .immediate)
                    }
                }
            }
        }
    }

    private func publish(text: String, progressPercent: Int) {
        let percent = max(0, min(100, progressPercent))
        let base = text.isEmpty ? "正在下载小说" : text
        let message = "\(base) \(percent)%"
        if #available(iOS 16.1, *), ActivityAuthorizationInfo().areActivitiesEnabled {
            let state = MasiroSyncAttributes.ContentState(
                message: message,
                updatedAt: Date(),
                progress: Double(percent) / 100.0
            )
            let activities = Activity<MasiroSyncAttributes>.activities.filter {
                $0.attributes.kind == "download"
            }
            if activities.isEmpty {
                if active && UIApplication.shared.applicationState == .active {
                    removeLocalNotification()
                    do {
                        _ = try Activity<MasiroSyncAttributes>.request(
                            attributes: MasiroSyncAttributes(
                                startedAt: Date(),
                                kind: "download"
                            ),
                            contentState: state,
                            pushType: nil
                        )
                        return
                    } catch {
                        // 用户关闭实时活动或系统拒绝时退化为本地通知。
                    }
                }
                scheduleLocalNotification(message: message)
                return
            }
            Task { @MainActor in
                for activity in activities {
                    if #available(iOS 16.2, *) {
                        await activity.update(
                            ActivityContent(state: state, staleDate: nil)
                        )
                    } else {
                        await activity.update(using: state)
                    }
                }
            }
            return
        }
        scheduleLocalNotification(message: message)
    }

    private func scheduleLocalNotification(message: String) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted, self.active else {
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "离线下载"
            content.body = message
            content.userInfo = ["masiroTarget": "downloads"]
            let request = UNNotificationRequest(
                identifier: self.notificationIdentifier,
                content: content,
                trigger: nil
            )
            center.add(request)
        }
    }

    private func removeLocalNotification() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [notificationIdentifier])
    }
}
