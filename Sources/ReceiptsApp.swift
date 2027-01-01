import SwiftUI

/// Receipt Scanner: a camera that sends receipts to your own hub. It opens
/// straight into the camera; a picture, maybe a voice note, and Send sends
/// that one scan now. Nothing is kept on the phone.
@main
struct ReceiptsApp: App {
    @State private var model = Scanner()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            CameraScreen(model: model)
                .preferredColorScheme(.dark)
                .onChange(of: phase, initial: true) { _, new in
                    Task { await model.setActive(new == .active) }
                }
                #if DEBUG
                // A simulator has no camera: launched with `-pose review|note|recording|sent|failed`
                // it poses that screen to look at.
                .task { if let p = UserDefaults.standard.string(forKey: "pose") { model.pose(p) } }
                #endif
        }
    }
}

/// The hub's address and the drop key, baked in by the build (HUB_URL and
/// DROP_TOKEN, project.yml). Empty in a plain build, or a hub address that is
/// not https: the app then says it isn't set up and sends nothing, so the key
/// never goes out in clear. RETURN_URL, if set, is the app the cross in the
/// top left opens.
struct HubConfig: Sendable {
    let hub: URL
    let token: String

    static let current: HubConfig? = {
        guard let u = info("HubURL"), let url = URL(string: u),
              url.scheme?.lowercased() == "https", url.host?.isEmpty == false,
              let t = info("DropToken")
        else { return nil }
        return HubConfig(hub: url, token: t)
    }()

    static let returnURL: URL? = info("ReturnURL").flatMap(URL.init(string:))

    private static func info(_ key: String) -> String? {
        let v = (Bundle.main.infoDictionary?[key] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        return v.isEmpty ? nil : v
    }
}
