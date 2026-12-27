//
//  JumpersEdgeUITests.swift
//  JumpersEdgeUITests
//
//  Created by Logan Wentz on 1/15/26.
//

import XCTest

final class JumpersEdgeUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testMainScreenAppears() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["Welcome Back, Coach"].waitForExistence(timeout: 10))
        for title in ["View Athlete Stats", "Add Athlete", "Record Jump"] {
            XCTAssertTrue(app.buttons[title].isHittable, "\(title) can't be tapped")
        }
    }
}
