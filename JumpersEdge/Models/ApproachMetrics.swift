//
//  ApproachMetrics.swift
//  JumpersEdge
//
//  Turns tracked body positions into approach measurements. Foundation only,
//  so it can be tested without a camera or Vision.
//
//  Method
//  1. RunwayCalibration turns a pixel position into meters from the board.
//  2. athleteTrack links the people found in each frame into tracks and picks
//     the one with the fastest believable run toward the board.
//  3. measure takes the fastest run in that track. Top speed, board speed and
//     stride length all come from that one run.
//
//  Units are meters, seconds and m/s. Positions are the hips' distance still to
//  run: they count down to 0 at the board and are negative past it. Times are
//  media presentation times.
//
//  Assumptions and limits
//  - The iPad doesn't move, and films square to the runway (see RunwayCalibration).
//  - A faster runner heading the same way as the athlete would be picked instead.
//  - The constants below are judgment calls checked with synthetic data. Accuracy
//    has not been validated against timed runs.
//

import Foundation

/// Two points on the runway a known distance apart, in pixels of the upright
/// video frame.
///
/// The scale between them is treated as the same everywhere, which is only true
/// when the camera is square to the runway. If it is turned, the end of the
/// runway nearer the camera looks bigger, so speeds read too high there and too
/// low at the far end. A few degrees is enough: geometrically, at 5 degrees a
/// 9 m/s run can read more than 1 m/s off. Two marks can't detect or correct this,
/// so the marking screen asks the coach to film side-on.
nonisolated struct RunwayCalibration: Codable, Equatable, Sendable {
    let board: CGPoint
    let mark: CGPoint       // on the runway, before the board
    let meters: Double      // real distance from board to mark

    init?(board: CGPoint, mark: CGPoint, meters: Double) {
        // Closer than this, a slightly misplaced tap changes the scale too much.
        let minimumPixelsApart: CGFloat = 20
        guard meters > 0, meters.isFinite,
              hypot(mark.x - board.x, mark.y - board.y) >= minimumPixelsApart else { return nil }
        self.board = board
        self.mark = mark
        self.meters = meters
    }

    /// Distance still to run to the board, along the runway. Positive on the
    /// runway side of the board, negative past it.
    func metersFromBoard(_ point: CGPoint) -> Double {
        let dx = Double(mark.x - board.x), dy = Double(mark.y - board.y)
        let px = Double(point.x - board.x), py = Double(point.y - board.y)
        return (px * dx + py * dy) / (dx * dx + dy * dy) * meters
    }
}

/// One person in one frame, in pixels of the upright video frame.
nonisolated struct PoseSample: Sendable {
    let time: Double        // seconds into the video (presentation time)
    let hips: CGPoint
    let leftAnkle: CGPoint?
    let rightAnkle: CGPoint?
}

nonisolated struct ApproachResult: Sendable {
    let topSpeed: Double        // m/s
    let boardSpeed: Double?     // m/s over the last 0.5 s; nil if the athlete never reached the board
    let strideLength: Double    // meters; 0 if undeterminable
    /// How much the last strides stray from a smooth pattern, as a fraction of
    /// their length; nil with fewer than 4 strides.
    let strideVariation: Double?
}

nonisolated enum ApproachError: LocalizedError, Equatable {
    case noRunUp
    case implausibleSpeed

    var errorDescription: String? {
        switch self {
        case .noRunUp:
            return "No run-up toward the board was found. Keep the whole runway and the athlete's body in frame."
        case .implausibleSpeed:
            return "The measured speed is faster than anyone can run. Check the runway marks and the distance between them."
        }
    }
}

nonisolated enum ApproachMetrics {
    // Speeds, in m/s
    private static let minimumRunSpeed = 3.0    // slower than this is walking or jogging up
    private static let maximumSpeed = 13.0      // above the fastest sprinters
    private static let stoppedSpeed = 0.5       // at or below this, not moving toward the board

    /// A stop shorter than this (seconds) is treated as noise, not the end of a run.
    private static let minimumStop = 0.2
    /// A burst covering less than this (meters) is more likely a tracking slip than a run.
    private static let minimumRunDistance = 3.0
    /// A move this large (meters) between two frames is suspected of being a jump
    /// to another person. Smaller ones can't reach `minimumRunSpeed` by themselves.
    private static let suspiciousJump = 1.0

    /// How long (seconds) someone can go undetected and still be the same track.
    private static let maximumTrackGap = 0.5
    /// How far (meters) a detected hip position may wander between frames on its own.
    private static let positionSlack = 0.5

    /// Speed at a sample is fitted over this many seconds either side of it, which
    /// is about one stride, so the surge within each stride averages out.
    private static let speedHalfWindow = 0.25
    /// "Into the board" is the speed over this many seconds before reaching it.
    private static let boardWindow = 0.5
    /// A run ending within this many meters of the board counts as reaching it.
    private static let boardTolerance = 0.5

    /// Links each frame's people into tracks and returns the one with the fastest
    /// believable run toward the board, so bystanders, people running the other
    /// way and slower runners aren't mistaken for the athlete.
    static func athleteTrack(in frames: [[PoseSample]],
                             calibration: RunwayCalibration) -> [PoseSample] {
        var tracks: [[PoseSample]] = []
        for people in frames {
            // Closest pairs first, so the result doesn't depend on the order
            // Vision lists people in.
            var pairs: [(track: Int, person: Int, distance: Double)] = []
            for (t, track) in tracks.enumerated() {
                guard let last = track.last else { continue }
                for (p, person) in people.enumerated() {
                    let gap = person.time - last.time
                    let moved = abs(calibration.metersFromBoard(person.hips)
                                    - calibration.metersFromBoard(last.hips))
                    // How far a person could have moved since last seen.
                    guard gap > 0, gap <= maximumTrackGap,
                          moved <= positionSlack + maximumSpeed * gap else { continue }
                    let expected = predictedHips(of: track, at: person.time)
                    let distance = Double(hypot(person.hips.x - expected.x, person.hips.y - expected.y))
                    pairs.append((t, p, distance))
                }
            }

            var matchedTracks = Set<Int>(), matchedPeople = Set<Int>()
            for pair in pairs.sorted(by: { $0.distance < $1.distance })
            where !matchedTracks.contains(pair.track) && !matchedPeople.contains(pair.person) {
                tracks[pair.track].append(people[pair.person])
                matchedTracks.insert(pair.track)
                matchedPeople.insert(pair.person)
            }
            for (p, person) in people.enumerated() where !matchedPeople.contains(p) {
                tracks.append([person])
            }
        }

        let ranked = tracks.map { track in
            (track: track, topSpeed: fastestRun(in: runs(in: track, calibration: calibration))?.topSpeed)
        }
        if let best = ranked.filter({ $0.topSpeed != nil })
            .max(by: { ($0.topSpeed ?? 0) < ($1.topSpeed ?? 0) }) {
            return best.track
        }

        // Nobody has a believable run. Return whoever moved most, so that measure
        // can say whether the speed was impossible or there was no run at all.
        func travel(_ track: [PoseSample]) -> Double {
            distanceCovered(track.map { calibration.metersFromBoard($0.hips) })
        }
        return tracks.max { travel($0) < travel($1) } ?? []
    }

    /// Measures the fastest believable run in one person's track. Throws
    /// `ApproachError` if there isn't one. `samples` must be in time order.
    static func measure(_ samples: [PoseSample],
                        calibration: RunwayCalibration) throws -> ApproachResult {
        let candidates = runs(in: samples, calibration: calibration)
        guard let run = fastestRun(in: candidates) else {
            let isTooFast = candidates.contains {
                $0.topSpeed > maximumSpeed && distanceCovered($0.positions) >= minimumRunDistance
            }
            throw isTooFast ? ApproachError.implausibleSpeed : ApproachError.noRunUp
        }

        let times = run.samples.map(\.time)
        let positions = run.positions
        let reachedBoard = run.crossedBoard || (positions.last.map { $0 <= boardTolerance } ?? false)

        var boardSpeed: Double?
        if reachedBoard, let end = positions.indices.last {
            let window = positions.indices.filter { times[end] - times[$0] <= boardWindow }
            boardSpeed = speed(times: window.map { times[$0] }, positions: window.map { positions[$0] })
        }

        let strides = strideLengths(run.samples, bodySpeeds: run.speeds, calibration: calibration)
        return ApproachResult(topSpeed: run.topSpeed,
                              boardSpeed: boardSpeed,
                              strideLength: strides.isEmpty ? 0 : strides.reduce(0, +) / Double(strides.count),
                              strideVariation: strideVariation(Array(strides.suffix(8))))
    }

    // MARK: - Runs

    /// One continuous stretch of moving toward the board, before reaching it.
    private struct Run {
        let samples: [PoseSample]
        let positions: [Double]     // meters from the board, smoothed
        let speeds: [Double?]       // m/s toward the board; nil where unknown
        let crossedBoard: Bool
        let topSpeed: Double
    }

    /// Splits a track wherever the person is past the board or stops moving
    /// toward it. Flight, landing, walking back and an aborted earlier run
    /// therefore never mix with the run being measured.
    private static func runs(in samples: [PoseSample], calibration: RunwayCalibration) -> [Run] {
        let allPositions = medianFiltered(samples.map { calibration.metersFromBoard($0.hips) })
        var result: [Run] = []
        var start = 0
        for end in 0...allPositions.count where end == allPositions.count || allPositions[end] <= 0 {
            let stretch = Array(samples[start..<end])
            let positions = Array(allPositions[start..<end])
            let times = stretch.map(\.time)
            let speeds = speedsTowardBoard(times: times, positions: positions)
            for range in movingRanges(times: times, speeds: speeds) {
                guard let top = speeds[range].compactMap({ $0 }).max() else { continue }
                result.append(Run(samples: Array(stretch[range]),
                                  positions: Array(positions[range]),
                                  speeds: Array(speeds[range]),
                                  crossedBoard: range.upperBound == stretch.count && end < allPositions.count,
                                  topSpeed: top))
            }
            start = end + 1
        }
        return result
    }

    private static func fastestRun(in runs: [Run]) -> Run? {
        runs.filter {
            (minimumRunSpeed...maximumSpeed).contains($0.topSpeed)
                && distanceCovered($0.positions) >= minimumRunDistance
        }
        .max { $0.topSpeed < $1.topSpeed }
    }

    /// Ranges between stops. Samples with unknown speed never cause a split, so
    /// dropped frames don't cut a run in two.
    private static func movingRanges(times: [Double], speeds: [Double?]) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var start = 0
        var stoppedAt: Int?
        for i in speeds.indices {
            guard let speed = speeds[i], speed <= stoppedSpeed else {
                stoppedAt = nil
                continue
            }
            let stop = stoppedAt ?? i
            stoppedAt = stop
            if times[i] - times[stop] >= minimumStop {
                if stop > start { ranges.append(start..<stop) }
                start = i + 1
            }
        }
        if start < speeds.count { ranges.append(start..<speeds.count) }
        return ranges
    }

    private static func distanceCovered(_ positions: [Double]) -> Double {
        (positions.max() ?? 0) - (positions.min() ?? 0)
    }

    // MARK: - Helpers

    /// Where a tracked person should be at `time` if they keep moving as they
    /// were over the last 0.15 s (at most 10 samples).
    private static func predictedHips(of track: [PoseSample], at time: Double) -> CGPoint {
        let last = track[track.count - 1]
        guard let earlier = track.suffix(10).first(where: { last.time - $0.time <= 0.15 }),
              last.time > earlier.time else { return last.hips }
        let scale = CGFloat((time - last.time) / (last.time - earlier.time))
        return CGPoint(x: last.hips.x + (last.hips.x - earlier.hips.x) * scale,
                       y: last.hips.y + (last.hips.y - earlier.hips.y) * scale)
    }

    /// Speed toward the board around each sample, or nil where it can't be known:
    /// too little data, or a jump that looks like the track switching people.
    private static func speedsTowardBoard(times: [Double], positions: [Double]) -> [Double?] {
        var lower = 0, upper = 0
        return positions.indices.map { i in
            while times[i] - times[lower] > speedHalfWindow { lower += 1 }
            while upper < times.count, times[upper] - times[i] <= speedHalfWindow { upper += 1 }
            let window = Array(positions[lower..<upper])
            let largestMove = zip(window, window.dropFirst()).map { abs($0 - $1) }.max() ?? 0
            let progress = abs((window.last ?? 0) - (window.first ?? 0))
            if largestMove > suspiciousJump, largestMove > progress / 2 { return nil }
            return speed(times: Array(times[lower..<upper]), positions: window)
        }
    }

    /// Median of up to 5 neighbors. The window shrinks evenly at the ends so
    /// steady motion isn't biased there.
    private static func medianFiltered(_ values: [Double]) -> [Double] {
        values.indices.map { i in
            let half = min(2, i, values.count - 1 - i)
            return values[(i - half)...(i + half)].sorted()[half]
        }
    }

    /// Least-squares speed toward the board, or nil with too little data.
    private static func speed(times: [Double], positions: [Double]) -> Double? {
        guard times.count >= 5, let first = times.first, let last = times.last,
              last - first >= 0.2 else { return nil }
        let meanTime = times.reduce(0, +) / Double(times.count)
        let meanPosition = positions.reduce(0, +) / Double(positions.count)
        var covariance = 0.0, variance = 0.0
        for (time, position) in zip(times, positions) {
            covariance += (time - meanTime) * (position - meanPosition)
            variance += (time - meanTime) * (time - meanTime)
        }
        return -covariance / variance
    }

    /// Distances between consecutive foot contacts, in running order. A planted
    /// foot stays nearly still while the body moves past it: under 35% of body
    /// speed for at least 3 frames. Contacts within 0.6 m count as one, and only
    /// steps of 0.5 to 3.5 m are kept.
    private static func strideLengths(_ samples: [PoseSample],
                                      bodySpeeds: [Double?],
                                      calibration: RunwayCalibration) -> [Double] {
        var contacts: [Double] = []

        for ankle in [\PoseSample.leftAnkle, \PoseSample.rightAnkle] {
            var run: [Double] = []
            func endRun() {
                if run.count >= 3 { contacts.append(run.sorted()[run.count / 2]) }
                run = []
            }
            for i in samples.indices {
                guard i > 0, i < samples.count - 1,
                      let bodySpeed = bodySpeeds[i], bodySpeed >= minimumRunSpeed,
                      let before = samples[i - 1][keyPath: ankle],
                      let here = samples[i][keyPath: ankle],
                      let after = samples[i + 1][keyPath: ankle],
                      samples[i + 1].time - samples[i - 1].time <= 0.1 else {
                    endRun()
                    continue
                }
                let footSpeed = abs(calibration.metersFromBoard(after) - calibration.metersFromBoard(before))
                    / (samples[i + 1].time - samples[i - 1].time)
                if footSpeed < 0.35 * bodySpeed {
                    run.append(calibration.metersFromBoard(here))
                } else {
                    endRun()
                }
            }
            endRun()
        }

        // Vision can swap left and right mid-contact; merge those duplicates.
        var merged: [Double] = []
        for contact in contacts.sorted(by: >) where merged.last.map({ $0 - contact > 0.6 }) ?? true {
            merged.append(contact)
        }

        let steps = zip(merged, merged.dropFirst())
            .map { $0 - $1 }
            .filter { $0 >= 0.5 && $0 <= 3.5 }
        guard steps.count >= 2 else { return [] }
        // A missed contact shows up as one step of double length; leave it out.
        let median = steps.sorted()[(steps.count - 1) / 2]
        return steps.filter { $0 <= 1.5 * median }
    }

    /// Spread around a straight-line trend, because strides naturally lengthen
    /// as the athlete accelerates.
    private static func strideVariation(_ strides: [Double]) -> Double? {
        guard strides.count >= 4 else { return nil }
        let count = Double(strides.count)
        let mean = strides.reduce(0, +) / count
        let middle = (count - 1) / 2
        var covariance = 0.0, variance = 0.0
        for (i, stride) in strides.enumerated() {
            covariance += (Double(i) - middle) * (stride - mean)
            variance += (Double(i) - middle) * (Double(i) - middle)
        }
        let slope = covariance / variance
        let squares = strides.enumerated().map { i, stride in
            pow(stride - mean - slope * (Double(i) - middle), 2)
        }
        return (squares.reduce(0, +) / count).squareRoot() / mean
    }
}
