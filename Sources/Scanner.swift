import Foundation
import Observation
import UIKit

/// What the camera screen shows: the picture, then a Send button, and a mic to
/// record a note before sending; no text. The shutter takes a picture and
/// holds it on screen; Send sends it with the note, if one was recorded,
/// straight to the hub; the cross throws it away. A green tick says it went;
/// if it didn't, the picture stays with the reason under it and Send tries
/// again.
@MainActor @Observable
final class Scanner {
    enum Outcome: Equatable { case sent, failed }

    let camera = Camera()
    var cameraOff = false
    /// The app is in front, not in the app switcher or the background.
    private(set) var active = false
    /// The picture under review, between the shutter and a send that went.
    var review: Data? { didSet { Task { await power() } } }
    var recordingSince: Date?
    /// A note recorded for the picture under review.
    var hasNote = false
    /// The last send's outcome, shown for a moment.
    var outcome: Outcome?
    /// Why the picture on screen did not go.
    var why: String?
    var sending = false
    /// Bumped on every shutter press, for the flash and the haptic.
    var shots = 0

    private let voice = VoiceNote()
    private var note: URL?
    /// The note's words, kept so a second Send does not transcribe again.
    private var words: String?
    private var outcomeTask: Task<Void, Never>?
    private var snapping = false

    var setUp: Bool { HubConfig.current != nil }
    var canClose: Bool { HubConfig.returnURL != nil }

    /// The app came to the front, or left it (the app switcher counts as left).
    func setActive(_ on: Bool) async {
        active = on
        await power()
    }

    /// The camera runs only while the app is in front and waiting for a
    /// picture: never in the app switcher, the background or under a review.
    private func power() async {
        guard active, review == nil else { return camera.stop() }
        cameraOff = !(await camera.start())
        // The access prompt can outlast the app being in front.
        if !active || review != nil { camera.stop() }
    }

    func shutter() async {
        guard review == nil, !snapping else { return }
        snapping = true
        defer { snapping = false }
        shots += 1
        guard let page = try? await camera.snap() else { return }
        review = page
    }

    /// Tap the mic: record; tap again: stop. A second recording replaces the first.
    func toggleNote() async {
        guard review != nil, !sending else { return }
        if recordingSince != nil {
            note = voice.stop()
            recordingSince = nil
            hasNote = note != nil
            return
        }
        clearNote()
        if await voice.start() { recordingSince = Date() }
    }

    func retake() {
        guard !sending else { return }
        if recordingSince != nil { drop(voice.stop()) }
        recordingSince = nil
        clearNote()
        why = nil
        review = nil
    }

    func send() async {
        guard let page = review, !sending else { return }
        if recordingSince != nil {
            note = voice.stop()
            hasNote = note != nil
        }
        recordingSince = nil
        guard let cfg = HubConfig.current else {
            why = "Not set up"
            return show(.failed)
        }
        sending = true
        defer { sending = false }
        if let note, words == nil { words = await VoiceNote.transcribe(note) }
        do {
            try await Drop.send(page: page, voice: note, note: words, cfg)
        } catch let e as SendError {
            why = e.why
            return show(.failed)
        } catch {
            why = error.localizedDescription
            return show(.failed)
        }
        clearNote()
        why = nil
        review = nil
        show(.sent)
    }

    /// iOS lets no app close itself, so the cross opens RETURN_URL's app.
    func close() {
        if let u = HubConfig.returnURL { UIApplication.shared.open(u) }
    }

    #if DEBUG
    func pose(_ p: String) {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 1000)).image { ctx in
            UIColor.darkGray.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 600, height: 1000))
            UIColor.white.setFill(); ctx.fill(CGRect(x: 150, y: 150, width: 300, height: 700))
            UIColor.gray.setFill()
            for i in 0..<14 { ctx.fill(CGRect(x: 180, y: 200 + i * 40, width: i % 3 == 0 ? 240 : 180, height: 12)) }
        }
        switch p {
        case "sent": outcome = .sent
        default:
            review = img.jpegData(compressionQuality: 0.8)
            hasNote = p == "note"
            if p == "recording" { recordingSince = Date().addingTimeInterval(-7) }
            if p == "failed" { why = "Can't find the hub. Is the VPN on?" }
        }
    }
    #endif

    private func show(_ o: Outcome) {
        outcome = o
        outcomeTask?.cancel()
        outcomeTask = Task {
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { outcome = nil }
        }
    }

    private func clearNote() {
        drop(note)
        note = nil
        words = nil
        hasNote = false
    }

    private func drop(_ u: URL?) {
        if let u { try? FileManager.default.removeItem(at: u) }
    }
}
