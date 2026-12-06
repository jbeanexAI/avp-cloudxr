import AVFoundation
import CoreVideo
import OSLog

/// Streams the Persona virtual camera to the desktop face tracker through FaceCaptureServer (port 9960, Bonjour
/// _alvrface._tcp, MJPEG). Faces are analyzed on the PC, so frames are only published here.
final class PersonaCamera: NSObject, @unchecked Sendable {
    static let shared = PersonaCamera()

    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "avpstream.persona.session")
    private let outputQueue = DispatchQueue(label: "avpstream.persona.output")
    private var configured = false
    private var frameIndex = 0

    func start() {
        FaceCaptureServer.shared.start()
        Task {
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                Logger.app.error("Camera access denied; face tracking is off")
                return
            }
            sessionQueue.async {
                self.configureIfNeeded()
                if !self.session.isRunning {
                    self.session.startRunning()
                }
            }
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
        FaceCaptureServer.shared.stop()
    }

    private func configureIfNeeded() {
        guard !configured else { return }
        configured = true
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else {
            Logger.app.error("No Persona camera")
            return
        }
        session.addInput(input)
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        // Mirrored like ALVR Face's stream; the desktop tracker un-mirrors by default.
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.isVideoMirrored = true
        }
        output.setSampleBufferDelegate(self, queue: outputQueue)
    }
}

extension PersonaCamera: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        frameIndex += 1
        FaceCaptureServer.shared.publish(pixelBuffer: pixelBuffer, frameIndex: frameIndex, state: [
            "frame_index": frameIndex,
            "unix_time": Date().timeIntervalSince1970,
            "image_width": CVPixelBufferGetWidth(pixelBuffer),
            "image_height": CVPixelBufferGetHeight(pixelBuffer),
            "mirrored": true,
            "analysis": "desktop",
        ])
    }
}
