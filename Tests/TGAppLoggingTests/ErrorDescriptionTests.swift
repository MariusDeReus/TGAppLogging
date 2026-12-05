//
//  ErrorDescriptionTests.swift
//  TGAppLoggingTests
//

import Testing
import Foundation
@testable import TGAppLogging

struct ErrorDescriptionTests {

    private enum SampleError: LocalizedError {

        case failed(reason: String)
        case wrapped(underlying: URLError)
        case plain

        var errorDescription: String? {

            "Localized sentence that must not be logged"
        }
    }

    private struct SampleStructError: Error {

        let code: Int
    }

    @Test
    func systemErrorShowsDomainAndCodeWithoutTheLocalizedSentence() {

        let error = NSError(
            domain: NSCocoaErrorDomain,
            code: 260,
            userInfo: [NSLocalizedDescriptionKey: "Localized sentence that must not be logged"]
        )

        let result = ErrorDescription.english(error)

        #expect(result == "NSCocoaErrorDomain 260")
    }

    @Test
    func systemErrorShowsPathUrlAndUnderlyingError() {

        let underlying = NSError(domain: NSPOSIXErrorDomain, code: 2)
        let error = NSError(
            domain: NSCocoaErrorDomain,
            code: 260,
            userInfo: [
                NSFilePathErrorKey: "/tmp/log.txt",
                NSURLErrorKey: URL(string: "file:///tmp/log.txt") as Any,
                NSUnderlyingErrorKey: underlying
            ]
        )

        let result = ErrorDescription.english(error)

        #expect(result == "NSCocoaErrorDomain 260 (path=/tmp/log.txt, url=file:///tmp/log.txt, underlying: NSPOSIXErrorDomain 2)")
    }

    @Test
    func swiftOverlayErrorsOfFoundationAreDescribedAsSystemErrors() {

        #expect(ErrorDescription.english(CocoaError(.fileReadNoSuchFile)) == "NSCocoaErrorDomain 260")
        #expect(ErrorDescription.english(URLError(.notConnectedToInternet)) == "NSURLErrorDomain -1009")
    }

    @Test
    func swiftErrorShowsTypeCaseAndAssociatedValuesWithoutTheLocalizedSentence() {

        let result = ErrorDescription.english(SampleError.failed(reason: "disk full"))

        #expect(result.hasSuffix("SampleError.failed(reason: \"disk full\")"))
        #expect(!result.contains("Localized sentence"))
    }

    @Test
    func swiftErrorWithoutAssociatedValuesShowsTheCase() {

        let result = ErrorDescription.english(SampleError.plain)

        #expect(result.hasSuffix("SampleError.plain"))
    }

    @Test
    func errorsNestedInASwiftErrorAreDescribedInEnglishToo() {

        let result = ErrorDescription.english(SampleError.wrapped(underlying: URLError(.notConnectedToInternet)))

        #expect(result.hasSuffix("SampleError.wrapped(underlying: NSURLErrorDomain -1009)"))
        #expect(!result.contains("Internet connection"))
    }

    @Test
    func swiftStructErrorShowsTypeAndValues() {

        let result = ErrorDescription.english(SampleStructError(code: 7))

        #expect(result.contains("SampleStructError"))
        #expect(result.contains("code: 7"))
    }

    @Test
    func decodingErrorKeepsTheKeyAndThePath() throws {

        struct Item: Decodable {

            let name: String
        }
        let data = Data(#"{"items": [{"title": "x"}]}"#.utf8)
        struct Wrapper: Decodable {

            let items: [Item]
        }

        let error = try #require(throws: DecodingError.self) {
            try JSONDecoder().decode(Wrapper.self, from: data)
        }
        let result = ErrorDescription.english(error)

        #expect(result.hasPrefix("DecodingError.keyNotFound(key=name, path=items.Index 0"))
    }

    @Test
    func decodingErrorWithBrokenJsonIsDescribedInEnglish() throws {

        let error = try #require(throws: DecodingError.self) {
            try JSONDecoder().decode([String].self, from: Data("not json".utf8))
        }
        let result = ErrorDescription.english(error)

        #expect(result.hasPrefix("DecodingError.dataCorrupted(path=, debug="))
    }
}
