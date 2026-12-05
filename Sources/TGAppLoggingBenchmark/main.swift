//
//  main.swift
//  TGAppLoggingBenchmark
//
//  Measures what logging costs the calling thread, using the public API only. Writes to a temporary
//  log folder. Run in release configuration: `swift run -c release TGAppLoggingBenchmark`
//

import Foundation
import TGAppLogging

// Show output as it comes, also when piped
setvbuf(stdout, nil, _IOLBF, 0)

func now() -> UInt64 {

    DispatchTime.now().uptimeNanoseconds
}

func milliseconds(_ nanoseconds: UInt64) -> String {

    String(format: "%.2f ms", Double(nanoseconds) / 1_000_000)
}

func microseconds(_ nanoseconds: UInt64) -> String {

    String(format: "%.1f µs", Double(nanoseconds) / 1_000)
}

func percentile(
    _ sortedValues: [UInt64],
    _ fraction: Double
) -> UInt64 {

    sortedValues[min(sortedValues.count - 1, Int(Double(sortedValues.count) * fraction))]
}

func makeManager() -> (LoggingManager, URL) {

    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("TGAppLoggingBenchmark-\(UUID().uuidString)")
    let manager = LoggingManager(
        configuration: LoggingConfiguration(
            isVerbose: false,
            formatsConsoleLog: false,
            logsDirectory: directory
        )
    )
    return (manager, directory)
}

let message = "Imported geocache GC12345 with 10 logs and 3 waypoints from Pocket Query 'Nearby caches'"

// 1. Throughput: how long does the calling thread take to log many info messages?
do {
    let (manager, directory) = makeManager()
    defer { try? FileManager.default.removeItem(at: directory) }
    let count = 100_000

    let start = now()
    for index in 0..<count {
        AppLog.info("\(message) #\(index)")
    }
    let callerTime = now() - start
    let flushStart = now()
    let copied = manager.copyApplicationLog(to: directory.appendingPathComponent("copy.log"))
    if !copied {
        print("Could not copy the log")
    }
    let flushTime = now() - flushStart

    // Fast is worthless if messages are lost. The log keeps the newest 5 MB, so older messages roll away by
    // design; what is in the file must be the newest messages, without gaps.
    let copy = try String(contentsOf: directory.appendingPathComponent("copy.log"), encoding: .utf8)
    let indexes = copy.split(separator: "\n").compactMap { line -> Int? in
        guard line.contains("Imported geocache"), let hash = line.range(of: " #") else {
            return nil
        }
        return Int(line[hash.upperBound...].prefix(while: { $0.isNumber }))
    }
    let isConsecutive = zip(indexes, indexes.dropFirst()).allSatisfy { $1 == $0 + 1 }
    let endsAtTheLast = indexes.last == count - 1

    print("Info throughput, \(count) messages")
    print("  calling thread: \(milliseconds(callerTime)) (\(microseconds(callerTime / UInt64(count))) per message)")
    print("  until all are in the file: \(milliseconds(callerTime + flushTime))")
    print("  newest \(indexes.count) messages in the file, without gaps: \(isConsecutive), ends at the last message: \(endsAtTheLast)")
}

// 2. Error latency when idle
do {
    let (manager, directory) = makeManager()
    defer { try? FileManager.default.removeItem(at: directory) }
    _ = manager

    var durations: [UInt64] = []
    for index in 0..<1_000 {
        let start = now()
        AppLog.error("Could not import geocache #\(index)")
        durations.append(now() - start)
    }
    durations.sort()
    print("Error latency, idle, 1000 errors")
    print("  median \(microseconds(percentile(durations, 0.5))), p99 \(microseconds(percentile(durations, 0.99))), max \(microseconds(durations.last ?? 0))")
}

// 3. Error latency right after a burst of info messages, which is what an import looks like
do {
    let (manager, directory) = makeManager()
    defer { try? FileManager.default.removeItem(at: directory) }
    _ = manager

    var durations: [UInt64] = []
    for round in 0..<5 {
        for index in 0..<20_000 {
            AppLog.info("\(message) #\(index)")
        }
        let start = now()
        AppLog.error("Could not import geocache in round \(round)")
        durations.append(now() - start)
    }
    print("Error latency right after a burst of 20000 info messages, 5 rounds")
    print("  " + durations.map(milliseconds).joined(separator: ", "))
}

// 4. Many threads logging at once, with errors in between: nothing may be lost, each thread's order must hold
do {
    let (manager, directory) = makeManager()
    defer { try? FileManager.default.removeItem(at: directory) }

    let producers = 8
    let perProducer = 2_000
    let start = now()
    DispatchQueue.concurrentPerform(iterations: producers) { producer in
        for index in 0..<perProducer {
            if index % 100 == 0 {
                AppLog.error("producer=\(producer) index=\(index)")
            } else {
                AppLog.info("producer=\(producer) index=\(index)")
            }
        }
    }
    let elapsed = now() - start
    _ = manager.copyApplicationLog(to: directory.appendingPathComponent("copy.log"))

    let copy = try String(contentsOf: directory.appendingPathComponent("copy.log"), encoding: .utf8)
    var indexesPerProducer: [Int: [Int]] = [:]
    for line in copy.split(separator: "\n") {
        guard
            let producerRange = line.range(of: "producer="),
            let indexRange = line.range(of: " index=") else {
            continue
        }
        let producer = Int(line[producerRange.upperBound..<indexRange.lowerBound])
        let index = Int(line[indexRange.upperBound...].prefix(while: { $0.isNumber }))
        if let producer, let index {
            indexesPerProducer[producer, default: []].append(index)
        }
    }
    let total = indexesPerProducer.values.reduce(0) { $0 + $1.count }
    let inOrder = indexesPerProducer.values.allSatisfy { $0 == Array(0..<perProducer) }
    print("\(producers) threads x \(perProducer) messages, every 100th an error: \(milliseconds(elapsed))")
    print("  messages in the file: \(total) of \(producers * perProducer), each thread complete and in order: \(inOrder)")
}
