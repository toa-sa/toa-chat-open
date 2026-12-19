import Foundation
import SwiftUI
import AVFoundation
import Speech
import UIKit

final class AudioBufferFeeder: @unchecked Sendable {
    let request: SFSpeechAudioBufferRecognitionRequest
    init(_ request: SFSpeechAudioBufferRecognitionRequest) { self.request = request }
    func feed(_ buffer: AVAudioPCMBuffer) { request.append(buffer) }
}

@MainActor
final class SpeechRecognizerController: NSObject, ObservableObject {
    @Published var isRecording = false
    @Published var isTranscribing = false
    @Published var transcript = ""
    @Published var errorMessage: String?

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var baseText = ""
    private var recordingLanguage = "ar-SA"
    private var onUpdate: (@MainActor (String) -> Void)?
    private var latestTranscript = ""
    nonisolated(unsafe) private var interruptionObserver: NSObjectProtocol?

    func currentKeyboardLanguage() -> String { "ar-SA" }

    nonisolated static func localeIdentifier(forKeyboardLanguage language: String) -> String {
        let normalized = language.replacingOccurrences(of: "_", with: "-").lowercased()
        if normalized == "ar" || normalized.hasPrefix("ar-") { return "ar-SA" }
        if normalized == "en" || normalized.hasPrefix("en-") { return "en-US" }
        return language.replacingOccurrences(of: "_", with: "-")
    }

    private nonisolated static func requestSpeechAuthorization() async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    private nonisolated static func requestRecordPermission() async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    func start(baseText: String, languageIdentifier: String? = nil, onUpdate: @escaping @MainActor (String) -> Void) async {
        guard !isRecording, !isTranscribing else { return }
        errorMessage = nil
        self.baseText = baseText
        recordingLanguage = languageIdentifier ?? "ar-SA"
        self.onUpdate = onUpdate
        transcript = ""
        latestTranscript = ""

        observeInterruptions()
        let speechAuthorized = await Self.requestSpeechAuthorization()
        guard speechAuthorized else { errorMessage = "يلزم السماح بالتعرّف على الكلام من إعدادات الجهاز."; return }
        let micAuthorized = await Self.requestRecordPermission()
        guard micAuthorized else { errorMessage = "يلزم السماح باستخدام الميكروفون من إعدادات الجهاز."; return }

        let localeID = Self.localeIdentifier(forKeyboardLanguage: recordingLanguage)
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeID)) ?? SFSpeechRecognizer(locale: Locale(identifier: localeID.hasPrefix("en") ? "en-US" : "ar-SA"))
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "التعرّف على الكلام غير متاح حاليًا. تحقق من الإنترنت وجرّب مرة أخرى."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default, options: [])
            try session.setActive(true)
            let engine = AVAudioEngine()
            let inputNode = engine.inputNode
            let format = inputNode.inputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                errorMessage = "تعذّر الوصول للميكروفون."
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
                return
            }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.taskHint = .dictation
            request.requiresOnDeviceRecognition = false
            inputNode.removeTap(onBus: 0)
            let feeder = AudioBufferFeeder(request)
            let tapBlock: @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void = { buffer, _ in
                feeder.feed(buffer)
            }
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format, block: tapBlock)
            engine.prepare()
            try engine.start()
            audioEngine = engine
            recognitionRequest = request
            isRecording = true
            let handler: @Sendable (SFSpeechRecognitionResult?, Error?) -> Void = { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let isFinal = result?.isFinal ?? false
                let hadError = error != nil
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let text {
                        self.latestTranscript = text
                        self.transcript = text
                        if !text.isEmpty {
                            let combined = self.baseText.isEmpty ? text : (self.baseText + " " + text)
                            self.onUpdate?(combined)
                        }
                        if isFinal { self.finishTranscription() }
                    } else if hadError {
                        if self.isRecording {
                            self.errorMessage = "تعذّر التعرف على الكلام. جرّب مرة أخرى."
                            self.stop()
                        } else {
                            self.finishTranscription()
                        }
                    }
                }
            }
            recognitionTask = recognizer.recognitionTask(with: request, resultHandler: handler)
        } catch {
            errorMessage = "تعذّر بدء التسجيل. تأكد من إذن الميكروفون."
            audioEngine = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func observeInterruptions() {
        guard interruptionObserver == nil else { return }
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            Task { @MainActor [weak self] in
                guard let self, self.isRecording else { return }
                self.stop()
            }
        }
    }

    func stop() {
        guard isRecording else { return }
        isRecording = false
        isTranscribing = true
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine = nil
        recognitionRequest?.endAudio()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.isTranscribing else { return }
            self.finishTranscription()
        }
    }

    func cancel() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine = nil
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        isRecording = false
        isTranscribing = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    deinit {
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
    }

    private func finishTranscription() {
        guard isTranscribing || isRecording else { return }
        isRecording = false
        isTranscribing = false
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        if latestTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "لم يُسمع كلام واضح. جرّب مرة أخرى."
        }
    }
}
