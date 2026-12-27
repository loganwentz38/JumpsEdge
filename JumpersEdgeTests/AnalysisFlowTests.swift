//
//  AnalysisFlowTests.swift
//  JumpersEdgeTests
//
//  Runs the real alerts in a window, with a fake analyzer and a temporary store.
//

import CoreData
import Foundation
import Testing
import UIKit
@testable import JumpersEdge

@MainActor
@Suite(.serialized)
final class AnalysisFlowTests {

    /// Finishes only when the test says so.
    private nonisolated final class FakeAnalyzer: ApproachAnalyzing {
        var completion: ((Result<JumpAnalysis, Error>) -> Void)?

        func analyze(videoURL: URL,
                     calibration: RunwayCalibration,
                     progress: @escaping (Float) -> Void,
                     completion: @escaping (Result<JumpAnalysis, Error>) -> Void) {
            self.completion = completion
        }
    }

    private final class ScreenLog {
        var changes: [Bool] = []
    }

    private let stack: CoreDataStack
    private let store: AthleteStore
    private let athleteID: UUID
    private let video = VideoStorage.directory.appendingPathComponent("a.mov")
    private let calibration: RunwayCalibration
    private let analyzer = FakeAnalyzer()
    private let screen = ScreenLog()
    private let window: UIWindow
    private var flow: AnalysisFlow?

    /// Starts an analysis of a video that is already linked, as after recording.
    init() async throws {
        let storeURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).sqlite")
        let defaults = try #require(UserDefaults(suiteName: "AnalysisFlowTests-\(UUID().uuidString)"))
        defaults.set(true, forKey: "hasSeededSampleAthletes")
        stack = CoreDataStack(storeURL: storeURL)
        store = AthleteStore(stack: stack, defaults: defaults, removeFile: { _ in
            Issue.record("The video file must not be deleted")
        })
        let athlete = Athlete(firstName: "Ann", lastName: "Lee", event: .longJump, height: 1.7)
        athleteID = athlete.id
        try store.add(athlete)
        try store.addVideo(video, toAthleteID: athleteID)
        calibration = try #require(RunwayCalibration(board: CGPoint(x: 900, y: 500), mark: CGPoint(x: 100, y: 500), meters: 10))

        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        let presenter = UIViewController()
        window.rootViewController = presenter
        window.isHidden = false

        flow = AnalysisFlow(presenter: presenter, analyzer: analyzer, store: store,
                            screenAwake: ScreenAwake { [screen] in screen.changes.append($0) })
        flow?.analyze(videoURL: video, athleteID: athleteID, calibration: calibration)
        _ = try await alert { $0.title == "Analyzing Approach" }
        #expect(screen.changes == [true])
    }

    isolated deinit {
        window.isHidden = true
    }

    private var analysis: JumpAnalysis {
        JumpAnalysis(approachSpeed: 8, topSpeed: 9, strideLength: 2.1, strideVariation: 0.03, videoURL: video)
    }

    private func finish(_ result: Result<JumpAnalysis, Error>) throws {
        let completion = try #require(analyzer.completion)
        completion(result)
        analyzer.completion = nil
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(condition())
    }

    /// Waits for a fully presented alert that matches.
    private func alert(where matches: (UIAlertController) -> Bool) async throws -> UIAlertController {
        var found: UIAlertController?
        try await wait {
            found = (window.rootViewController?.presentedViewController as? UIAlertController)
                .flatMap { !$0.isBeingPresented && !$0.isBeingDismissed && matches($0) ? $0 : nil }
            return found != nil
        }
        return try #require(found)
    }

    // MARK: - Tests

    @Test func successSavesOneAnalysisAndLinksTheVideoOnce() async throws {
        let saved = analysis
        try finish(.success(saved))
        let shown = try await alert { $0.title != "Analyzing Approach" }
        #expect(shown.message?.contains("Analysis complete for Ann Lee") == true)
        #expect(store.athletes[0].jumpAnalyses.map(\.id) == [saved.id])
        #expect(store.athletes[0].videoURLs == [video])
        #expect(screen.changes == [true, false])
    }

    @Test func aFailedAnalysisKeepsTheVideoAndSavesNothing() async throws {
        try finish(.failure(VideoAnalysisError.insufficientFrames))
        let shown = try await alert { $0.title != "Analyzing Approach" }
        #expect(shown.title == "Analysis Failed")
        #expect(store.athletes[0].jumpAnalyses.isEmpty)
        #expect(store.athletes[0].unanalyzedVideoURLs == [video])
        #expect(screen.changes == [true, false])
    }

    @Test func aFailedSaveIsReportedAndKeepsTheVideo() async throws {
        _ = AthleteEntity(context: stack.context)   // has no creation date, so the save fails
        try finish(.success(analysis))
        let shown = try await alert { $0.title != "Analyzing Approach" }
        #expect(shown.title == "Results Not Saved")
        #expect(shown.message == AthleteStoreError.notSaved.localizedDescription)
        #expect(store.athletes[0].jumpAnalyses.isEmpty)
        #expect(store.athletes[0].unanalyzedVideoURLs == [video])
        #expect(screen.changes == [true, false])
    }

    @Test func resultsAreSavedEvenIfTheWindowHasClosed() async throws {
        flow = nil
        window.rootViewController = nil
        try finish(.success(analysis))
        try await wait { screen.changes == [true, false] }
        #expect(store.athletes[0].jumpAnalyses.count == 1)
    }

    @Test func anAnalysisThatNeverFinishesLetsTheScreenSleep() async throws {
        flow = nil
        analyzer.completion = nil
        try await wait { screen.changes == [true, false] }
        #expect(store.athletes[0].jumpAnalyses.isEmpty)
    }
}
