//
//  OSLogHandler.swift
//  TGAppLogging
//

import Foundation
import Logging
import os

/// Writes log messages to the system log, so they show in Console.app and Xcode
struct OSLogHandler: LogHandler {

    var logLevel: Logger.Level
    var metadata: Logger.Metadata = [:]

    private let osLogger: os.Logger
    private let formatsMessages: Bool

    init(
        logLevel: Logger.Level,
        formatsMessages: Bool
    ) {

        self.logLevel = logLevel
        self.formatsMessages = formatsMessages
        osLogger = os.Logger(subsystem: Bundle.main.bundleIdentifier ?? "TGAppLogging", category: "app")
    }

    subscript(metadataKey key: String) -> Logger.Metadata.Value? {

        get {
            metadata[key]
        }
        set {
            metadata[key] = newValue
        }
    }

    func log(event: LogEvent) {

        let text: String
        if formatsMessages {
            text = LogLineFormatter.consoleLine(
                level: event.level,
                message: event.message.description,
                file: event.file,
                function: event.function,
                line: event.line
            )
        } else {
            text = event.message.description
        }
        osLogger.log(level: event.level.osLogType, "\(text, privacy: .public)")
    }
}

private extension Logger.Level {

    var osLogType: OSLogType {

        switch self {
            case .trace, .debug:
                return .debug
            case .info, .notice:
                return .info
            case .warning:
                return .default
            case .error:
                return .error
            case .critical:
                return .fault
        }
    }
}
