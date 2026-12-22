import Flutter
import Foundation
import WidgetKit

@available(iOS 14.0, *)
enum MasiroWidgetBridge {
    private static let queue = DispatchQueue(label: "com.qingnovel.masiro.widgets")

    @discardableResult
    static func register(messenger: FlutterBinaryMessenger) -> FlutterMethodChannel {
        let channel = FlutterMethodChannel(
            name: "com.qingnovel.masiro/widgets",
            binaryMessenger: messenger
        )
        channel.setMethodCallHandler { call, result in
            switch call.method {
            case "hasWidgets":
                guard let name = call.arguments as? String,
                      let kind = MasiroWidgetKind(rawValue: name) else {
                    result(FlutterError(
                        code: "INVALID_WIDGET_KIND",
                        message: "Unknown widget kind.",
                        details: nil
                    ))
                    return
                }
                WidgetCenter.shared.getCurrentConfigurations { configurations in
                    DispatchQueue.main.async {
                        switch configurations {
                        case .success(let widgets):
                            result(widgets.contains { $0.kind == kind.rawValue })
                        case .failure:
                            result(FlutterError(
                                code: "WIDGET_UNAVAILABLE",
                                message: "Unable to read widgets.",
                                details: nil
                            ))
                        }
                    }
                }
            case "update":
                guard let json = call.arguments as? String else {
                    result(FlutterError(
                        code: "INVALID_SNAPSHOT",
                        message: "Expected widget JSON.",
                        details: nil
                    ))
                    return
                }
                queue.async {
                    var kind: MasiroWidgetKind?
                    var reloadAll = false
                    var failure: FlutterError?
                    do {
                        let snapshot = try MasiroWidgetSnapshot.decode(json)
                        let store = try MasiroWidgetStore()
                        kind = snapshot.kind
                        reloadAll = snapshot.locked || store.isLocked
                        try store.update(
                            snapshot,
                            sourceDirectory: snapshot.locked
                                ? store.container
                                : applicationSupportDirectory()
                        )
                    } catch MasiroWidgetError.containerUnavailable {
                        failure = FlutterError(
                            code: "WIDGET_APP_GROUP_UNAVAILABLE",
                            message: "The widget App Group is unavailable.",
                            details: nil
                        )
                    } catch {
                        failure = FlutterError(
                            code: "WIDGET_UPDATE_FAILED",
                            message: "Unable to save widget data.",
                            details: nil
                        )
                    }
                    DispatchQueue.main.async {
                        // Reload even if clearing files failed after privacy was persisted.
                        if reloadAll {
                            WidgetCenter.shared.reloadAllTimelines()
                        } else if let kind = kind {
                            WidgetCenter.shared.reloadTimelines(ofKind: kind.rawValue)
                        }
                        result(failure)
                    }
                }
            default:
                result(FlutterMethodNotImplemented)
            }
        }
        return channel
    }

    private static func applicationSupportDirectory() throws -> URL {
        try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        )
    }
}
