//
//  StatsViewController.swift
//  JumpersEdge
//
//  Created by Logan Wentz on 2/10/26.
//

import UIKit

class StatsViewController: UIViewController,
                           UICollectionViewDelegate,
                           UICollectionViewDataSource,
                           UICollectionViewDelegateFlowLayout {

    @IBOutlet weak var collectionView: UICollectionView!

    /// A copy taken when the grid reloads. Reading the store for each cell could
    /// disagree with the cell count if another window changed it in between.
    private var athletes: [Athlete] = []

    override func viewDidLoad() {
        super.viewDidLoad()

        title = "Athletes"

        collectionView.delegate = self
        collectionView.dataSource = self
        collectionView.contentInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)

        // Disable automatic sizing so sizeForItemAt is used
        if let layout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout {
            layout.estimatedItemSize = .zero
        }

        NotificationCenter.default.addObserver(self,
                                               selector: #selector(reloadAthletes),
                                               name: AthleteStore.didChange,
                                               object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadAthletes()
    }

    @objc private func reloadAthletes() {
        athletes = AthleteStore.shared.athletes
        collectionView.reloadData()
        updateUnlinkedVideosButton()
    }

    // MARK: - Unlinked Videos

    /// Shown when there are some, and also when the check failed, so a problem
    /// isn't mistaken for having none.
    private func updateUnlinkedVideosButton() {
        let unlinked = try? AthleteStore.shared.unlinkedVideoURLs()
        guard unlinked?.isEmpty != true else {
            navigationItem.rightBarButtonItem = nil
            return
        }
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Unlinked Videos",
                                                            style: .plain,
                                                            target: self,
                                                            action: #selector(unlinkedVideosTapped))
    }

    @objc private func unlinkedVideosTapped() {
        guard reportingErrors({ _ = try AthleteStore.shared.unlinkedVideoURLs() }) else { return }
        navigationController?.pushViewController(UnlinkedVideosViewController(), animated: true)
    }

    // MARK: - Collection View Data

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        return 1
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return athletes.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: StatCell.reuseIdentifier, for: indexPath) as? StatCell else {
            return UICollectionViewCell()
        }
        cell.configure(with: athletes[indexPath.item])
        return cell
    }

    // MARK: - Layout

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let inset = collectionView.contentInset.left + collectionView.contentInset.right
        let spacing: CGFloat = 12
        let width = (collectionView.bounds.width - inset - spacing * 2) / 3
        return CGSize(width: width, height: width * 1.3)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let detailVC = AthleteDetailViewController(athlete: athletes[indexPath.item])
        navigationController?.pushViewController(detailVC, animated: true)
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        minimumInteritemSpacingForSectionAt section: Int) -> CGFloat {
        return 12
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        minimumLineSpacingForSectionAt section: Int) -> CGFloat {
        return 12
    }
}
