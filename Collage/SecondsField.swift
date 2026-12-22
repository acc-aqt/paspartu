import CollageCore
import SwiftUI

/// A time in seconds that the user can type, or change by one video frame at a time.
struct SecondsField: View {
    let title: LocalizedStringKey
    let seconds: TimeInterval
    let change: (TimeInterval) -> Void
    /// Called with true before the first step of a press on the arrows, and with false after the last one.
    var onStepping: (Bool) -> Void = { _ in }

    /// Tells video frames apart, which are 0.033 s long.
    private static let shownFraction = 0.01

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
            Spacer()
            TextField(title, value: typedSeconds, format: .number.precision(.fractionLength(2)).grouping(.never))
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 64)
            Text("s")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Stepper(title) {
                change(seconds + Self.videoFrame)
            } onDecrement: {
                change(seconds - Self.videoFrame)
            } onEditingChanged: {
                onStepping($0)
            }
        }
        .labelsHidden()
    }

    private static let videoFrame = 1 / Double(Project.framesPerSecond)

    /// Leaving the field without typing must not change anything, although it shows a rounded time.
    private var typedSeconds: Binding<TimeInterval> {
        Binding {
            seconds
        } set: {
            if abs($0 - seconds) >= Self.shownFraction / 2 { change($0) }
        }
    }
}
