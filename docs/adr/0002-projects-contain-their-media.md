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
