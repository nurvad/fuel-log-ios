import Foundation
import AVFoundation
import Speech

final class VoiceBridge {

    private let js: JSBridge
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU"))
    private let audioEngine = AVAudioEngine()

    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var taskGeneration = 0
    private var active = false
    private var sessionStarted = false
    private var tapInstalled = false

    init(js: JSBridge) {
        self.js = js
    }

    deinit {
        taskGeneration += 1
        task?.cancel()
        request?.endAudio()
        if audioEngine.isRunning { audioEngine.stop() }
        if tapInstalled { audioEngine.inputNode.removeTap(onBus: 0) }
    }

    func handle(_ body: [String: Any]) {
        let op = body["op"] as? String ?? ""
        switch op {
        case "start":
            start()
        case "stop":
            stop()
        default:
            break
        }
    }

    // MARK: - Управление сессией

    private func start() {
        active = true
        sessionStarted = false
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                guard let self = self, self.active else { return }
                guard status == .authorized else {
                    self.fail("9")
                    return
                }
                self.requestMicPermission { [weak self] granted in
                    guard let self = self, self.active else { return }
                    if granted {
                        self.beginSession()
                    } else {
                        self.fail("9")
                    }
                }
            }
        }
    }

    private func requestMicPermission(_ completion: @escaping (Bool) -> Void) {
        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        }
    }

    private func beginSession() {
        guard active else { return }
        guard let recognizer = recognizer, recognizer.isAvailable else {
            fail("not-supported")
            return
        }
        teardown()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let inputNode = audioEngine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                fail("not-supported")
                return
            }

            let req = makeRequest()
            request = req
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                self?.request?.append(buffer)
            }
            tapInstalled = true
            audioEngine.prepare()
            try audioEngine.start()
            startTask(for: req)
        } catch {
            fail("start")
        }
    }

    private func makeRequest() -> SFSpeechAudioBufferRecognitionRequest {
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.taskHint = .dictation
        return req
    }

    private func startTask(for req: SFSpeechAudioBufferRecognitionRequest) {
        taskGeneration += 1
        let generation = taskGeneration
        task = recognizer?.recognitionTask(with: req) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self = self, generation == self.taskGeneration else { return }
                if let result = result {
                    let text = result.bestTranscription.formattedString
                    if result.isFinal {
                        self.js.callFunction("__voiceOnResult", arguments: [text, true])
                        if self.active {
                            self.restartTask()
                        } else {
                            self.finish()
                        }
                        return
                    }
                    if !self.sessionStarted {
                        self.sessionStarted = true
                        self.js.callFunction("__voiceOnStart")
                    }
                    self.js.callFunction("__voiceOnResult", arguments: [text, false])
                }
                if let error = error {
                    self.handleError(error)
                }
            }
        }
    }

    private func restartTask() {
        guard active else { return }
        taskGeneration += 1
        task?.cancel()
        task = nil
        let req = makeRequest()
        request = req
        startTask(for: req)
    }

    /// Вызывается из JS (AndroidVoice.stop). Последний промежуточный текст JS уже
    /// зафиксировал синхронно, поэтому здесь только тихо останавливаем сессию.
    private func stop() {
        active = false
        teardown()
    }

    private func finish() {
        active = false
        teardown()
        js.callFunction("__voiceOnEnd")
    }

    private func fail(_ code: String) {
        active = false
        teardown()
        js.callFunction("__voiceOnError", arguments: [code])
    }

    private func teardown() {
        taskGeneration += 1
        task?.cancel()
        task = nil
        request?.endAudio()
        request = nil
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func handleError(_ error: Error) {
        guard active else { return }
        let ns = error as NSError
        let desc = (ns.userInfo[NSLocalizedDescriptionKey] as? String ?? ns.localizedDescription).lowercased()
        let code: String
        if desc.contains("network") || desc.contains("internet") || desc.contains("connection") || desc.contains("online") {
            code = "2"
        } else if desc.contains("no speech") || (desc.contains("speech") && desc.contains("detect")) || desc.contains("not recognized") {
            code = "7"
        } else if desc.contains("busy") || desc.contains("retry") || desc.contains("in progress") {
            code = "8"
        } else if desc.contains("denied") || desc.contains("not authorized") || desc.contains("authorization") {
            code = "9"
        } else if desc.contains("unavailable") || desc.contains("not available") {
            code = "not-supported"
        } else {
            code = "7"
        }
        fail(code)
    }
}
