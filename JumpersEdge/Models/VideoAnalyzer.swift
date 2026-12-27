//
//  VideoAnalyzer.swift
//  JumpersEdge
//

import AVFoundation
import Vision
import UIKit

nonisolated enum VideoAnalysisError: LocalizedError {
    case cannotReadAsset
    case noVideoTrack
    case cannotCreateReader
    case noBodyDetected(usableFrames: Int, framesWithPerson: Int, totalFrames: Int)
    case insufficientFrames

    var errorDescription: String? {
        switch self {
        case .cannotReadAsset: return "Cannot read the video file."
        case .noVideoTrack: return "No video track found in file."
        case .cannotCreateReader: return "Cannot create video reader."
        case let .noBodyDetected(usableFrames, framesWithPerson, totalFrames):
            if framesWithPerson == 0 {
                return "No person was detected in the video. Make sure the athlete is in frame and well lit."
            }
            return "The athlete's hips were only clearly visible in \(usableFrames) of \(totalFrames) frames. Keep the athlete's whole body in frame, film from the side, and hold the iPad still."
        case .insufficientFrames: return "The video is too short to analyze. Record the whole run-up, from the start until the athlete passes the board."
        }
    }
}

// `nonisolated` is required: the target defaults every type to @MainActor
// (SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor), so without it the whole
// frame-by-frame Vision loop runs on the main thread and freezes the UI.
/// Measures the approach in a recorded video.
///
/// Every frame is read with AVAssetReader and passed to Vision's 2D body-pose
/// detector. Each person whose hips are found becomes a PoseSample, and
/// ApproachMetrics picks the athlete and measures the run.
///
/// Coordinates: Vision reports points from 0 to 1 with the origin at the bottom
/// left of the upright image. They are converted to pixels with the origin at the
/// top left, the same space the coach's runway marks use.
///
/// Limits: the iPad must stay still and film side-on, and there is no lens or
/// perspective correction (see RunwayCalibration).
nonisolated final class VideoAnalyzer {

    typealias ProgressHandler = (Float) -> Void
    typealias CompletionHandler = (Result<JumpAnalysis, Error>) -> Void

    /// Fewer readable frames than this can't hold a measurable run.
    private static let minimumFrameCount = 10
    /// Vision's confidence (0 to 1) below which a joint is ignored.
    private static let minimumJointConfidence: Float = 0.3

    /// Analyzes a video in the background. `progress` (0 to 1) and `completion`
    /// are always called on the main queue. Nothing is saved.
    func analyze(videoURL: URL,
                 calibration: RunwayCalibration,
                 progress: @escaping ProgressHandler,
                 completion: @escaping CompletionHandler) {

        Task.detached(priority: .userInitiated) { [weak self] in
            await self?.performAnalysis(
                videoURL: videoURL,
                calibration: calibration,
                progress: progress,
                completion: completion
            )
        }
    }

    // MARK: - Analysis Pipeline

    @concurrent
    private func performAnalysis(videoURL: URL,
                                 calibration: RunwayCalibration,
                                 progress: @escaping ProgressHandler,
                                 completion: @escaping CompletionHandler) async {

        let asset = AVURLAsset(url: videoURL)

        guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first else {
            DispatchQueue.main.async { completion(.failure(VideoAnalysisError.noVideoTrack)) }
            return
        }

        let preferredTransform = (try? await videoTrack.load(.preferredTransform)) ?? .identity
        let videoOrientation = FrameGeometry.orientation(from: preferredTransform)

        let fps = (try? await videoTrack.load(.nominalFrameRate)) ?? 0
        guard fps > 0 else {
            DispatchQueue.main.async { completion(.failure(VideoAnalysisError.cannotReadAsset)) }
            return
        }

        let duration = CMTimeGetSeconds((try? await asset.load(.duration)) ?? .zero)
        // The nominal rate only estimates the frame count, for progress and to turn
        // away very short clips. Speeds use each frame's own timestamp.
        let estimatedFrameCount = Int(duration * Double(fps))
        guard estimatedFrameCount > Self.minimumFrameCount else {
            DispatchQueue.main.async { completion(.failure(VideoAnalysisError.insufficientFrames)) }
            return
        }

        // Set up AVAssetReader
        let outputSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]

        guard let reader = try? AVAssetReader(asset: asset) else {
            DispatchQueue.main.async { completion(.failure(VideoAnalysisError.cannotCreateReader)) }
            return
        }

        let trackOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: outputSettings)
        trackOutput.alwaysCopiesSampleData = false
        reader.add(trackOutput)
        reader.startReading()

        var frames: [[PoseSample]] = []   // everyone usable, per frame
        var frameIndex = 0
        var framesWithPerson = 0        // frames where anyone was detected, for the error message

        // Reuse request across frames — only the handler needs to be per-frame
        let poseRequest = VNDetectHumanBodyPoseRequest()

        // Extract body pose from each frame
        while let sampleBuffer = trackOutput.copyNextSampleBuffer() {
            // Drain Vision's per-frame temporaries each iteration instead of
            // letting them accumulate for the length of the video.
            autoreleasepool {
                // When the frame appears in the video, not wall-clock time.
                let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)

                guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

                let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer,
                                                    orientation: videoOrientation,
                                                    options: [:])

                do {
                    try handler.perform([poseRequest])
                } catch {
                    return
                }

                // Vision's points are relative to the upright image.
                let frameSize = CGSize(width: CVPixelBufferGetWidth(pixelBuffer),
                                       height: CVPixelBufferGetHeight(pixelBuffer))
                let size = FrameGeometry.uprightSize(ofFrame: frameSize, orientation: videoOrientation)

                let observations = poseRequest.results ?? []
                if !observations.isEmpty { framesWithPerson += 1 }
                let people = observations.compactMap {
                    makeSample(from: $0, at: CMTimeGetSeconds(presentationTime), imageSize: size)
                }
                if !people.isEmpty { frames.append(people) }
            }

            frameIndex += 1
            if frameIndex % 5 == 0 {
                let p = Float(frameIndex) / Float(estimatedFrameCount)
                DispatchQueue.main.async { progress(min(p, 0.99)) }
            }
        }

        // copyNextSampleBuffer() also returns nil when decoding fails partway
        // through; report that instead of blaming body detection.
        guard reader.status != .failed else {
            DispatchQueue.main.async { completion(.failure(VideoAnalysisError.cannotReadAsset)) }
            return
        }

        guard frames.count >= Self.minimumFrameCount else {
            let error = VideoAnalysisError.noBodyDetected(usableFrames: frames.count,
                                                          framesWithPerson: framesWithPerson,
                                                          totalFrames: frameIndex)
            DispatchQueue.main.async { completion(.failure(error)) }
            return
        }

        let track = ApproachMetrics.athleteTrack(in: frames, calibration: calibration)
        let approach: ApproachResult
        do {
            approach = try ApproachMetrics.measure(track, calibration: calibration)
        } catch {
            DispatchQueue.main.async { completion(.failure(error)) }
            return
        }

        let result = JumpAnalysis(
            approachSpeed: approach.boardSpeed ?? 0,
            topSpeed: approach.topSpeed,
            strideLength: approach.strideLength,
            strideVariation: approach.strideVariation,
            videoURL: videoURL
        )

        DispatchQueue.main.async {
            progress(1.0)
            completion(.success(result))
        }
    }

    // MARK: - Pose Helpers

    /// Converts one person to pixel positions (top-left origin), or nil if
    /// their hips weren't detected. Ankles only matter for stride length.
    private func makeSample(from observation: VNHumanBodyPoseObservation,
                            at time: Double,
                            imageSize: CGSize) -> PoseSample? {
        func point(_ joint: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
            guard let point = try? observation.recognizedPoint(joint),
                  point.confidence > Self.minimumJointConfidence else { return nil }
            return FrameGeometry.pixelPoint(fromVision: point.location, imageSize: imageSize)
        }
        guard let hips = point(.root) else { return nil }
        return PoseSample(time: time, hips: hips,
                          leftAnkle: point(.leftAnkle), rightAnkle: point(.rightAnkle))
    }
}
