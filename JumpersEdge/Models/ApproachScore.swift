//
//  ApproachScore.swift
//  JumpersEdge
//

import Foundation

/// Rates one approach from 0 to 100. The weights and ranges are starting points
/// to tune with coaches.
nonisolated enum ApproachScore {
    private static let heldSpeedWeight = 0.4
    private static let topSpeedWeight = 0.3
    private static let strideWeight = 0.3

    /// - Parameters:
    ///   - bestTopSpeed: the athlete's best so far, including this approach, so
    ///     athletes are compared with themselves.
    ///   - strideVariation: see `ApproachResult.strideVariation`.
    /// - Returns: nil unless all three parts were measured, so scores stay comparable.
    static func score(topSpeed: Double, boardSpeed: Double,
                      strideVariation: Double?, bestTopSpeed: Double) -> Double? {
        guard topSpeed > 0, boardSpeed > 0, bestTopSpeed > 0, let strideVariation else { return nil }
        let held = scaled(boardSpeed / topSpeed, zeroAt: 0.85, fullAt: 0.98)
        let top = scaled(topSpeed / bestTopSpeed, zeroAt: 0.85, fullAt: 1)
        let stride = scaled(strideVariation, zeroAt: 0.12, fullAt: 0.02)
        return 100 * (heldSpeedWeight * held + topSpeedWeight * top + strideWeight * stride)
    }

    private static func scaled(_ value: Double, zeroAt: Double, fullAt: Double) -> Double {
        min(1, max(0, (value - zeroAt) / (fullAt - zeroAt)))
    }
}
