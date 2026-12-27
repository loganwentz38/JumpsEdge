//
//  CardStyle.swift
//  JumpersEdge
//
//  Cards and dialogs shared by the screens that list jumps and videos.
//

import UIKit

enum CardStyle {

    static func makeCard() -> (card: UIView, stack: UIStackView) {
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

        return (card, stack)
    }

    static func makeCardHeader(title: String, date: Date?) -> UIView {
        let headerRow = UIStackView()
        headerRow.axis = .horizontal
        headerRow.distribution = .equalSpacing

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 14, weight: .bold)
        titleLabel.textColor = AppColors.onSurface

        let dateLabel = UILabel()
        dateLabel.text = date.map {
            DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .short)
        }
        dateLabel.font = .systemFont(ofSize: 12)
        dateLabel.textColor = AppColors.onSurfaceVariant

        headerRow.addArrangedSubview(titleLabel)
        headerRow.addArrangedSubview(dateLabel)
        return headerRow
    }

    static func makeCardButton(_ title: String, color: UIColor = .white, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(primaryAction: UIAction(title: title) { _ in action() })
        button.setTitleColor(color, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        return button
    }
}

extension UIViewController {

    /// Asks before deleting something. The lists refresh by themselves.
    func confirmDelete(title: String, message: String, delete: @escaping () throws -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            self?.reportingErrors(delete)
        })
        present(alert, animated: true)
    }

    func presentAthletePicker(_ athletes: [Athlete],
                              message: String,
                              source: (view: UIView, rect: CGRect),
                              onCancel: (() -> Void)? = nil,
                              onPick: @escaping (UUID) -> Void) {
        let sheet = UIAlertController(
            title: "Select Athlete",
            message: message,
            preferredStyle: .actionSheet
        )

        for athlete in athletes {
            sheet.addAction(UIAlertAction(title: athlete.name, style: .default) { _ in onPick(athlete.id) })
        }

        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in onCancel?() })

        if let popover = sheet.popoverPresentationController {
            popover.sourceView = source.view
            popover.sourceRect = source.rect
        }

        present(sheet, animated: true)
    }
}
