import SwiftUI
import UIKit

/// The whole app, with no words on it. The camera full screen and the
/// shutter; a press flashes white and the picture stays up with a cross
/// (retake), Send, and a mic (tap to record, tap to stop). Send flies the
/// picture up and off with a green tick once the hub has it; if it can't go,
/// a yellow mark and the reason, and the picture stays for another Send. With
/// RETURN_URL set, a cross in the top left goes back to that app.
struct CameraScreen: View {
    let model: Scanner
    @State private var flash = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            // Black when the app is not in front, so the app switcher shows no frozen view.
            CameraPreview(session: model.camera.session).ignoresSafeArea()
                .opacity(model.active ? 1 : 0)
            if let d = model.review, let img = UIImage(data: d) {
                // In an overlay, so the filled picture never widens the screen's layout.
                Color.clear.overlay { Image(uiImage: img).resizable().scaledToFill() }
                    .clipped().ignoresSafeArea()
                    .transition(.asymmetric(insertion: .opacity,
                                            removal: .scale(scale: 0.2, anchor: .top).combined(with: .offset(y: -400)).combined(with: .opacity)))
            }
            if model.cameraOff {
                Image(systemName: "video.slash.fill").font(.system(size: 54)).foregroundStyle(.white.opacity(0.7))
            }
            Color.white.ignoresSafeArea().opacity(flash ? 0.85 : 0).allowsHitTesting(false)
            if let o = model.outcome { OutcomeMark(outcome: o).transition(.scale(scale: 0.6).combined(with: .opacity)) }
            VStack(spacing: 0) {
                if let since = model.recordingSince { RecordingBar(since: since) }
                HStack(alignment: .top) {
                    if model.canClose {
                        Button { model.close() } label: { Badge(symbol: "xmark", tint: .white, count: nil) }
                            .buttonStyle(Press())
                    }
                    if !model.setUp { Badge(symbol: "exclamationmark.triangle.fill", tint: .orange, count: nil) }
                    Spacer()
                }
                .padding(.horizontal, 20).padding(.top, 8)
                Spacer()
                if let why = model.why, model.review != nil {
                    Text(why).font(.footnote).foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                        .padding(.horizontal, 40).padding(.bottom, 16)
                }
                Group {
                    if model.review == nil { Shutter { Task { await model.shutter() } } }
                    else { ReviewBar(model: model) }
                }
                .frame(height: 96).padding(.bottom, 28)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: model.review == nil)
        .animation(.spring(duration: 0.3), value: model.outcome)
        .onChange(of: model.shots) { _, _ in
            flash = true
            withAnimation(.easeOut(duration: 0.35)) { flash = false }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: model.shots)
        .sensoryFeedback(trigger: model.outcome) { _, new in
            switch new { case .sent: .success; case .failed: .warning; case nil: nil }
        }
    }
}

private struct Badge: View {
    let symbol: String
    let tint: Color
    let count: Int?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            if let count { Text("\(count)").monospacedDigit() }
        }
        .font(.headline).foregroundStyle(tint)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.black.opacity(0.6), in: Capsule())
    }
}

private struct OutcomeMark: View {
    let outcome: Scanner.Outcome

    var body: some View {
        Image(systemName: outcome == .sent ? "checkmark" : "exclamationmark")
            .font(.system(size: 56, weight: .bold)).foregroundStyle(.white)
            .frame(width: 120, height: 120)
            .background(outcome == .sent ? Color.green : Color.yellow.opacity(0.9), in: Circle())
            .shadow(radius: 12)
    }
}

private struct RecordingBar: View {
    let since: Date

    var body: some View {
        TimelineView(.periodic(from: since, by: 1)) { ctx in
            let s = max(0, Int(ctx.date.timeIntervalSince(since)))
            HStack(spacing: 8) {
                Circle().fill(.white).frame(width: 8, height: 8)
                Text(String(format: "%d:%02d", s / 60, s % 60)).monospacedDigit()
            }
            .font(.headline).foregroundStyle(.white)
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(.red)
        }
    }
}

private struct Shutter: View {
    let press: () -> Void

    var body: some View {
        Button(action: press) {
            ZStack {
                Circle().stroke(.white, lineWidth: 5).frame(width: 84, height: 84)
                Circle().fill(.white).frame(width: 70, height: 70)
            }
        }
        .buttonStyle(Press())
    }
}

/// Under the picture: cross on the left, Send in the middle, mic on the right.
private struct ReviewBar: View {
    let model: Scanner

    var body: some View {
        let recording = model.recordingSince != nil
        HStack {
            Round(symbol: "xmark", fill: .black.opacity(0.6), size: 64) { model.retake() }
            Spacer()
            Round(symbol: "paperplane.fill", fill: .green, size: 88) { Task { await model.send() } }
                .opacity(model.sending ? 0.5 : 1)
            Spacer()
            Round(symbol: recording ? "stop.fill" : (model.hasNote ? "waveform" : "mic.fill"),
                  fill: recording ? .red : (model.hasNote ? .blue : .black.opacity(0.6)), size: 64) {
                Task { await model.toggleNote() }
            }
        }
        .padding(.horizontal, 36)
        .transition(.opacity)
    }
}

private struct Round: View {
    let symbol: String
    let fill: Color
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(fill, in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.85), lineWidth: 2))
        }
        .buttonStyle(Press())
    }
}

private struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
