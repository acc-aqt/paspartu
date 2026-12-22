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
The spike's code was throwaway and has been removed (last in commit `d0f6dce`). Measured on an M2 Pro with a 21 s HDR clip (HLG, Dolby Vision 8), two looping Live Photo clips and a 60 MP photo.

**Renderer.** One `AVMutableComposition` (one track per clip) and one `AVVideoComposition` with a custom `AVVideoCompositing` class that draws with Core Image. `AVPlayer` plays them, and `AVAssetReader` with `AVAssetWriter` exports them.

| Question | Result |
| --- | --- |
| Preview at 30 fps | All 639 frames rendered before they were due and ready at their screen refresh. Median 4 ms per frame, about 17 % of one CPU core |
| Export | 639 frames in about 4 s. 1080x1920, 30 fps, H.264, BT.709, AAC |
| Preview against export, same time | 43-45 dB PSNR, average difference about 1 of 255 (H.264 loss). Margins are exactly white in both |
| Variable frame rate and looping | All 639 exported frames show the expected source frame of each clip |
| Audio | 0 ms offset at 1, 10 and 19.5 s |

"Ready" was measured with `AVPlayerItemVideoOutput` next to the player layer. What the screen finally showed was not measured. The window was visible in one of these runs; the screen was locked in the later ones, with the same frame counts.

**HDR.** Convert to BT.709 with Apple's converter. The result is close to Apple's own still conversion (`AVAssetImageGenerator`, average difference 4-7 of 255) and keeps highlights. `CIToneMapHeadroom` clipped 19 % of the pixels in a bright scene and is rejected. Only clips are converted, so margins and photos are not affected.

The spike let AVFoundation convert before the compositor got the frames. #13 found that the first frame of every `AVAssetReader` and `AVAssetImageGenerator`, and sometimes of an `AVPlayer`, then arrives unconverted but labeled BT.709. So the compositor now takes the frames as they are and converts HDR ones with a `VTPixelTransferSession`, which gives the same values from the first frame on.

### Reuse in later tickets
- Render to `CGColorSpace.coreMedia709`. `CGColorSpace.itur_709` uses another curve and washes out the whole page (sRGB grey 128 becomes 135 instead of 117).
- Attach that color space to the compositor's output buffers (`kCVImageBufferCGColorSpaceKey`). With only the names of primaries and curve, `AVPlayerLayer` shows them with another curve: grey 128 looked like 109 on screen (#13). Files don't have this problem.
- Crop source frames to `CVImageBufferGetCleanRect`. Live Photo clips store 1920x1440 but show 1744x1308. The track's `naturalSize` is already the visible size.
- Loop by inserting the clip's range repeatedly in its track. The renderer needs no loop logic.
- Round the project duration to whole 1/30 s frames.
- Keep a strong reference to each `AVAsset`. Its tracks don't, and `insertTimeRange` then fails with -12780.
- Export into a temporary folder of its own, move the MP4 out, then delete the folder. With `shouldOptimizeForNetworkUse`, `AVAssetWriter` keeps a full-size `<name>.mp4.sb-...` file next to the export until shortly after it finishes, and it stays there if the app quits right away.
- Decode photos at the size their frame needs, once, before playback.
- Export with the reader's `outputProvider` and the writer's `inputReceiver` (macOS 26). Append with `appendImmediately` and wait in between: the receiver's own `append` keeps waiting after its task is cancelled or the other track has failed (#14).
- AVFoundation keeps the files of a composition open, so a player or an export goes on after the project is moved or renamed (#14).
- Damaged data inside a clip gives no error: AVFoundation repeats the last good picture, in the preview and in the export. Only a clip without any picture yet, or with a missing end, makes an export fail (#14).
- Mixed sound clips above full scale: three loud clips had about 35 % distortion. There is no limiter that `AVPlayer` and `AVAssetReader` share, so `Project.gains` lowers all clips by the same factor once their volumes add up to more than 1 (#16).
- Give a playing item a new `audioMix` for every step of a volume drag. The player plays on without a gap (#16).
- `AVAssetReader` can't read an empty composition track. A video without sound gets its silent track from a file with silence (#16).
- A still of a page with clips is one frame read from the same rendition, drawn at twice the size for 2×. Read it with `AVAssetReader`: `AVAssetImageGenerator` gives the same picture, but replaces the compositor's error with a general one (#17).
- Hold a frame by inserting one tick of the clip's last frame and stretching it with `scaleTimeRange`. Stretching a longer range could bring in a second frame of a variable frame rate clip (#15).
- A track's `timeRange` can start before its first picture: with an empty edit after a cut without re-encoding, or without an edit list when the encoder reorders frames. `ClipFile.pictureRange` finds the first picture (#15).
- While a trim point is dragged, draw its picture instead of the clip's and leave the player alone. That takes about 25 ms per step with a 1080p HDR clip (#15).

### Avoid
- `AVAssetImageGenerator` for checking single frames of an exported file. It sometimes returns the frame before. Read them in order with `AVAssetReader` (#15).
- A new `MTAudioProcessingTap` in a playing item's `audioMix`, or its first `videoComposition`. Both hold up the player for about 0.3 s (#16).
- Giving a playing `AVPlayerItem` a new `videoComposition` for every step of a drag. It stops showing pictures. `PagePlayer` spaces them out; a paused player shows each one within about 10 ms (#13).
- `AVAssetImageGenerator.maximumSize` with this compositor. It garbles pictures of HDR clips. Use a smaller `renderSize` (#13).
- `copyNextSampleBuffer()` in async functions. It blocks one of the few threads that all Swift tasks share, and `Provider.next()` does too, so exports call it on a queue of its own (#15). When parallel tests blocked them all, AVFoundation could not read files anymore and everything hung (#16).
- Assuming that `supportsHDRSourceFrames` alone delivers HDR frames. AVFoundation still converts them unless `canConformColorOfSourceFrames` is also `true`.
- Reading `AVPlayerLayer.displayedPixelBuffer()` while the window is hidden or the screen is locked. It returns an old frame.
- `AVMutableVideoComposition`, deprecated in macOS 26. Use `AVVideoComposition.Configuration`.
