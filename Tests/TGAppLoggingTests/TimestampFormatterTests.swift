//
//  TimestampFormatterTests.swift
//  TGAppLoggingTests
//

import Testing
import Foundation
@testable import TGAppLogging

struct TimestampFormatterTests {

    /// What the formatter did before it was optimized: a `DateFormatter` for every line
    private func reference(
        _ date: Date,
        timeZone: TimeZone
    ) -> String {

        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS ZZZZ"
        return formatter.string(from: date)
    }

    @Test(arguments: [
        1_700_000_000.0, // winter
        1_700_000_000.25,
        1_720_000_000.5, // summer
        1_720_000_007.0,
        1_711_846_799.75, // just before the switch to summer time in Europe
        1_711_846_800.0 // just after
    ])
    func matchesTheDateFormatterOutput(interval: Double) {

        let timeZone = TimeZone(identifier: "Europe/Amsterdam") ?? .current
        let sut = TimestampFormatter(timeZone: timeZone)
        let date = Date(timeIntervalSince1970: interval)

        #expect(sut.string(from: date) == reference(date, timeZone: timeZone))
    }

    @Test
    func followsTheClockWhenTheSecondChanges() {

        let timeZone = TimeZone(identifier: "America/New_York") ?? .current
        let sut = TimestampFormatter(timeZone: timeZone)

        for interval in [1_700_000_000.5, 1_700_000_000.75, 1_700_000_001.0, 1_700_003_600.25] {
            let date = Date(timeIntervalSince1970: interval)
            #expect(sut.string(from: date) == reference(date, timeZone: timeZone))
        }
    }
}
