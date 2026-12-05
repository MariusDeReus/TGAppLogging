//
//  TimestampFormatter.swift
//  TGAppLogging
//

import Foundation

/// Formats time stamps like `2026-11-20 10:00:00.123 GMT+01:00`, according to the local time zone, to be
/// compatible with the system log.
///
/// A `DateFormatter` is too slow to call for every line of a big batch, so the part up to the seconds is
/// cached and only the milliseconds are added per call. Not thread safe; use from one thread at a time.
final class TimestampFormatter {

    private let secondsFormatter = DateFormatter()
    private let zoneFormatter = DateFormatter()
    private var cachedSecond = Int.min
    private var cachedPrefix = ""
    private var cachedZone = ""

    init(timeZone: TimeZone = .current) {

        secondsFormatter.timeZone = timeZone
        secondsFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        zoneFormatter.timeZone = timeZone
        zoneFormatter.dateFormat = "ZZZZ"
    }

    func string(from date: Date) -> String {

        let interval = date.timeIntervalSince1970
        let second = Int(interval.rounded(.down))
        if second != cachedSecond {
            let wholeSecond = Date(timeIntervalSince1970: Double(second))
            cachedSecond = second
            cachedPrefix = secondsFormatter.string(from: wholeSecond)
            cachedZone = zoneFormatter.string(from: wholeSecond)
        }

        let milliseconds = min(999, Int((interval - Double(second)) * 1000))
        let padding = milliseconds < 10 ? "00" : (milliseconds < 100 ? "0" : "")
        return "\(cachedPrefix).\(padding)\(milliseconds) \(cachedZone)"
    }
}
