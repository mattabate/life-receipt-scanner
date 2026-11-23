import Foundation

struct SendError: Error {}

/// Scans not sent yet, on disk so none is lost off Tailscale or when the app
/// is closed: one folder per scan (page-000.jpg, maybe voice.m4a and
/// note.txt), named by its time. `flush` sends oldest first, deletes each
/// once the hub took it, and stops at the first failure with the rest kept.
actor Outbox {
    let dir = URL.applicationSupportDirectory.appendingPathComponent("Outbox", isDirectory: true)
    private var flushing = false

    init() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func add(page: Data, voice: URL?, note: String?) {
        let d = dir.appendingPathComponent(String(Int(Date().timeIntervalSince1970 * 1000)), isDirectory: true)
        let fm = FileManager.default
        let part = dir.appendingPathComponent(".part-" + d.lastPathComponent, isDirectory: true)
        try? fm.createDirectory(at: part, withIntermediateDirectories: true)
        try? page.write(to: part.appendingPathComponent("page-000.jpg"))
        if let voice { try? fm.moveItem(at: voice, to: part.appendingPathComponent("voice.m4a")) }
        if let note { try? Data(note.utf8).write(to: part.appendingPathComponent("note.txt")) }
        // Whole or not at all: a scan is only seen once its folder is renamed in.
        try? fm.moveItem(at: part, to: d)
    }

    var waiting: Int { scans().count }

    /// How many went; 0 at once if a flush is already running.
    func flush(_ cfg: HubConfig) async -> Int {
        guard !flushing else { return 0 }
        flushing = true
        defer { flushing = false }
        var sent = 0
        for d in scans() {
            do { try await send(d, cfg) } catch { break }
            try? FileManager.default.removeItem(at: d)
            sent += 1
        }
        return sent
    }

    private func scans() -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { !$0.hasPrefix(".") }.sorted().map { dir.appendingPathComponent($0, isDirectory: true) }
    }

    /// POST /api/v1/drop, multipart: "page" parts, maybe "voice" and "note".
    private func send(_ d: URL, _ cfg: HubConfig) async throws {
        let fm = FileManager.default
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
        let files = ((try? fm.contentsOfDirectory(atPath: d.path)) ?? []).sorted()
        for f in files where f.hasPrefix("page-") {
            part("page", filename: "page.jpg", type: "image/jpeg", try Data(contentsOf: d.appendingPathComponent(f)))
        }
        if let v = try? Data(contentsOf: d.appendingPathComponent("voice.m4a")) {
            part("voice", filename: "voice.m4a", type: "audio/mp4", v)
        }
        if let n = try? Data(contentsOf: d.appendingPathComponent("note.txt")) {
            part("note", n)
        }
        body.append(Data("--\(boundary)--\r\n".utf8))

        var req = URLRequest(url: cfg.hub.appendingPathComponent("api/v1/drop"))
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("Bearer \(cfg.token)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let (_, resp) = try await URLSession.shared.upload(for: req, from: body)
        guard let code = (resp as? HTTPURLResponse)?.statusCode, (200..<300).contains(code) else { throw SendError() }
    }
}
