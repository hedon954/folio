# Changelog

## [Unreleased]

## [0.0.1] - 2026-12-02

- Open one or more local folders and edit `.excalidraw` files offline. The file on disk is the only copy of the drawing.
- Browse folders, search file names and canvas text, and open a drawing in the current view, a new tab, or a separate window.
- Create, rename, move, and trash canvases and folders. Folio refuses to overwrite an existing path.
- Drawings save automatically after real edits. Zooming and selecting do not write the file. Closing or quitting waits until the save finishes.
- If a drawing changes outside Folio while it has unsaved edits, Folio asks whether to save a copy, load the disk version, or keep the canvas.
- Export the selection or the whole canvas as SVG or PNG, copy either to the clipboard, and optionally embed the scene in SVG or PNG exports.
- Include Settings (`General` and `Updates`) with in-app update checking against GitHub Releases.
- Use the Folio notebook mark as the app icon. The plain backdrop around the mark is transparent.
- Folio does not call the network for drawing, fonts, export, or thumbnails. It is ad hoc signed and not notarized. Collaboration, cloud accounts, and other drawing formats are not included.
