//
//  StorageAndInputTests.swift
//  JumpersEdgeTests
//

import Foundation
import Testing
@testable import JumpersEdge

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
