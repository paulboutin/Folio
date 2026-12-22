<p align="center">
  <img src="Folio/Assets.xcassets/AppIcon.appiconset/Mac-128@2x.png" width="104" alt="">
</p>

<h1 align="center">Folio</h1>
<p align="center">Write on a styled page. Save a plain Markdown file.</p>

<p align="center">
  <strong><a href="https://github.com/paulboutin/Folio/releases/latest/download/Folio.dmg">Download Folio for Mac</a></strong> ·
  <a href="#install-on-mac">Install</a> ·
  <a href="https://github.com/paulboutin/Folio/releases/latest">Release notes</a> ·
  <a href="https://github.com/paulboutin/Folio/issues/new/choose">Report an issue</a>
</p>

![Folio on Mac with a weekend itinerary, its linked notes in the sidebar, and the formatting tools below the page](Screenshots/Mac.png)

Folio is a native Markdown editor for Mac, iPhone, and iPad. Open a local `.md` file and edit headings, lists, pictures, and links directly on the page. Your fonts, colors, and spacing stay in the app. The file stays readable in other editors.

## Install on Mac

**macOS 15 or later · Apple silicon and Intel · [Download the latest disk image](https://github.com/paulboutin/Folio/releases/latest/download/Folio.dmg)**

1. Open **Folio.dmg** and drag **Folio** into **Applications**. To update, quit Folio first and replace the previous copy.
2. Eject the disk image and open **Folio** from Applications.
3. To make Folio your default editor, select a Markdown file in Finder and choose **Get Info → Open with → Folio → Change All**.

This release is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. Review [Apple’s guidance on opening downloaded apps](https://support.apple.com/en-us/102445) before deciding whether to open it. You can also [build from source](CONTRIBUTING.md#build-from-source).

<details>
<summary>Verify the download</summary>

Save [Folio.dmg.sha256](https://github.com/paulboutin/Folio/releases/latest/download/Folio.dmg.sha256) beside the disk image. In Terminal, run the following from your Downloads folder.

```sh
cd ~/Downloads
shasum -a 256 -c Folio.dmg.sha256
```

A matching download prints `Folio.dmg: OK`. If it fails, discard the download and check that both files came from the same release.

</details>

## Working in Folio

- **Format as you write.** Select text for quick edits or use the bottom toolbar for headings, checklists, quotes, links, and images.
- **Follow a set of notes.** On Mac, open the tab panel with **⌃⌘S**. Linked Markdown files appear under their parent. Hover over a link to preview its destination.
- **Set your reading preferences.** Pick a theme, heading and body fonts, line spacing, and page width. Zoom from 50% to 300%.
- **Review and print.** Check US English spelling and grammar locally. Print the styled page or save it as a PDF.

Try the [weekend itinerary](Examples/Weekend/Itinerary.md) with the rest of its [folder](Examples/Weekend) to explore nested links. See the [user guide](GUIDE.md) for shortcuts, images, printing, and [how edits affect the original Markdown](GUIDE.md#file-behavior).

**Privacy.** Proofreading runs on your device. Hovering over a web link on Mac can contact that website to load a preview. Turn off **Appearance → Web previews on hover** to prevent those requests.

<details>
<summary>iPhone and iPad</summary>

The Xcode project supports iOS and iPadOS 18 or later. The downloadable disk image is for Mac. For mobile devices, follow the [Xcode build instructions](CONTRIBUTING.md#build-from-source).

<img src="Screenshots/iPhone.png" width="280" alt="Folio on iPhone showing a formatted page and an editable checklist">

</details>

## Get involved

[Report a bug or suggest a feature](https://github.com/paulboutin/Folio/issues/new/choose) or [browse open issues](https://github.com/paulboutin/Folio/issues). Small fixes, documentation improvements, and pull requests are welcome. Start from **development** and open your pull request against **development**. Maintainers promote tested changes to **main** for releases. The [contributing guide](CONTRIBUTING.md) covers setup and testing.

## License

Folio is available under the [MIT License](LICENSE). It uses [Swift Markdown](https://github.com/swiftlang/swift-markdown), [cmark-gfm](https://github.com/swiftlang/swift-cmark), and [Harper](https://github.com/Automattic/harper). Their licenses and other dependency notices are [included with the app](Proofreading/Notices.txt).
