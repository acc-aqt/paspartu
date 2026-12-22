import Foundation
import os

/// Timings of every frame the renderer produced, for the measurements in ADR 0001.
public final class RenderLog: Sendable {
    public struct Entry: Sendable {
        public let compositionTime: Double
        public let requestedAt: Double
        public let finishedAt: Double
        public let missingSourceFrames: Int
    }

    public static let shared = RenderLog()
    private let entries = OSAllocatedUnfairLock(initialState: [Entry]())

    func add(_ entry: Entry) {
        entries.withLock { $0.append(entry) }
    }

    public func takeAll() -> [Entry] {
        entries.withLock { log in
            defer { log = [] }
            return log
        }
    }
}
