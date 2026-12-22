# Using Folio

[Download Folio for Mac](https://github.com/paulboutin/Folio/releases/latest/download/Folio.dmg) · [Installation](README.md#install-on-mac) · [Getting help](https://github.com/paulboutin/Folio/issues)

## Try it

Open [First Light.md](First%20Light.md). Use the bottom bar to change paragraph style, bold, italic, strikethrough, inline code, lists, quotes, and links. The two A’s in the top toolbar open Appearance for fonts, line spacing, and page color across documents. The outline jumps to headings. On iPhone the formatting bar scrolls horizontally. On Mac use Command-B, Command-I, Command-K, and Command-F. Select Body to leave a block style.

## Tab panel on Mac

Use the top-left sidebar button or Control-Command-S to show or hide **Tabs**. The panel lists documents across Folio windows and hides the horizontal tab bar while open. Close the panel to return to the usual Mac tabs with the same document selected. Folio remembers the setting. Use the folder to open a file, the plus to create a document, and the × on a row to close its tab.

Each unrelated document starts a separate group. Expand a page to see the local Markdown files it links to. A chain means the file is still closed. Click it to open a tab in place. A page icon marks an open file and the highlight follows the current tab. A return arrow jumps to an existing tab when several pages link to it. Closing a parent keeps its open children available.

Try [Itinerary](Examples/Weekend/Itinerary.md) and open **Field Notes** from its group. Then open [Reading](Examples/Reading.md) to see an independent group.

## Selection and proofreading

Select text on Mac to show a floating bar for links, bold, italic, and paragraph styles. Press Escape to dismiss it and hover over the selection to bring it back. On iPhone and iPad, choose Format from the text selection menu.

Folio checks US English locally with [Harper](https://github.com/Automattic/harper). Red dots indicate spelling and blue dots indicate grammar or usage. Right-click a mark on Mac, or select the word on iPhone and iPad, to review suggestions. Ignoring a suggestion lasts for the current document session. Appearance has independent switches for spelling and grammar. System text-checking controls remain available separately. Folio skips markup, code, URLs, email addresses, and figure credits. Dots are screen decorations and never enter a saved file or printout.

## Link previews on Mac

Pause over a rendered link to see a preview anchored to its text. Move into the card to use the open or pencil button. The URL appears at the bottom left. To leave the card open, right-click the link and choose **Preview Link**. Press Escape or click outside to dismiss it.

Web links open in the default browser. Local Markdown links open in a Folio tab or reuse the document if it is already open. Relative paths resolve from the current file. A heading fragment such as `guide.md#first-steps` targets the matching heading. Common local files such as PDFs use Quick Look for previews and open with their default app.

Web previews contact the destination after a short hover delay. Folio uses an isolated, nonpersistent WebKit session with page JavaScript disabled and keeps up to 16 snapshots in memory. Sites that require scripts or a sign-in may have incomplete previews. Turn off **Appearance → Web previews on hover** to keep the URL and actions without loading websites. Local Markdown previews stay on the Mac.

## Pictures and HTML

Save the document first, then use **Insert Image** in the bottom bar. On Mac you can also paste an image with Command-V. Select an image to set alt text, resize a block image as a percentage of page width, or align it left, center, or right. New files go in a local `images` subfolder. Move that folder with your Markdown file. The document location needs to permit access to sibling files. Removing an image from a document leaves its file available for undo and reuse.

Default pictures use Markdown image syntax. Explicit size and alignment use an HTML image tag. Inline icons use the surrounding text size. Folio renders common HTML emphasis and links, line breaks, figures, images, and captions. Local paths resolve within the document folder. Site-root paths such as `/photos/lake.webp` resolve in nearby `public` or `static` directories. Missing or remote pictures display a placeholder. The editor does not run scripts, apply arbitrary site CSS, or fetch remote images. Unsupported HTML can remain visible as source.

## Zoom

On Mac, choose **View → Zoom** or click the percentage in the toolbar. On iPhone and iPad, tap the percentage at the top of Appearance. Each window starts at 100% and offers 12 levels from 50% to 300%. The page reflows to fit the window, and zoom leaves the file and font preferences unchanged.

| Shortcut | Action |
| --- | --- |
| Control–Plus | Zoom in (Control–Equals also works on Mac) |
| Control–Minus | Zoom out |
| Control–0 | Return to 100% |

## Print and save a PDF

On Mac, click the printer in the top toolbar, choose **File → Print…** or press **Command–P**. Check the preview, then select a printer or choose **PDF → Save as PDF…**. On iPhone or iPad, tap the printer in the top toolbar to open the system print options. Use the Share button in the print sheet to save or share a PDF.

Folio prints the full document as it appears while editing, including unsaved changes. The print layout uses your fonts and line spacing, dark text on white paper, and page numbers on multipage documents. The default body size is about 12 points on paper. The screen zoom and page width have no effect on printing. Use the print dialog to change paper size, orientation, or scale. Opening and cancelling the preview leaves the file unchanged.

## File behavior

Changing appearance leaves the Markdown untouched. Unchanged top-level blocks retain their original source. Edited blocks can normalize whitespace, list notation, link syntax, and line wrapping. The editor is designed for prose. Tables use tab stops. Nested combinations, custom extensions, and metadata are not guaranteed to round-trip when edited.
