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
}
