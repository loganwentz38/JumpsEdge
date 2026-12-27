//
//  MarkRunwayViewController.swift
//  JumpersEdge
//

import UIKit
import AVFoundation

/// Shows a frame of the recording so the coach can tap the takeoff board and one
/// earlier runway mark, then enter the distance between them. The last marks are
/// remembered, so with a stationary iPad later jumps only need "Analyze".
final class MarkRunwayViewController: UIViewController {

    /// Called after dismissal with the marks, or nil if the coach cancelled.
    var onFinish: ((RunwayCalibration?) -> Void)?

    private struct Saved: Codable {
        let calibration: RunwayCalibration
        let imageSize: CGSize
    }

    private static let savedKey = "runwayCalibration"

    private let videoURL: URL
    let imageView = UIImageView()
    private let instructionLabel = UILabel()
    private let guidanceLabel = UILabel()
    private let distanceField = UITextField()
    private let analyzeButton = UIButton(type: .system)
    let markerLayer = CAShapeLayer()
    var points: [CGPoint] = []      // image pixels: board, then mark

    init(videoURL: URL) {
        self.videoURL = videoURL
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) {
        fatalError("MarkRunwayViewController must be created with init(videoURL:)")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppColors.surface
        setupViews()
        loadFrame()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Only the stack itself has its new size here. Lay out its contents too, or
        // the marks are drawn for the image's position before a rotation.
        imageView.superview?.layoutIfNeeded()
        drawMarks()
    }

    // MARK: - Layout

    private func setupViews() {
        instructionLabel.textColor = AppColors.onSurface
        instructionLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        instructionLabel.textAlignment = .center
        instructionLabel.numberOfLines = 0

        // Two marks can't correct for an angled camera (see RunwayCalibration).
        guidanceLabel.text = "Film side-on: point the iPad straight across the runway. Even a slight angle makes speeds wrong."
        guidanceLabel.textColor = AppColors.onSurfaceVariant
        guidanceLabel.font = .systemFont(ofSize: 14)
        guidanceLabel.textAlignment = .center
        guidanceLabel.numberOfLines = 0

        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = true
        imageView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(imageTapped(_:))))
        markerLayer.strokeColor = AppColors.primaryContainer.cgColor
        markerLayer.fillColor = UIColor.clear.cgColor
        markerLayer.lineWidth = 3
        imageView.layer.addSublayer(markerLayer)

        AthleteFormStyle.styleTextField(distanceField, placeholder: "Meters between the two marks")
        distanceField.keyboardType = .decimalPad
        distanceField.addTarget(self, action: #selector(updateState), for: .editingChanged)

        let cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Cancel", for: .normal)
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        let clearButton = UIButton(type: .system)
        clearButton.setTitle("Clear Marks", for: .normal)
        clearButton.addTarget(self, action: #selector(clearTapped), for: .touchUpInside)
        analyzeButton.setTitle("Analyze", for: .normal)
        analyzeButton.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        analyzeButton.addTarget(self, action: #selector(analyzeTapped), for: .touchUpInside)

        let buttons = UIStackView(arrangedSubviews: [cancelButton, clearButton, analyzeButton])
        buttons.distribution = .fillEqually

        let stack = UIStackView(arrangedSubviews: [instructionLabel, guidanceLabel, distanceField, buttons, imageView])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
        ])
        updateState()
    }

    private func loadFrame() {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: videoURL))
        // Upright, matching the coordinates VideoAnalyzer reports.
        generator.appliesPreferredTrackTransform = true
        generator.generateCGImageAsynchronously(for: .zero) { [weak self] image, _, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                guard let image else {
                    self.instructionLabel.text = "The video couldn't be opened."
                    return
                }
                self.imageView.image = UIImage(cgImage: image)
                self.restoreSaved()
                self.view.setNeedsLayout()
            }
        }
    }

    private func restoreSaved() {
        guard let data = UserDefaults.standard.data(forKey: Self.savedKey),
              let saved = try? JSONDecoder().decode(Saved.self, from: data),
              saved.imageSize == imageView.image?.size else { return }
        points = [saved.calibration.board, saved.calibration.mark]
        distanceField.text = String(saved.calibration.meters)
        updateState()
    }

    // MARK: - Marks

    /// Where the aspect-fit image sits inside the image view.
    private var imageFrame: CGRect? {
        guard let size = imageView.image?.size else { return nil }
        return AVMakeRect(aspectRatio: size, insideRect: imageView.bounds)
    }

    @objc private func imageTapped(_ recognizer: UITapGestureRecognizer) {
        view.endEditing(true)
        let tap = recognizer.location(in: imageView)
        guard points.count < 2, let frame = imageFrame, frame.contains(tap),
              let size = imageView.image?.size else { return }
        points.append(CGPoint(x: (tap.x - frame.minX) / frame.width * size.width,
                              y: (tap.y - frame.minY) / frame.height * size.height))
        updateState()
        drawMarks()
    }

    private func drawMarks() {
        guard let frame = imageFrame, let size = imageView.image?.size else { return }
        let path = UIBezierPath()
        let shown = points.map {
            CGPoint(x: frame.minX + $0.x / size.width * frame.width,
                    y: frame.minY + $0.y / size.height * frame.height)
        }
        for point in shown {
            path.append(UIBezierPath(ovalIn: CGRect(x: point.x - 10, y: point.y - 10, width: 20, height: 20)))
        }
        if shown.count == 2 {
            path.move(to: shown[0])
            path.addLine(to: shown[1])
        }
        markerLayer.path = path.cgPath
    }

    private var calibration: RunwayCalibration? {
        let text = (distanceField.text ?? "").replacingOccurrences(of: ",", with: ".")
        guard points.count == 2, let meters = Double(text) else { return nil }
        return RunwayCalibration(board: points[0], mark: points[1], meters: meters)
    }

    @objc private func updateState() {
        switch points.count {
        case 0: instructionLabel.text = "Tap the takeoff board on the runway."
        case 1: instructionLabel.text = "Now tap a mark further back on the runway."
        default: instructionLabel.text = "Enter the distance between the marks, then tap Analyze."
        }
        analyzeButton.isEnabled = calibration != nil
    }

    // MARK: - Actions

    @objc private func clearTapped() {
        points = []
        updateState()
        drawMarks()
    }

    @objc private func cancelTapped() {
        dismiss(animated: true) { self.onFinish?(nil) }
    }

    @objc private func analyzeTapped() {
        guard let calibration, let size = imageView.image?.size else { return }
        if let data = try? JSONEncoder().encode(Saved(calibration: calibration, imageSize: size)) {
            UserDefaults.standard.set(data, forKey: Self.savedKey)
        }
        dismiss(animated: true) { self.onFinish?(calibration) }
    }
}
