//
//  FileLogWriterTests.swift
//  TGAppLoggingTests
//

import Testing
import Foundation
import Logging
@testable import TGAppLogging

struct FileLogWriterTests {

    private func makeDirectory() throws -> URL {

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileLogWriterTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func makeSUT(
        directory: URL,
        maximumFileSize: Int = 5_000_000,
        rollingInterval: TimeInterval = 60 * 60
    ) -> FileLogWriter {

        FileLogWriter(
            directory: directory,
            filePrefix: "Test",
            maximumFileSize: maximumFileSize,
            rollingInterval: rollingInterval
        )
    }

    private func entry(
        _ message: String,
        level: Logger.Level = .info
    ) -> FileLogEntry {

        FileLogEntry(
            timestamp: Date(),
            level: level,
            message: message,
            file: "/a/B.swift",
            function: "run()",
            line: 1
        )
    }

    /// What is in the log file right now, without asking the writer to flush
    private func contentOnDisk(of directory: URL) throws -> String {

        let url = try #require(try logFiles(in: directory).first)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func logFiles(in directory: URL) throws -> [URL] {

        try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".log") }
            .sorted(by: >)
            .map { directory.appendingPathComponent($0) }
    }

    @Test
    func writesEntriesToTheCurrentFile() throws {

        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sut = makeSUT(directory: directory)

        sut.write(entry("first"))
        sut.write(entry("second"))

        let url = try #require(sut.currentFileURL)
        let content = try String(contentsOf: url, encoding: .utf8)
        #expect(content.contains("Info: first  at: B:1  run()"))
        #expect(content.contains("Info: second  at: B:1  run()"))
    }

    @Test
    func resumesTheNewestFileOfAnEarlierRun() throws {

        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = makeSUT(directory: directory)
        first.write(entry("before restart"))
        let firstURL = try #require(first.currentFileURL)

        let sut = makeSUT(directory: directory)
        sut.write(entry("after restart"))

        #expect(sut.currentFileURL == firstURL)
        let content = try String(contentsOf: firstURL, encoding: .utf8)
        #expect(content.contains("before restart"))
        #expect(content.contains("after restart"))
    }

    @Test
    func rollsToANewFileWhenTooBigAndKeepsOnlyTheNewest() throws {

        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sut = makeSUT(directory: directory, maximumFileSize: 100)

        sut.write(entry(String(repeating: "a", count: 80)))
        let firstURL = try #require(sut.currentFileURL)
        // Make sure the new file name differs from the first: names have millisecond resolution
        Thread.sleep(forTimeInterval: 0.01)
        sut.write(entry(String(repeating: "b", count: 80)))

        let secondURL = try #require(sut.currentFileURL)
        #expect(secondURL != firstURL)
        #expect(try logFiles(in: directory) == [secondURL])
    }

    @Test
    func removesLogFilesOfOtherRunsThatAreNotTheCurrent() throws {

        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let oldURL = directory.appendingPathComponent("Test 2020-01-01--00-00-00-000.log")
        try Data("old".utf8).write(to: oldURL)
        // The age of a file is its creation date, not the date in its name
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSinceNow: -2 * 60 * 60)], ofItemAtPath: oldURL.path)
        let unrelatedURL = directory.appendingPathComponent("Other 2020-01-01--00-00-00-000.log")
        try Data("other".utf8).write(to: unrelatedURL)

        // The old file is older than the rolling interval (one hour), so a new one is started and the old one removed
        let sut = makeSUT(directory: directory)
        sut.write(entry("new"))
        sut.flush()

        #expect(!FileManager.default.fileExists(atPath: oldURL.path))
        #expect(FileManager.default.fileExists(atPath: unrelatedURL.path))
        let url = try #require(sut.currentFileURL)
        #expect(url != oldURL)
        #expect(try String(contentsOf: url, encoding: .utf8).contains("new"))
    }

    @Test
    func errorIsInTheFileWhenWriteReturns() throws {

        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sut = makeSUT(directory: directory)

        sut.write(entry("broken", level: .error))

        #expect(try contentOnDisk(of: directory).contains("Error: broken"))
    }

    @Test
    func errorWritesTheEntriesLoggedBeforeFirst() throws {

        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        // No background drain, so the entries are still pending when the error comes in
        let sut = FileLogWriter(
            directory: directory,
            filePrefix: "Test",
            maximumFileSize: 5_000_000,
            rollingInterval: 60 * 60,
            schedulesDrains: false
        )

        sut.write(entry("one"))
        sut.write(entry("two"))
        #expect(try contentOnDisk(of: directory).isEmpty)
        sut.write(entry("three", level: .error))

        let lines = try contentOnDisk(of: directory).split(separator: "\n")
        #expect(lines.count == 3)
        #expect(lines[0].contains("one"))
        #expect(lines[1].contains("two"))
        #expect(lines[2].contains("three"))
    }

    @Test
    func dropsDebugEntriesWhenTheBufferIsFullAndReportsHowMany() throws {

        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sut = FileLogWriter(
            directory: directory,
            filePrefix: "Test",
            maximumFileSize: 5_000_000,
            rollingInterval: 60 * 60,
            maximumPendingEntries: 2,
            schedulesDrains: false
        )

        sut.write(entry("debug1", level: .debug))
        sut.write(entry("debug2", level: .debug))
        sut.write(entry("debug3", level: .debug))
        sut.write(entry("verbose4", level: .trace))
        sut.flush()

        let content = try contentOnDisk(of: directory)
        #expect(content.contains("2 log messages were dropped"))
        #expect(content.contains("debug1"))
        #expect(content.contains("debug2"))
        #expect(!content.contains("debug3"))
        #expect(!content.contains("verbose4"))
    }

    @Test
    func neverDropsInfoOrAboveWhenTheBufferIsFull() throws {

        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sut = FileLogWriter(
            directory: directory,
            filePrefix: "Test",
            maximumFileSize: 5_000_000,
            rollingInterval: 60 * 60,
            maximumPendingEntries: 2,
            schedulesDrains: false
        )

        // The caller writes the pending entries itself when the buffer is full
        for index in 0..<7 {
            sut.write(entry("message \(index)", level: index % 2 == 0 ? .info : .warning))
        }
        sut.flush()

        let content = try contentOnDisk(of: directory)
        #expect(!content.contains("dropped"))
        let lines = content.split(separator: "\n")
        #expect(lines.count == 7)
        for index in 0..<7 {
            #expect(lines[index].contains("message \(index)"))
        }
    }

    @Test
    func aBatchBiggerThanTheMaximumFileSizeDoesNotMakeTheFileTooBig() throws {

        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sut = FileLogWriter(
            directory: directory,
            filePrefix: "Test",
            maximumFileSize: 300,
            rollingInterval: 60 * 60,
            schedulesDrains: false
        )

        for index in 0..<50 {
            sut.write(entry("message \(index)"))
        }
        sut.flush()

        let url = try #require(sut.currentFileURL)
        let size = try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int)
        #expect(size <= 300)
        #expect(try logFiles(in: directory).count == 1)
    }

    @Test
    func keepsEveryEntryInOrderPerProducerWithManyProducers() throws {

        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sut = makeSUT(directory: directory, maximumFileSize: 50_000_000)
        let producers = 8
        let perProducer = 1_000

        DispatchQueue.concurrentPerform(iterations: producers) { producer in
            for index in 0..<perProducer {
                let level: Logger.Level = index % 50 == 0 ? .error : .info
                sut.write(
                    FileLogEntry(
                        timestamp: Date(),
                        level: level,
                        message: "producer=\(producer) index=\(index)",
                        file: "/a/B.swift",
                        function: "run()",
                        line: 1
                    )
                )
            }
        }
        sut.flush()

        let content = try contentOnDisk(of: directory)
        var indexesPerProducer: [Int: [Int]] = [:]
        for line in content.split(separator: "\n") {
            let words = line.split(separator: " ")
            let producer = words.first { $0.hasPrefix("producer=") }.flatMap { Int($0.dropFirst("producer=".count)) }
            let index = words.first { $0.hasPrefix("index=") }.flatMap { Int($0.dropFirst("index=".count)) }
            if let producer, let index {
                indexesPerProducer[producer, default: []].append(index)
            }
        }
        #expect(indexesPerProducer.count == producers)
        for indexes in indexesPerProducer.values {
            #expect(indexes == Array(0..<perProducer))
        }
    }
}
