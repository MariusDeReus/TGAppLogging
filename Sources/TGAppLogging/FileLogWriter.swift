//
//  FileLogWriter.swift
//  TGAppLogging
//

import Foundation
import Logging

/// One line for the log file
struct FileLogEntry: Sendable {

    let timestamp: Date
    let level: Logger.Level
    let message: String
    let file: String
    let function: String
    let line: UInt
}

/// Writes log entries to a rolling log file: a new file is started when the current one is too big or too old.
/// Only the newest file is kept. Files are named `<prefix> <date>.log`, like CocoaLumberjack did, so files
/// of earlier versions of the app are picked up and cleaned up.
///
/// Callers never wait for each other's file I/O. An entry is put in a pending buffer, which a background drain
/// writes to the file in batches, one `write` per batch. Errors are drained by the calling thread itself, so
/// they are in the file (and so out of reach of a crash) when `write` returns, without waiting for a queue
/// that may be behind. Pending lines are always written first, so the order in the file is the order of logging.
final class FileLogWriter: @unchecked Sendable {
    // Unchecked: `pending`, `droppedCount` and `isDrainScheduled` are only touched with `bufferLock` held,
    // all other mutable state only with `fileLock` held.

    private let directory: URL
    private let filePrefix: String
    private let maximumFileSize: Int
    private let rollingInterval: TimeInterval
    private let maximumPendingEntries: Int
    private let schedulesDrains: Bool
    private let queue = DispatchQueue(label: "TGAppLogging.FileLogWriter")

    // Held briefly, to put an entry in the buffer or take the buffer
    private let bufferLock = NSLock()
    private var pending: [FileLogEntry] = []
    private var droppedCount = 0
    private var isDrainScheduled = false

    // Held while formatting and writing, so batches are written one at a time and in order
    private let fileLock = NSLock()
    private var fileHandle: FileHandle?
    private var fileURL: URL?
    private var fileCreationDate = Date.distantPast
    private var fileSize = 0
    private let timestampFormatter = TimestampFormatter()
    private let fileNameFormatter: DateFormatter

    init(
        directory: URL,
        filePrefix: String,
        maximumFileSize: Int,
        rollingInterval: TimeInterval,
        maximumPendingEntries: Int = 10_000,
        schedulesDrains: Bool = true
    ) {

        self.directory = directory
        self.filePrefix = filePrefix
        self.maximumFileSize = maximumFileSize
        self.rollingInterval = rollingInterval
        self.maximumPendingEntries = max(1, maximumPendingEntries)
        self.schedulesDrains = schedulesDrains

        fileNameFormatter = DateFormatter()
        // UTC like CocoaLumberjack, so names of old and new files sort chronologically, also around DST changes
        fileNameFormatter.locale = Locale(identifier: "en_US_POSIX")
        fileNameFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        fileNameFormatter.dateFormat = "yyyy-MM-dd'--'HH'-'mm'-'ss'-'SSS"

        resumeOrCreateFile()
    }

    deinit {

        drainPending()
        try? fileHandle?.close()
    }

    /// Errors are in the file when this returns, so they are not lost if the app crashes right after.
    /// Other entries are written in the background.
    func write(_ entry: FileLogEntry) {

        var outcome = bufferLock.withLock {
            enqueue(entry)
        }
        while outcome == .full {
            // The log can't keep up. Instead of losing the entry, this caller writes what is pending first.
            flush()
            outcome = bufferLock.withLock {
                enqueue(entry)
            }
        }

        if entry.level >= .error {
            flush()
        } else if outcome == .stored(needsDrainScheduled: true) {
            queue.async {
                self.flush()
            }
        }
    }

    /// Writes all entries logged before to the file, on the calling thread
    func flush() {

        fileLock.withLock {
            drainPending()
        }
    }

    /// The file that is written to now. Flushes first, so it contains all entries logged so far.
    var currentFileURL: URL? {

        fileLock.withLock {
            drainPending()
            return fileURL
        }
    }
}

private extension FileLogWriter {

    enum EnqueueOutcome: Equatable {

        case stored(needsDrainScheduled: Bool)
        /// Debug and verbose entries are dropped if the buffer is full; the number is reported in the file
        case dropped
        /// The buffer is full and the entry is too important to drop
        case full
    }

    /// Puts the entry in the buffer. Call with `bufferLock` held.
    func enqueue(_ entry: FileLogEntry) -> EnqueueOutcome {

        if pending.count >= maximumPendingEntries {
            guard entry.level >= .info else {
                droppedCount += 1
                return .dropped
            }
            return .full
        }
        pending.append(entry)

        guard schedulesDrains, !isDrainScheduled else {
            return .stored(needsDrainScheduled: false)
        }
        isDrainScheduled = true
        return .stored(needsDrainScheduled: true)
    }

    /// Writes everything that is pending as one batch. Call with `fileLock` held.
    func drainPending() {

        let (entries, dropped) = bufferLock.withLock {
            isDrainScheduled = false
            let taken = (pending, droppedCount)
            pending = []
            droppedCount = 0
            return taken
        }
        guard !entries.isEmpty || dropped > 0 else {
            return
        }

        if fileHandle == nil || Date().timeIntervalSince(fileCreationDate) >= rollingInterval {
            startNewFile()
        }

        var chunk = Data()
        if dropped > 0 {
            let timestamp = timestampFormatter.string(from: Date())
            chunk.append(Data("\(timestamp)  Warning: \(dropped) log messages were dropped, the log could not keep up\n".utf8))
        }
        for entry in entries {
            let line = LogLineFormatter.fileLine(
                timestamp: timestampFormatter.string(from: entry.timestamp),
                level: entry.level,
                message: entry.message,
                file: entry.file,
                function: entry.function,
                line: entry.line
            ) + "\n"
            let data = Data(line.utf8)

            // A batch can be bigger than what is left in the file; fill the file, then continue in a new one
            let isTooBig = fileSize + chunk.count > 0 && fileSize + chunk.count + data.count > maximumFileSize
            if isTooBig {
                write(&chunk)
                startNewFile()
            }
            chunk.append(data)
        }
        write(&chunk)
    }

    func write(_ chunk: inout Data) {

        guard !chunk.isEmpty else {
            return
        }
        // Nowhere to report a failure to write to the log; the system log still has the message
        try? fileHandle?.write(contentsOf: chunk)
        fileSize += chunk.count
        chunk.removeAll(keepingCapacity: true)
    }

    func startNewFile() {

        createFile()
        pruneOldFiles()
    }

    /// The log files in the directory, newest first. The date in the name sorts chronologically.
    /// The URLs are built from `directory`, like the one of the file we create, so they compare equal;
    /// URLs from a directory listing may differ in form (`/private/var` versus `/var`).
    func logFileURLs() -> [URL] {

        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names
            .filter { $0.hasPrefix("\(filePrefix) ") && $0.hasSuffix(".log") }
            .sorted(by: >)
            .map { directory.appendingPathComponent($0) }
    }

    /// Continues with the newest file if it is still small and young enough, otherwise starts a new one
    func resumeOrCreateFile() {

        if
            let latest = logFileURLs().first,
            let attributes = try? FileManager.default.attributesOfItem(atPath: latest.path),
            let size = attributes[.size] as? Int,
            let created = attributes[.creationDate] as? Date,
            size < maximumFileSize,
            Date().timeIntervalSince(created) < rollingInterval,
            let handle = try? FileHandle(forWritingTo: latest) {

            _ = try? handle.seekToEnd()
            fileHandle = handle
            fileURL = latest
            fileCreationDate = created
            fileSize = size
        } else {
            createFile()
        }
        pruneOldFiles()
    }

    func createFile() {

        try? fileHandle?.close()
        fileHandle = nil
        fileURL = nil
        fileSize = 0

        let now = Date()
        let url = directory.appendingPathComponent("\(filePrefix) \(fileNameFormatter.string(from: now)).log")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
                return
            }
            fileHandle = try FileHandle(forWritingTo: url)
            fileURL = url
            fileCreationDate = now
        } catch {
            // Nowhere to report this to; we keep going without a log file
        }
    }

    /// Only the current file is kept
    func pruneOldFiles() {

        for url in logFileURLs() where url != fileURL {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
