//
//  FileLogHandler.swift
//  TGAppLogging
//

import Foundation
import Logging

/// Writes log messages to the rolling log file
struct FileLogHandler: LogHandler {

    var logLevel: Logger.Level
    var metadata: Logger.Metadata = [:]

    private let writer: FileLogWriter

    init(
        logLevel: Logger.Level,
        writer: FileLogWriter
    ) {

        self.logLevel = logLevel
        self.writer = writer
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

        let entry = FileLogEntry(
            timestamp: Date(),
            level: event.level,
            message: event.message.description,
            file: event.file,
            function: event.function,
            line: event.line
        )
        writer.write(entry)
    }
}
