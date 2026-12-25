import Foundation
import UIKit

/// 从其他 App 的分享面板接收链接，保存到 App Group。
///
/// iOS 不允许 Share Extension 可靠地直接拉起宿主 App，因此这里只负责保存；
/// 用户回到真白萌后由 AppDelegate 读取并跳转。
final class ShareViewController: UIViewController {
  private static let appGroup = "group.com.qingnovel.masiro"
  private static let pendingKey = "masiro_pending_share_link"

  private let statusLabel = UILabel()

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground

    let titleLabel = UILabel()
    titleLabel.text = localized("真白萌", "Masiro")
    titleLabel.font = .preferredFont(forTextStyle: .headline)
    titleLabel.textAlignment = .center

    statusLabel.font = .preferredFont(forTextStyle: .body)
    statusLabel.textColor = .secondaryLabel
    statusLabel.numberOfLines = 0
    statusLabel.textAlignment = .center
    statusLabel.text = localized("正在读取链接…", "Reading link…")

    let doneButton = UIButton(type: .system)
    doneButton.setTitle(localized("完成", "Done"), for: .normal)
    doneButton.addTarget(self, action: #selector(finish), for: .touchUpInside)

    let stack = UIStackView(arrangedSubviews: [titleLabel, statusLabel, doneButton])
    stack.axis = .vertical
    stack.alignment = .fill
    stack.spacing = 16
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
      stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
    ])

    extractLink { [weak self] link in
      guard let self else { return }
      guard let link, !link.isEmpty else {
        DispatchQueue.main.async {
          self.statusLabel.text = self.localized(
            "没有找到可用的链接。",
            "No usable link was found."
          )
        }
        return
      }
      UserDefaults(suiteName: Self.appGroup)?.set(link, forKey: Self.pendingKey)
      DispatchQueue.main.async {
        self.statusLabel.text = self.localized(
          "链接已保存，请返回并打开真白萌。",
          "Link saved. Return and open Masiro."
        )
      }
    }
  }

  private func extractLink(completion: @escaping (String?) -> Void) {
    guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
      completion(nil)
      return
    }
    let group = DispatchGroup()
    var found: String?
    var finished = false

    func finish(_ link: String?) {
      guard !finished else { return }
      finished = true
      completion(link)
    }

    for item in items {
      for attachment in item.attachments ?? [] {
        group.enter()
        attachment.loadItem(forTypeIdentifier: attachment.hasItemConformingToTypeIdentifier("public.url")
          ? "public.url"
          : "public.plain-text", options: nil) { value, _ in
          defer { group.leave() }
          if let url = value as? URL {
            found = found ?? url.absoluteString
          } else if let string = value as? String {
            found = found ?? Self.firstLink(in: string)
          } else if let data = value as? Data,
                    let string = String(data: data, encoding: .utf8) {
            found = found ?? Self.firstLink(in: string)
          }
        }
      }
    }
    group.notify(queue: .main) {
      finish(found)
    }
  }

  private static func firstLink(in text: String) -> String? {
    let pattern = "(?:https?://|masiro://)[^\\s<>\"']+|(?:www\\.)?(?:masiro\\.me|masiro\\.moe|masi\\.ro|masiro\\.ro)(?:/[^\\s<>\"']*)?"
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
      return nil
    }
    let ns = text as NSString
    guard let match = regex.firstMatch(
      in: text,
      options: [],
      range: NSRange(location: 0, length: ns.length)
    ) else {
      return nil
    }
    var result = ns.substring(with: match.range)
    while let last = result.last, ",.;，。；）】".contains(last) {
      result.removeLast()
    }
    if !result.isEmpty,
       result.range(of: "^[a-zA-Z]+://", options: .regularExpression) == nil {
      result = "https://" + result
    }
    return result.isEmpty ? nil : result
  }

  @objc private func finish() {
    extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
  }

  private func localized(_ chinese: String, _ english: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("zh") == true ? chinese : english
  }
}
