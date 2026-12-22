import CollageCore
import SwiftUI

/// Every frame in stacking order, front first. Its selection is the editor's selection.
struct LayerList: View {
    let editor: Editor
    @State private var thumbnails: MediaThumbnails

    init(editor: Editor) {
        self.editor = editor
        _thumbnails = State(initialValue: MediaThumbnails(mediaStore: editor.mediaStore))
    }

    var body: some View {
        List(selection: Binding(get: { editor.selection }, set: { editor.select($0) })) {
            Section("Layers") {
                ForEach(editor.project.frames.reversed()) { frame in
                    LayerRow(frame: frame, thumbnails: thumbnails)
                }
            }
        }
    }
}

private struct LayerRow: View {
    let frame: Frame
    let thumbnails: MediaThumbnails

    var body: some View {
        HStack(spacing: 8) {
            LayerThumbnail(media: frame.media, thumbnails: thumbnails)
            name
                .lineLimit(1)
                .truncationMode(.middle)
            if let clip = frame.media?.clip, clip.hasSound {
                Spacer(minLength: 0)
                SoundIndicator(isAudible: clip.isAudible)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var name: Text {
        guard let media = frame.media else { return Text("Empty Frame").foregroundStyle(.secondary) }
        return media.name.map { Text(verbatim: $0) } ?? Text(media.clip == nil ? "Photo" : "Clip")
    }
}

/// Tells which clips are heard. Clips without sound have none.
private struct SoundIndicator: View {
    let isAudible: Bool

    var body: some View {
        Image(systemName: isAudible ? "speaker.wave.2.fill" : "speaker.slash")
            .foregroundStyle(isAudible ? .primary : .tertiary)
            .help(isAudible ? "This clip is heard" : "This clip is muted")
            .accessibilityLabel(isAudible ? "Sound on" : "Muted")
    }
}

private struct LayerThumbnail: View {
    let media: Media?
    let thumbnails: MediaThumbnails
    @State private var image: CGImage?

    private static let size: CGFloat = 36

    var body: some View {
        ZStack {
            if media != nil, let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(.quaternary)
                Image(systemName: media?.clip == nil ? "photo" : "video")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .clipShape(.rect(cornerRadius: 4))
        .task(id: media?.file) {
            guard let media else { return image = nil }
            let thumbnail = await thumbnails.thumbnail(of: media)
            if !Task.isCancelled { image = thumbnail }
        }
    }
}
