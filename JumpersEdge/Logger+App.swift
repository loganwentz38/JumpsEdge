//
//  Logger+App.swift
//  JumpersEdge
//
//  Shared os.Logger instances for structured, release-safe logging.
//  Interpolated strings are private by default: release logs show them as
//  <private>. Mark a value `privacy: .public` only if it holds nothing personal.
//

import Foundation
import os

extension Logger {
    nonisolated private static let subsystem = Bundle.main.bundleIdentifier ?? "JumpersEdge"

    nonisolated static let camera = Logger(subsystem: subsystem, category: "camera")
    nonisolated static let store = Logger(subsystem: subsystem, category: "store")
    nonisolated static let coreData = Logger(subsystem: subsystem, category: "coredata")
}
