//
//  AddAthleteViewController.swift
//  JumpersEdge
//
//  Created by Logan Wentz on 3/7/26.
//

import UIKit

class AddAthleteViewController: UIViewController {

    private let firstNameField = UITextField()
    private let lastNameField = UITextField()
    private let eventSegment = UISegmentedControl(items: ["Long Jump", "Triple Jump", "Both"])
    private let heightField = UITextField()
    private let saveButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Add Athlete"
        view.backgroundColor = AppColors.surface
        setupForm()
    }

    // MARK: - UI Setup

    private func setupForm() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false

        // Scrolls above the keyboard so Save stays reachable.
        let scrollView = UIScrollView()
        scrollView.keyboardDismissMode = .onDrag
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        scrollView.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 32),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -32),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -32),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -64),
        ])

        // First Name
        let firstNameLabel = AthleteFormStyle.makeLabel("First Name")
        AthleteFormStyle.styleTextField(firstNameField, placeholder: "Enter first name")
        firstNameField.autocapitalizationType = .words

        // Last Name
        let lastNameLabel = AthleteFormStyle.makeLabel("Last Name")
        AthleteFormStyle.styleTextField(lastNameField, placeholder: "Enter last name")
        lastNameField.autocapitalizationType = .words

        // Event
        let eventLabel = AthleteFormStyle.makeLabel("Event")
        eventSegment.selectedSegmentIndex = 0
        eventSegment.backgroundColor = AppColors.surfaceContainerHigh
        eventSegment.selectedSegmentTintColor = AppColors.primaryContainer
        eventSegment.setTitleTextAttributes([.foregroundColor: AppColors.onSurface], for: .normal)
        eventSegment.setTitleTextAttributes([.foregroundColor: AppColors.onPrimaryFixed], for: .selected)

        // Height
        let heightLabel = AthleteFormStyle.makeLabel("Height (meters)")
        AthleteFormStyle.styleTextField(heightField, placeholder: "e.g. 1.83")
        heightField.keyboardType = .decimalPad

        // Save Button
        saveButton.setTitle("Save Athlete", for: .normal)
        saveButton.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        saveButton.backgroundColor = AppColors.primaryContainer
        saveButton.setTitleColor(AppColors.onPrimaryFixed, for: .normal)
        saveButton.layer.cornerRadius = 10
        saveButton.heightAnchor.constraint(equalToConstant: 50).isActive = true
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)

        // Add to stack
        stack.addArrangedSubview(firstNameLabel)
        stack.addArrangedSubview(firstNameField)
        stack.addArrangedSubview(lastNameLabel)
        stack.addArrangedSubview(lastNameField)
        stack.addArrangedSubview(eventLabel)
        stack.addArrangedSubview(eventSegment)
        stack.addArrangedSubview(heightLabel)
        stack.addArrangedSubview(heightField)

        // Extra spacing before save button
        let spacer = UIView()
        spacer.heightAnchor.constraint(equalToConstant: 12).isActive = true
        stack.addArrangedSubview(spacer)
        stack.addArrangedSubview(saveButton)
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

        let athlete = Athlete(
            firstName: firstName.trimmingCharacters(in: .whitespaces),
            lastName: lastName,
            event: selectedEvent,
            height: height
        )

        AthleteStore.shared.add(athlete)
        navigationController?.popViewController(animated: true)
    }

    private func showAlert(_ message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}
