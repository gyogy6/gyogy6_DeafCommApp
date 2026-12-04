import Foundation
import Speech
import AVFoundation

@MainActor
final class SpeechRecognizer: ObservableObject {
    enum State: Equatable {
        case idle, listening, heard, notHeard, unclear
        case error(String)
    }

    enum Availability: Equatable {
        case ok, noRecognizer, noOnDevice, speechDenied, micDenied
    }

    static let maxDuration: Double = 60
    static let endSilence: Double = 1.0
    static let noSpeechTimeout: Double = 8
    static let lowConfidence: Float = 0.3

    @Published private(set) var state: State = .idle
    @Published private(set) var text = ""
    @Published private(set) var availability: Availability = .ok
    @Published private(set) var finalSerial = 0
    @Published private(set) var finalText = ""

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP"))
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var limitTask: Task<Void, Never>?
    private var silenceTask: Task<Void, Never>?
    private var fallbackTask: Task<Void, Never>?
    private var session = 0
    private var confidence: Float = 0
    private var ending = false
    private var starting = false

    var isListening: Bool { state == .listening }
    var onDeviceSupported: Bool { recognizer?.supportsOnDeviceRecognition ?? false }

    var availabilityMessage: String? {
        switch availability {
        case .ok:
            return nil
        case .noRecognizer:
            return "このiPadでは日本語の音声認識が使えません。キーボードと定型文で会話してください。"
        case .noOnDevice:
            return "このiPadではオフライン音声認識が使えません。インターネットにつながる場所で、設定アプリ上の検索欄に「音声入力」と入れて出てくる項目をオンにし、日本語のデータのダウンロードを待ってから、アプリを開き直してください。"
        case .speechDenied:
            return "音声認識が許可されていません。設定 > プライバシーとセキュリティ > 音声認識 で、このアプリをオンにしてください。"
        case .micDenied:
            return "マイクが許可されていません。設定 > プライバシーとセキュリティ > マイク で、このアプリをオンにしてください。"
        }
    }

    func refreshAvailability() {
        guard let r = recognizer else { availability = .noRecognizer; return }
        guard r.supportsOnDeviceRecognition else { availability = .noOnDevice; return }
        let status = SFSpeechRecognizer.authorizationStatus()
        if status == .denied || status == .restricted { availability = .speechDenied; return }
        if AVAudioApplication.shared.recordPermission == .denied { availability = .micDenied; return }
        availability = .ok
    }

    func start() async {
        guard state != .listening, !starting else { return }
        starting = true
        defer { starting = false }

        refreshAvailability()
        guard let r = recognizer, availability == .ok else {
            state = .error(availabilityMessage ?? "音声認識が使えません。")
            return
        }
        if await Self.requestSpeechAuthorization() != .authorized {
            availability = .speechDenied
            state = .error(availabilityMessage ?? "")
            return
        }
        if await AVAudioApplication.requestRecordPermission() == false {
            availability = .micDenied
            state = .error(availabilityMessage ?? "")
            return
        }
        do {
            try begin(with: r)
        } catch {
            teardown()
            state = .error("マイクを開始できませんでした。もう一度「聞き取り開始」を押してください。")
        }
    }

    func stop() {
        guard isListening else { return }
        endAudio(session)
    }

    func cancel() {
        session += 1
        teardown()
        state = .idle
        text = ""
    }

    func reset() {
        guard !isListening else { return }
        state = .idle
    }

    func acceptUnclear() {
        guard state == .unclear else { return }
        commit(text)
    }


    private enum RecognizerError: Error { case noInput }

    private func begin(with r: SFSpeechRecognizer) throws {
        AudioSessionManager.activate()

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.requiresOnDeviceRecognition = true
        req.shouldReportPartialResults = true
        req.addsPunctuation = true
        req.taskHint = .dictation

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw RecognizerError.noInput }
        input.removeTap(onBus: 0)
        Self.installTap(on: input, format: format, request: req)
        engine.prepare()
        try engine.start()

        session += 1
        let sid = session
        request = req
        text = ""
        confidence = 0
        ending = false
        state = .listening

        task = Self.makeTask(r, req) { [weak self] newText, isFinal, conf, failed in
            Task { @MainActor in
                self?.handle(sid: sid, text: newText, isFinal: isFinal, confidence: conf, failed: failed)
            }
        }
        limitTask = after(Self.maxDuration, sid) { $0.endAudio(sid) }
        silenceTask = after(Self.noSpeechTimeout, sid) { $0.endAudio(sid) }
    }

    private func handle(sid: Int, text newText: String?, isFinal: Bool, confidence conf: Float, failed: Bool) {
        guard sid == session else { return }
        if let newText, !newText.isEmpty {
            text = newText
            if isFinal { confidence = conf }
            if !ending {
                silenceTask?.cancel()
                silenceTask = after(Self.endSilence, sid) { $0.endAudio(sid) }
            }
        }
        if isFinal || failed { complete(sid) }
    }

    private func endAudio(_ sid: Int) {
        guard sid == session, isListening, !ending else { return }
        ending = true
        silenceTask?.cancel()
        stopEngine()
        request?.endAudio()
        fallbackTask = after(2.0, sid) { $0.complete(sid) }
    }

    private func complete(_ sid: Int) {
        guard sid == session else { return }
        session += 1
        teardown()
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty {
            state = .notHeard
        } else if confidence > 0 && confidence < Self.lowConfidence {
            state = .unclear
        } else {
            commit(t)
        }
    }

    private func commit(_ t: String) {
        finalText = t
        finalSerial += 1
        state = .heard
    }

    private func teardown() {
        limitTask?.cancel(); limitTask = nil
        silenceTask?.cancel(); silenceTask = nil
        fallbackTask?.cancel(); fallbackTask = nil
        stopEngine()
        task?.cancel(); task = nil
        request = nil
        ending = false
    }

    private func stopEngine() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
    }

    private func after(_ seconds: Double, _ sid: Int, _ action: @escaping (SpeechRecognizer) -> Void) -> Task<Void, Never> {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, self.session == sid else { return }
            action(self)
        }
    }

    nonisolated private static func installTap(on input: AVAudioInputNode, format: AVAudioFormat, request: SFSpeechAudioBufferRecognitionRequest) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

    nonisolated private static func makeTask(
        _ r: SFSpeechRecognizer,
        _ req: SFSpeechAudioBufferRecognitionRequest,
        handler: @escaping @Sendable (String?, Bool, Float, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        r.recognitionTask(with: req) { result, error in
            let newText = result?.bestTranscription.formattedString
            let segments = result?.bestTranscription.segments ?? []
            let conf: Float = segments.isEmpty ? 0 : segments.map(\.confidence).reduce(0, +) / Float(segments.count)
            handler(newText, result?.isFinal ?? false, conf, error != nil)
        }
    }

    nonisolated private static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
    }
}
