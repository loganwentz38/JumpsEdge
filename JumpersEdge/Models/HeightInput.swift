//
//  HeightInput.swift
//  JumpersEdge
//

import Foundation

nonisolated enum HeightInput {
    static let errorMessage = "Enter the height in meters, such as 1.83, or leave it empty."

    /// Meters from typed text: 0 when left empty, nil when it isn't a plausible
    /// height. Accepts a decimal comma.
    static func parse(_ text: String?) -> Double? {
        let trimmed = (text ?? "").trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return 0 }
        guard let meters = Double(trimmed.replacingOccurrences(of: ",", with: ".")),
              (1.0...2.5).contains(meters) else { return nil }
        return meters
    }
}
