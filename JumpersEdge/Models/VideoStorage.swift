//
//  VideoStorage.swift
//  JumpersEdge
//

import Foundation

/// Where recordings live. Only file names are saved, because iOS can move the
/// app's folder on an update, which breaks saved full paths.
nonisolated enum VideoStorage {

    static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JumpVideos", isDirectory: true)
    }

    static func storedName(for url: URL) -> String {
        url.lastPathComponent
    }

    /// Accepts a saved file name, or a full path saved by older versions.
    static func url(forStored stored: String) -> URL? {
        guard !stored.isEmpty else { return nil }
        return directory.appendingPathComponent((stored as NSString).lastPathComponent)
    }
}
