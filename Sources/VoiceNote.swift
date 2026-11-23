import AVFoundation
import Speech

/// The note recorded while the shutter is held: an m4a file, then its words,
/// recognised on the phone.
@MainActor
final class VoiceNote {
    private var recorder: AVAudioRecorder?
    private var url: URL?

    /// False when the microphone is off or busy; the picture still goes.
    func start() async -> Bool {
        guard await AVAudioApplication.requestRecordPermission() else { return false }
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try s.setActive(true)
        } catch { return false }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100,
                                       AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue]
        guard let r = try? AVAudioRecorder(url: u, settings: settings), r.record() else { return false }
        recorder = r
        url = u
        return true
    }

    /// The recording, or nil when none ran.
    func stop() -> URL? {
        recorder?.stop()
        recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        defer { url = nil }
        return url
    }

    /// The note's words, on the phone only; nil when speech is off or it heard nothing.
    nonisolated static func transcribe(_ url: URL) async -> String? {
        do {
            let transcriber = SpeechTranscriber(locale: Locale(identifier: "en_US"), transcriptionOptions: [], reportingOptions: [], attributeOptions: [])
            // First use downloads the on-device model, once.
            if let req = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) { try await req.downloadAndInstall() }
            let file = try AVAudioFile(forReading: url)
            let words = Task {
                var out = ""
                for try await r in transcriber.results where r.isFinal { out += String(r.text.characters) }
                return out
            }
            _ = try await SpeechAnalyzer(inputAudioFile: file, modules: [transcriber], finishAfterFile: true)
            let t = try await words.value.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        } catch {
            return nil
        }
    }
}
