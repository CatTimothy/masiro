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

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func start(result: @escaping FlutterResult) {
        active = true
        beginBackgroundTask()
        removeLocalNotification()
        guard UIApplication.shared.applicationState == .active else {
            result(true)
            return
        }
        if #available(iOS 16.1, *), ActivityAuthorizationInfo().areActivitiesEnabled {
            let attributes = MasiroSyncAttributes(startedAt: Date())
            let state = MasiroSyncAttributes.ContentState(
                message: "WebDAV 同步中",
                updatedAt: Date()
            )
            do {
                if Activity<MasiroSyncAttributes>.activities.isEmpty {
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
        scheduleLocalNotification()
        result(true)
    }

    func stop(result: @escaping FlutterResult) {
        active = false
        removeLocalNotification()
        if #available(iOS 16.1, *) {
            Task { @MainActor in
                for activity in Activity<MasiroSyncAttributes>.activities {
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

    private func scheduleLocalNotification() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted, self.active else {
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "WebDAV 同步"
            content.body = "WebDAV 同步中"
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
