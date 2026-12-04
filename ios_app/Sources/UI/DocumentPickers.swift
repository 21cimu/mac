import UIKit
import UniformTypeIdentifiers

/// 直接通过当前最顶层 UIViewController 弹出原生文档选择器 / 分享面板，
/// 彻底避免 SwiftUI `.sheet` 与 `UIDocumentPickerViewController` 自动关闭导致的状态不同步（二次点击无反应）问题。
@MainActor
public final class NativeDocumentPresenter: NSObject, UIDocumentPickerDelegate {
    public static let shared = NativeDocumentPresenter()

    private var onPickCallback: ((URL) -> Void)?
    private var onExportCallback: ((URL?) -> Void)?

    public func presentOpenPicker(onPick: @escaping (URL) -> Void) {
        guard let host = Self.topViewController() else { return }
        onPickCallback = onPick
        onExportCallback = nil

        let types: [UTType] = [.item, .data, .content, .archive, .zip, .gamesave]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = self
        host.present(picker, animated: true)
    }

    public func presentExportPicker(fileURL: URL, onComplete: @escaping (URL?) -> Void) {
        guard let host = Self.topViewController() else { return }
        onPickCallback = nil
        onExportCallback = onComplete

        let picker = UIDocumentPickerViewController(forExporting: [fileURL], asCopy: true)
        picker.shouldShowFileExtensions = true
        picker.delegate = self
        host.present(picker, animated: true)
    }

    public func presentShareSheet(fileURL: URL) {
        guard let host = Self.topViewController() else { return }
        let vc = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
        if let pop = vc.popoverPresentationController {
            pop.sourceView = host.view
            pop.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.midY, width: 1, height: 1)
        }
        host.present(vc, animated: true)
    }

    public nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        Task { @MainActor in
            if let pick = self.onPickCallback {
                self.onPickCallback = nil
                if let first = urls.first {
                    pick(first)
                }
            } else if let exp = self.onExportCallback {
                self.onExportCallback = nil
                exp(urls.first)
            }
        }
    }

    public nonisolated func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        Task { @MainActor in
            let exp = self.onExportCallback
            self.onPickCallback = nil
            self.onExportCallback = nil
            exp?(nil)
        }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
        let keyWindow = scenes
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
            ?? scenes.flatMap(\.windows).first
        var top = keyWindow?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}
