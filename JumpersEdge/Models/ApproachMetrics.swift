//
//  ApproachMetrics.swift
//  JumpersEdge
//
//  Turns tracked body positions into approach measurements. Foundation only,
//  so it can be tested without a camera or Vision.
//

import Foundation

/// Two points on the runway a known distance apart, in pixels of the upright
/// video frame.
nonisolated struct RunwayCalibration: Codable, Equatable, Sendable {
    let board: CGPoint
    let mark: CGPoint       // on the runway, before the board
    let meters: Double      // real distance from board to mark

    init?(board: CGPoint, mark: CGPoint, meters: Double) {
        guard meters > 0, meters.isFinite,
              hypot(mark.x - board.x, mark.y - board.y) >= 20 else { return nil }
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
    let time: Double        // seconds
    let hips: CGPoint
    let leftAnkle: CGPoint?
    let rightAnkle: CGPoint?
}

nonisolated struct ApproachResult: Sendable {
    let topSpeed: Double        // m/s
    let boardSpeed: Double?     // m/s; nil if the athlete never reached the board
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
    private static let minimumRunSpeed = 3.0    // m/s
    private static let maximumSpeed = 13.0      // m/s, above the fastest sprinters

    /// Links each frame's people into tracks and returns the one that travels
    /// furthest along the runway, so bystanders (even large ones near the
    /// camera) aren't mistaken for the athlete.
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
                    guard gap > 0, gap <= 0.5, moved <= 0.5 + maximumSpeed * gap else { continue }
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

        func travel(_ track: [PoseSample]) -> Double {
            let positions = track.map { calibration.metersFromBoard($0.hips) }
            return (positions.max() ?? 0) - (positions.min() ?? 0)
        }
        return tracks.max { travel($0) < travel($1) } ?? []
    }

    static func measure(_ samples: [PoseSample],
                        calibration: RunwayCalibration) throws -> ApproachResult {
        let allPositions = medianFiltered(samples.map { calibration.metersFromBoard($0.hips) })

        // Look at each stretch spent on the runway side of the board and keep the
        // fastest. This ignores flight and landing, and walking back past the
        // board before or after the run.
        var approach = 0..<0
        var speeds: [Double?] = []
        var fastest = -Double.infinity
        var start = 0
        for end in 0...allPositions.count where end == allPositions.count || allPositions[end] <= 0 {
            let candidate = speedsTowardBoard(times: samples[start..<end].map(\.time),
                                              positions: Array(allPositions[start..<end]))
            if let top = candidate.compactMap({ $0 }).max(), top > fastest {
                (approach, speeds, fastest) = (start..<end, candidate, top)
            }
            start = end + 1
        }

        let run = Array(samples[approach])
        let times = run.map(\.time)
        let positions = Array(allPositions[approach])
        let crossedBoard = approach.upperBound < allPositions.count
        let reachedBoard = crossedBoard || (positions.last.map { $0 <= 0.5 } ?? false)

        guard let topSpeed = speeds.compactMap({ $0 }).max(),
              topSpeed >= minimumRunSpeed else { throw ApproachError.noRunUp }
        guard topSpeed <= maximumSpeed else { throw ApproachError.implausibleSpeed }

        var boardSpeed: Double?
        if reachedBoard, let end = positions.indices.last {
            let window = positions.indices.filter { times[end] - times[$0] <= 0.5 }
            boardSpeed = speed(times: window.map { times[$0] }, positions: window.map { positions[$0] })
        }

        let strides = strideLengths(run, bodySpeeds: speeds, calibration: calibration)
        return ApproachResult(topSpeed: topSpeed,
                              boardSpeed: boardSpeed,
                              strideLength: strides.isEmpty ? 0 : strides.reduce(0, +) / Double(strides.count),
                              strideVariation: strideVariation(Array(strides.suffix(8))))
    }

    // MARK: - Helpers

    /// Where a tracked person should be at `time` if they keep moving as they were.
    private static func predictedHips(of track: [PoseSample], at time: Double) -> CGPoint {
        let last = track[track.count - 1]
        guard let earlier = track.suffix(10).first(where: { last.time - $0.time <= 0.15 }),
              last.time > earlier.time else { return last.hips }
        let scale = CGFloat((time - last.time) / (last.time - earlier.time))
        return CGPoint(x: last.hips.x + (last.hips.x - earlier.hips.x) * scale,
                       y: last.hips.y + (last.hips.y - earlier.hips.y) * scale)
    }

    /// Speed toward the board around each sample.
    private static func speedsTowardBoard(times: [Double], positions: [Double]) -> [Double?] {
        positions.indices.map { i in
            let window = positions.indices.filter { abs(times[$0] - times[i]) <= 0.25 }
            return speed(times: window.map { times[$0] }, positions: window.map { positions[$0] })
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
    /// foot stays nearly still while the body moves past it.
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
