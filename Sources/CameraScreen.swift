import SwiftUI
import UIKit

/// The whole app: the camera full screen, the shutter at the bottom, the
/// waiting pill and toast at the top, a red bar while a note records.
struct CameraScreen: View {
    let model: Scanner

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(session: model.camera.session).ignoresSafeArea()
            if let d = model.held, let img = UIImage(data: d) {
                Image(uiImage: img).resizable().scaledToFill().ignoresSafeArea()
            }
            if model.cameraOff {
                Text("Camera access is off for Receipt Scanner.\nTurn it on in Settings.")
                    .multilineTextAlignment(.center).foregroundStyle(.white)
            }
            VStack(spacing: 10) {
                if let since = model.recordingSince { RecordingBar(since: since) }
                HStack(spacing: 8) {
                    if !model.setUp { Pill(text: "Not set up", tint: .orange) }
                    if model.waiting > 0 { Pill(text: "\(model.waiting) waiting", tint: .yellow) }
                }
                if let t = model.toast { Pill(text: t, tint: .white).transition(.opacity) }
                Spacer()
                Shutter(model: model).padding(.bottom, 28)
            }
            .padding(.top, 8)
            .animation(.easeInOut(duration: 0.2), value: model.toast)
        }
    }
}

private struct Pill: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(.black.opacity(0.6), in: Capsule())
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

/// Tap = send the picture. Hold (past a quarter second) = keep the picture
/// and record a note until the finger lifts.
private struct Shutter: View {
    let model: Scanner
    @State private var down = false
    @State private var held = false
    @State private var timer: Task<Void, Never>?

    var body: some View {
        ZStack {
            Circle().stroke(.white, lineWidth: 5).frame(width: 84, height: 84)
            Circle().fill(held ? Color.red : .white).frame(width: held ? 56 : 70, height: held ? 56 : 70)
        }
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !down else { return }
                    down = true
                    timer = Task {
                        try? await Task.sleep(for: .milliseconds(250))
                        guard !Task.isCancelled, down else { return }
                        held = true
                        await model.holdBegan()
                    }
                }
                .onEnded { _ in
                    down = false
                    timer?.cancel()
                    if held {
                        held = false
                        Task { await model.holdEnded() }
                    } else {
                        Task { await model.tap() }
                    }
                }
        )
        .animation(.easeInOut(duration: 0.15), value: held)
        .sensoryFeedback(.impact, trigger: held)
    }
}
