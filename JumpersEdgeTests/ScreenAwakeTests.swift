//
//  ScreenAwakeTests.swift
//  JumpersEdgeTests
//

import Testing
import UIKit
@testable import JumpersEdge

@MainActor
struct ScreenAwakeTests {

    private final class Log {
        var changes: [Bool] = []
    }

    private let log = Log()
    private let screen: ScreenAwake

    init() {
        screen = ScreenAwake { [log] in log.changes.append($0) }
    }

    @Test func theScreenStaysOnUntilTheLastUserIsDone() {
        let first = screen.keepAwake()
        let second = screen.keepAwake()
        first.release()
        #expect(log.changes == [true])
        second.release()
        #expect(log.changes == [true, false])
    }

    @Test func releasingTwiceDoesNotEndAnotherUsersTurn() {
        let first = screen.keepAwake()
        let second = screen.keepAwake()
        first.release()
        first.release()
        #expect(log.changes == [true])
        second.release()
        #expect(log.changes == [true, false])
    }

    @Test func aForgottenTokenIsReleased() {
        var token: ScreenAwake.Token? = screen.keepAwake()
        #expect(token != nil && log.changes == [true])
        token = nil
        #expect(log.changes == [true, false])
    }

    /// As when the camera screen appears again without having disappeared.
    @Test func replacingATokenKeepsTheScreenOn() {
        var token: ScreenAwake.Token? = screen.keepAwake()
        token = screen.keepAwake()
        #expect(token != nil && log.changes == [true])
        token = nil
        #expect(log.changes == [true, false])
    }

    @Test func theCameraScreenKeepsTheIPadAwakeOnlyWhileShowing() {
        let app = UIApplication.shared
        let camera = CameraViewController()
        #expect(!app.isIdleTimerDisabled)
        camera.viewWillAppear(false)
        #expect(app.isIdleTimerDisabled)
        camera.viewWillDisappear(false)
        #expect(!app.isIdleTimerDisabled)
    }
}
