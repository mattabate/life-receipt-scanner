import SwiftUI

/// Receipt Scanner: a camera that sends receipts to the life agents (Matt
/// 2026-11-23 01:54; the name, 02:29). It
/// opens straight into the camera; a tap sends the picture, a hold adds a
/// voice note. Whatever can't reach the hub waits on the phone and goes when
/// the app comes forward again, or on the next 20-second try while it's open.
@main
struct ReceiptsApp: App {
    @State private var model = Scanner()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            CameraScreen(model: model)
                .preferredColorScheme(.dark)
                .task { await model.appear() }
                .task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(20))
                        await model.flush()
                    }
                }
                .onChange(of: phase) { _, p in
                    if p == .active { Task { await model.flush() } }
                }
        }
    }
}

/// The hub's address and the drop key, baked in by the ship. Empty in a
/// plain build: the app then says it isn't set up and only keeps scans.
struct HubConfig: Sendable {
    let hub: URL
    let token: String

    static let current: HubConfig? = {
        let info = Bundle.main.infoDictionary ?? [:]
        guard let u = (info["LifeHubURL"] as? String)?.trimmingCharacters(in: .whitespaces), !u.isEmpty,
              let url = URL(string: u),
              let t = (info["LifeDropToken"] as? String)?.trimmingCharacters(in: .whitespaces), !t.isEmpty
        else { return nil }
        return HubConfig(hub: url, token: t)
    }()
}
