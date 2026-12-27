//
//  ApproachMetricsTests.swift
//  JumpersEdgeTests
//

import Foundation
import Testing
@testable import JumpersEdge

struct ApproachMetricsTests {

    // 100 px per meter. Board at x = 1900, mark 10 m before it.
    let calibration = RunwayCalibration(board: CGPoint(x: 1900, y: 800),
                                        mark: CGPoint(x: 900, y: 800),
                                        meters: 10)!

    /// A runner `start` meters from the board at a steady `speed`, at 60fps.
    private func runner(speed: Double, start: Double = 18, seconds: Double,
                        boardX: Double = 1900, direction: Double = 1) -> [PoseSample] {
        (0..<Int(seconds * 60)).map { frame in
            let time = Double(frame) / 60
            let x = boardX - direction * (start - speed * time) * 100
            return PoseSample(time: time, hips: CGPoint(x: x, y: 700), leftAnkle: nil, rightAnkle: nil)
        }
    }

    @Test func distanceIsSignedAlongTheRunway() {
        #expect(calibration.metersFromBoard(CGPoint(x: 900, y: 800)) == 10)
        #expect(calibration.metersFromBoard(CGPoint(x: 1400, y: 300)) == 5)
        #expect(calibration.metersFromBoard(CGPoint(x: 2000, y: 800)) == -1)
    }

    @Test func rejectsUnusableMarks() {
        let point = CGPoint(x: 10, y: 10)
        #expect(RunwayCalibration(board: point, mark: point, meters: 10) == nil)
        #expect(RunwayCalibration(board: point, mark: CGPoint(x: 500, y: 10), meters: 0) == nil)
    }

    @Test func steadyRunUpToTheBoard() throws {
        let result = try ApproachMetrics.measure(runner(speed: 9, seconds: 2.5), calibration: calibration)
        #expect(abs(result.topSpeed - 9) < 0.05)
        #expect(abs(try #require(result.boardSpeed) - 9) < 0.05)
    }

    @Test func worksRunningRightToLeft() throws {
        let mirrored = try #require(RunwayCalibration(board: CGPoint(x: 100, y: 800),
                                                      mark: CGPoint(x: 1100, y: 800),
                                                      meters: 10))
        let samples = runner(speed: 8, seconds: 2.5, boardX: 100, direction: -1)
        let result = try ApproachMetrics.measure(samples, calibration: mirrored)
        #expect(abs(result.topSpeed - 8) < 0.05)
    }

    @Test func noBoardSpeedWhenClipEndsEarly() throws {
        let result = try ApproachMetrics.measure(runner(speed: 9, seconds: 1), calibration: calibration)
        #expect(result.boardSpeed == nil)
        #expect(abs(result.topSpeed - 9) < 0.05)
    }

    @Test func ignoresEverythingAfterTheBoard() throws {
        var samples = runner(speed: 9, seconds: 2)
        // Stops dead in the pit after reaching the board.
        samples += (120..<240).map {
            PoseSample(time: Double($0) / 60, hips: CGPoint(x: 2000, y: 700), leftAnkle: nil, rightAnkle: nil)
        }
        let result = try ApproachMetrics.measure(samples, calibration: calibration)
        #expect(abs(try #require(result.boardSpeed) - 9) < 0.1)
    }

    @Test func toleratesDroppedFramesAndOneBadDetection() throws {
        var samples = runner(speed: 9, seconds: 2.5).enumerated()
            .filter { $0.offset % 4 != 0 }.map(\.element)
        samples[30] = PoseSample(time: samples[30].time, hips: CGPoint(x: 1800, y: 700),
                                 leftAnkle: nil, rightAnkle: nil)
        let result = try ApproachMetrics.measure(samples, calibration: calibration)
        #expect(abs(result.topSpeed - 9) < 0.3)
    }

    @Test func standingStillIsNotARunUp() {
        #expect(throws: ApproachError.noRunUp) {
            try ApproachMetrics.measure(runner(speed: 0, seconds: 2), calibration: calibration)
        }
        #expect(throws: ApproachError.noRunUp) {
            try ApproachMetrics.measure([], calibration: calibration)
        }
    }

    @Test func flagsImpossibleSpeed() {
        #expect(throws: ApproachError.implausibleSpeed) {
            try ApproachMetrics.measure(runner(speed: 20, start: 40, seconds: 2), calibration: calibration)
        }
    }

    /// The bystander stands 0.3 m before the board, level with the runway, so
    /// the athlete runs straight past them.
    @Test(arguments: [true, false])
    func picksTheRunnerOverABystander(bystanderFirst: Bool) {
        let frames = runner(speed: 9, seconds: 2.5).enumerated().map { index, athlete in
            let bystander = PoseSample(time: athlete.time,
                                       hips: CGPoint(x: 1870 + (index % 2 == 0 ? 2 : -2), y: 703),
                                       leftAnkle: nil, rightAnkle: nil)
            return bystanderFirst ? [bystander, athlete] : [athlete, bystander]
        }
        let track = ApproachMetrics.athleteTrack(in: frames, calibration: calibration)
        #expect(track.count == 150)
        #expect(track.allSatisfy { $0.hips.y == 700 })
    }

    @Test func walkingBackPastTheBoardFirstDoesNotHideTheRun() throws {
        // Walks from 1 m past the board back to the 18 m start, then runs.
        let walk = (0..<570).map { frame -> PoseSample in
            let time = Double(frame) / 60
            return PoseSample(time: time, hips: CGPoint(x: 2000 - 200 * time, y: 700),
                              leftAnkle: nil, rightAnkle: nil)
        }
        let run = runner(speed: 9, seconds: 2.5).map {
            PoseSample(time: $0.time + 9.5, hips: $0.hips, leftAnkle: nil, rightAnkle: nil)
        }
        let result = try ApproachMetrics.measure(walk + run, calibration: calibration)
        #expect(abs(result.topSpeed - 9) < 0.1)
        #expect(abs(try #require(result.boardSpeed) - 9) < 0.1)
    }

    @Test func measuresStrideFromPlantedFeet() throws {
        // 8 m/s with a 2 m step every 0.25 s. Each foot is planted for the first
        // 0.1 s of its step and then swings to its next contact.
        let samples = (0..<135).map { frame -> PoseSample in
            let time = Double(frame) / 60
            func foot(offset: Int) -> CGPoint {
                // Each foot repeats every two steps (30 frames, 4 m).
                let shifted = frame - offset * 15 + 30
                let cycle = shifted / 30 - 1, phase = shifted % 30
                let planted = Double(cycle) * 4 + Double(offset) * 2
                let meters = phase < 6 ? planted : planted + 4 * Double(phase - 5) / 25
                return CGPoint(x: 100 + meters * 100, y: 800)
            }
            return PoseSample(time: time, hips: CGPoint(x: 100 + 8 * time * 100, y: 700),
                              leftAnkle: foot(offset: 0), rightAnkle: foot(offset: 1))
        }
        let result = try ApproachMetrics.measure(samples, calibration: calibration)
        #expect(abs(result.strideLength - 2) < 0.1)
        #expect(try #require(result.strideVariation) < 0.02)
    }

    @Test func strideIsZeroWithoutAnkles() throws {
        let result = try ApproachMetrics.measure(runner(speed: 9, seconds: 2.5), calibration: calibration)
        #expect(result.strideLength == 0)
        #expect(result.strideVariation == nil)
    }

    // MARK: - Choosing the athlete

    /// Someone moving steadily, `y` pixels down the frame. Negative speeds move
    /// away from the board.
    private func person(speed: Double, start: Double, seconds: Double, y: Double) -> [PoseSample] {
        runner(speed: speed, start: start, seconds: seconds).map {
            PoseSample(time: $0.time, hips: CGPoint(x: $0.hips.x, y: y), leftAnkle: nil, rightAnkle: nil)
        }
    }

    private func frames(_ people: [[PoseSample]]) -> [[PoseSample]] {
        (0..<(people.map(\.count).max() ?? 0)).map { frame in
            people.compactMap { frame < $0.count ? $0[frame] : nil }
        }
    }

    /// Both others cover more ground than the athlete's 14 m.
    @Test(arguments: [(-5.0, 1.0, 3.6), (6.0, 20.0, 3.2)])
    func picksTheFastestRunTowardTheBoard(speed: Double, start: Double, seconds: Double) throws {
        let athlete = person(speed: 9, start: 14, seconds: 1.6, y: 700)
        let other = person(speed: speed, start: start, seconds: seconds, y: 500)
        let track = ApproachMetrics.athleteTrack(in: frames([other, athlete]), calibration: calibration)
        #expect(track.allSatisfy { $0.hips.y == 700 })
        let result = try ApproachMetrics.measure(track, calibration: calibration)
        #expect(abs(result.topSpeed - 9) < 0.05)
    }

    /// One standing person is lost and another picked up 5 m closer to the board
    /// 0.4 s later. A line fitted across that jump looks like a sprint.
    @Test func aTrackThatJumpsBetweenPeopleIsNotTheAthlete() {
        let bystanders = (0..<120).map { frame -> [PoseSample] in
            if (60..<84).contains(frame) { return [] }
            return [PoseSample(time: Double(frame) / 60, hips: CGPoint(x: frame < 60 ? 900 : 1400, y: 500),
                               leftAnkle: nil, rightAnkle: nil)]
        }
        let athlete = person(speed: 7, start: 14, seconds: 2, y: 700)
        let all = zip(bystanders, athlete).map { $0 + [$1] }
        let track = ApproachMetrics.athleteTrack(in: all, calibration: calibration)
        #expect(track.allSatisfy { $0.hips.y == 700 })
        #expect(throws: ApproachError.noRunUp) {
            try ApproachMetrics.measure(bystanders.flatMap(\.self), calibration: calibration)
        }
    }

    @Test func anImpossiblyFastTrackDoesNotBeatTheAthlete() {
        let athlete = person(speed: 9, start: 14, seconds: 1.5, y: 700)
        let impossible = person(speed: 20, start: 30, seconds: 1.5, y: 500)
        let track = ApproachMetrics.athleteTrack(in: frames([impossible, athlete]), calibration: calibration)
        #expect(track.allSatisfy { $0.hips.y == 700 })
    }

    // MARK: - Several runs in one clip

    /// 8.4 m/s with a 2.1 m step every 0.25 s, planted for the first 0.1 s of each.
    private func strider(start: Double, seconds: Double, from startTime: Double) -> [PoseSample] {
        (0..<Int(seconds * 60)).map { frame in
            func foot(offset: Int) -> CGPoint {
                let shifted = frame - offset * 15 + 30
                let cycle = shifted / 30 - 1, phase = shifted % 30
                let planted = Double(cycle) * 4.2 + Double(offset) * 2.1
                let run = phase < 6 ? planted : planted + 4.2 * Double(phase - 5) / 25
                return CGPoint(x: 1900 - (start - run) * 100, y: 800)
            }
            let time = Double(frame) / 60
            return PoseSample(time: startTime + time, hips: CGPoint(x: 1900 - (start - 8.4 * time) * 100, y: 700),
                              leftAnkle: foot(offset: 0), rightAnkle: foot(offset: 1))
        }
    }

    /// An aborted run, a walk back, then a run that stops short of the board,
    /// starting 1 m from where the first one did.
    @Test func anAbortedRunDoesNotCorruptStrideLength() throws {
        let aborted = strider(start: 18, seconds: 1.5, from: 0)            // ends 5.4 m out
        let walkBack = (0..<464).map { frame -> PoseSample in
            let time = Double(frame) / 60
            return PoseSample(time: 1.5 + time, hips: CGPoint(x: 1900 - (5.4 + 1.5 * time) * 100, y: 700),
                              leftAnkle: nil, rightAnkle: nil)
        }
        let full = strider(start: 17, seconds: 1.75, from: 1.5 + 464.0 / 60)   // ends 2.3 m out
        let result = try ApproachMetrics.measure(aborted + walkBack + full, calibration: calibration)
        #expect(abs(result.strideLength - 2.1) < 0.1)
        #expect(abs(result.topSpeed - 8.4) < 0.1)
        #expect(result.boardSpeed == nil)
    }

    /// Repeatable noise of up to 8 cm, one frame in five missing and a 0.25 s
    /// dropout. Cut in two, neither half would have the 4 strides that
    /// strideVariation needs.
    @Test func noiseAndDroppedFramesDoNotSplitARun() throws {
        let samples = strider(start: 18, seconds: 2.3, from: 0).enumerated().filter { index, _ in
            index % 5 != 3 && !(62..<77).contains(index)
        }.map { index, sample in
            PoseSample(time: sample.time,
                       hips: CGPoint(x: sample.hips.x + 8 * sin(Double(index) * 2.3), y: 700),
                       leftAnkle: sample.leftAnkle, rightAnkle: sample.rightAnkle)
        }
        let result = try ApproachMetrics.measure(samples, calibration: calibration)
        #expect(abs(result.topSpeed - 8.4) < 0.5)
        #expect(abs(try #require(result.boardSpeed) - 8.4) < 0.5)
        #expect(abs(result.strideLength - 2.1) < 0.1)
        #expect(result.strideVariation != nil)
    }
}
