import CollageCore
import SwiftUI

/// Play and pause, and a scrubber, for all clips together.
struct PlaybackBar: View {
    let playback: PagePlayer

    var body: some View {
        HStack(spacing: 12) {
            Button(
                playback.isPlaying ? "Pause" : "Play", systemImage: playback.isPlaying ? "pause.fill" : "play.fill"
            ) {
                playback.togglePlayback()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .font(.title3)
            .frame(width: 24)
            .keyboardShortcut(.space, modifiers: [])
            .help("Play or pause all clips (Space)")
            TimeLabel(seconds: playback.time)
            Slider(value: playhead, in: 0...max(playback.duration, 0.1)) {
                Text("Playhead")
            } onEditingChanged: { isEditing in
                isEditing ? playback.startScrubbing() : playback.endScrubbing()
            }
            .labelsHidden()
            .controlSize(.small)
            TimeLabel(seconds: playback.duration)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
        .disabled(playback.player == nil)
    }

    private var playhead: Binding<TimeInterval> {
        Binding { playback.time } set: { playback.seek(to: $0) }
    }
}

private struct TimeLabel: View {
    let seconds: TimeInterval

    var body: some View {
        Text(Duration.seconds(seconds), format: .time(
            pattern: .minuteSecond(padMinuteToLength: 1, fractionalSecondsLength: 1, roundFractionalSeconds: .down)))
            .monospacedDigit()
            .font(.callout)
            .foregroundStyle(.secondary)
    }
}
