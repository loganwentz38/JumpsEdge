//
//  ViewController.swift
//  JumpersEdge
//
//  Created by Logan Wentz on 1/15/26.
//

import UIKit

class ViewController: UIViewController {

    private lazy var analysisFlow = AnalysisFlow(presenter: self)

    /// A recording with no athlete to belong to, kept while the coach adds one.
    private var videoAwaitingAthlete: (url: URL, athleteID: UUID)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let video = videoAwaitingAthlete {
            videoAwaitingAthlete = nil
            showNotLinkedAlert(for: video.url, athleteID: video.athleteID,
                               message: "The last recording still needs an athlete.")
        }
    }

    @IBAction func viewStatsButtonTapped(_ sender: UIButton) {
        performSegue(withIdentifier: "goToStats", sender: self)
    }

    @IBAction func addAthleteButtonTapped(_ sender: UIButton) {
        performSegue(withIdentifier: "goToAddAthlete", sender: self)
    }

    @IBAction func recordJumpButtonTapped(_ sender: UIButton) {
        guard !AthleteStore.shared.athletes.isEmpty else {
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

        presentAthletePicker(AthleteStore.shared.athletes, message: "Choose an athlete for this jump recording",
                             source: (sender, sender.bounds)) { [weak self] athleteID in
            self?.presentCamera(forAthleteID: athleteID)
        }
    }

    // MARK: - Camera

    private func presentCamera(forAthleteID athleteID: UUID) {
        let cameraVC = CameraViewController()
        cameraVC.modalPresentationStyle = .fullScreen
        var linkError: Error?
        cameraVC.onFileReady = { url in
            do {
                try AthleteStore.shared.addVideo(url, toAthleteID: athleteID)
            } catch {
                linkError = error
            }
        }
        cameraVC.onVideoRecorded = { [weak self] url in
            if let linkError {
                self?.showNotLinkedAlert(for: url, athleteID: athleteID, message: linkError.localizedDescription)
            } else {
                self?.analysisFlow.start(videoURL: url, athleteID: athleteID, isNewRecording: true)
            }
        }
        present(cameraVC, animated: true)
    }

    // MARK: - Recordings without an athlete

    /// The athlete was deleted in another window, or saving failed. Ask now rather
    /// than leaving the recording to be found under Unlinked Videos.
    private func showNotLinkedAlert(for url: URL, athleteID: UUID, message: String) {
        let alert = UIAlertController(title: "Video Not Saved to an Athlete",
                                      message: "\(message)\n\nChoose which athlete the video belongs to, or delete it.",
                                      preferredStyle: .alert)
        if AthleteStore.shared.athletes.isEmpty {
            alert.addAction(UIAlertAction(title: "Add Athlete", style: .default) { [weak self] _ in
                self?.videoAwaitingAthlete = (url, athleteID)
                self?.performSegue(withIdentifier: "goToAddAthlete", sender: self)
            })
        } else {
            alert.addAction(UIAlertAction(title: "Choose Athlete", style: .default) { [weak self] _ in
                self?.chooseAthlete(for: url, athleteID: athleteID, message: message)
            })
        }
        alert.addAction(UIAlertAction(title: "Delete Video", style: .destructive) { [weak self] _ in
            self?.reportingErrors {
                try AthleteStore.shared.deleteUnlinkedVideo(url)
            }
        })
        present(alert, animated: true)
    }

    private func chooseAthlete(for url: URL, athleteID: UUID, message: String) {
        let center = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        presentAthletePicker(AthleteStore.shared.athletes, message: "Choose an athlete for this video", source: (view, center), onCancel: { [weak self] in
            self?.showNotLinkedAlert(for: url, athleteID: athleteID, message: message)
        }) { [weak self] chosenID in
            do {
                try AthleteStore.shared.assignUnlinkedVideo(url, toAthleteID: chosenID)
                self?.analysisFlow.start(videoURL: url, athleteID: chosenID, isNewRecording: true)
            } catch AthleteStoreError.videoNotUnlinked {
                // Dealt with in another window, so there is nothing left to choose.
                self?.showMessage(AthleteStoreError.videoNotUnlinked.localizedDescription)
            } catch {
                self?.showNotLinkedAlert(for: url, athleteID: athleteID, message: error.localizedDescription)
            }
        }
    }
}
