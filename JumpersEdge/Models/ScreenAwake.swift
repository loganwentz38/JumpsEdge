//
//  ScreenAwake.swift
//  JumpersEdge
//

import UIKit

/// Stops the iPad locking itself while anything needs the screen on.
///
/// The setting belongs to the whole app, so each user holds a token and the
/// screen may sleep again only when every token has been released.
final class ScreenAwake {
    static let shared = ScreenAwake { UIApplication.shared.isIdleTimerDisabled = $0 }

    private let setAwake: (Bool) -> Void
    private var tokenCount = 0 {
        didSet {
            if (tokenCount > 0) != (oldValue > 0) { setAwake(tokenCount > 0) }
        }
    }

    /// The parameter exists so tests can avoid the app's own setting.
    init(setAwake: @escaping (Bool) -> Void) {
        self.setAwake = setAwake
    }

    /// Keeps the screen on until the token is released or no longer referenced.
    func keepAwake() -> Token {
        tokenCount += 1
        return Token(owner: self)
    }

    final class Token {
        private var owner: ScreenAwake?

        fileprivate init(owner: ScreenAwake) {
            self.owner = owner
        }

        /// Safe to call more than once.
        func release() {
            owner?.tokenCount -= 1
            owner = nil
        }

        // Covers a window that closes without telling its screens. `isolated`
        // because the last reference can go away on a background thread.
        isolated deinit {
            release()
        }
    }
}
