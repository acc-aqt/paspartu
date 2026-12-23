# paspartu

A Mac app for making 9:16 photo and video collages, for example for Instagram stories. A new project opens with a layout in place: drop in photos and clips, adjust frames and crops, and export an image or an MP4. It works offline and needs no account.

![Four cat pictures become a collage: dropped in, arranged, cropped, trimmed and exported](docs/images/demo.gif)

- Drop in photos and clips from Finder or Apple Photos
- Six layouts, with adjustable margin and gap
- Crop, move and resize frames with snapping, and even everything out with Tidy
- Trim clips, choose whether they loop, and preview them together
- Export a JPG, PNG or MP4

The demo is made by [paspartu-demo](https://github.com/acc-aqt/paspartu-demo).

It needs an Apple Silicon Mac with macOS 26 or later, and Xcode 27 to build it.

## Install

```sh
scripts/install.sh
```

This makes a release build and puts `Paspartu.app` into `/Applications`. Run it again to update; quit the app first. The app is signed only for local use, not for passing on to others.

Projects are saved as `.paspartu` documents, which contain copies of their media. Help > Tips and Shortcuts lists what has no button.

## Develop

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test --package-path CollageCore   # test
scripts/build-app.sh                    # build build/Paspartu.app
scripts/draw-icon.py                    # draw the icon again after changing it
```

`Collage.xcodeproj` builds the same app in Xcode. `CollageCore/` holds the project, editing, rendering and export; `Collage/` is the interface.

## Documents

- [Handover.md](Handover.md): what the app does, and the acceptance checks
- [GLOSSARY.md](GLOSSARY.md): the terms used in the app and the code
- [docs/adr/](docs/adr): technical decisions and what was learned about video
- [CLAUDE.md](CLAUDE.md): notes for coding agents
