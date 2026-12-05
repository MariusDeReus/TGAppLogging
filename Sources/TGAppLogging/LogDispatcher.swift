//
//  LogDispatcher.swift
//  TGAppLogging
//

import Foundation
import Logging

/// Holds the logger `AppLog` logs to. Until a `LoggingManager` installs one, messages are dropped.
enum LogDispatcher {

    private final class Storage: @unchecked Sendable {
        // Unchecked: `logger` is only accessed with the lock held.
        let lock = NSLock()
        var logger = Logger(label: "TGAppLogging") { _ in SwiftLogNoOpLogHandler() }
    }

    private static let storage = Storage()

    static var logger: Logger {

        storage.lock.withLock { storage.logger }
    }

    static func install(_ logger: Logger) {

        storage.lock.withLock { storage.logger = logger }
    }
}
