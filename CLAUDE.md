## Agent skills

### Issue tracker

Issues are tracked in GitHub Issues on `acc-aqt/paspartu`, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.

## Build and test

Run from the repo root, with `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` (`xcode-select` points at the Command Line Tools).

- **Test** the core module: `swift test --package-path CollageCore`
- **Test sound sync of a 60 s export**, about 30 s and not part of the normal run: `SLOW_TESTS=1 swift test --package-path CollageCore --filter ExportSync`
- **Build** the app: `scripts/build-app.sh`, which writes `build/Paspartu.app` and adds new interface texts to `Collage/Localizable.xcstrings`. Commit that file with your change.
- **Install** into `/Applications`: `scripts/install.sh`.
- **Build with Xcode**: `xcodebuild -project Collage.xcodeproj -scheme Collage -derivedDataPath build/xcode build`.

`CollageCore/` holds the project, actions, renderer and export; `Collage/` is the thin interface. New files in either folder are picked up without editing the Xcode project. The app name is set only in `Config/App.xcconfig`. The icon is drawn by `scripts/draw-icon.py`; don't edit `Collage/AppIcon.icon` by hand.
