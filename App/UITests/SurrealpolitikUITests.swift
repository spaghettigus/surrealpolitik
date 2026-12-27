import XCTest

final class SurrealpolitikUITests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  @MainActor
  func testPlayFullMatchToResultAndPlayAgain() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--surrealpolitik-seed", "1924"]
    app.launch()

    let startDebateButton = app.buttons["chooseBase.startDebate"]
    XCTAssertTrue(startDebateButton.waitForExistence(timeout: 5))

    for index in 0..<5 {
      XCTAssertTrue(
        app.buttons["compass.node.\(index)"].exists,
        "Expected compass.node.\(index) to exist on choose base screen"
      )
    }

    let liberalNode = app.buttons["compass.node.1"]
    liberalNode.tap()

    let defeatsReadout = app.staticTexts["compass.defeatsReadout"]
    XCTAssertTrue(defeatsReadout.waitForExistence(timeout: 3))
    XCTAssertTrue(
      defeatsReadout.label.contains("LIBERAL DEFEATS MODERATE & REACTIONARY"),
      "Unexpected defeats readout label: \(defeatsReadout.label)"
    )

    let radicalNode = app.buttons["compass.node.0"]
    radicalNode.tap()
    startDebateButton.tap()

    let primaryAction = app.buttons["debate.primaryAction"]
    let revealHeadline = app.staticTexts["debate.revealHeadline"]
    let outcomeTitle = app.staticTexts["result.outcomeTitle"]

    XCTAssertTrue(primaryAction.waitForExistence(timeout: 5))

    for turn in 0..<8 {
      if outcomeTitle.exists {
        break
      }

      let node = app.buttons["compass.node.\(turn % 5)"]
      XCTAssertTrue(node.waitForExistence(timeout: 3))
      node.tap()
      XCTAssertTrue(defeatsReadout.exists)

      primaryAction.tap()
      XCTAssertTrue(revealHeadline.waitForExistence(timeout: 3))

      primaryAction.tap()
    }

    XCTAssertTrue(outcomeTitle.waitForExistence(timeout: 5))
    XCTAssertTrue(
      ["VICTORY", "DEFEAT", "DRAW"].contains(outcomeTitle.label),
      "Unexpected outcome title: \(outcomeTitle.label)"
    )

    let playAgainButton = app.buttons["result.playAgain"]
    XCTAssertTrue(playAgainButton.waitForExistence(timeout: 3))
    playAgainButton.tap()

    XCTAssertTrue(primaryAction.waitForExistence(timeout: 5))
  }
}
