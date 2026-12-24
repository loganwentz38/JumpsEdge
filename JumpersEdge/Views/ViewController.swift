//
//  ViewController.swift
//  JumpersEdge
//
//  Created by Logan Wentz on 1/15/26.
//

import UIKit
import AVFoundation
import AVKit

class ViewController: UIViewController {

    private var selectedAthleteID: UUID?
    private let analyzer = VideoAnalyzer()

    override func viewDidLoad() {
        super.viewDidLoad()
    }

    @IBAction func viewStatsButtonTapped(_ sender: UIButton) {
        performSegue(withIdentifier: "goToStats", sender: self)
    }

    @IBAction func addAthleteButtonTapped(_ sender: UIButton) {
        performSegue(withIdentifier: "goToAddAthlete", sender: self)
    }

    @IBAction func recordJumpButtonTapped(_ sender: UIButton) {
        let athletes = AthleteStore.shared.athletes
        guard !athletes.isEmpty else {
            let alert = UIAlertController(
                title: "No Athletes",
                message: "Please add an athlete before recording a jump.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "Add Athlete", style: .default) { [weak self] _ in
                self?.performSegue(withIdentifier: "goToAddAthlete", sender: self)
            })
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            present(alert, animated: true)
            return
        }

        let sheet = UIAlertController(
            title: "Select Athlete",
            message: "Choose an athlete for this jump recording",
            preferredStyle: .actionSheet
        )

        for athlete in athletes {
            sheet.addAction(UIAlertAction(title: athlete.name, style: .default) { [weak self] _ in
                self?.selectedAthleteID = athlete.id
                self?.presentCamera()
            })
        }

        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))

        if let popover = sheet.popoverPresentationController {
            popover.sourceView = sender
            popover.sourceRect = sender.bounds
        }

        present(sheet, animated: true)
    }

    // MARK: - Camera

    private func presentCamera() {
        let cameraVC = CameraViewController()
        cameraVC.modalPresentationStyle = .fullScreen
        cameraVC.onVideoRecorded = { [weak self] url in
            guard let self, let athleteID = self.selectedAthleteID else { return }
            self.selectedAthleteID = nil
            self.handleRecordedVideo(at: url, forAthleteID: athleteID)
        }
        present(cameraVC, animated: true)
    }

    private func handleRecordedVideo(at videoURL: URL, forAthleteID athleteID: UUID) {
        let marks = MarkRunwayViewController(videoURL: videoURL)
        marks.onFinish = { [weak self] calibration in
            guard let self else { return }
            if let calibration {
                self.analyzeVideo(at: videoURL, forAthleteID: athleteID, calibration: calibration)
            } else {
                self.showKeepVideoAlert(title: "Not Analyzed",
                                        message: "Keep the video?",
                                        videoURL: videoURL,
                                        athleteID: athleteID)
            }
        }
        present(marks, animated: true)
    }

    // MARK: - Video Analysis

    private func analyzeVideo(at url: URL, forAthleteID athleteID: UUID, calibration: RunwayCalibration) {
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

        present(progressAlert, animated: true)

        analyzer.analyze(videoURL: url, calibration: calibration, progress: { value in
            DispatchQueue.main.async {
                progressView.setProgress(value, animated: true)
            }
        }) { [weak self] result in
            DispatchQueue.main.async {
                progressAlert.dismiss(animated: true) {
                    let athleteName = AthleteStore.shared.athletes.first(where: { $0.id == athleteID })?.name ?? "Athlete"
                    switch result {
                    case .success(let analysis):
                        AthleteStore.shared.addVideo(url, toAthleteID: athleteID)
                        AthleteStore.shared.addJumpAnalysis(analysis, toAthleteID: athleteID)
                        let boardText = analysis.approachSpeed > 0
                            ? String(format: "%.1f m/s", analysis.approachSpeed)
                            : "— (board not reached)"
                        let strideText = analysis.strideLength > 0
                            ? String(format: "%.2f m", analysis.strideLength)
                            : "—"
                        let scoreText = AthleteStore.shared.athletes
                            .first { $0.id == athleteID }?
                            .score(for: analysis)
                            .map { String(format: "%.0f / 100", $0) } ?? "—"
                        let message = String(
                            format: "Analysis complete for %@!\nApproach Score: %@\nTop Speed: %.1f m/s\nSpeed Into Board: %@\nStride Length: %@",
                            athleteName, scoreText, analysis.topSpeed, boardText, strideText
                        )
                        self?.showAlert(message)

                    case .failure(let error):
                        self?.showKeepVideoAlert(
                            title: "Analysis Failed",
                            message: "Analysis failed for \(athleteName): \(error.localizedDescription)",
                            videoURL: url,
                            athleteID: athleteID
                        )
                    }
                }
            }
        }
    }

    // MARK: - Alerts

    /// Lets the coach watch the clip to see what went wrong (framing, lighting,
    /// feet out of shot) instead of silently losing the recording. Kept videos
    /// are attached to the athlete, so they're cleaned up if the athlete is deleted.
    private func showKeepVideoAlert(title: String, message: String, videoURL: URL, athleteID: UUID) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Set Runway Marks", style: .default) { [weak self] _ in
            self?.handleRecordedVideo(at: videoURL, forAthleteID: athleteID)
        })
        alert.addAction(UIAlertAction(title: "Watch Video", style: .default) { [weak self] _ in
            AthleteStore.shared.addVideo(videoURL, toAthleteID: athleteID)
            self?.playVideo(at: videoURL)
        })
        alert.addAction(UIAlertAction(title: "Keep Video", style: .default) { _ in
            AthleteStore.shared.addVideo(videoURL, toAthleteID: athleteID)
        })
        alert.addAction(UIAlertAction(title: "Delete Video", style: .destructive) { _ in
            try? FileManager.default.removeItem(at: videoURL)
        })
        present(alert, animated: true)
    }

    private func playVideo(at url: URL) {
        let player = AVPlayer(url: url)
        let playerVC = AVPlayerViewController()
        playerVC.player = player
        present(playerVC, animated: true) {
            player.play()
        }
    }

    private func showAlert(_ message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}
