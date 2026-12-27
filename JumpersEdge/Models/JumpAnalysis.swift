//
//  JumpAnalysis.swift
//  JumpersEdge
//

import Foundation

struct JumpAnalysis: Sendable {
    let id: UUID
    let approachSpeed: Double   // m/s into the board; 0.0 if the athlete never reached it
    let topSpeed: Double        // m/s; 0.0 for jumps recorded before it was measured
    let strideLength: Double    // meters, average over approach; 0.0 if undetectable
    let strideVariation: Double?    // see ApproachResult; nil if too few strides. Stored but not shown anywhere.
    let date: Date
    let videoURL: URL

    /// Speed into the board, or nil if it isn't known. Jumps without a top speed
    /// predate runway marks, and their approachSpeed came from an unreliable method.
    var boardSpeed: Double? {
        topSpeed > 0 && approachSpeed > 0 ? approachSpeed : nil
    }

    nonisolated init(id: UUID = UUID(),
         approachSpeed: Double,
         topSpeed: Double,
         strideLength: Double,
         strideVariation: Double? = nil,
         date: Date = Date(),
         videoURL: URL) {
        self.id = id
        self.approachSpeed = approachSpeed
        self.strideLength = strideLength
        self.topSpeed = topSpeed
        self.strideVariation = strideVariation
        self.date = date
        self.videoURL = videoURL
    }
}
