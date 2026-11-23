import Foundation
import Observation

/// What the camera screen shows: the waiting count, the toast, the held
/// picture and the voice note's timer. A tap queues and sends; a hold keeps
/// the picture on screen while the note records, and both go on release.
@MainActor @Observable
final class Scanner {
    let camera = Camera()
    var cameraOff = false
    var waiting = 0
    var toast: String?
    /// The picture on screen while the shutter is held.
    var held: Data?
    var recordingSince: Date?

    private let outbox = Outbox()
    private let voice = VoiceNote()
    private var toastTask: Task<Void, Never>?
    private var holding = false

    var setUp: Bool { HubConfig.current != nil }

    func appear() async {
        cameraOff = !(await camera.start())
        waiting = await outbox.waiting
        await flush()
    }

    func tap() async {
        guard let page = try? await camera.snap() else { return say("The camera didn't take it") }
        await outbox.add(page: page, voice: nil, note: nil)
        await send()
    }

    /// The shutter went down and stayed: take the picture, start the note.
    func holdBegan() async {
        guard !holding else { return }
        holding = true
        guard let page = try? await camera.snap() else { holding = false; return say("The camera didn't take it") }
        // Let go before the picture came back: it goes like a tap.
        guard holding else {
            await outbox.add(page: page, voice: nil, note: nil)
            return await send()
        }
        held = page
        let on = await voice.start()
        // Let go during the microphone prompt: the picture already went.
        guard holding else {
            if let u = voice.stop() { try? FileManager.default.removeItem(at: u) }
            return
        }
        if on { recordingSince = Date() }
    }

    func holdEnded() async {
        guard holding else { return }
        holding = false
        let audio = voice.stop()
        recordingSince = nil
        guard let page = held else { return }
        held = nil
        let note = audio == nil ? nil : await VoiceNote.transcribe(audio!)
        await outbox.add(page: page, voice: audio, note: note)
        await send()
    }

    func flush() async {
        guard let cfg = HubConfig.current else { waiting = await outbox.waiting; return }
        _ = await outbox.flush(cfg)
        waiting = await outbox.waiting
    }

    private func send() async {
        guard let cfg = HubConfig.current else {
            waiting = await outbox.waiting
            return say("Kept on the phone: not set up")
        }
        let went = await outbox.flush(cfg)
        waiting = await outbox.waiting
        say(went > 0 ? "Sent" : "Kept on the phone, will send")
    }

    private func say(_ s: String) {
        toast = s
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { toast = nil }
        }
    }
}
