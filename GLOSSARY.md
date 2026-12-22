# Glossary

- **Project**: one saved collage, including its own copies of all media. Stored as a `.paspartu` document.
- **Page**: the 9:16 area that gets exported. Everything outside it is clipped.
- **Frame**: a rectangle on the page that shows one piece of media, or is empty.
- **Layers**: the list of all frames in stacking order, front first.
- **Media**: the photo or clip inside a frame.
- **Clip**: a video used as media, with its trim, sound and end behavior.
- **Crop**: which part of the media is visible in its frame, and how far the media is rotated. The media always fills the frame.
- **Crop mode**: the editor state for moving and zooming the media of one frame, with its hidden parts dimmed.
- **Layout**: a predefined arrangement of frames in rows. Picking one sets the frames once; it does not link them.
- **Margin**: the space between the page edge and the outer frames.
- **Gap**: the space between neighboring frames.
- **Row**: one frame, or two side by side. Two frames are side by side when they share more than half of the shorter one's height.
- **Tidy**: makes margins, gaps and edges even again while keeping the proportions the user changed. Needs a page that can be read as rows: no three frames side by side, and no two that cover each other by more than half in both directions.
- **End behavior**: what a clip does when it is shorter than the project: loop, or hold its last frame.
- **Project duration**: the length of the longest trimmed clip, unless the user overrides it.
- **Safe areas**: an optional overlay showing roughly where Instagram covers a story. Never exported.
