# paspartu v1 spec

A Mac app for making single-page 9:16 photo and video collages. Terms are defined in `GLOSSARY.md`, and the main technical decisions in `docs/adr/`.

## Problem Statement

I make story collages in the iPhone app SCRL: usually a white page with three stacked photos or clips, an even margin and thin gaps. I want to do this on my Mac. Video matters most to me, and SCRL requires a paid subscription for it. I want tidy, structured layouts without having to place everything by hand.

## Solution

A native Mac app that opens with a layout already in place. I drop in photos and clips from Apple Photos or Finder, adjust frames and crops, preview all clips together, and export an image or a video. Snapping, alignment tools and Tidy keep the result even. It works offline, with no account and no watermark.

## User Stories

### Projects
1. As a collage maker, I want a new project to open with a layout in place, so that I never start from a blank page.
2. As a collage maker, I want to save and reopen projects, so that I can continue later.
3. As a collage maker, I want autosave, so that I don't lose work.
4. As a collage maker, I want New, Open, Open Recent and one window per project, so that it works like other Mac apps.
5. As a collage maker, I want projects to contain their media, so that moving the originals breaks nothing.

### Import
6. As a collage maker, I want to pick media from Apple Photos, so that I can use my iPhone photos and clips.
7. As a collage maker, I want to drag media in from Photos and Finder, so that importing is quick.
8. As a collage maker, I want to choose files in an open dialog, so that I can import without dragging.
9. As a collage maker, I want JPG, PNG, WebP and HEIC photos and MP4 and MOV clips in H.264 or HEVC to work, so that I don't have to convert anything.
10. As a collage maker, I want photos and clips to appear upright, so that I don't have to correct their orientation.
11. As a collage maker, I want to rotate media in 90° steps inside its frame, so that I can fix clips with the wrong orientation.
12. As a collage maker, I want Live Photos to come in as stills, so that they behave like other photos.
13. As a collage maker, I want several files dropped on an untouched page to fill it from top to bottom, with the layout adapting to 2, 3 or 4 files, so that a collage is ready in one step.
14. As a collage maker, I want files dropped on a changed page to fill empty frames first and then become new frames on top, so that my arrangement is kept.
15. As a collage maker, I want a file dropped on a frame to replace its media and keep the frame's position and size, so that I can swap media freely.
16. As a collage maker, I want a clear message when a file can't be imported, so that I know what went wrong.

### Layouts
17. As a collage maker, I want stacks of 2, 3 and 4, so that I can make my usual stories.
18. As a collage maker, I want a 2×2 grid and one wide frame with two side by side, in both orders, so that I have some variety.
19. As a collage maker, I want media to move over in order when I switch layouts, so that I can compare them quickly.
20. As a collage maker, I want to be asked before a smaller layout removes media, so that nothing disappears by surprise.
21. As a collage maker, I want to adjust margin and gap with sliders and see the result live, so that I can tune the look.
22. As a collage maker, I want Tidy to make spacing even while keeping my proportions, so that I can adjust by hand and still get a clean result.
23. As a collage maker, I want to pick the layout again to get equal frames, so that I can start over.
24. As a collage maker, I want to change the background color, so that the page isn't always white.

### Arranging
25. As a collage maker, I want to select, move, duplicate and delete frames, so that I can arrange the page.
26. As a collage maker, I want corner handles to scale a frame proportionally, so that its shape stays the same.
27. As a collage maker, I want edge handles to change one dimension and re-crop the media, so that it is never stretched.
28. As a collage maker, I want frames to snap to the margin, page center, other frames and the standard gap, with guides, so that things line up.
29. As a collage maker, I want a modifier key that turns snapping off, so that I can place a frame exactly.
30. As a collage maker, I want to select several frames by Shift-clicking or dragging, so that I can move, align, space or delete them together.
31. As a collage maker, I want buttons for aligning and equal spacing, so that I don't need to do it by eye.
32. As a collage maker, I want arrow keys to nudge by 1 px, or 10 px with Shift, so that I can make fine adjustments.
33. As a collage maker, I want to bring frames forward and send them backward, so that I control overlaps.
34. As a collage maker, I want a list of all frames, so that one hidden behind another isn't lost.
35. As a collage maker, I want one undo to revert one complete action, so that undo is predictable.
36. As a collage maker, I want standard Mac shortcuts, so that I can work quickly.
37. As a collage maker, I want an optional overlay of Instagram's safe areas, so that nothing important is covered.

### Cropping
38. As a collage maker, I want to double-click a frame, then drag to move and scroll or pinch to zoom, so that I can choose the visible part.
39. As a collage maker, I want hidden parts shown dimmed while cropping, so that I can see what is available.
40. As a collage maker, I want media to always fill its frame, so that there are never empty bars.

### Video
41. As a collage maker, I want all clips to play together with one play button and a scrubber, so that I can judge the result.
42. As a collage maker, I want to trim each clip, so that I use only the best part.
43. As a collage maker, I want shorter clips to loop or hold their last frame, so that every frame stays filled.
44. As a collage maker, I want the project to last as long as its longest trimmed clip, with an override, so that the length is right by default.
45. As a collage maker, I want only the first clip added to be audible, with mute and volume per clip, so that the sound isn't chaotic.
46. As a collage maker, I want a warning above 60 seconds, so that I know Instagram may split the story.
47. As a collage maker, I want HDR clips to have natural colors next to white margins and photos, so that the collage looks consistent.

### Export
48. As a collage maker, I want to export a photo collage as JPG or PNG at 1× or 2×, so that it is sharp.
49. As a collage maker, I want a collage with clips to export as an MP4, so that I can post it as a story.
50. As a collage maker, I want to export the current frame of a video project as an image, so that I can also use it as a still.
51. As a collage maker, I want the export to match the preview, so that there are no surprises.
52. As a collage maker, I want progress and a cancel button, with no partial file left after cancelling, so that I stay in control.
53. As a collage maker, I want a warning if frames are still empty, so that I don't export an unfinished collage.
54. As a collage maker, I want to share the export, including by AirDrop, so that it reaches my phone quickly.

## Implementation Decisions

### Platform
- Native Swift app for Apple Silicon, macOS 26 or later (ADR 0001). English interface, with text kept translatable.
- The app name lives in one place.
- Built and signed locally. No notarization, installer or updater.

### Structure
- A core module without UI holds the project, all editing actions, undo history, the renderer and the exporter.
- The interface only sends actions to the core and displays its state.
- Preview and export share one renderer and one crop calculation.

### Project
- A project holds a format version, page size, background, margin, gap, chosen layout, optional duration override and an ordered list of frames. The order is the stacking order.
- A frame holds an identifier, position, size, crop and optional media.
- A crop holds a focus point relative to the media, a zoom of at least 1, and a rotation in 90° steps.
- A clip also holds trim points, mute, volume and end behavior.
- Positions and sizes are in page pixels. Media dimensions are stored after orientation is applied.
- Media is copied into the project (ADR 0002).

### Layouts and Tidy
- The page is 1080×1920. Defaults are a 68 px margin, a 16 px gap and a white background. The default layout is a stack of 3, with frames of 944×584 px.
- Layouts are rows of one or two frames. Picking one sets frames once and resets crops to centered.
- Editing one frame never changes another.
- Tidy recognizes rows, keeps their relative heights and the relative widths within them, and fits them to the margin and gap. It is unavailable when frames can't be read as rows.
- The margin and gap sliders use the same calculation as Tidy.
- "Untouched" means no media has been added and no frame has been changed since the layout was applied. A single file fills the first empty frame. With more than four files, four fill a stack of 4 and the rest are added on top.

### Rendering and video
- Media is scaled to cover its frame, multiplied by the zoom, and the visible area is kept within the media.
- One clock drives all clips.
- Video export: 1080×1920, 30 fps, H.264, SDR BT.709, AAC audio, MP4 optimized for streaming. Variable frame rates are normalized.
- HDR is always converted to SDR, in both preview and export.
- Image export: 1080×1920 or 2160×3840, with 2× as the default.
- Empty frames are left out of exports.
- Exports are written to a temporary file and moved into place only on success.

### Interface
- Dark workspace around the page. Selection outlines stay visible outside the page.
- Empty frames show a light grey drop area in the editor.

## Testing Decisions

- Good tests check what a user would notice, not internal structure.
- **One main seam: the core module.** Tests send the same actions as the interface, then check the resulting project or the exported file. The interface stays thin and is checked by hand.
- Project tests cover layouts, Tidy, snapping, alignment, crop, dropping files, switching layouts, undo, and saving and reopening.
- Export tests use small generated clips and check size, duration, frame rate, codec, color, audio and selected frames against reference images.
- Real iPhone clips are used for manual checks and never committed.
- There are no existing tests to follow.

### Acceptance checks
- [ ] Three dropped photos become an evenly spaced image in under 30 seconds.
- [ ] Dragging an edge handle never distorts media.
- [ ] Replacing media leaves the frame's position and size unchanged.
- [ ] One undo reverts one complete drag.
- [ ] Two clips and a photo export as an MP4 that plays in QuickTime, in VLC and on an iPhone.
- [ ] A photo above a clip stays above it in the export.
- [ ] Clips of 4 s and 10 s give a 10 s video, with the shorter one looping.
- [ ] Portrait clips are upright, and HDR clips have natural colors.
- [ ] Audio is still in sync at the end of a 60 s export.
- [ ] Exported frames match the preview to within 1-2 px.
- [ ] A project still opens correctly after its original files are moved.

## Out of Scope

- Windows, Linux, Intel Macs and public distribution
- Page formats other than 9:16, and multi-page carousels
- Free rotation of frames
- Linked frames that resize their neighbors
- Text, stickers, shapes, filters, borders, shadows, rounded corners and background images
- Added music, HDR export, moving Live Photos and timeline editing beyond trimming
- Accounts, cloud sync, direct posting and saving to the Photos library

## Further Notes

### Milestones
0. **Video spike.** One photo and two or three real iPhone clips, including HDR and portrait, previewed and exported from a hard-coded project. Confirms or changes ADR 0001. Needs test clips from the user in `~/Movies/paspartu-test`.
1. **Photo editor.** Core module, documents, import, layouts, alignment, Tidy, crop, layers, undo and image export.
2. **Video.** Import, synced preview, trim, end behavior, sound and MP4 export.
3. **Daily use.** Safe areas, shortcuts, share sheet, warnings and polish.
4. **Packaging.** Icon and a locally signed build in Applications. Icon idea: a white mat around a small dark photo.

### Risks
- Preview of several HEVC clips at once must stay smooth. The spike tests this.
- HDR conversion must look natural and be the same in preview and export. The spike tests this.
- Large clips must not make autosave slow.
- The 60-second story limit comes mainly from third-party sources and may change.

### Boundaries
- Reimplement the workflow, not the product. Don't use SCRL's name, logo, icons, templates or other assets in the app.
- The SCRL screen recording shows private content. Never commit or publish it.
