//
//  Athlete.swift
//  JumpersEdge
//
//  Created by Logan Wentz on 2/10/26.
//

import Foundation

enum JumpEvent: String, CaseIterable {
    case longJump = "Long Jump"
    case tripleJump = "Triple Jump"
    case both = "Both"
}

struct Athlete {
    let id: UUID
    let firstName: String
    let lastName: String
    let event: JumpEvent
    let height: Double              // meters (e.g. 1.83)
    var jumpAnalyses: [JumpAnalysis] = []
    var videoURLs: [URL] = []

    init(id: UUID = UUID(),
         firstName: String,
         lastName: String,
         event: JumpEvent,
         height: Double,
         jumpAnalyses: [JumpAnalysis] = [],
         videoURLs: [URL] = []) {
        self.id = id
        self.firstName = firstName
        self.lastName = lastName
        self.event = event
        self.height = height
        self.jumpAnalyses = jumpAnalyses
        self.videoURLs = videoURLs
    }

    var name: String {
        if lastName.isEmpty {
            return firstName
        }
        return firstName + " " + lastName
    }

    // MARK: - Computed Aggregate Stats

    var jumpCount: Int {
        jumpAnalyses.count
    }

    /// Speed into the board. 0.0 values mean the board was never reached.
    var averageApproachSpeed: Double? {
        average(of: \.approachSpeed)
    }

    var averageTopSpeed: Double? {
        average(of: \.topSpeed)
    }

    var averageStrideLength: Double? {
        // Exclude 0.0 values — they represent undetectable strides, not actual zero-length strides
        average(of: \.strideLength)
    }

    /// Score out of 100 for one approach, against the athlete's best top speed
    /// up to that date so later jumps don't change it.
    func score(for analysis: JumpAnalysis) -> Double? {
        let best = jumpAnalyses.filter { $0.date <= analysis.date }.map(\.topSpeed).max() ?? 0
        return ApproachScore.score(topSpeed: analysis.topSpeed,
                                   boardSpeed: analysis.approachSpeed,
                                   strideVariation: analysis.strideVariation,
                                   bestTopSpeed: max(best, analysis.topSpeed))
    }

    var averageScore: Double? {
        let scores = jumpAnalyses.compactMap { score(for: $0) }
        guard !scores.isEmpty else { return nil }
        return scores.reduce(0, +) / Double(scores.count)
    }

    private func average(of value: KeyPath<JumpAnalysis, Double>) -> Double? {
        let valid = jumpAnalyses.map { $0[keyPath: value] }.filter { $0 > 0 }
        guard !valid.isEmpty else { return nil }
        return valid.reduce(0, +) / Double(valid.count)
    }
}
