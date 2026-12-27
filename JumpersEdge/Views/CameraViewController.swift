//
//  CameraViewController.swift
//  JumpersEdge
//

import UIKit
import AVFoundation
import os

class CameraViewController: UIViewController {

    /// Called as soon as a recording is complete, while the camera is still showing.
    var onFileReady: ((URL) -> Void)?
    /// Called for the same recording once the camera has closed.
    var onVideoRecorded: ((URL) -> Void)?

    private let session = AVCaptureSession()
    /// Starting and stopping block, so they run here, in order, off the main thread.
    private let sessionQueue = DispatchQueue(label: "JumpersEdge.camera.session")
    private var movieOutput = AVCaptureMovieFileOutput()
    private var previewLayer: AVCaptureVideoPreviewLayer!
    private var selectedFrameRate: Int = 60
    private var recordingState = RecordingState()
    private var cameraFailed = false        // setup failed, so waiting won't help
    private var isCancelling = false
    private var isOnScreen = false
    private var awakeToken: ScreenAwake.Token?
    private var supports120fps = false
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var previewRotationObservation: NSKeyValueObservation?

    /// Longest shutter time auto-exposure may use. At the default (up to 1/60s
    /// at 60fps) a sprinter's ankles smear across the frame and Vision can't
    /// place them. Auto-exposure raises ISO to compensate; shorten this for
    /// outdoor-only use, lengthen it if indoor footage comes out too dark.
    private static let maxExposureDuration = CMTime(value: 1, timescale: 250)

    // MARK: - Controls

    private let recordButton = UIButton()
    private let fpsToggle = UISegmentedControl(items: ["60fps", "120fps"])
    private let cancelButton = UIButton(type: .system)
    private let fpsUnavailableLabel = UILabel()
    private let cameraUnavailableLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppColors.surfaceContainerLowest
        requestPermissionsAndSetup()
        setupControls()
        observeSessionInterruptions()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isOnScreen = true
        awakeToken = ScreenAwake.shared.keepAwake()
        // On first appearance the session isn't configured yet; it starts
        // once setup finishes.
        if !session.inputs.isEmpty { startSession() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isOnScreen = false
        awakeToken = nil
        stopSession()
    }

    private func startSession() {
        let session = session
        sessionQueue.async { session.startRunning() }
    }

    private func stopSession() {
        let session = session
        sessionQueue.async { session.stopRunning() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    // MARK: - Permissions

    private func requestPermissionsAndSetup() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] videoGranted in
            guard videoGranted else {
                DispatchQueue.main.async { self?.showPermissionDeniedAlert() }
                return
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.setupSession()
                self.setupPreview()
                // Skip if the coach already left the screen.
                if self.isOnScreen { self.startSession() }
            }
        }
    }

    private func showPermissionDeniedAlert() {
        let alert = UIAlertController(
            title: "Camera Access Required",
            message: "Please enable camera access in Settings to record jumps.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Open Settings", style: .default) { _ in
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
            self?.dismiss(animated: true)
        })
        present(alert, animated: true)
    }

    // MARK: - Session Setup

    private func setupSession() {
        session.beginConfiguration()
        session.sessionPreset = .hd1920x1080

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera,
                                                    for: .video,
                                                    position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            cameraFailed = true
            return
        }

        session.addInput(input)

        if session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
        } else {
            cameraFailed = true
        }

        supports120fps = bestFormat(for: device, fps: 120) != nil
        updateFrameRateAvailability()

        configureFrameRate(device: device, fps: 60)
        session.commitConfiguration()
    }

    /// The 1080p format that reaches `fps` with the least headroom. Formats built
    /// for higher rates trade away image quality, and larger ones slow analysis.
    private func bestFormat(for device: AVCaptureDevice, fps: Int) -> AVCaptureDevice.Format? {
        func maxRate(_ format: AVCaptureDevice.Format) -> Double {
            format.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
        }
        return device.formats
            .filter {
                let dims = CMVideoFormatDescriptionGetDimensions($0.formatDescription)
                return dims.width == 1920 && dims.height == 1080 && maxRate($0) >= Double(fps)
            }
            .min { maxRate($0) < maxRate($1) }
    }

    /// The camera is set up after the controls, so this runs again once its
    /// capabilities are known.
    private func updateFrameRateAvailability() {
        fpsToggle.setEnabled(supports120fps, forSegmentAt: 1)
        fpsUnavailableLabel.isHidden = supports120fps
    }

    private func configureFrameRate(device: AVCaptureDevice, fps: Int) {
        guard let best = bestFormat(for: device, fps: fps) else { return }

        do {
            try device.lockForConfiguration()
            device.activeFormat = best
            device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
            device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
            limitExposureDuration(device: device)
            device.unlockForConfiguration()
        } catch {
            Logger.camera.error("Frame rate configuration failed: \(error.localizedDescription)")
        }
    }

    /// Caps auto-exposure's shutter time to reduce motion blur. Must be called
    /// while the device is locked for configuration and after `activeFormat` is
    /// set, because changing the format resets the cap.
    private func limitExposureDuration(device: AVCaptureDevice) {
        let format = device.activeFormat
        // Setting a value outside the format's supported range raises an
        // Objective-C exception, which Swift can't catch, so clamp.
        device.activeMaxExposureDuration = CMTimeMaximum(
            format.minExposureDuration,
            CMTimeMinimum(Self.maxExposureDuration, format.maxExposureDuration)
        )
    }

    // MARK: - Preview

    private func setupPreview() {
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.frame = view.bounds
        view.layer.insertSublayer(previewLayer, at: 0)
        setupRotationCoordinator()
    }

    // MARK: - Rotation

    /// Uses RotationCoordinator (gravity-based) instead of UIDevice orientation,
    /// which reports faceUp/faceDown/unknown when the iPad is flat or tilted
    /// down — common when filming a runway from stands — leaving the recorded
    /// file's rotation metadata wrong and breaking body-pose detection.
    private func setupRotationCoordinator() {
        guard let device = (session.inputs.first as? AVCaptureDeviceInput)?.device else { return }

        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        rotationCoordinator = coordinator

        previewRotationObservation = coordinator.observe(
            \.videoRotationAngleForHorizonLevelPreview,
            options: [.initial, .new]
        ) { [weak self] coordinator, _ in
            let angle = coordinator.videoRotationAngleForHorizonLevelPreview
            DispatchQueue.main.async {
                guard let connection = self?.previewLayer?.connection,
                      connection.isVideoRotationAngleSupported(angle) else { return }
                connection.videoRotationAngle = angle
            }
        }
    }

    // MARK: - Controls Setup

    private func setupControls() {
        // Record button
        recordButton.translatesAutoresizingMaskIntoConstraints = false
        recordButton.backgroundColor = AppColors.error
        recordButton.layer.cornerRadius = 36
        recordButton.layer.borderWidth = 4
        recordButton.layer.borderColor = UIColor.white.cgColor
        recordButton.addTarget(self, action: #selector(toggleRecording), for: .touchUpInside)
        view.addSubview(recordButton)

        // FPS toggle
        fpsToggle.translatesAutoresizingMaskIntoConstraints = false
        fpsToggle.selectedSegmentIndex = 0
        fpsToggle.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        fpsToggle.selectedSegmentTintColor = .white
        let normalAttr: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor.white]
        let selectedAttr: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor.black]
        fpsToggle.setTitleTextAttributes(normalAttr, for: .normal)
        fpsToggle.setTitleTextAttributes(selectedAttr, for: .selected)
        fpsToggle.addTarget(self, action: #selector(switchFrameRate(_:)), for: .valueChanged)
        view.addSubview(fpsToggle)

        // 120fps unavailable label
        fpsUnavailableLabel.translatesAutoresizingMaskIntoConstraints = false
        fpsUnavailableLabel.text = "120fps not available on this device"
        fpsUnavailableLabel.font = .systemFont(ofSize: 12)
        fpsUnavailableLabel.textColor = UIColor.white.withAlphaComponent(0.7)
        view.addSubview(fpsUnavailableLabel)
        updateFrameRateAvailability()

        // Cancel button
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.setTitle("Cancel", for: .normal)
        cancelButton.setTitleColor(.white, for: .normal)
        cancelButton.titleLabel?.font = .systemFont(ofSize: 18, weight: .medium)
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        view.addSubview(cancelButton)

        // Explains why recording is blocked while the camera is interrupted
        cameraUnavailableLabel.translatesAutoresizingMaskIntoConstraints = false
        cameraUnavailableLabel.font = .systemFont(ofSize: 17, weight: .medium)
        cameraUnavailableLabel.textColor = .white
        cameraUnavailableLabel.textAlignment = .center
        cameraUnavailableLabel.numberOfLines = 0
        cameraUnavailableLabel.isHidden = true
        view.addSubview(cameraUnavailableLabel)

        NSLayoutConstraint.activate([
            cameraUnavailableLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            cameraUnavailableLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            cameraUnavailableLabel.widthAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.widthAnchor, constant: -64),

            recordButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            recordButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
            recordButton.widthAnchor.constraint(equalToConstant: 72),
            recordButton.heightAnchor.constraint(equalToConstant: 72),

            fpsToggle.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            fpsToggle.bottomAnchor.constraint(equalTo: recordButton.topAnchor, constant: -24),
            fpsToggle.widthAnchor.constraint(equalToConstant: 200),

            fpsUnavailableLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            fpsUnavailableLabel.topAnchor.constraint(equalTo: fpsToggle.bottomAnchor, constant: 6),

            cancelButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            cancelButton.centerYAnchor.constraint(equalTo: recordButton.centerYAnchor),
        ])
    }

    // MARK: - Actions

    @objc private func switchFrameRate(_ sender: UISegmentedControl) {
        guard !movieOutput.isRecording else { return }
        selectedFrameRate = sender.selectedSegmentIndex == 0 ? 60 : 120
        guard let device = (session.inputs.first as? AVCaptureDeviceInput)?.device else { return }
        session.beginConfiguration()
        configureFrameRate(device: device, fps: selectedFrameRate)
        session.commitConfiguration()
    }

    @objc private func toggleRecording() {
        if movieOutput.isRecording {
            movieOutput.stopRecording()
            recordingState.stop()
            updateRecordingUI(isRecording: false)
        } else {
            guard recordingState.canStart else { return }

            // startRecording raises an Objective-C exception, which Swift can't
            // catch, so the app would crash, when the video
            // connection isn't live — before setup finishes or while interrupted.
            guard let movieConnection = movieOutput.connection(with: .video),
                  movieConnection.isActive,
                  movieConnection.isEnabled else {
                showNotReadyAlert()
                return
            }

            VideoStorage.prepareDirectory()
            let url = VideoStorage.directory.appendingPathComponent("jump_\(UUID().uuidString).mov")

            // Ensure the recorded video has the correct orientation before starting.
            // The angle is fixed for the duration of the recording so the file's
            // rotation metadata stays consistent even if the iPad rotates mid-jump.
            if let coordinator = rotationCoordinator {
                let angle = coordinator.videoRotationAngleForHorizonLevelCapture
                if movieConnection.isVideoRotationAngleSupported(angle) {
                    movieConnection.videoRotationAngle = angle
                }
            }

            recordingState.start()
            AthleteStore.shared.recordingWillStart(at: url)
            movieOutput.startRecording(to: url, recordingDelegate: self)
            updateRecordingUI(isRecording: true)
        }
    }

    private func updateRecordingUI(isRecording: Bool) {
        if isRecording {
            recordButton.backgroundColor = AppColors.error.withAlphaComponent(0.6)
            recordButton.layer.cornerRadius = 8
            fpsToggle.isUserInteractionEnabled = false
            fpsUnavailableLabel.isHidden = true
        } else {
            recordButton.backgroundColor = AppColors.error
            recordButton.layer.cornerRadius = 36
            fpsToggle.isUserInteractionEnabled = true
            fpsUnavailableLabel.isHidden = supports120fps
        }
        updateRecordButtonAvailability()
    }

    private func updateRecordButtonAvailability() {
        recordButton.isEnabled = recordingState.canTapRecord
        recordButton.alpha = recordingState.canTapRecord ? 1.0 : 0.4
    }

    private func showNotReadyAlert() {
        let authorization = AVCaptureDevice.authorizationStatus(for: .video)
        if authorization == .denied || authorization == .restricted {
            showMessage("Jumpers Edge isn't allowed to use the camera. Turn on camera access for it in the Settings app.",
                        title: "Camera Access Is Off")
        } else if cameraFailed {
            showMessage("This iPad's camera couldn't be started, so recording isn't possible. Tap Cancel and open this screen again. If that doesn't help, restart the iPad.",
                        title: "Camera Unavailable")
        } else {
            showMessage("The camera isn't ready to record yet. Try again in a moment.",
                        title: "Camera Not Ready")
        }
    }

    @objc private func cancelTapped() {
        if recordingState.isFileOpen {
            // Teardown happens in fileOutput(_:didFinishRecordingTo:)
            isCancelling = true
            if !recordingState.isFinalizing {
                movieOutput.stopRecording()
                recordingState.stop()
                updateRecordingUI(isRecording: false)
            }
        } else {
            dismiss(animated: true)     // viewWillDisappear stops the session
        }
    }

    // MARK: - Interruptions

    /// The camera can be taken away mid-session: iPad multitasking (Split View,
    /// Slide Over, Stage Manager), another app using the camera, or overheating.
    /// While that lasts, show why and block recording.
    private func observeSessionInterruptions() {
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(sessionWasInterrupted(_:)),
                                               name: AVCaptureSession.wasInterruptedNotification,
                                               object: session)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(sessionInterruptionEnded(_:)),
                                               name: AVCaptureSession.interruptionEndedNotification,
                                               object: session)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(sessionRuntimeError(_:)),
                                               name: AVCaptureSession.runtimeErrorNotification,
                                               object: session)
    }

    /// The session has stopped by itself. A media-services reset is recoverable by
    /// starting it again; for anything else, explain why the preview froze.
    @objc private nonisolated func sessionRuntimeError(_ notification: Notification) {
        let error = notification.userInfo?[AVCaptureSessionErrorKey] as? NSError
        let wasReset = error?.domain == AVFoundationErrorDomain
            && error?.code == AVError.Code.mediaServicesWereReset.rawValue
        Logger.camera.error("Camera session error: \(error?.localizedDescription ?? "unknown")")
        DispatchQueue.main.async {
            if wasReset {
                if self.isOnScreen { self.startSession() }
            } else {
                self.setCameraUnavailableMessage("The camera stopped working. Tap Cancel and open this screen again. If that doesn't help, restart the iPad.")
            }
        }
    }

    // AVFoundation doesn't promise these arrive on the main thread.
    @objc private nonisolated func sessionWasInterrupted(_ notification: Notification) {
        let reason = (notification.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int)
            .flatMap(AVCaptureSession.InterruptionReason.init(rawValue:))
        let message = Self.interruptionMessage(for: reason)
        DispatchQueue.main.async {
            self.setCameraUnavailableMessage(message)
        }
    }

    @objc private nonisolated func sessionInterruptionEnded(_ notification: Notification) {
        DispatchQueue.main.async {
            self.setCameraUnavailableMessage(nil)
        }
    }

    private nonisolated static func interruptionMessage(for reason: AVCaptureSession.InterruptionReason?) -> String {
        switch reason {
        case .videoDeviceNotAvailableWithMultipleForegroundApps:
            return "The camera isn't available while Jumpers Edge shares the screen with other apps. Make it full screen to record."
        case .videoDeviceInUseByAnotherClient:
            return "The camera is being used by another app."
        case .videoDeviceNotAvailableDueToSystemPressure:
            return "The camera paused because the iPad is too hot. Let it cool down, then try again."
        default:
            return "The camera is temporarily unavailable."
        }
    }

    /// Pass nil once the camera is available again.
    private func setCameraUnavailableMessage(_ message: String?) {
        cameraUnavailableLabel.text = message
        cameraUnavailableLabel.isHidden = message == nil
        recordingState.isCameraAvailable = message == nil
        updateRecordButtonAvailability()
    }
}

// MARK: - RecordingState

/// Decides when Record can be tapped. After Stop, the file takes a moment to
/// finish, and a recording started meanwhile would be lost. AVFoundation always
/// reports the end of every recording it starts, which calls `finish`.
nonisolated struct RecordingState {
    var isCameraAvailable = true
    private(set) var isFileOpen = false
    private(set) var isFinalizing = false

    var canStart: Bool { isCameraAvailable && !isFileOpen }
    /// Stays true while recording, because the same button stops it.
    var canTapRecord: Bool { isCameraAvailable && !isFinalizing }

    mutating func start() { isFileOpen = true }
    mutating func stop() { isFinalizing = true }
    mutating func finish() {
        isFileOpen = false
        isFinalizing = false
    }
}

// MARK: - AVCaptureFileOutputRecordingDelegate

extension CameraViewController: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput,
                    didFinishRecordingTo url: URL,
                    from connections: [AVCaptureConnection],
                    error: Error?) {
        // An error doesn't always mean the clip is lost: when recording is cut
        // short (app backgrounded, camera interrupted, storage nearly full),
        // AVFoundation still finalizes a playable file and says so in userInfo.
        let recordingIsUsable: Bool = {
            guard let error else { return true }
            return (error as NSError).userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? false
        }()

        if recordingIsUsable {
            session.stopRunning()
        }
        DispatchQueue.main.async {
            self.recordingState.finish()
            self.updateRecordingUI(isRecording: false)
            if !recordingIsUsable && !self.isCancelling {
                // Stay on the camera so the coach can record again right away.
                try? FileManager.default.removeItem(at: url)
                AthleteStore.shared.recordingDidEnd(at: url)
                self.showMessage("\(error?.localizedDescription ?? "The video couldn't be saved.")\n\nPlease try again.",
                                 title: "Recording Failed")
                return
            }
            if self.isCancelling {
                try? FileManager.default.removeItem(at: url)
            } else {
                self.onFileReady?(url)
            }
            AthleteStore.shared.recordingDidEnd(at: url)
            self.dismiss(animated: true) {
                if !self.isCancelling { self.onVideoRecorded?(url) }
            }
        }
    }
}
