//
//  ErrorDescription.swift
//  TGAppLogging
//

import Foundation

/// Describes errors for the log in English, whatever the language of the user.
///
/// `localizedDescription`, and the description of any error that comes from Foundation or another system
/// framework, contain a sentence in the user's language. Logs are for us, so that is replaced by what is
/// always the same: the domain, the code and the details that are not localized (path, URL, underlying error).
/// Errors defined in Swift are described by their type and case, with the associated values.
enum ErrorDescription {

    /// Deeper than this, nested errors are cut off
    private static let maximumDepth = 4

    static func english(_ error: any Error) -> String {

        describe(error, depth: 0)
    }
}

private extension ErrorDescription {

    static func describe(
        _ error: any Error,
        depth: Int
    ) -> String {

        if let decodingError = error as? DecodingError {
            return describeDecodingError(decodingError)
        }

        let nsError = error as NSError
        let isDefinedInSwift = nsError.domain.contains(".")
            && !nsError.domain.hasPrefix("com.apple")
            && Mirror(reflecting: error).displayStyle != .class
        return isDefinedInSwift ? describeSwiftError(error, depth: depth) : describeSystemError(nsError, depth: depth)
    }

    /// `NSCocoaErrorDomain 260 (path=/tmp/log.txt, underlying: NSPOSIXErrorDomain 2)`
    static func describeSystemError(
        _ error: NSError,
        depth: Int
    ) -> String {

        var result = "\(error.domain) \(error.code)"
        guard depth < maximumDepth else {
            return result
        }

        var details: [String] = []
        let userInfo = error.userInfo
        if let path = userInfo[NSFilePathErrorKey] as? String {
            details.append("path=\(path)")
        }
        let failingURL = (userInfo["NSErrorFailingURLKey"] as? URL)?.absoluteString ?? userInfo["NSErrorFailingURLStringKey"] as? String
        if let url = (userInfo[NSURLErrorKey] as? URL)?.absoluteString ?? failingURL {
            details.append("url=\(url)")
        }
        // Meant for developers and not localized
        if let debugDescription = userInfo[NSDebugDescriptionErrorKey] as? String {
            details.append("debug=\(debugDescription)")
        }
        if let underlying = userInfo[NSUnderlyingErrorKey] as? any Error {
            details.append("underlying: \(describe(underlying, depth: depth + 1))")
        }
        if let underlyingErrors = userInfo["NSMultipleUnderlyingErrorsKey"] as? [any Error] {
            details.append("underlying: [\(underlyingErrors.map { describe($0, depth: depth + 1) }.joined(separator: ", "))]")
        }

        if !details.isEmpty {
            result += " (\(details.joined(separator: ", ")))"
        }
        return result
    }

    /// `DecodingError.keyNotFound(key=name, path=items.0, debug=No value associated with key name)`. The debug
    /// description is English; the generic description of the error would drop the key and the path.
    static func describeDecodingError(_ error: DecodingError) -> String {

        func details(_ context: DecodingError.Context) -> String {

            "path=\(context.codingPath.map(\.stringValue).joined(separator: ".")), debug=\(context.debugDescription)"
        }

        switch error {
            case .typeMismatch(let type, let context):
                return "DecodingError.typeMismatch(\(type), \(details(context)))"
            case .valueNotFound(let type, let context):
                return "DecodingError.valueNotFound(\(type), \(details(context)))"
            case .keyNotFound(let key, let context):
                return "DecodingError.keyNotFound(key=\(key.stringValue), \(details(context)))"
            case .dataCorrupted(let context):
                return "DecodingError.dataCorrupted(\(details(context)))"
            @unknown default:
                return "DecodingError"
        }
    }

    /// `Alamofire.AFError.sessionTaskFailed(error: NSURLErrorDomain -1009)`
    static func describeSwiftError(
        _ error: any Error,
        depth: Int
    ) -> String {

        let typeName = String(reflecting: type(of: error))
        let mirror = Mirror(reflecting: error)
        guard mirror.displayStyle == .enum else {
            let fields = mirror.children.map { child in
                (child.label.map { "\($0): " } ?? "") + describeValue(child.value, depth: depth)
            }
            return "\(typeName)(\(fields.joined(separator: ", ")))"
        }
        guard let payload = mirror.children.first else {
            return "\(typeName).\(error)"
        }
        // The label of the child is the name of the case
        return "\(typeName).\(payload.label ?? "")\(describePayload(payload.value, depth: depth))"
    }

    static func describePayload(
        _ value: Any,
        depth: Int
    ) -> String {

        let mirror = Mirror(reflecting: value)
        guard mirror.displayStyle == .tuple else {
            return "(\(describeValue(value, depth: depth)))"
        }
        let parts = mirror.children.map { child -> String in
            let label = child.label.flatMap { $0.hasPrefix(".") ? nil : "\($0): " } ?? ""
            return label + describeValue(child.value, depth: depth)
        }
        return "(\(parts.joined(separator: ", ")))"
    }

    static func describeValue(
        _ value: Any,
        depth: Int
    ) -> String {

        guard depth < maximumDepth else {
            return "…"
        }
        if let error = value as? any Error {
            return describe(error, depth: depth + 1)
        }
        // `String(reflecting:)` would show the localized text of an error nested in a collection or an optional
        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
            case .optional:
                return mirror.children.first.map { describeValue($0.value, depth: depth) } ?? "nil"
            case .collection:
                return "[\(mirror.children.map { describeValue($0.value, depth: depth) }.joined(separator: ", "))]"
            default:
                return String(reflecting: value)
        }
    }
}
