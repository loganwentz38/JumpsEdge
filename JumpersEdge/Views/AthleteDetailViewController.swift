//
//  AthleteDetailViewController.swift
//  JumpersEdge
//
//  Created by Logan Wentz on 3/10/26.
//

import UIKit
import AVKit

class AthleteDetailViewController: UIViewController {

    let athlete: Athlete

    init(athlete: Athlete) {
        self.athlete = athlete
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("AthleteDetailViewController must be created with init(athlete:)")
    }

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    private let firstNameField = UITextField()
    private let lastNameField = UITextField()
    private let eventSegment = UISegmentedControl(items: ["Long Jump", "Triple Jump", "Both"])
    private let heightField = UITextField()

    private let saveButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Edit Athlete"
        view.backgroundColor = AppColors.surface
        setupScrollView()
        setupForm()
        populateFields()
    }

    // MARK: - Layout

    private func setupScrollView() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.delaysContentTouches = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 20
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 32),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -32),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -32),
            contentStack.widthAnchor.constraint(equalTo: scrollView.widthAnchor, constant: -64),
        ])
    }

    private func setupForm() {
        // First Name
        contentStack.addArrangedSubview(AthleteFormStyle.makeLabel("First Name"))
        AthleteFormStyle.styleTextField(firstNameField, placeholder: "Enter first name")
        firstNameField.autocapitalizationType = .words
        contentStack.addArrangedSubview(firstNameField)

        // Last Name
        contentStack.addArrangedSubview(AthleteFormStyle.makeLabel("Last Name"))
        AthleteFormStyle.styleTextField(lastNameField, placeholder: "Enter last name")
        lastNameField.autocapitalizationType = .words
        contentStack.addArrangedSubview(lastNameField)

        // Event
        contentStack.addArrangedSubview(AthleteFormStyle.makeLabel("Event"))
        eventSegment.backgroundColor = AppColors.surfaceContainerHigh
        eventSegment.selectedSegmentTintColor = AppColors.primaryContainer
        eventSegment.setTitleTextAttributes([.foregroundColor: AppColors.onSurface], for: .normal)
        eventSegment.setTitleTextAttributes([.foregroundColor: AppColors.onPrimaryFixed], for: .selected)
        contentStack.addArrangedSubview(eventSegment)

        // Height
        contentStack.addArrangedSubview(AthleteFormStyle.makeLabel("Height (meters)"))
        AthleteFormStyle.styleTextField(heightField, placeholder: "e.g. 1.83")
        heightField.keyboardType = .decimalPad
        contentStack.addArrangedSubview(heightField)

        // Aggregate Stats Section
        contentStack.addArrangedSubview(makeSectionHeader("Jump Statistics"))
        contentStack.addArrangedSubview(makeStatsSection())

        // Jump History Section
        contentStack.addArrangedSubview(makeSectionHeader("Jump History"))
        contentStack.addArrangedSubview(makeJumpHistorySection())

        // Spacer
        let spacer = UIView()
        spacer.heightAnchor.constraint(equalToConstant: 8).isActive = true
        contentStack.addArrangedSubview(spacer)

        // Save Button
        saveButton.setTitle("Save Changes", for: .normal)
        saveButton.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        saveButton.backgroundColor = AppColors.primaryContainer
        saveButton.setTitleColor(AppColors.onPrimaryFixed, for: .normal)
        saveButton.layer.cornerRadius = 10
        saveButton.heightAnchor.constraint(equalToConstant: 50).isActive = true
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(saveButton)

        // Delete Button
        deleteButton.setTitle("Delete Athlete", for: .normal)
        deleteButton.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        deleteButton.backgroundColor = AppColors.error
        deleteButton.setTitleColor(AppColors.onSurface, for: .normal)
        deleteButton.layer.cornerRadius = 10
        deleteButton.heightAnchor.constraint(equalToConstant: 50).isActive = true
        deleteButton.addTarget(self, action: #selector(deleteTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(deleteButton)
    }

    private func populateFields() {
        firstNameField.text = athlete.firstName
        lastNameField.text = athlete.lastName

        let events: [JumpEvent] = [.longJump, .tripleJump, .both]
        if let idx = events.firstIndex(of: athlete.event) {
            eventSegment.selectedSegmentIndex = idx
        }

        heightField.text = athlete.height > 0 ? String(format: "%.2f", athlete.height) : ""
    }

    // MARK: - Stats Section

    private func makeStatsSection() -> UIView {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8

        let stats: [(String, String)] = [
            ("Avg Approach Score", formatOptional(athlete.averageScore, format: "%.0f / 100")),
            ("Avg Top Speed", formatOptional(athlete.averageTopSpeed, format: "%.1f m/s")),
            ("Avg Speed Into Board", formatOptional(athlete.averageApproachSpeed, format: "%.1f m/s")),
            ("Avg Stride Length", formatOptional(athlete.averageStrideLength, format: "%.2f m")),
            ("Total Jumps", "\(athlete.jumpCount)"),
        ]

        for (label, value) in stats {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = .equalSpacing

            let nameLabel = UILabel()
            nameLabel.text = label
            nameLabel.font = .systemFont(ofSize: 15, weight: .medium)
            nameLabel.textColor = AppColors.onSurfaceVariant

            let valueLabel = UILabel()
            valueLabel.text = value
            valueLabel.font = .systemFont(ofSize: 15, weight: .semibold)
            valueLabel.textColor = AppColors.onSurface
            valueLabel.textAlignment = .right

            row.addArrangedSubview(nameLabel)
            row.addArrangedSubview(valueLabel)
            stack.addArrangedSubview(row)
        }

        if athlete.jumpCount == 0 {
            let emptyLabel = UILabel()
            emptyLabel.text = "No jumps recorded yet. Record a jump to see statistics."
            emptyLabel.font = .systemFont(ofSize: 14)
            emptyLabel.textColor = AppColors.outlineVariant
            emptyLabel.numberOfLines = 0
            emptyLabel.textAlignment = .center
            stack.addArrangedSubview(emptyLabel)
        }

        return stack
    }

    // MARK: - Jump History

    private func makeJumpHistorySection() -> UIView {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12

        if athlete.jumpAnalyses.isEmpty {
            let emptyLabel = UILabel()
            emptyLabel.text = "No jumps recorded yet."
            emptyLabel.font = .systemFont(ofSize: 14)
            emptyLabel.textColor = AppColors.outlineVariant
            emptyLabel.textAlignment = .center
            stack.addArrangedSubview(emptyLabel)
            return stack
        }

        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short

        for (index, analysis) in athlete.jumpAnalyses.reversed().enumerated() {
            let card = makeJumpCard(analysis: analysis, number: athlete.jumpAnalyses.count - index, dateFormatter: dateFormatter)
            stack.addArrangedSubview(card)
        }

        return stack
    }

    private func makeJumpCard(analysis: JumpAnalysis, number: Int, dateFormatter: DateFormatter) -> UIView {
        let card = UIView()
        card.backgroundColor = AppColors.surfaceContainerHigh
        card.layer.cornerRadius = 10

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
        ])

        // Header: Jump # and date
        let headerRow = UIStackView()
        headerRow.axis = .horizontal
        headerRow.distribution = .equalSpacing

        let titleLabel = UILabel()
        titleLabel.text = "Jump #\(number)"
        titleLabel.font = .systemFont(ofSize: 14, weight: .bold)
        titleLabel.textColor = AppColors.onSurface

        let dateLabel = UILabel()
        dateLabel.text = dateFormatter.string(from: analysis.date)
        dateLabel.font = .systemFont(ofSize: 12)
        dateLabel.textColor = AppColors.onSurfaceVariant

        headerRow.addArrangedSubview(titleLabel)
        headerRow.addArrangedSubview(dateLabel)
        stack.addArrangedSubview(headerRow)

        // Stat rows
        let metrics: [(String, String)] = [
            ("Approach Score", formatOptional(athlete.score(for: analysis), format: "%.0f / 100")),
            ("Top Speed", analysis.topSpeed > 0 ? String(format: "%.1f m/s", analysis.topSpeed) : "—"),
            ("Speed Into Board", analysis.approachSpeed > 0 ? String(format: "%.1f m/s", analysis.approachSpeed) : "—"),
            ("Stride Length", analysis.strideLength > 0 ? String(format: "%.2f m", analysis.strideLength) : "—"),
        ]

        for (name, value) in metrics {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = .equalSpacing

            let nameLabel = UILabel()
            nameLabel.text = name
            nameLabel.font = .systemFont(ofSize: 13)
            nameLabel.textColor = AppColors.onSurfaceVariant

            let valueLabel = UILabel()
            valueLabel.text = value
            valueLabel.font = .systemFont(ofSize: 13, weight: .semibold)
            valueLabel.textColor = AppColors.onSurface

            row.addArrangedSubview(nameLabel)
            row.addArrangedSubview(valueLabel)
            stack.addArrangedSubview(row)
        }

        // Play Video button
        if FileManager.default.fileExists(atPath: analysis.videoURL.path) {
            let playButton = VideoPlayButton(videoURL: analysis.videoURL)
            playButton.setTitle("Play Video", for: .normal)
            playButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
            playButton.addTarget(self, action: #selector(playVideoTapped(_:)), for: .touchUpInside)
            stack.addArrangedSubview(playButton)
        }

        return card
    }

    @objc private func playVideoTapped(_ sender: UIButton) {
        guard let button = sender as? VideoPlayButton else { return }
        let player = AVPlayer(url: button.videoURL)
        let playerVC = AVPlayerViewController()
        playerVC.player = player
        present(playerVC, animated: true) {
            player.play()
        }
    }

    // MARK: - Helpers

    private func makeSectionHeader(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 20, weight: .bold)
        label.textColor = AppColors.onSurface
        return label
    }

    private func formatOptional(_ value: Double?, format: String) -> String {
        guard let value = value else { return "—" }
        return String(format: format, value)
    }

    // MARK: - Save

    @objc private func saveTapped() {
        guard let firstName = firstNameField.text, !firstName.trimmingCharacters(in: .whitespaces).isEmpty else {
            showAlert("Please enter a first name.")
            return
        }

        let lastName = lastNameField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        let events: [JumpEvent] = [.longJump, .tripleJump, .both]
        let selectedEvent = events[eventSegment.selectedSegmentIndex]

        guard let height = HeightInput.parse(heightField.text) else {
            showAlert(HeightInput.errorMessage)
            return
        }

        let updated = Athlete(
            id: athlete.id,
            firstName: firstName.trimmingCharacters(in: .whitespaces),
            lastName: lastName,
            event: selectedEvent,
            height: height,
            jumpAnalyses: athlete.jumpAnalyses,
            videoURLs: athlete.videoURLs
        )

        AthleteStore.shared.update(updated)
        navigationController?.popViewController(animated: true)
    }

    // MARK: - Delete

    @objc private func deleteTapped() {
        let alert = UIAlertController(
            title: "Delete \(athlete.name)?",
            message: "This will permanently remove this athlete and all their data, including recorded videos. This action cannot be undone.",
            preferredStyle: .alert
        )

        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            AthleteStore.shared.delete(id: self.athlete.id)
            self.navigationController?.popViewController(animated: true)
        })

        present(alert, animated: true)
    }

    // MARK: - Alert

    private func showAlert(_ message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - VideoPlayButton

/// A button that carries the video URL it should play, avoiding the need
/// for associated objects or UIButton.tag lookups.
private final class VideoPlayButton: UIButton {
    let videoURL: URL

    init(videoURL: URL) {
        self.videoURL = videoURL
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("VideoPlayButton must be created with init(videoURL:)")
    }
}
