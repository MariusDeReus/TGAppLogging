//
//  AppLog.swift
//  TGAppLogging
//
//  The logging API of the app:
//
//      AppLog.error("Could not check for an update", error: error)
//      AppLog.warning("Email sharing service not available")
//      AppLog.info("Updated logs: \(stats.updatedLogs)")
//

import Foundation
import Logging

public enum AppLog {

    /// Something went wrong. Errors are in the log file when this returns, so they are not lost if the app crashes
    /// right after.
    /// - Parameter error: The cause, added to the message in English, see `ErrorDescription`
    public static func error(
        _ message: @autoclosure () -> String,
        error: (any Error)? = nil,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line
    ) {

        log(.error, message(), error, file, function, line)
    }

    /// Logs the error alone, for the rare cases there is nothing to add
    public static func error(
        _ error: any Error,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line
    ) {

        LogDispatcher.logger.log(
            level: .error,
            "\(ErrorDescription.english(error))",
            file: file,
            function: function,
            line: line
        )
    }

    public static func warning(
        _ message: @autoclosure () -> String,
        error: (any Error)? = nil,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line
    ) {

        log(.warning, message(), error, file, function, line)
    }

    public static func info(
        _ message: @autoclosure () -> String,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line
    ) {

        log(.info, message(), nil, file, function, line)
    }

    /// Only logged in verbose mode
    public static func debug(
        _ message: @autoclosure () -> String,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line
    ) {

        log(.debug, message(), nil, file, function, line)
    }

    /// Only logged in verbose mode
    public static func verbose(
        _ message: @autoclosure () -> String,
        file: String = #fileID,
        function: String = #function,
        line: UInt = #line
    ) {

        log(.trace, message(), nil, file, function, line)
    }
}

private extension AppLog {

    // The message and the description of the error are only built if a log handler wants the message
    static func log(
        _ level: Logger.Level,
        _ message: @autoclosure () -> String,
        _ error: (any Error)?,
        _ file: String,
        _ function: String,
        _ line: UInt
    ) {

        LogDispatcher.logger.log(
            level: level,
            "\(compose(message(), error))",
            file: file,
            function: function,
            line: line
        )
    }

    static func compose(
        _ message: String,
        _ error: (any Error)?
    ) -> String {

        guard let error else {
            return message
        }
        return "\(message): \(ErrorDescription.english(error))"
    }
}
