import Foundation
import UIKit

/// Why a scan did not go, short enough for the line under the picture.
struct SendError: Error {
    let why: String
}

/// One scan straight to the hub, no outbox. A send that fails leaves the
/// picture on screen with the reason, and Send tries again.
enum Drop {
    /// POST /api/v1/drop, multipart: one "page", maybe "voice" and "note". It
    /// asks iOS for time to finish, so leaving the app right after Send does
    /// not cut the upload off.
    @MainActor
    static func send(page: Data, voice: URL?, note: String?, _ cfg: HubConfig) async throws {
        let bg = UIApplication.shared.beginBackgroundTask(withName: "scan")
        defer { if bg != .invalid { UIApplication.shared.endBackgroundTask(bg) } }
        let boundary = "scan-" + UUID().uuidString
        var body = Data()
        func part(_ name: String, filename: String? = nil, type: String? = nil, _ data: Data) {
            var h = "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\""
            if let filename { h += "; filename=\"\(filename)\"" }
            h += "\r\n"
            if let type { h += "Content-Type: \(type)\r\n" }
            body.append(Data((h + "\r\n").utf8))
            body.append(data)
            body.append(Data("\r\n".utf8))
        }
        part("page", filename: "page.jpg", type: "image/jpeg", page)
        if let voice, let v = try? Data(contentsOf: voice), !v.isEmpty {
            part("voice", filename: "voice.m4a", type: "audio/mp4", v)
        }
        if let note { part("note", Data(note.utf8)) }
        body.append(Data("--\(boundary)--\r\n".utf8))

        var req = URLRequest(url: cfg.hub.appendingPathComponent("api/v1/drop"))
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("Bearer \(cfg.token)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let data: Data, resp: URLResponse
        do {
            (data, resp) = try await URLSession.shared.upload(for: req, from: body)
        } catch let e as URLError {
            throw SendError(why: offline(e))
        }
        guard let code = (resp as? HTTPURLResponse)?.statusCode else { throw SendError(why: "No answer") }
        if (200..<300).contains(code) { return }
        let said = (try? JSONDecoder().decode([String: String].self, from: data))?["error"] ?? ""
        throw SendError(why: "Hub said \(code)" + (said.isEmpty ? "" : ": " + said))
    }

    private static func offline(_ e: URLError) -> String {
        switch e.code {
        case .notConnectedToInternet: "No internet"
        case .timedOut: "The hub didn't answer"
        case .cannotFindHost, .dnsLookupFailed: "Can't find the hub. Is the VPN on?"
        case .cannotConnectToHost: "The hub refused the connection"
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate: "The hub's certificate failed"
        default: e.localizedDescription
        }
    }
}
