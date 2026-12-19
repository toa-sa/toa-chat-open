import SwiftUI
import QuickLook
import UIKit

struct LocalPreviewItem: Identifiable {
    let id = UUID()
    let url: URL
}

enum LocalFileCache {
    static func previewURL(data: Data, fileName: String) throws -> URL {
        let cleaned = fileName
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let name = cleaned.isEmpty ? "file" : cleaned
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("TOAChatPreview", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }
}

struct FilePreviewSheet: View {
    let item: LocalPreviewItem
    @Environment(\.dismiss) private var dismiss
    @Environment(\.toaDark) private var toaDark
    @State private var showExporter = false

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        QuickLookPreview(url: item.url)
            .ignoresSafeArea(edges: .top)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: 8) {
                    Button {
                        showExporter = true
                    } label: {
                        Label("حفظ", systemImage: "square.and.arrow.down")
                            .font(ToaFont.cairo(15, .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.toa(.secondary))
                    ShareLink(item: item.url) {
                        Label("مشاركة", systemImage: "square.and.arrow.up")
                            .font(ToaFont.cairo(15, .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.toa(.secondary))
                    Button { dismiss() } label: {
                        Label("إغلاق", systemImage: "xmark")
                            .font(ToaFont.cairo(15, .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.toa(.primary))
                }
                .padding(.horizontal, ToaLayout.Space.s4)
                .padding(.vertical, 10)
                .background(roles.page)
                .overlay(alignment: .top) { Rectangle().fill(roles.border).frame(height: 1) }
            }
            .sheet(isPresented: $showExporter) {
                DocumentExportPicker(url: item.url)
                    .ignoresSafeArea()
            }
    }
}

struct DocumentExportPicker: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: [url], asCopy: true)
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}

struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) {
        context.coordinator.url = url
        controller.reloadData()
    }

    @MainActor
    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { url.isFileURL ? 1 : 0 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}
