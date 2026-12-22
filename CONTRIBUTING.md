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

1. Fork Folio. Create a short-lived branch from the latest `development`, the default branch.
2. Keep the change focused. Test it, push your branch to your fork, and [open a pull request against development](https://github.com/paulboutin/Folio/compare/development...).
3. Explain the user-visible result and list the checks you ran. Include a screenshot for visual changes. Contributions are covered by the project’s [MIT license](LICENSE).
4. Resolve review conversations and update your branch if the base changes. GitHub checks the target branch, builds the Mac and iOS simulator apps, and runs Mac tests. A maintainer may need to approve the first CI run from a fork.

Both `development` and `main` require pull requests. Only a maintainer promoting this repository’s `development` branch should target `main`. Pull request workflows have read-only repository permissions and do not publish binaries.

The Swift sources live in `Folio/`. If you add files or change build settings, update `Tools/project.rb` as needed and run `ruby Tools/project.rb` with the `xcodeproj` gem installed. After dependency changes, run `swift package resolve` and `python3 Tools/notices.py` with Python 3.11 or later to refresh the bundled license notices.

## Release for Mac

Maintainers can [run Release for Mac](https://github.com/paulboutin/Folio/actions/workflows/release.yml) on `development` with **Publish** unchecked to test the universal app. This produces a downloadable workflow artifact for seven days. The public download stays on the last release.

1. For a new release, increment `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in both `Tools/project.rb` and the Folio target’s Debug and Release configurations. Use a three-part version such as `1.0.1`. Merge the version change through a normal PR to `development`.
2. [Open a promotion PR from development into main](https://github.com/paulboutin/Folio/compare/main...development?expand=1). Review the changes, wait for the required checks, and use **Create a merge commit** to preserve the shared history. Keep both branches.
3. In **Actions → Release for Mac → Run workflow**, select **main** and check **Publish**. The workflow tests a clean build, checks both Mac architectures and the signature, and verifies the disk image. Only the publishing job has write access. It checks that the commit is still the tip of protected `main` and refuses an existing tag.
4. Confirm the [latest release](https://github.com/paulboutin/Folio/releases/latest) points to the intended commit and verify the [README download](README.md#install-on-mac). Each release uses the app version for its tag, with a leading `v`. A two-part version such as `1.0` becomes `v1.0.0`.

### Local packaging

From a clean checkout, build the universal macOS checker and Release app as above, run the tests, and run `Tools/package.sh`. Verify the disk image before publishing. Attach both `Folio.dmg` and `Folio.dmg.sha256` from `.build/release/` to the same GitHub release. Keep these names stable so the latest-download links work. The local build uses ad hoc signing. Packaging preserves the app signature and does not submit anything to Apple.
