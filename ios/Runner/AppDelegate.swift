import Flutter
import Foundation
import Photos
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var filesChannel: FlutterMethodChannel?
  private var syncChannel: FlutterMethodChannel?
  private var deepLinkChannel: FlutterMethodChannel?
  private var widgetChannel: FlutterMethodChannel?
  private var pendingDeepLink: String?
  private var deepLinkReady = false
  private var exportDelegate: DocumentExportDelegate?
  private var updateFileController: UIDocumentInteractionController?
  private lazy var backgroundTransfer = BackgroundOfflineTransfer()
  private let syncCard = MasiroSyncCardBridge()
  private let downloadCard = MasiroDownloadCardBridge()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    backgroundTransfer.downloadCard = downloadCard
    syncCard.onOpenTarget = { [weak self] target in
      self?.handleDeepLink("masiro://\(target)")
    }

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "com.qingnovel.masiro/files",
        binaryMessenger: controller.binaryMessenger
      )
      filesChannel = channel
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleFilesMethod(call, result: result)
      }

      let syncChannel = FlutterMethodChannel(
        name: "com.qingnovel.masiro/sync",
        binaryMessenger: controller.binaryMessenger
      )
      self.syncChannel = syncChannel
      syncChannel.setMethodCallHandler { [weak self] call, result in
        guard let self else {
          result(FlutterMethodNotImplemented)
          return
        }
        switch call.method {
        case "startSyncCard":
          self.syncCard.start(result: result)
        case "updateSyncCard":
          let direction = (call.arguments as? [String: Any])?["direction"] as? String ?? ""
          self.syncCard.update(direction: direction, result: result)
        case "stopSyncCard":
          self.syncCard.stop(result: result)
        default:
          result(FlutterMethodNotImplemented)
        }
      }

      let deepLinkChannel = FlutterMethodChannel(
        name: "com.qingnovel.masiro/deeplink",
        binaryMessenger: controller.binaryMessenger
      )
      self.deepLinkChannel = deepLinkChannel
      deepLinkChannel.setMethodCallHandler { [weak self] call, result in
        if call.method == "getInitialLink" {
          self?.deepLinkReady = true
          let link = self?.pendingDeepLink
          self?.pendingDeepLink = nil
          result(link)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }

      if #available(iOS 14.0, *) {
        widgetChannel = MasiroWidgetBridge.register(
          messenger: controller.binaryMessenger
        )
      }
    }

    let launched = super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
    // 旧 iOS 的本地通知回退需要前台展示；放在 super 之后避免被 FlutterAppDelegate 覆盖。
    UNUserNotificationCenter.current().delegate = syncCard
    return launched
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    handleDeepLink(url.absoluteString)
    _ = super.application(app, open: url, options: options)
    return true
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    consumePendingShare()
  }

  override func application(
    _ application: UIApplication,
    performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) {
    let link: String?
    switch shortcutItem.type {
    case "masiro.history":
      link = "masiro://history"
    case "masiro.favorites":
      link = "masiro://favorites"
    case "masiro.signin":
      link = "masiro://signin"
    case "masiro.tts.resume":
      link = "masiro://tts/control?command=resume"
    default:
      link = nil
    }
    if let link {
      handleDeepLink(link)
      completionHandler(true)
    } else {
      completionHandler(false)
    }
  }

  private func consumePendingShare() {
    guard let defaults = UserDefaults(suiteName: "group.com.qingnovel.masiro"),
          let link = defaults.string(forKey: "masiro_pending_share_link"),
          !link.isEmpty else {
      return
    }
    defaults.removeObject(forKey: "masiro_pending_share_link")
    handleDeepLink(link)
  }

  private func handleDeepLink(_ link: String) {
    guard !link.isEmpty else { return }
    if deepLinkReady, let channel = deepLinkChannel {
      channel.invokeMethod("onDeepLink", arguments: link)
    } else {
      pendingDeepLink = link
    }
  }

  override func application(
    _ application: UIApplication,
    handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    if identifier == BackgroundOfflineTransfer.sessionIdentifier {
      backgroundTransfer.handleEvents(
        identifier: identifier,
        completionHandler: completionHandler
      )
      return
    }
    super.application(
      application,
      handleEventsForBackgroundURLSession: identifier,
      completionHandler: completionHandler
    )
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

    case "startBackgroundDownload":
      let text = args["text"] as? String ?? ""
      let progress = args["progress"] as? Int ?? 0
      downloadCard.start(text: text, progressPercent: progress)
      result(true)

    case "updateBackgroundDownload":
      let text = args["text"] as? String ?? ""
      let progress = args["progress"] as? Int ?? 0
      downloadCard.update(text: text, progressPercent: progress)
      result(true)

    case "stopBackgroundDownload":
      downloadCard.stop()
      result(true)

    case "startIosBackgroundDownload":
      guard let root = args["root"] as? String,
            let chapters = args["chapters"] as? [[String: Any]] else {
        result(FlutterError(code: "BAD_ARGS", message: "缺少离线目录或章节列表", details: nil))
        return
      }
      let cookie = args["cookie"] as? String ?? ""
      let cardText = args["cardText"] as? String ?? ""
      let cardCompleted = args["cardCompleted"] as? Int ?? 0
      let cardTotal = args["cardTotal"] as? Int ?? 0
      backgroundTransfer.start(
        root: root,
        cookie: cookie,
        chapters: chapters,
        cardText: cardText,
        cardCompleted: cardCompleted,
        cardTotal: cardTotal
      )
      result(true)

    case "stopIosBackgroundDownload":
      backgroundTransfer.stop {
        DispatchQueue.main.async { result(true) }
      }

    case "openFile":
      guard let path = args["path"] as? String else {
        result(FlutterError(code: "BAD_ARGS", message: "缺少文件路径", details: nil))
        return
      }
      let controller = UIDocumentInteractionController(
        url: URL(fileURLWithPath: path)
      )
      updateFileController = controller
      guard let view = window?.rootViewController?.view else {
        result(false)
        return
      }
      let opened = controller.presentOptionsMenu(
        from: view.bounds,
        in: view,
        animated: true
      )
      result(opened)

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


/// iOS 后台下载：把待下载章节的原始 HTML 和图片交给 background URLSession。
///
/// 这里不做 HTML -> 离线 JSON 的解析（那套逻辑在 Dart 里），只负责在 App 被挂起
/// 或杀掉后继续下载网络内容，并把文件落到 offline/<novelId>/bg/ 与 images/。
/// 用户回到 App 后由 Dart 解析、整理成离线章节。
final class BackgroundOfflineTransfer: NSObject, URLSessionDownloadDelegate {
  static let sessionIdentifier = "com.qingnovel.masiro.offline.transfer"
  private static let userAgent =
    "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) " +
    "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
  private static let baseUrl = "https://masiro.me"

  private struct TaskDescription: Codable {
    let kind: String
    let novelId: Int
    let chapterId: Int
    let includeImages: Bool
    let url: String
    let root: String
    let cookie: String?
    let referer: String?
    let filename: String?
  }

  private var session: URLSession?
  private var eventsCompletionHandler: (() -> Void)?
  private var stopping = false
  var downloadCard: MasiroDownloadCardBridge?
  private var cardText = "正在下载小说"
  private var cardCompleted = 0
  private var cardTotal = 0

  override init() {
    super.init()
    configureSession()
  }

  private func configureSession() {
    guard session == nil else {
      return
    }
    let config = URLSessionConfiguration.background(withIdentifier: Self.sessionIdentifier)
    config.sessionSendsLaunchEvents = true
    config.isDiscretionary = false
    config.waitsForConnectivity = true
    config.httpShouldSetCookies = false
    config.httpMaximumConnectionsPerHost = 4
    let queue = OperationQueue()
    queue.name = "MasiroOfflineBackground"
    queue.maxConcurrentOperationCount = 1
    session = URLSession(configuration: config, delegate: self, delegateQueue: queue)
  }

  func handleEvents(
    identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    guard identifier == Self.sessionIdentifier else {
      completionHandler()
      return
    }
    configureSession()
    eventsCompletionHandler = completionHandler
  }

  func start(
    root: String,
    cookie: String,
    chapters: [[String: Any]],
    cardText: String,
    cardCompleted: Int,
    cardTotal: Int
  ) {
    configureSession()
    stopping = false
    self.cardText = cardText.isEmpty ? "正在下载小说" : cardText
    self.cardCompleted = max(0, cardCompleted)
    self.cardTotal = max(0, cardTotal)
    publishCardProgress()
    guard let session else {
      return
    }
    let baseDate = Date()
    var index = 0
    for item in chapters {
      guard let novelId = intValue(item["novelId"]),
            let chapterId = intValue(item["chapterId"]),
            let urlString = item["url"] as? String,
            let url = URL(string: urlString) else {
        continue
      }
      let includeImages = boolValue(item["includeImages"])
      let referer = item["referer"] as? String ?? ""
      let desc = TaskDescription(
        kind: "chapter",
        novelId: novelId,
        chapterId: chapterId,
        includeImages: includeImages,
        url: urlString,
        root: root,
        cookie: cookie.isEmpty ? nil : cookie,
        referer: referer,
        filename: nil
      )
      guard let taskDescription = encode(desc) else {
        continue
      }
      var request = URLRequest(url: url)
      request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
      if !cookie.isEmpty {
        request.setValue(cookie, forHTTPHeaderField: "Cookie")
      }
      if !referer.isEmpty {
        request.setValue(referer, forHTTPHeaderField: "Referer")
      }
      let task = session.downloadTask(with: request)
      task.taskDescription = taskDescription
      if #available(iOS 13.0, *) {
        task.earliestBeginDate = baseDate.addingTimeInterval(Double(index) * 4.0)
      }
      task.resume()
      index += 1
    }
  }

  func stop(completion: @escaping () -> Void) {
    configureSession()
    stopping = true
    downloadCard?.stop()
    guard let session else {
      DispatchQueue.main.async { completion() }
      return
    }
    session.getAllTasks { tasks in
      for task in tasks {
        task.cancel()
      }
      DispatchQueue.main.async { completion() }
    }
  }

  func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    guard !stopping,
          let description = decode(downloadTask.taskDescription) else {
      return
    }
    switch description.kind {
    case "chapter":
      handleChapter(description, location: location, session: session)
    case "image":
      handleImage(description, location: location)
    default:
      break
    }
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    didCompleteWithError error: Error?
  ) {
    if let error {
      NSLog("MasiroOfflineBackground task failed: \(error.localizedDescription)")
    }
  }

  func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    guard let completion = eventsCompletionHandler else {
      return
    }
    eventsCompletionHandler = nil
    DispatchQueue.main.async {
      completion()
    }
  }

  private func publishCardProgress() {
    guard cardTotal > 0 else {
      return
    }
    let percent = Int(
      (Double(max(0, min(cardTotal, cardCompleted))) / Double(cardTotal) * 100).rounded()
    )
    downloadCard?.update(text: cardText, progressPercent: percent)
  }

  private func handleChapter(
    _ description: TaskDescription,
    location: URL,
    session: URLSession
  ) {
    let fileManager = FileManager.default
    let novelDir = novelDirectory(description)
    let bgDir = novelDir.appendingPathComponent("bg", isDirectory: true)
    do {
      try fileManager.createDirectory(at: bgDir, withIntermediateDirectories: true)
    } catch {
      return
    }
    let rawURL = bgDir.appendingPathComponent("\(description.chapterId).html")
    do {
      if fileManager.fileExists(atPath: rawURL.path) {
        try fileManager.removeItem(at: rawURL)
      }
      try fileManager.moveItem(at: location, to: rawURL)
    } catch {
      return
    }
    if cardTotal > 0 {
      cardCompleted = min(cardTotal, cardCompleted + 1)
      publishCardProgress()
    }
    guard description.includeImages else {
      return
    }
    guard let html = try? String(contentsOf: rawURL, encoding: .utf8) else {
      return
    }
    let imageUrls = extractImageUrls(from: html)
    var seen = Set<String>()
    var entries: [(String, String)] = []
    for imageUrl in imageUrls where seen.insert(imageUrl).inserted {
      let filename = "bg_\(description.chapterId)_\(entries.count)\(imageExtension(imageUrl))"
      entries.append((imageUrl, filename))
    }
    var mapping: [String: String] = [:]
    for (imageUrl, filename) in entries {
      mapping[imageUrl] = filename
    }
    let mappingURL = bgDir.appendingPathComponent("\(description.chapterId).images.json")
    if let data = try? JSONSerialization.data(
      withJSONObject: mapping,
      options: [.prettyPrinted, .sortedKeys]
    ) {
      try? data.write(to: mappingURL, options: .atomic)
    }
    for (imageUrl, filename) in entries {
      scheduleImage(
        urlString: imageUrl,
        filename: filename,
        description: description,
        session: session
      )
    }
  }

  private func scheduleImage(
    urlString: String,
    filename: String,
    description: TaskDescription,
    session: URLSession
  ) {
    guard !stopping, let url = URL(string: urlString) else {
      return
    }
    let imageDescription = TaskDescription(
      kind: "image",
      novelId: description.novelId,
      chapterId: description.chapterId,
      includeImages: false,
      url: urlString,
      root: description.root,
      cookie: description.cookie,
      referer: description.referer,
      filename: filename
    )
    guard let taskDescription = encode(imageDescription) else {
      return
    }
    var request = URLRequest(url: url)
    request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
    if let cookie = description.cookie, !cookie.isEmpty {
      request.setValue(cookie, forHTTPHeaderField: "Cookie")
    }
    if let referer = description.referer, !referer.isEmpty {
      request.setValue(referer, forHTTPHeaderField: "Referer")
    }
    let task = session.downloadTask(with: request)
    task.taskDescription = taskDescription
    task.resume()
  }

  private func handleImage(_ description: TaskDescription, location: URL) {
    guard let filename = description.filename, !filename.isEmpty else {
      return
    }
    let fileManager = FileManager.default
    let imagesDir = novelDirectory(description).appendingPathComponent("images", isDirectory: true)
    do {
      try fileManager.createDirectory(at: imagesDir, withIntermediateDirectories: true)
      let destination = imagesDir.appendingPathComponent(filename)
      if fileManager.fileExists(atPath: destination.path) {
        try fileManager.removeItem(at: destination)
      }
      try fileManager.moveItem(at: location, to: destination)
    } catch {
      return
    }
  }

  private func novelDirectory(_ description: TaskDescription) -> URL {
    URL(fileURLWithPath: description.root, isDirectory: true)
      .appendingPathComponent(String(description.novelId), isDirectory: true)
  }

  private func extractImageUrls(from html: String) -> [String] {
    let pattern = "<img\\b[^>]*?\\bsrc\\s*=\\s*[\"']([^\"']+)[\"'][^>]*>"
    guard let regex = try? NSRegularExpression(
      pattern: pattern,
      options: [.caseInsensitive]
    ) else {
      return []
    }
    let nsHtml = html as NSString
    let range = NSRange(location: 0, length: nsHtml.length)
    var urls: [String] = []
    for match in regex.matches(in: html, options: [], range: range) {
      guard match.numberOfRanges > 1 else {
        continue
      }
      var src = nsHtml.substring(with: match.range(at: 1))
      src = src.replacingOccurrences(of: "&amp;", with: "&")
      let resolved = resolveImageUrl(src)
      if !resolved.isEmpty {
        urls.append(resolved)
      }
    }
    return urls
  }

  private func resolveImageUrl(_ src: String) -> String {
    if src.hasPrefix("http://") || src.hasPrefix("https://") {
      return src
    }
    if src.hasPrefix("//") {
      return "https:" + src
    }
    if src.hasPrefix("/") {
      return Self.baseUrl + src
    }
    if src.isEmpty {
      return src
    }
    return Self.baseUrl + "/" + src
  }

  private func imageExtension(_ urlString: String) -> String {
    let ext = URL(string: urlString)?.pathExtension.lowercased() ?? ""
    switch ext {
    case "jpeg":
      return ".jpeg"
    case "jpg", "png", "gif", "webp", "bmp":
      return "." + ext
    default:
      return ".jpg"
    }
  }

  private func encode(_ description: TaskDescription) -> String? {
    guard let data = try? JSONEncoder().encode(description) else {
      return nil
    }
    return String(data: data, encoding: .utf8)
  }

  private func decode(_ value: String?) -> TaskDescription? {
    guard let value,
          let data = value.data(using: .utf8) else {
      return nil
    }
    return try? JSONDecoder().decode(TaskDescription.self, from: data)
  }

  private func intValue(_ value: Any?) -> Int? {
    if let number = value as? NSNumber {
      return number.intValue
    }
    return value as? Int
  }

  private func boolValue(_ value: Any?) -> Bool {
    if let value = value as? Bool {
      return value
    }
    if let number = value as? NSNumber {
      return number.boolValue
    }
    return false
  }
}
