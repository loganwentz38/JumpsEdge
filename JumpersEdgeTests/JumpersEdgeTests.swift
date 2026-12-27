//
//  JumpersEdgeTests.swift
//  JumpersEdgeTests
//
//  Created by Logan Wentz on 1/15/26.
//

import Foundation
import Testing
@testable import JumpersEdge

struct AthleteTests {

    let dummyURL = URL(fileURLWithPath: "/tmp/video.mov")

    // MARK: - Name

    @Test func nameWithLastName() {
        let athlete = Athlete(firstName: "Logan", lastName: "Wentz", event: .longJump, height: 1.83)
        #expect(athlete.name == "Logan Wentz")
    }

    @Test func nameWithEmptyLastName() {
        let athlete = Athlete(firstName: "Logan", lastName: "", event: .longJump, height: 1.83)
        #expect(athlete.name == "Logan")
    }

    // MARK: - Aggregates with no analyses

    @Test func aggregatesAreNilWithNoJumps() {
        let athlete = Athlete(firstName: "A", lastName: "B", event: .tripleJump, height: 1.75)
        #expect(athlete.jumpCount == 0)
        #expect(athlete.averageApproachSpeed == nil)
        #expect(athlete.averageTopSpeed == nil)
        #expect(athlete.averageStrideLength == nil)
    }

    // MARK: - Aggregates with analyses

    @Test func averageApproachSpeed() {
        let analyses = [
            JumpAnalysis(approachSpeed: 8.0, topSpeed: 10.0, strideLength: 2.1, videoURL: dummyURL),
            JumpAnalysis(approachSpeed: 10.0, topSpeed: 10.0, strideLength: 2.3, videoURL: dummyURL)
        ]
        let athlete = Athlete(firstName: "A", lastName: "B", event: .longJump, height: 1.80, jumpAnalyses: analyses)
        #expect(athlete.averageApproachSpeed == 9.0)
    }

    @Test func averagesSkipUnmeasuredSpeeds() {
        let analyses = [
            JumpAnalysis(approachSpeed: 0.0, topSpeed: 9.0, strideLength: 2.0, videoURL: dummyURL),
            JumpAnalysis(approachSpeed: 8.0, topSpeed: 9.0, strideLength: 2.0, videoURL: dummyURL)
        ]
        let athlete = Athlete(firstName: "A", lastName: "B", event: .both, height: 1.80, jumpAnalyses: analyses)
        #expect(athlete.averageApproachSpeed == 8.0)
        #expect(athlete.averageTopSpeed == 9.0)
    }

    /// Jumps from before top speed was measured have a speed from a faulty method.
    @Test func boardSpeedIgnoresJumpsWithoutATopSpeed() {
        let old = JumpAnalysis(approachSpeed: 4.0, topSpeed: 0.0, strideLength: 2.0, videoURL: dummyURL)
        let new = JumpAnalysis(approachSpeed: 8.0, topSpeed: 9.0, strideLength: 2.0, videoURL: dummyURL)
        #expect(old.boardSpeed == nil)
        #expect(old.approachSpeed == 4.0)
        let athlete = Athlete(firstName: "A", lastName: "B", event: .both, height: 1.80, jumpAnalyses: [old, new])
        #expect(athlete.averageApproachSpeed == 8.0)
    }

    @Test func unanalyzedVideosLeaveOutAnalyzedAndRepeatedOnes() {
        let kept = URL(fileURLWithPath: "/tmp/kept.mov")
        let athlete = Athlete(firstName: "A", lastName: "B", event: .both, height: 1.80,
                              jumpAnalyses: [JumpAnalysis(approachSpeed: 8, topSpeed: 9, strideLength: 2, videoURL: dummyURL)],
                              videoURLs: [dummyURL, kept, kept])
        #expect(athlete.unanalyzedVideoURLs == [kept])
    }

    @Test func averageStrideLengthExcludesZeros() {
        let analyses = [
            JumpAnalysis(approachSpeed: 8.0, topSpeed: 10.0, strideLength: 0.0, videoURL: dummyURL),
            JumpAnalysis(approachSpeed: 9.0, topSpeed: 10.0, strideLength: 2.4, videoURL: dummyURL),
            JumpAnalysis(approachSpeed: 9.5, topSpeed: 10.0, strideLength: 2.6, videoURL: dummyURL)
        ]
        let athlete = Athlete(firstName: "A", lastName: "B", event: .longJump, height: 1.80, jumpAnalyses: analyses)
        #expect(athlete.averageStrideLength == 2.5)
    }

    @Test func averageStrideLengthNilWhenAllZero() {
        let analyses = [
            JumpAnalysis(approachSpeed: 8.0, topSpeed: 10.0, strideLength: 0.0, videoURL: dummyURL)
        ]
        let athlete = Athlete(firstName: "A", lastName: "B", event: .longJump, height: 1.80, jumpAnalyses: analyses)
        #expect(athlete.averageStrideLength == nil)
    }
}

struct JumpEventTests {

    @Test func allCases() {
        #expect(JumpEvent.allCases.count == 3)
    }

    @Test func rawValues() {
        #expect(JumpEvent.longJump.rawValue == "Long Jump")
        #expect(JumpEvent.tripleJump.rawValue == "Triple Jump")
        #expect(JumpEvent.both.rawValue == "Both")
    }
}
