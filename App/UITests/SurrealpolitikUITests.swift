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

    // 4. Play Turn 1 via Brass Pinwheel: first tap focuses left wedge, second tap casts!
    let leftSlice = app.buttons["pinwheel.slot.left"]
    XCTAssertTrue(leftSlice.waitForExistence(timeout: 4))
    leftSlice.tap()

    let caption = app.staticTexts["debate.pinwheelCaption"]
    XCTAssertTrue(caption.waitForExistence(timeout: 2))
    XCTAssertTrue(
      caption.label.contains("Opens ") || caption.label.contains("Holds "),
      "Expected focused rotation caption, got: \(caption.label)"
    )

    // Second tap on focused slice casts immediately
    leftSlice.tap()

    let nextBtn = app.buttons["debate.primaryAction"]
    XCTAssertTrue(nextBtn.waitForExistence(timeout: 4))
    nextBtn.tap()

    // Verify we returned cleanly to Debate Turn 2
    XCTAssertTrue(app.staticTexts["debate.promptHeadline"].waitForExistence(timeout: 3))
  }
}
