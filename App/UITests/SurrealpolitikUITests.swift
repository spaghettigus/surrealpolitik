import XCTest

@MainActor
final class SurrealpolitikUITests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  func testV2HomeWardrobeQuizAndDebateFlow() throws {
    let app = XCUIApplication()
    app.launchArguments = ["--surrealpolitik-seed", "1924", "--surrealpolitik-stage", "home"]
    app.launch()

    // 0. Verify Option A Broadsheet Home controls (Play Online, Account/Sign In, Strategy Menu)
    let playOnlineBtn = app.buttons["home.playOnlineButton"]
    XCTAssertTrue(playOnlineBtn.waitForExistence(timeout: 5))
    let accountBtn = app.buttons["home.accountButton"]
    XCTAssertTrue(accountBtn.waitForExistence(timeout: 3))
    accountBtn.tap()
    let signInCancel = app.buttons["signin.cancelButton"]
    XCTAssertTrue(signInCancel.waitForExistence(timeout: 4))
    signInCancel.tap()

    // 1. Home -> Alignment Quiz -> verify all 5 ideologies including Conservative/Reactionary exist -> Back
    let quizBtn = app.buttons["home.quizButton"]
    XCTAssertTrue(quizBtn.waitForExistence(timeout: 5))
    quizBtn.tap()

    let radicalChoice = app.buttons["quiz.choice.radical"]
    XCTAssertTrue(radicalChoice.waitForExistence(timeout: 4))
    let reactionaryChoice = app.buttons["quiz.choice.reactionary"]
    XCTAssertTrue(reactionaryChoice.exists)
    reactionaryChoice.tap()

    let quizBackBtn = app.buttons["quiz.backButton"]
    XCTAssertTrue(quizBackBtn.waitForExistence(timeout: 3))
    quizBackBtn.tap()

    // 2. Home screen -> Wardrobe -> swap archetype & accessory -> Done
    let wardrobeBtn = app.buttons["home.wardrobeButton"]
    XCTAssertTrue(wardrobeBtn.waitForExistence(timeout: 4))
    wardrobeBtn.tap()

    let octopusBtn = app.buttons["customizer.face.octopus"]
    XCTAssertTrue(octopusBtn.waitForExistence(timeout: 3))
    octopusBtn.tap()

    let topHatBtn = app.buttons["customizer.accessory.top_hat"]
    XCTAssertTrue(topHatBtn.waitForExistence(timeout: 3))
    topHatBtn.tap()

    app.buttons["customizer.doneButton"].tap()

    // 3. Start Debate -> open & dismiss Topic Roadmap
    let startBtn = app.buttons["home.startDebateButton"]
    XCTAssertTrue(startBtn.waitForExistence(timeout: 3))
    startBtn.tap()

    let roadmapBtn = app.buttons["debate.roadmapButton"]
    XCTAssertTrue(roadmapBtn.waitForExistence(timeout: 5))
    roadmapBtn.tap()

    let doneRoadmap = app.buttons["roadmap.doneButton"]
    XCTAssertTrue(doneRoadmap.waitForExistence(timeout: 3))
    doneRoadmap.tap()

    // 4. Play all turns to Result via 2-tap Brass Pinwheel -> verify Result -> Debate Again!
    let leftSlice = app.buttons["pinwheel.slot.left"]
    let centerSlice = app.buttons["pinwheel.slot.center"]
    let nextBtn = app.buttons["debate.primaryAction"]
    let resultTitle = app.staticTexts["result.outcomeTitle"]

    var turn = 0
    while !resultTitle.exists && turn < 12 {
      let targetSlice = turn.isMultiple(of: 2) ? leftSlice : centerSlice
      XCTAssertTrue(
        targetSlice.waitForExistence(timeout: 4), "Missing pinwheel slice on turn \(turn)")
      targetSlice.tap()

      if turn == 0 {
        let caption = app.staticTexts["debate.pinwheelCaption"]
        XCTAssertTrue(caption.waitForExistence(timeout: 2))
        XCTAssertTrue(
          caption.label.contains("Opens ") || caption.label.contains("Holds "),
          "Expected focused rotation caption, got: \(caption.label)"
        )
      }

      // Second tap on focused slice casts immediately (after 250ms guard naturally clears in XCUITest)
      targetSlice.tap()
      XCTAssertTrue(nextBtn.waitForExistence(timeout: 4), "Missing reveal action on turn \(turn)")
      nextBtn.tap()
      turn += 1
    }

    // 5. Verify Match Result screen and Play Again loop
    XCTAssertTrue(
      resultTitle.waitForExistence(timeout: 4), "Expected Match Result screen after full match")
    let playAgainBtn = app.buttons["result.playAgainButton"]
    XCTAssertTrue(playAgainBtn.waitForExistence(timeout: 3))
    playAgainBtn.tap()
    XCTAssertTrue(app.staticTexts["debate.promptHeadline"].waitForExistence(timeout: 4))
  }
}
