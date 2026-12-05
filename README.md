# TGAppLogging

Small logging package for macOS apps, built on [swift-log](https://github.com/apple/swift-log). Messages go to the system log (`os.Logger`) and to a rolling log file that can be handed to support.

- Platform: macOS 12+, Swift 6 (strict concurrency)
- Product: `TGAppLogging`

## Installation

```swift
// Package.swift
.package(path: "../Packages/TGAppLogging") // or a URL + version once it has a remote
// target dependencies:
.product(name: "TGAppLogging", package: "TGAppLogging")
```

In an Xcode project, add it as a local Swift package and link the `TGAppLogging` product to the target.

## Usage

### 1. Set up once at app start

Keep the `LoggingManager` alive for the lifetime of the app (e.g. in your dependency root). Creating it installs the logger.

```swift
import TGAppLogging

let loggingManager = LoggingManager(
    configuration: LoggingConfiguration(
        isVerbose: false,         // true: also debug and verbose messages
        formatsConsoleLog: false, // true: console format like the file log
        logsDirectory: nil        // default: ~/Library/Logs/<process name>
    )
)
AppLog.info("Started MyApp version 1.0, build: 1")   // the app logs its own start line
```

Until a `LoggingManager` is created, messages are dropped (no-op handler).

### 2. Log with `AppLog`

```swift
AppLog.error("Could not check for an update", error: error)
AppLog.error(error)                      // error alone
AppLog.warning("Email sharing service not available")
AppLog.info("Updated logs: \(count)")
AppLog.debug("...")                      // verbose mode only
AppLog.verbose("...")                    // verbose mode only
```

- Messages are `@autoclosure`s: they are only built when a handler wants them.
- `error:` is appended to the message in English (see `ErrorDescription`).
- Errors are written to the file before `AppLog.error` returns, so they survive a crash right after.
- File, function and line are captured automatically.

### 3. Hand the log to support

```swift
let copied = loggingManager.copyApplicationLog(to: destinationURL) // flushes first; false if it failed
```

The file log rolls every 7 days or at 5 MB, whichever comes first.

## Development

```bash
swift build
swift test
swift run -c release TGAppLoggingBenchmark   # cost of logging for the calling thread
```

## Instructions for Claude (consuming projects)

When working in a project that depends on TGAppLogging:

- Log through `AppLog` only. Don't use `print`, `NSLog`, or `os.Logger`/swift-log `Logger` directly.
- `import TGAppLogging` in every file that logs. The module was formerly named `AppLogging`; if you meet that name, rename it.
- Pass failures as `error:` (`AppLog.error("What failed", error: error)`) instead of interpolating them into the message.
- Choose levels: `error` = something failed and the user or support should know; `warning` = unexpected but handled; `info` = notable events; `debug`/`verbose` = diagnostics (verbose mode only).
- Don't put personal data, credentials or tokens in messages: the log file is sent to support.
- Create exactly one `LoggingManager`, keep a strong reference to it (create it at launch). Don't configure logging inside libraries or packages: they only call `AppLog` and the app decides where it goes.
- Don't edit the package sources from a consuming project's checkout unless asked; changes belong in this repository (`~/Developer/Packages/TGAppLogging`), and the consumer is updated afterwards.
- Style: functions with more than one argument put each argument on its own line; every function body starts with an empty line after `{`.
