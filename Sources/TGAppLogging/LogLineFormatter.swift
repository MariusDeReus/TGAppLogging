//
//  LogLineFormatter.swift
//  TGAppLogging
//
//  Created by MLA de Reus on 28/07/2017.
//  Copyright © 2017 teamGiants. All rights reserved.
//

import Foundation
import Logging

/// swift-log's `Logger`. The `os` framework has a `Logger` too, which makes the name ambiguous in files that
/// import both; a declaration in this module wins over both imports.
typealias Logger = Logging.Logger

/// Formats a log message as a line of text, for the console and for the log file
enum LogLineFormatter {

    static func levelIndication(for level: Logger.Level) -> String {

        switch level {
            case .critical, .error:
                return "Error"
            case .warning:
                return "Warning"
            case .notice, .info:
                return "Info"
            case .debug:
                return "Debug"
            case .trace:
                return "Verbose"
        }
    }

    /// The name of the source file, without folder and extension
    static func fileName(from file: String) -> String {

        // Plain string handling: building a URL for every line is slow
        let start = file.lastIndex(of: "/").map { file.index(after: $0) } ?? file.startIndex
        let name = file[start...]
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else {
            return String(name)
        }
        return String(name[..<dot])
    }

    /// The console format omits the time stamp; it is provided automatically.
    static func consoleLine(
        level: Logger.Level,
        message: String,
        file: String,
        function: String,
        line: UInt
    ) -> String {

        var result = "\(levelIndication(for: level)): \(message)"
        // We include the source code stuff only if this is not an Info
        if levelIndication(for: level) != "Info" {
            result += "  at: \(fileName(from: file)):\(line)  \(function)"
        }
        return result
    }

    static func fileLine(
        timestamp: String,
        level: Logger.Level,
        message: String,
        file: String,
        function: String,
        line: UInt
    ) -> String {

        "\(timestamp)  \(levelIndication(for: level)): \(message)  at: \(fileName(from: file)):\(line)  \(function)"
    }
}
