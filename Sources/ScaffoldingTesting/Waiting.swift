//
//  Waiting.swift
//  ScaffoldingTesting
//

import Testing

/// Waits until a condition holds or a monotonic deadline is reached.
/// Returns false on cancellation without recording an issue. A timeout records
/// an issue at the call site and returns false, so callers can stop the test.
///
/// ```swift
/// guard await waitUntil({ coordinator.isPresentingModal }, timeout: .seconds(2)) else { return }
/// coordinator.dismissPresentedModal()
/// ```
@MainActor
@discardableResult
public func waitUntil(
    _ condition: @MainActor () -> Bool,
    timeout: Duration = .seconds(5),
    pollInterval: Duration = .milliseconds(1),
    _ comment: Comment? = nil,
    sourceLocation: SourceLocation = #_sourceLocation
) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: timeout)
    while !Task.isCancelled {
        if condition() { return true }
        guard clock.now < deadline else { break }
        do {
            try await clock.sleep(until: min(deadline, clock.now.advanced(by: max(pollInterval, .milliseconds(1)))))
        } catch { return false }
    }
    guard !Task.isCancelled else { return false }
    Issue.record(comment ?? "waitUntil timed out after \(timeout)", sourceLocation: sourceLocation)
    return false
}
