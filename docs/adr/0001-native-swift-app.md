# 0001: Native Swift app instead of Tauri

**Status:** accepted, confirmed by the video spike (milestone 0). Color on an iPhone still needs a look by the user.

## Context
The handover recommended Tauri, React and FFmpeg to stay cross-platform. The app is now for personal use on Apple Silicon Macs with macOS 26 or later. iPhone HEVC, HDR and HEIC files are the main input, and preview must match export.

## Decision
Use Swift, with SwiftUI for the interface and AVFoundation and Core Image for video and rendering. One renderer serves both preview and export.

## Consequences
- The system handles HEVC, HDR and HEIC decoding.
- No Rust, webview, preview proxies, bundled FFmpeg or GPL obligations.
- A Windows or Linux version would be a rewrite.

## Findings from the video spike
The code is in `spike/` and is throwaway. Measured on an M2 Pro with a 21 s HDR clip (HLG, Dolby Vision 8), two looping Live Photo clips and a 60 MP photo.

**Renderer.** One `AVMutableComposition` (one track per clip) and one `AVVideoComposition` with a custom `AVVideoCompositing` class that draws with Core Image. `AVPlayer` plays them, and `AVAssetReader` with `AVAssetWriter` exports them.

| Question | Result |
| --- | --- |
| Preview at 30 fps | All 639 frames rendered before they were due and ready at their screen refresh. Median 4 ms per frame, about 17 % of one CPU core |
| Export | 639 frames in about 4 s. 1080x1920, 30 fps, H.264, BT.709, AAC |
| Preview against export, same time | 43-45 dB PSNR, average difference about 1 of 255 (H.264 loss). Margins are exactly white in both |
| Variable frame rate and looping | All 639 exported frames show the expected source frame of each clip |
| Audio | 0 ms offset at 1, 10 and 19.5 s |

"Ready" was measured with `AVPlayerItemVideoOutput` next to the player layer. What the screen finally showed was not measured. The window was visible in one of these runs; the screen was locked in the later ones, with the same frame counts.

**HDR.** Let AVFoundation convert: the compositor returns `false` for HDR and wide color sources, and the video composition is set to BT.709. The result is close to Apple's own still conversion (`AVAssetImageGenerator`, average difference 4-7 of 255) and keeps highlights. `CIToneMapHeadroom` clipped 19 % of the pixels in a bright scene and is rejected. Only clips are converted, so margins and photos are not affected.

### Reuse in later tickets
- Render to `CGColorSpace.coreMedia709`. `CGColorSpace.itur_709` uses another curve and washes out the whole page (sRGB grey 128 becomes 135 instead of 117).
- Crop source frames to `CVImageBufferGetCleanRect`. Live Photo clips store 1920x1440 but show 1744x1308. The track's `naturalSize` is already the visible size.
- Loop by inserting the clip's range repeatedly in its track. The renderer needs no loop logic.
- Round the project duration to whole 1/30 s frames.
- Keep a strong reference to each `AVAsset`. Its tracks don't, and `insertTimeRange` then fails with -12780.
- Export into a temporary folder of its own, move the MP4 out, then delete the folder. With `shouldOptimizeForNetworkUse`, `AVAssetWriter` keeps a full-size `<name>.mp4.sb-...` file next to the export until shortly after it finishes, and it stays there if the app quits right away.
- Decode photos at the size their frame needs, once, before playback.

### Avoid
- Assuming that `supportsHDRSourceFrames` alone delivers HDR frames. AVFoundation still converts them unless `canConformColorOfSourceFrames` is also `true`.
- Reading `AVPlayerLayer.displayedPixelBuffer()` while the window is hidden or the screen is locked. It returns an old frame.
- `AVMutableVideoComposition`, deprecated in macOS 26. Use `AVVideoComposition.Configuration`.
