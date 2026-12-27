//
//  AnalysisFlow.swift
//  JumpersEdge
//
//  Marking and analyzing a recording, shared by the main screen (new recordings)
//  and the athlete page (recordings kept for later).
//

import UIKit
import AVKit

/// The part of VideoAnalyzer used here, so tests can replace it.
nonisolated protocol ApproachAnalyzing {
    func analyze(videoURL: URL,
                 calibration: RunwayCalibration,
                 progress: @escaping (Float) -> Void,
                 completion: @escaping (Result<JumpAnalysis, Error>) -> Void)
}

extension VideoAnalyzer: ApproachAnalyzing {}

/// Asks for the runway marks, analyzes the video, saves the result and shows it.
/// The recording must already be linked to the athlete.
final class AnalysisFlow {

    private weak var presenter: UIViewController?
    private let analyzer: ApproachAnalyzing
    private let store: AthleteStore
    private let screenAwake: ScreenAwake

    /// The defaults are the app's own; tests replace them.
    init(presenter: UIViewController,
         analyzer: ApproachAnalyzing = VideoAnalyzer(),
         store: AthleteStore = .shared,
         screenAwake: ScreenAwake = .shared) {
        self.presenter = presenter
        self.analyzer = analyzer
        self.store = store
        self.screenAwake = screenAwake
    }

    /// `isNewRecording` asks whether to keep the video if the coach cancels.
    func start(videoURL: URL, athleteID: UUID, isNewRecording: Bool) {
        let marks = MarkRunwayViewController(videoURL: videoURL)
        marks.onFinish = { [weak self] calibration in
            guard let self else { return }
            if let calibration {
                self.analyze(videoURL: videoURL, athleteID: athleteID, calibration: calibration)
            } else if isNewRecording {
                self.showKeepVideoAlert(title: "Not Analyzed",
                                        message: "Keep the video? You can analyze it later from the athlete's page.",
                                        videoURL: videoURL,
                                        athleteID: athleteID)
            }
        }
        presenter?.present(marks, animated: true)
    }

    // MARK: - Analysis

    /// Not private so tests can skip the marks screen.
    func analyze(videoURL: URL, athleteID: UUID, calibration: RunwayCalibration) {
        let progressAlert = UIAlertController(
            title: "Analyzing Approach",
            message: "Processing video...\n\n",
            preferredStyle: .alert
        )

        let progressView = UIProgressView(progressViewStyle: .bar)
        progressView.progressTintColor = AppColors.primaryContainer
        progressView.trackTintColor = AppColors.outlineVariant
        progressView.translatesAutoresizingMaskIntoConstraints = false
        progressAlert.view.addSubview(progressView)

        NSLayoutConstraint.activate([
            progressView.leadingAnchor.constraint(equalTo: progressAlert.view.leadingAnchor, constant: 20),
            progressView.trailingAnchor.constraint(equalTo: progressAlert.view.trailingAnchor, constant: -20),
            progressView.bottomAnchor.constraint(equalTo: progressAlert.view.bottomAnchor, constant: -20),
        ])

        presenter?.present(progressAlert, animated: true)

        let awakeToken = screenAwake.keepAwake()
        analyzer.analyze(videoURL: videoURL, calibration: calibration, progress: { value in
            DispatchQueue.main.async {
                progressView.setProgress(value, animated: true)
            }
        }) { [weak self, store] result in
            DispatchQueue.main.async {
                awakeToken.release()
                // Save before touching the screen, in case the window is gone.
                let outcome = result.flatMap { analysis in
                    Result { try store.addJumpAnalysis(analysis, toAthleteID: athleteID) }
                        .map { analysis }
                }
                progressAlert.dismiss(animated: true) {
                    self?.show(outcome, videoURL: videoURL, athleteID: athleteID)
                }
            }
        }
    }

    private func show(_ outcome: Result<JumpAnalysis, Error>, videoURL: URL, athleteID: UUID) {
        let athleteName = store.athletes.first(where: { $0.id == athleteID })?.name ?? "Athlete"
        switch outcome {
        case .success(let analysis):
            let boardText = analysis.boardSpeed.map { String(format: "%.1f m/s", $0) }
                ?? "— (board not reached)"
            let strideText = analysis.strideLength > 0
                ? String(format: "%.2f m", analysis.strideLength)
                : "—"
            presenter?.showMessage(String(
                format: "Analysis complete for %@!\nTop Speed: %.1f m/s\nSpeed Into Board: %@\nStride Length: %@",
                athleteName, analysis.topSpeed, boardText, strideText
            ))

        case .failure(let error as AthleteStoreError):
            presenter?.showMessage(error.localizedDescription, title: "Results Not Saved")

        case .failure(let error):
            showKeepVideoAlert(
                title: "Analysis Failed",
                message: "Analysis failed for \(athleteName): \(error.localizedDescription)",
                videoURL: videoURL,
                athleteID: athleteID
            )
        }
    }

    // MARK: - Keep or delete

    /// Lets the coach watch the clip to see what went wrong (framing, lighting,
    /// feet out of shot). The video is already linked to the athlete, so only
    /// "Delete Video" changes anything.
    private func showKeepVideoAlert(title: String, message: String, videoURL: URL, athleteID: UUID) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Set Runway Marks", style: .default) { [weak self] _ in
            self?.start(videoURL: videoURL, athleteID: athleteID, isNewRecording: true)
        })
        alert.addAction(UIAlertAction(title: "Watch Video", style: .default) { [weak self] _ in
            self?.presenter?.playVideo(at: videoURL)
        })
        alert.addAction(UIAlertAction(title: "Keep Video", style: .default))
        alert.addAction(UIAlertAction(title: "Delete Video", style: .destructive) { [weak self] _ in
            self?.presenter?.reportingErrors {
                try self?.store.deleteVideo(videoURL, fromAthleteID: athleteID)
            }
        })
        presenter?.present(alert, animated: true)
    }
}

// MARK: - Shared presentation

extension UIViewController {

    func playVideo(at url: URL) {
        let player = AVPlayer(url: url)
        let playerVC = AVPlayerViewController()
        playerVC.player = player
        present(playerVC, animated: true) {
            player.play()
        }
    }

    func showMessage(_ message: String, title: String? = nil, onOK: (() -> Void)? = nil) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in onOK?() })
        present(alert, animated: true)
    }

    /// Runs a change to the store. Returns false, after telling the coach, if it failed.
    @discardableResult
    func reportingErrors(_ change: () throws -> Void) -> Bool {
        do {
            try change()
            return true
        } catch {
            showMessage(error.localizedDescription)
            return false
        }
    }
}
