//
//  UnlinkedVideosViewController.swift
//  JumpersEdge
//

import UIKit

/// Lists recordings that belong to no athlete, for example because the app closed
/// while recording, so the coach can watch, assign or delete them.
final class UnlinkedVideosViewController: UIViewController {

    private let store: AthleteStore
    private let contentStack = UIStackView()

    init(store: AthleteStore = .shared) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("UnlinkedVideosViewController must be created with init(store:)")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Unlinked Videos"
        view.backgroundColor = AppColors.surface
        setupScrollView()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(reloadVideos),
                                               name: AthleteStore.didChange,
                                               object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadVideos()
    }

    // MARK: - Layout

    private func setupScrollView() {
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 32),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -32),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -32),
            contentStack.widthAnchor.constraint(equalTo: scrollView.widthAnchor, constant: -64),
        ])
    }

    @objc private func reloadVideos() {
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        do {
            let videos = try store.unlinkedVideoURLs()
            addMessage(videos.isEmpty
                ? "No unlinked videos. Every recording belongs to an athlete."
                : "These recordings don't belong to an athlete. Assign each one to an athlete, or delete it.")
            videos.forEach { contentStack.addArrangedSubview(makeVideoCard(url: $0)) }
        } catch {
            addMessage(error.localizedDescription)
        }
    }

    private func addMessage(_ text: String) {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 15)
        label.textColor = AppColors.onSurfaceVariant
        label.textAlignment = .center
        label.numberOfLines = 0
        contentStack.addArrangedSubview(label)
    }

    private func makeVideoCard(url: URL) -> UIView {
        let (card, stack) = CardStyle.makeCard()
        stack.addArrangedSubview(CardStyle.makeCardHeader(title: "Video", date: VideoStorage.recordingDate(of: url)))

        let buttons = UIStackView(arrangedSubviews: [
            CardStyle.makeCardButton("Play Video") { [weak self] in self?.playVideo(at: url) },
            CardStyle.makeCardButton("Assign to Athlete") { [weak self, weak card] in
                guard let self, let card else { return }
                self.assign(url, from: card)
            },
            CardStyle.makeCardButton("Delete Video", color: AppColors.error) { [weak self] in
                guard let self else { return }
                self.confirmDelete(title: "Delete this video?",
                                   message: "The video will be permanently removed. This action cannot be undone.") { [store = self.store] in
                    try store.deleteUnlinkedVideo(url)
                }
            },
        ])
        buttons.distribution = .fillEqually
        stack.addArrangedSubview(buttons)
        return card
    }

    // MARK: - Assign

    private func assign(_ url: URL, from card: UIView) {
        let athletes = store.athletes
        guard !athletes.isEmpty else {
            showMessage("Add an athlete first, then come back to assign this video.", title: "No Athletes")
            return
        }
        presentAthletePicker(athletes,
                             message: "Choose an athlete for this video. You can then analyze it from their page.",
                             source: (card, card.bounds)) { [weak self] athleteID in
            guard let self else { return }
            self.reportingErrors { try self.store.assignUnlinkedVideo(url, toAthleteID: athleteID) }
        }
    }
}
