//
//  LogLineFormatterTests.swift
//  TGAppLoggingTests
//

import Testing
import Logging
@testable import TGAppLogging

struct LogLineFormatterTests {

    @Test(arguments: [
        (Logger.Level.critical, "Error"),
        (.error, "Error"),
        (.warning, "Warning"),
        (.notice, "Info"),
        (.info, "Info"),
        (.debug, "Debug"),
        (.trace, "Verbose")
    ])
    func levelIndication(
        level: Logger.Level,
        expected: String
    ) {

        #expect(LogLineFormatter.levelIndication(for: level) == expected)
    }

    @Test
    func fileNameHasNoFolderAndNoExtension() {

        #expect(LogLineFormatter.fileName(from: "/Users/someone/Sources/MyFile.swift") == "MyFile")
    }

    @Test
    func consoleLineOmitsSourceForInfo() {

        let line = LogLineFormatter.consoleLine(
            level: .info,
            message: "Hello",
            file: "/a/B.swift",
            function: "run()",
            line: 12
        )

        #expect(line == "Info: Hello")
    }

    @Test
    func consoleLineIncludesSourceForError() {

        let line = LogLineFormatter.consoleLine(
            level: .error,
            message: "Broken",
            file: "/a/B.swift",
            function: "run()",
            line: 12
        )

        #expect(line == "Error: Broken  at: B:12  run()")
    }

    @Test
    func fileLineAlwaysIncludesSource() {

        let line = LogLineFormatter.fileLine(
            timestamp: "2026-11-20 10:00:00.000 GMT+1",
            level: .info,
            message: "Hello",
            file: "/a/B.swift",
            function: "run()",
            line: 12
        )

        #expect(line == "2026-11-20 10:00:00.000 GMT+1  Info: Hello  at: B:12  run()")
    }
}
