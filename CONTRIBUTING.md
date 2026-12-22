# Contributing to Folio

You can [report a bug or suggest a feature](https://github.com/paulboutin/Folio/issues/new/choose), improve the [user guide](GUIDE.md), or send a pull request. Please search [existing issues](https://github.com/paulboutin/Folio/issues) first. For a substantial change, start an issue so we can discuss the behavior before you build it.

Use invented examples in reports and screenshots. A few lines of Markdown, the steps to reproduce the problem, and the expected result usually help more than a whole document. Keep private files, credentials, and personal paths out of public reports.

## Build from source

Use a Mac with Xcode, Swift 6.2 or later, and [Rust via rustup](https://rustup.rs/). Select the full Xcode installation in Xcode’s command line tools settings. The first build downloads dependencies and compiles the offline checker.

```sh
git clone https://github.com/paulboutin/Folio.git
cd Folio
Tools/proof.sh macOS
Tools/build.sh macOS Release
open .build/Xcode/Build/Products/Release/Folio.app
```

You can also open **Folio.xcodeproj** and run the **Folio** scheme on **My Mac**. The minimum deployment target is macOS 15. The generated `Proofreading/FolioProof.xcframework` stays out of Git. Rebuild it after changes to the Rust code or dependency lockfile.

For iPhone or iPad, run `Tools/proof.sh` without arguments to build the Mac, device, and simulator slices. Run `Tools/build.sh iOS` to compile for the simulator, or choose an iOS 18 or later simulator in Xcode. For a physical device, select your own development team and a unique bundle identifier locally. Keep personal signing settings out of pull requests.

## Test a change

- Run `swift test -j 2` on Mac after building the checker. The print tests create PDFs locally.
- Exercise the affected workflow with a copy of [First Light](First%20Light.md) or the [linked example](Examples/Weekend). For editing changes, save and reopen the file and check its Markdown in a plain text editor.
- For mobile UI changes, run `Tools/test-ios.sh <simulator-UDID>` with the simulator at the Folio document browser. The test opens an example and checks the print sheet.
- When you fix a bug, add a small test that reproduces the original problem when practical.

## Send a pull request

Fork the repository and create a branch from `main`. Keep the change focused, explain the user-visible result, and list the checks you ran. Include a screenshot for visual changes. Contributions are covered by the project’s [MIT license](LICENSE).

The Swift sources live in `Folio/`. If you add files or change build settings, update `Tools/project.rb` as needed and run `ruby Tools/project.rb` with the `xcodeproj` gem installed. After dependency changes, run `swift package resolve` and `python3 Tools/notices.py` with Python 3.11 or later to refresh the bundled license notices.

## Package a Mac release

From a clean checkout, build the universal macOS checker and Release app as above, run the tests, and run `Tools/package.sh`. Verify the disk image before publishing. Attach both `Folio.dmg` and `Folio.dmg.sha256` from `.build/release/` to the same GitHub release. Keep these names stable so the latest-download links work. The local build uses ad hoc signing. Packaging preserves the app signature and does not submit anything to Apple.
