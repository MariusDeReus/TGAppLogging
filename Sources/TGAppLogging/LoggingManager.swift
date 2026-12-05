//
//  LoggingManager.swift
//  TGAppLogging
//
//  Created by MLA de Reus on 28/07/2017.
//  Copyright © 2017 teamGiants. All rights reserved.
//

import Foundation
import Logging

/// How the app wants its logging set up
public struct LoggingConfiguration: Sendable {

    /// Log everything, including debug and verbose messages. Otherwise info, warning and error only.
    public let isVerbose: Bool
    /// Format the console log like the file log. At the customer side the console log is irrelevant, so
    /// by default it is not formatted, to not reveal too much.
    public let formatsConsoleLog: Bool
    /// Where the log file goes. By default the app's folder in `~/Library/Logs`.
    public let logsDirectory: URL?

    public init(
        isVerbose: Bool,
        formatsConsoleLog: Bool,
        logsDirectory: URL? = nil
    ) {

        self.isVerbose = isVerbose
        self.formatsConsoleLog = formatsConsoleLog
        self.logsDirectory = logsDirectory
    }
}

/// The LoggingManager is responsible for setting up our log listeners: the system log and a rolling log file,
/// which can be handed to support. Messages are logged with `AppLog`.
public final class LoggingManager: Sendable {

    private let fileWriter: FileLogWriter

    public init(configuration: LoggingConfiguration) {

        let logLevel: Logger.Level = configuration.isVerbose ? .trace : .info
        let processName = ProcessInfo.processInfo.processName

        let logsDirectory = configuration.logsDirectory ?? FileManager.default
            .urls(for: .libraryDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("Logs")
            .appendingPathComponent(processName) ?? FileManager.default.temporaryDirectory
        let fileWriter = FileLogWriter(
            directory: logsDirectory,
            filePrefix: processName,
            maximumFileSize: 5_000_000,
            rollingInterval: 60 * 60 * 24 * 7 // 7 days rolling
        )
        self.fileWriter = fileWriter

        let handlers: [any LogHandler] = [
            OSLogHandler(logLevel: logLevel, formatsMessages: configuration.formatsConsoleLog),
            FileLogHandler(logLevel: logLevel, writer: fileWriter)
        ]
        LogDispatcher.install(Logger(label: "TGAppLogging") { _ in MultiplexLogHandler(handlers) })
    }

    public func logAppStart(
        version: String,
        build: String,
        deployment: String
    ) {

        AppLog.info("Started iCaching version \(version) \(deployment), build: \(build)")
    }

    /// Copies the application log file to the given URL
    /// - Returns: false if there is no log file or it could not be copied
    public func copyApplicationLog(to url: URL) -> Bool {

        // Make sure the most recent log entries are written to the file
        fileWriter.flush()

        guard let logFileURL = fileWriter.currentFileURL else {
            AppLog.error("No application log file to copy")
            return false
        }

        do {
            try? FileManager.default.removeItem(at: url) // just in case
            try FileManager.default.copyItem(at: logFileURL, to: url)
            return true
        } catch {
            AppLog.error("Could not copy application log", error: error)
            return false
        }
    }
}
