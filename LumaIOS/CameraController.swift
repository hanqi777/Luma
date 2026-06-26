import AVFoundation
import CoreImage
import UIKit

protocol CameraControllerDelegate: AnyObject {
    func cameraController(_ controller: CameraController, didOutput image: CIImage)
    func cameraController(_ controller: CameraController, didCapturePhoto image: CIImage)
    func cameraControllerShouldUsePreviewFrameForPhoto(_ controller: CameraController)
    func cameraController(_ controller: CameraController, didFail message: String)
    func cameraController(_ controller: CameraController, didChangeTorchAvailable isAvailable: Bool)
}

final class CameraController: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate {
    weak var delegate: CameraControllerDelegate?

    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.luma.camera-session")
    private let output = AVCaptureVideoDataOutput()
    private let photoOutput = AVCapturePhotoOutput()
    private var input: AVCaptureDeviceInput?
    private var position: AVCaptureDevice.Position = .back
    private var torchMode: AVCaptureDevice.TorchMode = .off
    private var zoomFactor: CGFloat = 1
    private let preferredMaxZoomFactor: CGFloat = 8

    var isRunning: Bool {
        session.isRunning
    }

    var isTorchOn: Bool {
        torchMode == .on
    }

    var isUsingFrontCamera: Bool {
        position == .front
    }

    var canToggleTorch: Bool {
        position == .back && input?.device.hasTorch == true
    }

    func currentZoomFactor() -> CGFloat {
        queue.sync {
            zoomFactor
        }
    }

    func currentExposureBias() -> Float {
        queue.sync {
            input?.device.exposureTargetBias ?? 0
        }
    }

    func exposureBiasRange() -> ClosedRange<Float> {
        queue.sync {
            guard let device = input?.device else { return 0...0 }
            return device.minExposureTargetBias...device.maxExposureTargetBias
        }
    }

    func setZoomFactor(_ factor: CGFloat) {
        queue.async {
            guard let device = self.input?.device else { return }
            self.applyZoomFactor(factor, on: device)
        }
    }

    func setExposureBias(_ bias: Float) {
        queue.async {
            guard let device = self.input?.device else { return }
            let clampedBias = min(max(bias, device.minExposureTargetBias), device.maxExposureTargetBias)
            do {
                try device.lockForConfiguration()
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.setExposureTargetBias(clampedBias)
                device.unlockForConfiguration()
            } catch {
                return
            }
        }
    }

    func focusAndExpose(at point: CGPoint) {
        queue.async {
            guard let device = self.input?.device else { return }

            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }

                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = point
                    if device.isFocusModeSupported(.autoFocus) {
                        device.focusMode = .autoFocus
                    } else if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                }

                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = point
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                }
            } catch {
                return
            }
        }
    }

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            guard let self else { return }
            if granted {
                self.queue.async {
                    self.configureIfNeeded()
                    self.session.startRunning()
                }
            } else {
                DispatchQueue.main.async {
                    self.delegate?.cameraController(self, didFail: "Camera permission was denied.")
                }
            }
        }
    }

    func stop() {
        queue.async {
            self.session.stopRunning()
        }
    }

    func flip() {
        position = position == .back ? .front : .back
        if position == .front {
            torchMode = .off
        }
        queue.async {
            self.configureSession(position: self.position)
        }
    }

    func toggleTorch() {
        queue.async {
            guard self.position == .back, let device = self.input?.device, device.hasTorch else {
                DispatchQueue.main.async {
                    self.delegate?.cameraController(self, didChangeTorchAvailable: false)
                }
                return
            }

            self.torchMode = self.torchMode == .on ? .off : .on
            do {
                try device.lockForConfiguration()
                if self.torchMode == .on {
                    try device.setTorchModeOn(level: min(AVCaptureDevice.maxAvailableTorchLevel, 0.75))
                } else {
                    device.torchMode = .off
                }
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.delegate?.cameraController(self, didChangeTorchAvailable: true)
                }
            } catch {
                self.torchMode = .off
                DispatchQueue.main.async {
                    self.delegate?.cameraController(self, didFail: "Flash is unavailable.")
                    self.delegate?.cameraController(self, didChangeTorchAvailable: false)
                }
            }
        }
    }

    func capturePhoto() {
        queue.async {
            guard self.session.isRunning else {
                DispatchQueue.main.async {
                    self.delegate?.cameraController(self, didFail: "Camera is not running.")
                }
                return
            }

            let codec: AVVideoCodecType = self.photoOutput.availablePhotoCodecTypes.contains(.hevc) ? .hevc : .jpeg
            let settings = AVCapturePhotoSettings(format: [
                AVVideoCodecKey: codec
            ])
            if self.photoOutput.isHighResolutionCaptureEnabled {
                settings.isHighResolutionPhotoEnabled = true
            }
            if #available(iOS 13.0, *) {
                settings.photoQualityPrioritization = .balanced
            } else {
                settings.isAutoStillImageStabilizationEnabled = true
            }
            if #available(iOS 16.0, *) {
                settings.maxPhotoDimensions = self.photoOutput.maxPhotoDimensions
            }

            guard let connection = self.photoOutput.connection(with: .video), connection.isActive else {
                DispatchQueue.main.async {
                    self.delegate?.cameraControllerShouldUsePreviewFrameForPhoto(self)
                }
                return
            }

            if connection.isVideoMirroringSupported {
                connection.isVideoMirrored = self.position == .front
            }
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }

            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func configureIfNeeded() {
        guard input == nil else { return }
        configureSession(position: position)
    }

    private func configureSession(position: AVCaptureDevice.Position) {
        session.beginConfiguration()
        if session.canSetSessionPreset(.photo) {
            session.sessionPreset = .photo
        } else if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        }

        if let input {
            session.removeInput(input)
        }

        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
            let nextInput = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(nextInput)
        else {
            session.commitConfiguration()
            DispatchQueue.main.async {
                self.delegate?.cameraController(self, didFail: "Camera is unavailable on this device.")
            }
            return
        }

        session.addInput(nextInput)
        input = nextInput
        zoomFactor = 1
        configureDeviceForSharpCapture(device)
        applyZoomFactor(zoomFactor, on: device)
        applyTorchIfPossible(on: device)

        if output.sampleBufferDelegate == nil {
            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            output.alwaysDiscardsLateVideoFrames = false
            output.setSampleBufferDelegate(self, queue: queue)
            if session.canAddOutput(output) {
                session.addOutput(output)
            }
        }

        if photoOutput.connections.isEmpty, session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.isHighResolutionCaptureEnabled = true
            if #available(iOS 13.0, *) {
                photoOutput.maxPhotoQualityPrioritization = .balanced
            }
        }

        if let connection = output.connection(with: .video) {
            if connection.isVideoMirroringSupported {
                connection.isVideoMirrored = position == .front
            }
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
        }

        if let connection = photoOutput.connection(with: .video) {
            if connection.isVideoMirroringSupported {
                connection.isVideoMirrored = position == .front
            }
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
        }

        session.commitConfiguration()
        DispatchQueue.main.async {
            self.delegate?.cameraController(self, didChangeTorchAvailable: device.hasTorch && position == .back)
        }
    }

    private func applyTorchIfPossible(on device: AVCaptureDevice) {
        guard device.hasTorch else {
            torchMode = .off
            return
        }

        do {
            try device.lockForConfiguration()
            device.torchMode = position == .back ? torchMode : .off
            device.unlockForConfiguration()
        } catch {
            torchMode = .off
        }
    }

    private func configureDeviceForSharpCapture(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }
            if device.isLowLightBoostSupported {
                device.automaticallyEnablesLowLightBoostWhenAvailable = false
            }
            device.isSubjectAreaChangeMonitoringEnabled = true
            device.unlockForConfiguration()
        } catch {
            return
        }
    }

    private func applyZoomFactor(_ factor: CGFloat, on device: AVCaptureDevice) {
        let maxZoomFactor = max(1, min(device.activeFormat.videoMaxZoomFactor, preferredMaxZoomFactor))
        let clampedFactor = min(max(factor, 1), maxZoomFactor)

        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = clampedFactor
            device.unlockForConfiguration()
            zoomFactor = clampedFactor
        } catch {
            return
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let image = CIImage(cvPixelBuffer: pixelBuffer)
        delegate?.cameraController(self, didOutput: image)
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        if let error {
            DispatchQueue.main.async {
                self.delegate?.cameraController(self, didFail: error.localizedDescription)
            }
            return
        }

        guard
            let data = photo.fileDataRepresentation(),
            let image = CIImage(data: data, options: [.applyOrientationProperty: true])
        else {
            DispatchQueue.main.async {
                self.delegate?.cameraController(self, didFail: "Photo capture failed.")
            }
            return
        }

        DispatchQueue.main.async {
            self.delegate?.cameraController(self, didCapturePhoto: image)
        }
    }
}
