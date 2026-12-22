import Foundation

/// Tells the tones in a recording apart. Frequencies must be multiples of 10 Hz.
struct Tones {
    /// A whole number of tenths of a second at 48 kHz.
    private let samples: [Double]

    init(_ recording: [Float], from start: Double, to end: Double) {
        let tenths = Int(((end - start) * 10).rounded(.down))
        let first = Int(start * 48_000)
        samples = recording[first..<first + tenths * 4_800].map(Double.init)
    }

    /// The level of one tone, where 1 is the loudest a file can hold.
    func level(of frequency: Double) -> Double {
        var (sine, cosine) = (0.0, 0.0)
        for (index, sample) in samples.enumerated() {
            let angle = Double(index) * 2 * .pi * frequency / 48_000
            sine += sample * sin(angle)
            cosine += sample * cos(angle)
        }
        return 2 * hypot(sine, cosine) / Double(samples.count)
    }

    /// How loud everything except these tones is, relative to them. Clipping adds other tones.
    func distortion(besides frequencies: [Double]) -> Double {
        let expected = frequencies.reduce(0) { $0 + pow(level(of: $1), 2) / 2 }
        let total = samples.reduce(0) { $0 + $1 * $1 } / Double(samples.count)
        return (max(total - expected, 0) / expected).squareRoot()
    }

    var peak: Double { samples.map(abs).max() ?? 0 }
}
