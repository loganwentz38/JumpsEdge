//
//  VideoStorage.swift
//  JumpersEdge
//

import Foundation
import os

/// Where recordings live. Only file names are saved, because iOS can move the
/// app's folder on an update, which breaks saved full paths.
nonisolated enum VideoStorage {

    static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JumpVideos", isDirectory: true)
    }

    /// Creates the folder and has iOS encrypt recordings while the iPad is locked.
    /// "Unless open" lets a recording or analysis already under way finish. New
    /// files inherit this from the folder; existing ones are updated here.
    static func prepareDirectory() {
        let fileManager = FileManager.default
        let protection: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUnlessOpen]
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try fileManager.setAttributes(protection, ofItemAtPath: directory.path)
            for file in try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
                try fileManager.setAttributes(protection, ofItemAtPath: file.path)
            }
        } catch {
            Logger.store.error("Couldn't prepare the video folder: \(error.localizedDescription)")
        }
    }

    static func recordingDate(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.creationDate] as? Date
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
