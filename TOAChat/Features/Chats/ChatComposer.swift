import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

struct ChatComposer: View {
    @Binding var text: String
    @Binding var attachments: [ChatAttachment]
    @Binding var quotedText: String?
    var placeholder: String = "اكتب رسالتك"
    var isStreaming: Bool = false
    var onStop: (() -> Void)?
    var onSend: (String, [ChatAttachment]) -> Bool

    @Environment(\.toaDark) private var toaDark
    @Environment(\.colorScheme) private var scheme
    @StateObject private var speech = SpeechRecognizerController()
    @StateObject private var textInput = TextInputBox()
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showAttachmentSheet = false
    @State private var pendingAttachmentSource: AttachmentSource?
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showFileImporter = false
    @State private var loadingAttachment = false
    @State private var attachmentError: String?
    @State private var composerHeight: CGFloat = 40

    private var maxComposerHeight: CGFloat {
        max(340, UIScreen.main.bounds.height * 0.54)
    }

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty
    }

    var body: some View {
        let roles = ToaRoles(dark: toaDark)
        VStack(alignment: .leading, spacing: 6) {
            if let speechError = speech.errorMessage {
                Text(verbatim: speechError).font(ToaFont.plex(12.5)).foregroundStyle(ToaColor.error)
            }
            if let quotedText, !quotedText.isEmpty {
                HStack(alignment: .top, spacing: ToaLayout.Space.s2) {
                    RoundedRectangle(cornerRadius: 2).fill(ToaColor.brandGold).frame(width: 3)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: "اقتباس").font(ToaFont.cairo(12.5, .semibold)).foregroundStyle(ToaColor.accent)
                        Text(verbatim: quotedText).font(ToaFont.plex(14)).foregroundStyle(roles.textSecondary).lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    Button { self.quotedText = nil } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(roles.textSecondary).accessibilityLabel("إلغاء الاقتباس")
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(roles.card))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(roles.border, lineWidth: 1))
            }
            if !attachments.isEmpty { attachmentStrip(roles: roles) }
            HStack(alignment: .bottom, spacing: 5) {
                Button { showAttachmentSheet = true } label: {
                    ZStack {
                        Circle().fill(roles.page).frame(width: 38, height: 38)
                        if loadingAttachment {
                            ProgressView().tint(ToaColor.accent).scaleEffect(0.8)
                        } else {
                            Image(systemName: "plus")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(ToaColor.accent)
                        }
                    }
                    .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("إضافة مرفق")

                ZStack(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(verbatim: speech.isRecording ? "جارٍ التسجيل..." : (speech.isTranscribing ? "جارٍ تحويل الصوت إلى نص..." : placeholder))
                            .font(ToaFont.plex(16))
                            .foregroundStyle(roles.textSecondary)
                            .padding(.vertical, 9)
                            .allowsHitTesting(false)
                    }
                    ComposerTextView(
                        maxHeight: maxComposerHeight,
                        text: $text,
                        measuredHeight: $composerHeight,
                        inputBox: textInput,
                        textColor: UIColor(roles.textPrimary),
                        tintColor: UIColor(ToaColor.accent),
                        barBackgroundColor: UIColor(roles.page)
                    )
                    .frame(height: composerHeight)
                }
                .frame(height: composerHeight)

                if speech.isTranscribing {
                    ProgressView().tint(ToaColor.accent).frame(width: 40, height: 40)
                        .accessibilityLabel("جارٍ تحويل الصوت إلى نص")
                } else {
                    Button {
                        if speech.isRecording {
                            speech.stop()
                        } else {
                            let base = text
                            let language = textInput.currentKeyboardLanguage() ?? speech.currentKeyboardLanguage()
                            Task { await speech.start(baseText: base, languageIdentifier: language) { updated in text = updated } }
                        }
                    } label: {
                        ZStack {
                            Circle().fill(speech.isRecording ? ToaColor.error.opacity(0.14) : roles.page).frame(width: 38, height: 38)
                            Image(systemName: speech.isRecording ? "mic.fill" : "mic")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(speech.isRecording ? ToaColor.error : ToaColor.accent)
                        }
                        .frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(speech.isRecording ? "إيقاف التسجيل" : "تسجيل صوتي")
                }

                if isStreaming {
                    Button { onStop?() } label: {
                        ZStack {
                            Circle().fill(ToaColor.brandUiGreen).frame(width: 38, height: 38)
                            Image(systemName: "stop.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(ToaColor.brandIvory)
                        }
                        .frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("إيقاف الرد")
                } else {
                    let active = canSend && !speech.isRecording && !speech.isTranscribing
                    Button {
                        var outgoing = text
                        if let quote = quotedText?.trimmingCharacters(in: .whitespacesAndNewlines), !quote.isEmpty {
                            let quotedLines = quote.components(separatedBy: "\n").map { "> " + $0 }.joined(separator: "\n")
                            outgoing = outgoing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? quotedLines : quotedLines + "\n\n" + outgoing
                        }
                        if onSend(outgoing, attachments) {
                            text = ""
                            attachments = []
                            quotedText = nil
                            hideKeyboard()
                        }
                    } label: {
                        ZStack {
                            Circle().fill(active ? ToaColor.brandUiGreen : roles.page).frame(width: 38, height: 38)
                            Image(systemName: "arrow.up")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(active ? ToaColor.brandIvory : roles.textSecondary)
                        }
                        .frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                    .disabled(!active)
                    .accessibilityLabel("إرسال")
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 27, style: .continuous).fill(roles.card))
            .overlay(RoundedRectangle(cornerRadius: 27, style: .continuous).strokeBorder(speech.isRecording ? ToaColor.error : roles.border, lineWidth: speech.isRecording ? 1.5 : 1))
        }
        .sheet(isPresented: $showAttachmentSheet, onDismiss: openPendingAttachment) {
            AttachmentSourceSheet(hasCamera: UIImagePickerController.isSourceTypeAvailable(.camera)) { source in
                pendingAttachmentSource = source
                showAttachmentSheet = false
            }
            .presentationDetents([.height(360)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItems, maxSelectionCount: 10, matching: .any(of: [.images, .videos]))
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            loadingAttachment = true
            Task {
                var loaded: [ChatAttachment] = []
                for (index, item) in items.enumerated() {
                    let isVideo = item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) || $0.conforms(to: .video) })
                    if isVideo {
                        if let movie = try? await item.loadTransferable(type: PickedVideoFile.self) {
                            if let attachment = await AttachmentProcessor.videoAttachment(url: movie.url) {
                                loaded.append(attachment)
                            }
                            try? FileManager.default.removeItem(at: movie.url)
                        }
                    } else if let data = try? await item.loadTransferable(type: Data.self), let attachment = AttachmentProcessor.imageAttachment(name: "صورة \(index + 1)", data: data) {
                        loaded.append(attachment)
                    }
                }
                attachments.append(contentsOf: loaded)
                if loaded.isEmpty { attachmentError = "تعذّر قراءة المرفقات. تأكد أن الفيديو أقل من 14 ميجا وأن الصيغة مدعومة." }
                loadingAttachment = false
                photoItems = []
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                if let data = image.jpegData(compressionQuality: 0.85), let attachment = AttachmentProcessor.imageAttachment(name: "صورة الكاميرا", data: data) {
                    attachments.append(attachment)
                }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showFileImporter) {
            DocumentPicker(allowsMultipleSelection: true, isPresented: $showFileImporter) { urls in
                loadFiles(urls)
            }
            .ignoresSafeArea()
        }
        .alert("تعذّر إضافة المرفق", isPresented: Binding(get: { attachmentError != nil }, set: { if !$0 { attachmentError = nil } })) {
            Button("تم", role: .cancel) {}
        } message: { Text(verbatim: attachmentError ?? "") }
        .onDisappear { speech.cancel() }
    }

    private func attachmentStrip(roles: ToaRoles) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: ToaLayout.Space.s2) {
                ForEach(attachments) { file in
                    HStack(spacing: 6) {
                        if file.kind == "image" {
                            AttachmentThumbnail(attachment: file, size: 34, cornerRadius: 6)
                        } else if file.kind == "video" {
                            Image(systemName: "film").foregroundStyle(ToaColor.accent)
                        } else {
                            Image(systemName: "doc.text").foregroundStyle(ToaColor.accent)
                        }
                        Text(verbatim: file.name).font(ToaFont.cairo(12.5)).foregroundStyle(roles.textPrimary).lineLimit(1)
                        Button {
                            if let reference = file.fileReference { AttachmentFileStore.delete(reference) }
                            attachments.removeAll { $0.id == file.id }
                        } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(roles.textSecondary).accessibilityLabel("إزالة المرفق")
                    }
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(Capsule().fill(roles.card))
                    .overlay(Capsule().strokeBorder(roles.border, lineWidth: 1))
                }
            }
        }
    }

    private func loadFiles(_ urls: [URL]) {
        loadingAttachment = true
        attachmentError = nil
        Task {
            var loaded: [ChatAttachment] = []
            for url in urls {
                if let attachment = await AttachmentProcessor.fileAttachment(url: url) {
                    loaded.append(attachment)
                }
            }
            attachments.append(contentsOf: loaded)
            if loaded.isEmpty { attachmentError = "تعذّر قراءة الملفات. المدعوم: PDF نصي والنصوص والصور والفيديو، والفيديو حتى 14 ميجا." }
            loadingAttachment = false
        }
    }

    private func openPendingAttachment() {
        guard let source = pendingAttachmentSource else { return }
        pendingAttachmentSource = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            switch source {
            case .photos: showPhotoPicker = true
            case .camera: showCamera = true
            case .files: showFileImporter = true
            }
        }
    }
}


struct PickedVideoFile: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { received in
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + received.file.lastPathComponent)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: received.file, to: destination)
            return PickedVideoFile(url: destination)
        }
    }
}
