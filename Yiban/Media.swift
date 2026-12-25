import SwiftUI
import Speech
import AVFoundation
import Vision
import ImageIO

@MainActor
final class Audio: ObservableObject {
    private let speaker = AVSpeechSynthesizer()
    private let engine = AVAudioEngine()
    private var task: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognizer: SFSpeechRecognizer?
    private var tag = UUID()
    private var hasTap = false
    @Published var recording = false
    @Published var status = ""
    func stop() {
        tag = UUID()
        speaker.stopSpeaking(at: .immediate)
        if engine.isRunning { engine.stop() }
        if hasTap { engine.inputNode.removeTap(onBus: 0); hasTap = false }
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        recognizer = nil
        if recording { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        recording = false
    }
    func say(_ text: String, _ lang: Lang) {
        stop()
        status = ""
        guard let voice = AVSpeechSynthesisVoice(language: lang.voice) else {
            status = "未找到匹配的声音，请在系统辅助功能中下载。"
            return
        }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [])
            try session.setActive(true)
        } catch { status = "无法启动扬声器"; return }
        let line = AVSpeechUtterance(string: text)
        line.voice = voice
        line.rate = 0.46
        speaker.speak(line)
    }
    func listen(_ lang: Lang, receive: @escaping (String) -> Void) async {
        stop()
        let key = tag
        status = ""
        guard let listener = SFSpeechRecognizer(locale: Locale(identifier: lang.voice)), listener.supportsOnDeviceRecognition else {
            status = "此设备暂不支持该语言的离线听写，请打字或使用照片。"
            return
        }
        let permission = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard permission == .authorized, await AVAudioApplication.requestRecordPermission() else {
            status = "请在系统设置中允许麦克风与语音识别。"; return
        }
        guard key == tag else { return }
        do {
            recording = true
            recognizer = listener
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [])
            try session.setActive(true)
            let buffer = SFSpeechAudioBufferRecognitionRequest()
            buffer.requiresOnDeviceRecognition = true
            buffer.shouldReportPartialResults = true
            request = buffer
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                status = "没有可用麦克风"; stop(); return
            }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { audio, _ in buffer.append(audio) }
            hasTap = true
            task = listener.recognitionTask(with: buffer) { [weak self] response, error in
                let value = response?.bestTranscription.formattedString
                let done = response?.isFinal == true
                Task { @MainActor in
                    guard let self, self.tag == key else { return }
                    if let value { receive(value) }
                    if error != nil { self.status = "离线听写中断，请检查已识别的文字。" }
                    if done || error != nil { self.stop() }
                }
            }
            engine.prepare()
            try engine.start()
        } catch { status = error.localizedDescription; stop() }
    }
}

enum Scan {
    static func read(_ data: Data, lang: Lang) throws -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw CocoaError(.fileReadCorruptFile) }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 3000]
        guard let photo = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let supported = try request.supportedRecognitionLanguages()
        let preferred = [lang == .zh ? "zh-Hans" : lang.voice, "en-US", "zh-Hans"]
        var langs = [String]()
        for l in preferred where supported.contains(l) && !langs.contains(l) { langs.append(l) }
        if !langs.isEmpty { request.recognitionLanguages = langs }
        request.usesLanguageCorrection = lang != .idn || langs.contains("id-ID")
        try VNImageRequestHandler(cgImage: photo, options: [:]).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
