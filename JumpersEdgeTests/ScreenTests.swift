//
//  ScreenTests.swift
//  JumpersEdgeTests
//

import Foundation
import Testing
import UIKit
@testable import JumpersEdge

@MainActor
struct ScreenTests {

    /// Marks must follow the picture when the iPad rotates.
    @Test func runwayMarksStayOnTheImageAfterRotation() throws {
        let screen = MarkRunwayViewController(videoURL: URL(fileURLWithPath: "/missing.mov"))
        screen.loadViewIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        screen.imageView.image = UIGraphicsImageRenderer(size: CGSize(width: 1920, height: 1080), format: format).image { _ in }
        screen.points = [CGPoint(x: 1500, y: 800), CGPoint(x: 300, y: 800)]

        for size in [CGSize(width: 820, height: 1180), CGSize(width: 1180, height: 820)] {
            screen.view.frame = CGRect(origin: .zero, size: size)
            screen.view.layoutIfNeeded()

            let bounds = screen.imageView.bounds
            let scale = min(bounds.width / 1920, bounds.height / 1080)
            let expected = CGPoint(x: bounds.midX + (900 - 960) * scale, y: bounds.midY + (800 - 540) * scale)
            let drawn = try #require(screen.markerLayer.path).boundingBox
            #expect(abs(drawn.midX - expected.x) < 1)
            #expect(abs(drawn.midY - expected.y) < 1)
        }
    }

    @Test func athletePageListsKeptVideosAndHidesOldSpeeds() throws {
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
        try Data([0]).write(to: kept)
        defer { try? FileManager.default.removeItem(at: kept) }
        let missing = URL(fileURLWithPath: "/missing.mov")
        let old = JumpAnalysis(approachSpeed: 4.4, topSpeed: 0, strideLength: 2, videoURL: missing)

        // Not in the store, so the page shows exactly this.
        let page = AthleteDetailViewController(athlete: Athlete(
            firstName: "A", lastName: "B", event: .longJump, height: 1.8,
            jumpAnalyses: [old], videoURLs: [kept, URL(fileURLWithPath: "/also-missing.mov")]))
        page.loadViewIfNeeded()

        let texts = allTexts(in: page.view)
        #expect(texts.contains("Videos Not Analyzed"))
        #expect(texts.filter { $0 == "Analyze" }.count == 1)
        #expect(texts.contains("Delete Jump"))
        #expect(!texts.contains("4.4 m/s"))
    }

    private func allTexts(in view: UIView) -> [String] {
        if let button = view as? UIButton { return [button.title(for: .normal)].compactMap(\.self) }
        if let label = view as? UILabel { return [label.text].compactMap(\.self) }
        return view.subviews.flatMap(allTexts)
    }
}

struct RecordingStateTests {

    @Test func recordWaitsForThePreviousFile() {
        var state = RecordingState()
        #expect(state.canStart && state.canTapRecord)
        state.start()
        #expect(!state.canStart && state.canTapRecord)      // the button now stops
        state.stop()
        #expect(!state.canStart && !state.canTapRecord)
        state.finish()
        #expect(state.canStart && state.canTapRecord)
    }

    @Test func anInterruptionDoesNotReenableOrBlockTheButtonForGood() {
        var state = RecordingState()
        state.start()
        state.isCameraAvailable = false
        state.finish()                  // cut short, without Stop being tapped
        #expect(!state.canTapRecord)
        state.isCameraAvailable = true
        #expect(state.canStart && state.canTapRecord)

        state.start()
        state.stop()
        state.isCameraAvailable = false
        state.isCameraAvailable = true
        #expect(!state.canTapRecord)    // still waiting for the file
        state.finish()
        #expect(state.canTapRecord)
    }
}

struct AppBundleTests {

    @Test func privacyManifestIsInTheApp() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try #require(NSDictionary(contentsOf: url))
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        let apis = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        #expect(apis.contains { $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults" })
    }

    @Test func theMicrophoneIsNotRequested() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") == nil)
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil)
    }
}
