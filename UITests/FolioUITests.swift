import XCTest

final class FolioUITests: XCTestCase {
    @MainActor
    func testEditExample() throws {
        let app = XCUIApplication()
        app.launch()
        let page = app.textViews.firstMatch
        let examples = app.buttons.matching(NSPredicate(format: "label == %@", "Explore Folio"))
        let example = examples.firstMatch
        guard example.waitForExistence(timeout: 30) else {
            throw XCTSkip("Start from the Folio document browser to create the example.")
        }
        // UIDocumentBrowser exposes a compact hidden copy before the launch card animates in.
        let visible = examples.element(boundBy: 1)
        _ = visible.waitForExistence(timeout: 10)
        // The document browser can absorb the first tap while loading Recents.
        for _ in 0..<2 {
            guard let card = examples.allElementsBoundByIndex.max(by: { $0.frame.height < $1.frame.height }),
                  card.isHittable, !page.exists else { break }
            let frame = card.frame
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
            if page.waitForExistence(timeout: 8) { break }
        }
        guard page.waitForExistence(timeout: 24) else {
            return XCTFail("The example did not open.")
        }
        let text = try XCTUnwrap(page.value as? String)
        XCTAssertTrue(text.contains("Welcome to Folio"))
        XCTAssertFalse(text.contains("# Welcome"))
        XCTAssertFalse(text.contains("**bold**"))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Folio on iPhone"
        attachment.lifetime = .keepAlways
        add(attachment)
        let appearance = app.navigationBars.buttons["Appearance"].firstMatch
        XCTAssertTrue(appearance.wait(for: \.isHittable, toEqual: true, timeout: 8))
        XCTAssertTrue(app.buttons["Insert Image"].firstMatch.exists)
        let zoom = app.buttons["Document zoom"].firstMatch
        appearance.tap()
        if !zoom.waitForExistence(timeout: 3), appearance.isHittable { appearance.tap() }
        XCTAssertTrue(zoom.waitForExistence(timeout: 8))
        guard zoom.exists else { return }
        zoom.tap()
        let larger = app.buttons["125%"].firstMatch
        XCTAssertTrue(larger.waitForExistence(timeout: 8))
        guard larger.exists else { return }
        larger.tap()
        XCTAssertTrue(zoom.waitForExistence(timeout: 8))
        XCTAssertEqual(zoom.value as? String, "125%")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        XCTAssertTrue(page.waitForExistence(timeout: 8))
        XCTAssertEqual(page.value as? String, text)
        page.tap()
        let bold = app.buttons["Bold"].firstMatch
        XCTAssertTrue(bold.waitForExistence(timeout: 10))
        bold.tap()
        page.typeText("Meadow")
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", "Meadow"), object: page)
        wait(for: [typed], timeout: 10)

        // Open the system sheet from Folio's navigation bar and cancel it.
        let printer = app.navigationBars.buttons["Print"].firstMatch
        XCTAssertTrue(printer.waitForExistence(timeout: 5), app.debugDescription)
        guard printer.exists else { return }
        printer.tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 12), app.debugDescription)
        if cancel.exists {
            let preview = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            preview.name = "Print preview"
            preview.lifetime = .keepAlways
            add(preview)
            cancel.tap()
            XCTAssertTrue(page.waitForExistence(timeout: 8))
            XCTAssertTrue((page.value as? String)?.contains("Meadow") == true)
        }
    }
}
