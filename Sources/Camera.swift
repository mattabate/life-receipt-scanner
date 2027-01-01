import AVFoundation
import SwiftUI
import UIKit

struct CameraError: Error {}

/// The back camera and one photo output. All session work runs on its own
/// queue; `snap` hands back a JPEG small enough to send quickly.
final class Camera: NSObject, @unchecked Sendable, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "camera")
    private var configured = false
    private var pending: CheckedContinuation<Data, Error>?

    /// False when camera access is off.
    func start() async -> Bool {
        guard await AVCaptureDevice.requestAccess(for: .video) else { return false }
        queue.async { [self] in
            if !configured {
                configured = true
                session.beginConfiguration()
                session.sessionPreset = .photo
                if let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                   let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input) {
                    session.addInput(input)
                }
                if session.canAddOutput(output) { session.addOutput(output) }
                session.commitConfiguration()
            }
            if !session.isRunning { session.startRunning() }
        }
        return true
    }

    /// Turns the camera hardware off. A picture still being taken fails.
    func stop() {
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
            let c = pending
            pending = nil
            c?.resume(throwing: CameraError())
        }
    }

    func snap() async throws -> Data {
        let raw: Data = try await withCheckedThrowingContinuation { c in
            queue.async { [self] in
                guard pending == nil, session.isRunning else { c.resume(throwing: CameraError()); return }
                pending = c
                output.capturePhoto(with: AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg]), delegate: self)
            }
        }
        // The full-size JPEG is several MB; 0.6 keeps the print readable.
        return await Task.detached { UIImage(data: raw)?.jpegData(compressionQuality: 0.6) ?? raw }.value
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        queue.async { [self] in
            let c = pending
            pending = nil
            if let d = photo.fileDataRepresentation() { c?.resume(returning: d) } else { c?.resume(throwing: error ?? CameraError()) }
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.preview.session = session
        v.preview.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ v: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
