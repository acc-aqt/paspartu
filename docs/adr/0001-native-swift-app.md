# 0001: Native Swift app instead of Tauri

**Status:** accepted, to be confirmed by the video spike (milestone 0)

## Context
The handover recommended Tauri, React and FFmpeg to stay cross-platform. The app is now for personal use on Apple Silicon Macs with macOS 26 or later. iPhone HEVC, HDR and HEIC files are the main input, and preview must match export.

## Decision
Use Swift, with SwiftUI for the interface and AVFoundation and Core Image for video and rendering. One renderer serves both preview and export.

## Consequences
- The system handles HEVC, HDR and HEIC decoding.
- No Rust, webview, preview proxies, bundled FFmpeg or GPL obligations.
- A Windows or Linux version would be a rewrite.
