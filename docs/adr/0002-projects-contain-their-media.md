# 0002: Projects contain copies of their media

**Status:** accepted

## Context
The handover stored paths to original files and offered relinking when files moved. The Apple Photos picker hands over copies, so there is no lasting path to store.

## Decision
A project is a document package that contains its media. Imported files are copied into it, as APFS clones where possible.

## Consequences
- Moving or deleting originals never breaks a project, and relinking is not needed.
- Files from the same APFS volume take almost no extra space. Photos imports may take their full size.
- Removed media must remain available for undo, so unused files are cleaned up only when no undo history can refer to them.
- A save only adds media files and then replaces `project.json` in one step. The last version stays intact if it fails, and clips are not rewritten by autosave.
- The app uses `NSDocument`, because it lets us write the package this way. On macOS 26, SwiftUI's `DocumentGroup` only offers `FileWrapper`.
- Unused files are removed only when a project is opened, and only if no other running copy of the app has it open. Old versions (Browse All Versions) are turned off.
