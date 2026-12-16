import Flutter
import Photos
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var filesChannel: FlutterMethodChannel?
  private var exportDelegate: DocumentExportDelegate?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "com.qingnovel.masiro/files",
        binaryMessenger: controller.binaryMessenger
      )
      filesChannel = channel
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleFilesMethod(call, result: result)
      }
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func handleFilesMethod(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]

    switch call.method {
    case "excludeFromBackup":
      guard let path = args["path"] as? String else {
        result(FlutterError(code: "BAD_ARGS", message: "缺少备份排除路径", details: nil))
        return
      }
      let root = URL(fileURLWithPath: path, isDirectory: true)
      DispatchQueue.global(qos: .utility).async { [weak self] in
        guard let self else {
          DispatchQueue.main.async {
            result(FlutterError(code: "INTERNAL", message: "AppDelegate 已释放", details: nil))
          }
          return
        }
        do {
          try self.excludeFromBackup(root)
          DispatchQueue.main.async { result(true) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "EXCLUDE_FAILED", message: error.localizedDescription, details: nil))
          }
        }
      }

    case "saveWithPicker":
      guard let name = args["name"] as? String,
            let data = bytes(from: args) else {
        result(FlutterError(code: "BAD_ARGS", message: "缺少文件名或文件内容", details: nil))
        return
      }
      saveWithDocumentPicker(name: name, data: data, result: result)

    case "saveImageToGallery":
      guard let data = bytes(from: args),
            let image = UIImage(data: data) else {
        result(FlutterError(code: "BAD_IMAGE", message: "图片数据无法解析", details: nil))
        return
      }
      saveImageToGallery(image, result: result)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func bytes(from args: [String: Any]) -> Data? {
    if let typed = args["bytes"] as? FlutterStandardTypedData {
      return typed.data
    }
    return args["bytes"] as? Data
  }

  /// 把离线目录及其当前内容标记为不进入 iCloud 备份。
  private func excludeFromBackup(_ root: URL) throws {
    var directory = root
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try directory.setResourceValues(values)

    guard let enumerator = FileManager.default.enumerator(
      at: root,
      includingPropertiesForKeys: nil
    ) else {
      return
    }
    for case let fileURL as URL in enumerator {
      var fileValues = URLResourceValues()
      fileValues.isExcludedFromBackup = true
      var mutableURL = fileURL
      try? mutableURL.setResourceValues(fileValues)
    }
  }

  private func saveWithDocumentPicker(
    name: String,
    data: Data,
    result: @escaping FlutterResult
  ) {
    guard let host = topViewController else {
      result(FlutterError(code: "NO_VIEW", message: "当前没有可展示页面的控制器", details: nil))
      return
    }

    let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(name)
    do {
      try data.write(to: tempURL, options: .atomic)
    } catch {
      result(FlutterError(code: "WRITE_FAILED", message: error.localizedDescription, details: nil))
      return
    }

    let picker: UIDocumentPickerViewController
    if #available(iOS 14.0, *) {
      picker = UIDocumentPickerViewController(forExporting: [tempURL], asCopy: true)
    } else {
      picker = UIDocumentPickerViewController(urls: [tempURL], in: .exportToService)
    }

    let delegate = DocumentExportDelegate { [weak self] savedPath in
      DispatchQueue.main.async {
        try? FileManager.default.removeItem(at: tempURL)
        result(savedPath)
        self?.exportDelegate = nil
      }
    }
    exportDelegate = delegate
    picker.delegate = delegate
    host.present(picker, animated: true)
  }

  private func saveImageToGallery(_ image: UIImage, result: @escaping FlutterResult) {
    let performSave = {
      PHPhotoLibrary.shared().performChanges({
        PHAssetChangeRequest.creationRequestForAsset(from: image)
      }) { success, error in
        DispatchQueue.main.async {
          if success {
            result(true)
          } else {
            result(
              FlutterError(
                code: "SAVE_FAILED",
                message: error?.localizedDescription ?? "保存到相册失败",
                details: nil
              )
            )
          }
        }
      }
    }

    let handleStatus: (PHAuthorizationStatus) -> Void = { status in
      var allowed = status == .authorized
      if #available(iOS 14.0, *), status == .limited {
        allowed = true
      }
      if allowed {
        performSave()
      } else {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "PHOTO_PERMISSION",
              message: "没有相册写入权限",
              details: nil
            )
          )
        }
      }
    }

    if #available(iOS 14.0, *) {
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
        handleStatus(status)
      }
    } else {
      PHPhotoLibrary.requestAuthorization { status in
        handleStatus(status)
      }
    }
  }

  private var topViewController: UIViewController? {
    var top = window?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
}

private final class DocumentExportDelegate: NSObject, UIDocumentPickerDelegate {
  private let completion: (String?) -> Void

  init(completion: @escaping (String?) -> Void) {
    self.completion = completion
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController,
    didPickDocumentsAt urls: [URL]
  ) {
    completion(urls.first?.path)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    completion(nil)
  }
}
