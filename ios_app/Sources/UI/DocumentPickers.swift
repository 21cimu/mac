import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 原生 UIDocumentPickerViewController（打开模式）：
/// - 使用 `[.item]`（public.item），确保所有自定义后缀（包括 .gamesave）都可正常高亮点击，绝不会灰掉无反应；
/// - 使用 `asCopy: true`，系统会自动处理 iCloud 下载并复制到本 App 可直接读取的临时沙盒路径。
public struct DocumentOpenPicker: UIViewControllerRepresentable {
    public let onPick: (URL) -> Void
    public let onCancel: () -> Void

    public init(onPick: @escaping (URL) -> Void, onCancel: @escaping () -> Void = {}) {
        self.onPick = onPick
        self.onCancel = onCancel
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onCancel: onCancel)
    }

    public func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let types: [UTType] = [.item, .data, .content, .archive, .zip, .gamesave]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    public func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    public final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        let onCancel: () -> Void

        init(onPick: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let first = urls.first {
                onPick(first)
            } else {
                onCancel()
            }
        }

        public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }
}

/// 原生 UIDocumentPickerViewController（导出模式）：
/// 直接保留完整的 `.gamesave` 后缀保存到「文件」App 任意目录。
public struct DocumentExportPicker: UIViewControllerRepresentable {
    public let fileURL: URL
    public let onComplete: (URL?) -> Void

    public init(fileURL: URL, onComplete: @escaping (URL?) -> Void) {
        self.fileURL = fileURL
        self.onComplete = onComplete
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(onComplete: onComplete)
    }

    public func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [fileURL], asCopy: true)
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    public func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    public final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onComplete: (URL?) -> Void

        init(onComplete: @escaping (URL?) -> Void) {
            self.onComplete = onComplete
        }

        public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onComplete(urls.first)
        }

        public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onComplete(nil)
        }
    }
}

/// 系统分享面板（可直接把导出的 .gamesave 发送到其他 App 或隔空投送）。
public struct ShareSheet: UIViewControllerRepresentable {
    public let items: [Any]

    public init(items: [Any]) {
        self.items = items
    }

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
