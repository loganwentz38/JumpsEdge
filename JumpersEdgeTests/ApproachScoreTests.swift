//
//  ApproachScoreTests.swift
//  JumpersEdgeTests
//

import Foundation
import Testing
@testable import JumpersEdge

struct ApproachScoreTests {

    private func isClose(_ value: Double?, _ expected: Double) -> Bool {
        value.map { abs($0 - expected) < 0.001 } ?? false
    }

    @Test func bestPossibleApproachScoresFull() {
        #expect(isClose(ApproachScore.score(topSpeed: 10, boardSpeed: 9.9, strideVariation: 0.01, bestTopSpeed: 10), 100))
    }

    @Test func eachPartCostsItsWeight() {
        #expect(isClose(ApproachScore.score(topSpeed: 10, boardSpeed: 8, strideVariation: 0.01, bestTopSpeed: 10), 60))
        #expect(isClose(ApproachScore.score(topSpeed: 8, boardSpeed: 8, strideVariation: 0.01, bestTopSpeed: 10), 70))
        #expect(isClose(ApproachScore.score(topSpeed: 10, boardSpeed: 10, strideVariation: 0.2, bestTopSpeed: 10), 70))
    }

    @Test func noScoreWhenSomethingIsMissing() {
        #expect(ApproachScore.score(topSpeed: 10, boardSpeed: 0, strideVariation: 0.01, bestTopSpeed: 10) == nil)
        #expect(ApproachScore.score(topSpeed: 10, boardSpeed: 10, strideVariation: nil, bestTopSpeed: 10) == nil)
        #expect(ApproachScore.score(topSpeed: 0, boardSpeed: 9, strideVariation: 0.01, bestTopSpeed: 10) == nil)
    }

    @Test @MainActor func laterBestDoesNotChangeAnEarlierScore() {
        func jump(_ speed: Double, day: Double) -> JumpAnalysis {
            JumpAnalysis(approachSpeed: speed, topSpeed: speed, strideLength: 2, strideVariation: 0.01,
                         date: Date(timeIntervalSince1970: day * 86_400),
                         videoURL: URL(fileURLWithPath: "/tmp/video.mov"))
        }
        let first = jump(8, day: 1), second = jump(10, day: 2), third = jump(8, day: 3)
        let athlete = Athlete(firstName: "A", lastName: "B", event: .longJump, height: 1.8,
                              jumpAnalyses: [first, second, third])
        #expect(isClose(athlete.score(for: first), 100))
        #expect(isClose(athlete.score(for: third), 70))
    }
}

struct VideoStorageTests {

    @Test func oldFullPathsResolveToTheCurrentFolder() {
        let old = "/var/mobile/Containers/Data/Application/OLD-ID/Documents/JumpVideos/jump_1.mov"
        let expected = VideoStorage.directory.appendingPathComponent("jump_1.mov")
        #expect(VideoStorage.url(forStored: old) == expected)
        #expect(VideoStorage.url(forStored: "jump_1.mov") == expected)
        #expect(VideoStorage.storedName(for: expected) == "jump_1.mov")
    }

    @Test func emptyNameHasNoVideo() {
        #expect(VideoStorage.url(forStored: "") == nil)
    }
}

struct HeightInputTests {

    @Test func acceptsPointCommaAndEmpty() {
        #expect(HeightInput.parse(" 1.83 ") == 1.83)
        #expect(HeightInput.parse("1,83") == 1.83)
        #expect(HeightInput.parse("") == 0)
        #expect(HeightInput.parse(nil) == 0)
    }

    @Test(arguments: ["abc", "1.8.3", "183", "0", "-1.8", "nan"])
    func rejectsAnythingElse(text: String) {
        #expect(HeightInput.parse(text) == nil)
    }
}
