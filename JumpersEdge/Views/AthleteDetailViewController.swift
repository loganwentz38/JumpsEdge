//
//  AthleteDetailViewController.swift
//  JumpersEdge
//
//  Created by Logan Wentz on 3/10/26.
//

import UIKit

class AthleteDetailViewController: UIViewController {

    private var athlete: Athlete
    private lazy var analysisFlow = AnalysisFlow(presenter: self)

    init(athlete: Athlete) {
        self.athlete = athlete
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("AthleteDetailViewController must be created with init(athlete:)")
    }

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    /// Statistics, videos and history, rebuilt when the stored data changes.
    private let dataStack = UIStackView()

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
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(reloadData),
                                               name: AthleteStore.didChange,
                                               object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadData()
    }

    /// Leaves the form alone, so unsaved typing isn't lost.
    @objc private func reloadData() {
        // Missing means it was just deleted, here or in another window. Keep what's
        // shown; any further change reports that the athlete is gone.
        guard let current = AthleteStore.shared.athletes.first(where: { $0.id == athlete.id }) else { return }
        athlete = current
        populateData()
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

        dataStack.axis = .vertical
        dataStack.spacing = 20
        contentStack.addArrangedSubview(dataStack)
        populateData()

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

    private func populateData() {
        dataStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        dataStack.addArrangedSubview(makeSectionHeader("Jump Statistics"))
        dataStack.addArrangedSubview(makeStatsSection())

        let videos = athlete.unanalyzedVideoURLs.filter { FileManager.default.fileExists(atPath: $0.path) }
        if !videos.isEmpty {
            dataStack.addArrangedSubview(makeSectionHeader("Videos Not Analyzed"))
            dataStack.addArrangedSubview(makeVideosSection(videos))
        }

        dataStack.addArrangedSubview(makeSectionHeader("Jump History"))
        dataStack.addArrangedSubview(makeJumpHistorySection())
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

    // MARK: - Videos Not Analyzed

    /// Newest first. Videos whose file is missing are left out by the caller.
    private func makeVideosSection(_ videos: [URL]) -> UIView {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        for url in videos.reversed() {
            stack.addArrangedSubview(makeVideoCard(url: url))
        }
        return stack
    }

    private func makeVideoCard(url: URL) -> UIView {
        let (card, stack) = CardStyle.makeCard()
        stack.addArrangedSubview(CardStyle.makeCardHeader(title: "Video", date: VideoStorage.recordingDate(of: url)))

        let athleteID = athlete.id
        let buttons = UIStackView(arrangedSubviews: [
            CardStyle.makeCardButton("Play Video") { [weak self] in self?.playVideo(at: url) },
            CardStyle.makeCardButton("Analyze") { [weak self] in
                guard let self else { return }
                self.analysisFlow.start(videoURL: url, athleteID: self.athlete.id, isNewRecording: false)
            },
            CardStyle.makeCardButton("Delete Video", color: AppColors.error) { [weak self] in
                self?.confirmDelete(title: "Delete this video?",
                                    message: "The video will be permanently removed. This action cannot be undone.") {
                    try AthleteStore.shared.deleteVideo(url, fromAthleteID: athleteID)
                }
            },
        ])
        buttons.distribution = .fillEqually
        stack.addArrangedSubview(buttons)
        return card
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

        for (index, analysis) in athlete.jumpAnalyses.reversed().enumerated() {
            let card = makeJumpCard(analysis: analysis, number: athlete.jumpAnalyses.count - index)
            stack.addArrangedSubview(card)
        }

        return stack
    }

    private func makeJumpCard(analysis: JumpAnalysis, number: Int) -> UIView {
        let (card, stack) = CardStyle.makeCard()
        stack.addArrangedSubview(CardStyle.makeCardHeader(title: "Jump #\(number)", date: analysis.date))

        // Stat rows
        let metrics: [(String, String)] = [
            ("Top Speed", analysis.topSpeed > 0 ? String(format: "%.1f m/s", analysis.topSpeed) : "—"),
            ("Speed Into Board", formatOptional(analysis.boardSpeed, format: "%.1f m/s")),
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

        let buttons = UIStackView()
        buttons.distribution = .fillEqually
        if FileManager.default.fileExists(atPath: analysis.videoURL.path) {
            buttons.addArrangedSubview(CardStyle.makeCardButton("Play Video") { [weak self] in
                self?.playVideo(at: analysis.videoURL)
            })
        }
        buttons.addArrangedSubview(CardStyle.makeCardButton("Delete Jump", color: AppColors.error) { [weak self] in
            self?.confirmDelete(title: "Delete Jump #\(number)?",
                                message: "This jump's measurements and video will be permanently removed. This action cannot be undone.") {
                try AthleteStore.shared.deleteJumpAnalysis(id: analysis.id)
            }
        })
        stack.addArrangedSubview(buttons)

        return card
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
            showMessage("Please enter a first name.")
            return
        }

        let lastName = lastNameField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        let events: [JumpEvent] = [.longJump, .tripleJump, .both]
        let selectedEvent = events[eventSegment.selectedSegmentIndex]

        guard let height = HeightInput.parse(heightField.text) else {
            showMessage(HeightInput.errorMessage)
            return
        }

        let updated = Athlete(
            id: athlete.id,
            firstName: firstName.trimmingCharacters(in: .whitespaces),
            lastName: lastName,
            event: selectedEvent,
            height: height
        )

        guard reportingErrors({ try AthleteStore.shared.update(updated) }) else { return }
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
            var filesLeft = 0
            guard self.reportingErrors({ filesLeft = try AthleteStore.shared.delete(id: self.athlete.id) }) else { return }
            if filesLeft > 0 {
                self.showMessage("\(self.athlete.name) was deleted, but \(filesLeft == 1 ? "1 video" : "\(filesLeft) videos") couldn't be removed. To try again, open Unlinked Videos on the Athletes page.") {
                    self.navigationController?.popViewController(animated: true)
                }
            } else {
                self.navigationController?.popViewController(animated: true)
            }
        })

        present(alert, animated: true)
    }
}
