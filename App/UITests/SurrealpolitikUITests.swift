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
    XCTAssertTrue(
      signInCancel.waitForExistence(timeout: 3),
      "Expected Sign In sheet when launching signed-out home stage"
    )
    signInCancel.tap()

    // 1. Home -> Party HQ via Party pill -> Retake Quiz -> verify all 5 ideologies including Conservative/Reactionary exist -> Back
    let partyPillBtn = app.buttons["home.partyBadge"]
    XCTAssertTrue(partyPillBtn.waitForExistence(timeout: 5))
    partyPillBtn.tap()

    let retakeQuizBtn = app.buttons["partyHQ.retakeQuizButton"]
    XCTAssertTrue(retakeQuizBtn.waitForExistence(timeout: 4))
    retakeQuizBtn.tap()

    let radicalChoice = app.buttons["quiz.choice.radical"]
    XCTAssertTrue(radicalChoice.waitForExistence(timeout: 4))
    let reactionaryChoice = app.buttons["quiz.choice.reactionary"]
    XCTAssertTrue(reactionaryChoice.exists)
    reactionaryChoice.tap()

    let quizBackBtn = app.buttons["quiz.backButton"]
    XCTAssertTrue(quizBackBtn.waitForExistence(timeout: 3))
    quizBackBtn.tap()

    // 2. Home screen -> Wardrobe Option A -> swap head, arms, audition Pass #1 hat + Revert, equip free hat & cycle pose -> Done
    let wardrobeBtn = app.buttons["home.wardrobeButton"]
    XCTAssertTrue(wardrobeBtn.waitForExistence(timeout: 4))
    wardrobeBtn.tap()

    let octopusBtn = app.buttons["customizer.head.octopus"]
    XCTAssertTrue(octopusBtn.waitForExistence(timeout: 3))
    octopusBtn.tap()

    selectWardrobeSlot(app, id: "arms", label: "Arms")

    let tentaclesBtn = app.buttons["customizer.arms.tentacles"]
    XCTAssertTrue(tentaclesBtn.waitForExistence(timeout: 3))
    tentaclesBtn.tap()

    selectWardrobeSlot(app, id: "hat", label: "Hat")

    let fezBtn = app.buttons["customizer.hat.gilded_fez"]
    XCTAssertTrue(fezBtn.waitForExistence(timeout: 3))
    fezBtn.tap()

    let revertBtn = app.buttons["customizer.revertPreviewButton"]
    XCTAssertTrue(revertBtn.waitForExistence(timeout: 3))
    revertBtn.tap()

    let topHatBtn = app.buttons["customizer.hat.top_hat"]
    XCTAssertTrue(topHatBtn.waitForExistence(timeout: 3))
    topHatBtn.tap()

    // Apply per-slot custom color + toggle inline Custom Ink Mixer
    let cobaltColorBtn = app.buttons["customizer.color.cobalt"]
    XCTAssertTrue(cobaltColorBtn.waitForExistence(timeout: 3))
    cobaltColorBtn.tap()

    let mixBtn = app.buttons["customizer.color.mixButton"]
    XCTAssertTrue(mixBtn.waitForExistence(timeout: 3))
    mixBtn.tap()
    let mixDoneBtn = app.buttons["customizer.mixer.doneButton"]
    XCTAssertTrue(mixDoneBtn.waitForExistence(timeout: 3))
    mixDoneBtn.tap()

    // Switch to Emotes tab, preview Season 1 Charleston dance, and revert
    let emotesTab = app.buttons["customizer.tab.emotes"]
    XCTAssertTrue(emotesTab.waitForExistence(timeout: 3))
    emotesTab.tap()
    let charlestonBtn = app.buttons["customizer.emote.dance.charleston"]
    XCTAssertTrue(charlestonBtn.waitForExistence(timeout: 3))
    charlestonBtn.tap()
    XCTAssertTrue(revertBtn.waitForExistence(timeout: 3))
    revertBtn.tap()

    let poseCycleBtn = app.buttons["customizer.poseCycleButton"]
    XCTAssertTrue(poseCycleBtn.waitForExistence(timeout: 3))
    poseCycleBtn.tap()

    app.buttons["customizer.doneButton"].tap()

    // 3. Open Practice Setup dialog -> Start Debate -> open & dismiss Topic Roadmap
    let practiceBtn = app.buttons["home.startDebateButton"]
    XCTAssertTrue(practiceBtn.waitForExistence(timeout: 3))
    practiceBtn.tap()
    let startPracticeBtn = app.buttons["practiceSetup.startButton"]
    XCTAssertTrue(startPracticeBtn.waitForExistence(timeout: 3))
    startPracticeBtn.tap()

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
    while !resultTitle.exists && turn < 19 {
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
      // Wait for Beat 1 (1.05s) + Beat 2 (2.8s-3.4s) auto-advance without racing self-dismissing buttons.
      XCTAssertTrue(
        waitForNextTurnOrResult(
          nextButton: nextBtn,
          result: resultTitle,
          pinwheelSlice: leftSlice,
          timeout: 8
        ),
        "Expected next turn or Match Result after turn \(turn)"
      )
      turn += 1
    }

    // 5. Verify Match Result screen and explicit Double Down 2x Rematch loop
    XCTAssertTrue(
      resultTitle.waitForExistence(timeout: 4), "Expected Match Result screen after full match")
    let rematchBtn = app.buttons["result.rematchButton"]
    XCTAssertTrue(
      rematchBtn.waitForExistence(timeout: 3),
      "Expected Double Down 2x rematch button on Practice Match Result"
    )
    rematchBtn.tap()
    XCTAssertTrue(app.staticTexts["debate.promptHeadline"].waitForExistence(timeout: 4))
    XCTAssertTrue(app.staticTexts["debate.seriesBadge"].waitForExistence(timeout: 3))

    #if DEBUG
      // 6. Deterministically verify Beat 1 REBUT skip exits frozen Beat 1 -> Beat 2 -> Turn 2
      let beat1App = launchApp(stage: "reveal-beat1")
      let skipBeatBtn = beat1App.buttons["debate.skipBeatButton"]
      XCTAssertTrue(
        skipBeatBtn.waitForExistence(timeout: 4),
        "Expected Beat 1 REBUT button on reveal-beat1 stage"
      )
      let turn2Slice = beat1App.buttons["pinwheel.slot.center"]
      XCTAssertFalse(
        turn2Slice.exists,
        "Pinwheel slice should stay hidden while frozen on Beat 1 reveal"
      )
      skipBeatBtn.tap()
      // `reveal-beat1` freezes Beat 1 with no opening timer, so reaching Turn 2's pinwheel
      // proves REBUT exited Beat 1 and entered Beat 2's 2.8s hands-free auto-advance cleanly,
      // without racing a self-dismissing `debate.primaryAction` button on loaded CI simulators.
      XCTAssertTrue(
        turn2Slice.waitForExistence(timeout: 8),
        "Expected Beat 1 REBUT tap to advance through Beat 2 into Turn 2 pinwheel"
      )
      XCTAssertFalse(skipBeatBtn.exists, "Beat 1 REBUT button should be gone on Turn 2")
    #endif
  }

  func testPlaytestAllStrategiesFullMatches() throws {
    let app = launchApp(stage: "home")
    let strategies = [
      (rawValue: "random", displayName: "Wildcard"),
      (rawValue: "optimal", displayName: "Balanced"),
      (rawValue: "strategist", displayName: "Strategist"),
    ]

    for strategy in strategies {
      let started = Date()
      let practiceBtn = app.buttons["home.startDebateButton"]
      XCTAssertTrue(practiceBtn.waitForExistence(timeout: 5))
      practiceBtn.tap()

      let item = app.buttons["home.strategy.\(strategy.rawValue)"]
      XCTAssertTrue(item.waitForExistence(timeout: 3), "No radio row for \(strategy.displayName)")
      item.tap()

      let startPractice = app.buttons["practiceSetup.startButton"]
      XCTAssertTrue(startPractice.waitForExistence(timeout: 3))
      startPractice.tap()
      let turns = playToResult(app)

      let outcome = app.staticTexts["result.outcomeTitle"]
      XCTAssertTrue(outcome.waitForExistence(timeout: 4), "No result vs \(strategy.displayName)")
      let summary = app.descendants(matching: .any).matching(identifier: "result.scoreSummary")
      XCTAssertTrue(summary.firstMatch.exists)
      let score = summary.allElementsBoundByIndex.map(\.label).filter { !$0.isEmpty }
        .joined(separator: " ")
      XCTAssertFalse(score.isEmpty, "Empty score summary vs \(strategy.displayName)")
      assertNoFallbacksOrErrors(app)

      let elapsed = Int(Date().timeIntervalSince(started).rounded())
      let report = XCTAttachment(
        string: "\(strategy.displayName): \(turns) turns, \(outcome.label), \(score), \(elapsed)s")
      report.name = "playtest-\(strategy.rawValue)"
      report.lifetime = .keepAlways
      add(report)

      app.buttons["result.homeButton"].tap()
    }
    XCTAssertTrue(app.buttons["home.startDebateButton"].waitForExistence(timeout: 5))
  }

  func testWardrobeAllFourSpeciesAccessoriesAndPoses() throws {
    let app = launchApp(stage: "home")
    let wardrobe = app.buttons["home.wardrobeButton"]
    XCTAssertTrue(wardrobe.waitForExistence(timeout: 5))
    wardrobe.tap()

    for (face, expectedHeadLabel) in [
      ("boar", "Boar / Bear"),
      ("human", "Human"),
      ("boar", "Boar / Bear"),
      ("equine", "Donkey / Horse"),
      ("vulture", "Vulture"),
      ("octopus", "Octopus"),
      ("elephant", "Elephant"),
    ] {
      tapSelecting(app.buttons["customizer.head.\(face)"])
      // Positive control: the live avatar names its head shortLabel, so the fallback query can see it.
      let avatar = app.descendants(matching: .any).matching(
        NSPredicate(format: "label BEGINSWITH %@", "\(expectedHeadLabel) candidate wearing"))
      XCTAssertTrue(avatar.firstMatch.waitForExistence(timeout: 4), "No live \(face) avatar")
      assertNoFallbacksOrErrors(app)
    }

    selectWardrobeSlot(app, id: "hat", label: "Hat")
    for hat in ["top_hat", "bowler", "homburg"] {
      tapSelecting(app.buttons["customizer.hat.\(hat)"])
      assertNoFallbacksOrErrors(app)
    }

    for color in ["vermilion", "cobalt", "original"] {
      tapSelecting(app.buttons["customizer.color.\(color)"])
    }

    // Cycle poses via top-bar pose pill
    let poseCycle = app.buttons["customizer.poseCycleButton"]
    XCTAssertTrue(poseCycle.waitForExistence(timeout: 3))
    for _ in 0..<4 {
      poseCycle.tap()
      assertNoFallbacksOrErrors(app)
    }

    // Stage tab: verify 5-slot modular Stage + UI Chrome + Pinwheel Finish + Full Set preset
    tapSelecting(app.buttons["customizer.tab.stage"])
    tapSelecting(app.buttons["customizer.stage.preset.midnight_grand_opera"])
    let revertBtn = app.buttons["customizer.revertPreviewButton"]
    XCTAssertTrue(revertBtn.waitForExistence(timeout: 3))
    revertBtn.tap()

    app.buttons["customizer.doneButton"].tap()
    XCTAssertTrue(app.buttons["home.startDebateButton"].waitForExistence(timeout: 4))
  }

  func testAlignmentQuizFullCompletionAndBack() throws {
    let app = launchApp(stage: "home-first-launch")
    let quiz = app.buttons["home.partyBadge"]
    XCTAssertTrue(quiz.waitForExistence(timeout: 5))
    quiz.tap()

    let prompt = app.staticTexts["quiz.prompt"]
    XCTAssertTrue(prompt.waitForExistence(timeout: 4))
    for ideology in ["radical", "liberal", "moderate", "conservative", "reactionary"] {
      XCTAssertTrue(app.buttons["quiz.choice.\(ideology)"].exists, "Missing \(ideology) choice")
    }

    let firstPrompt = prompt.label
    let next = app.buttons["quiz.nextButton"]
    XCTAssertFalse(next.isEnabled, "Next must wait for an answer")
    let firstChoice = tapVisibleQuizChoice(app)
    XCTAssertTrue(next.isEnabled)
    next.tap()
    XCTAssertTrue(waitForLabel(of: prompt, toDifferFrom: firstPrompt), "Q2 prompt did not change")

    app.buttons["quiz.backButton"].tap()
    XCTAssertTrue(waitForLabel(of: prompt, toContain: firstPrompt), "Q1 prompt did not return")
    XCTAssertTrue(next.isEnabled, "Prior answer was not restored")
    XCTAssertTrue(firstChoice.isSelected, "Prior choice is not marked selected")

    let revealTitle = app.staticTexts["quizResult.title"]
    let radicalChoice = app.buttons["quiz.choice.radical"]
    for question in 1...21 {
      let current = prompt.label
      if question > 1 || !next.isEnabled {
        if radicalChoice.isHittable {
          radicalChoice.tap()
        } else {
          tapVisibleQuizChoice(app)
        }
        if !next.isEnabled {
          tapVisibleQuizChoice(app)
        }
      }
      XCTAssertTrue(next.isEnabled, "Next stayed disabled on question \(question)")
      next.tap()
      if question == 21 {
        XCTAssertTrue(
          revealTitle.waitForExistence(timeout: 8),
          "21-question quiz did not transition to Party Reveal screen"
        )
      } else {
        XCTAssertTrue(
          waitForLabel(of: prompt, toDifferFrom: current, timeout: 6),
          "Quiz stuck on question \(question)")
      }
    }

    XCTAssertTrue(
      revealTitle.waitForExistence(timeout: 5),
      "21-question quiz did not transition to Party Reveal screen"
    )
    let confirmTicket = app.buttons["quizResult.confirmButton"]
    XCTAssertTrue(confirmTicket.waitForExistence(timeout: 3))
    confirmTicket.tap()

    XCTAssertTrue(
      app.buttons["home.playOnlineButton"].waitForExistence(timeout: 5),
      "Claim Ticket did not return to Home"
    )
    assertNoFallbacksOrErrors(app)
  }

  func testLeagueStagedTabsSmoke() throws {
    #if DEBUG
      let standings = ["league.standingsList", "league.seasonSummaryCard"]
      let hall = ["league.hallOfFameContent", "league.hallPodium", "league.hallClosingCard"]
      let reports = ["league.metaReportsContent", "league.matrixSection", "league.privacyGateCard"]

      let app = launchApp(stage: "league-standings")
      XCTAssertTrue(app.staticTexts["league.headerTitle"].waitForExistence(timeout: 5))
      assertAnyExists(app, standings)

      // This stage preloads Standings only. The other tabs ask the server, which launchApp
      // points at a closed port, so they show their Retry state.
      app.buttons["league.tab.hallOfFame"].tap()
      assertAnyExists(app, hall + ["league.hallRetryButton"])
      dismissNoticeIfShown(app)
      app.buttons["league.tab.reports"].tap()
      assertAnyExists(app, reports + ["league.reportsRetryButton"])
      dismissNoticeIfShown(app)
      app.buttons["league.tab.standings"].tap()
      assertAnyExists(app, standings)

      app.buttons["league.closeButton"].tap()
      XCTAssertTrue(app.buttons["home.playOnlineButton"].waitForExistence(timeout: 5))

      // Each tab's content, from its own preloaded stage.
      assertAnyExists(launchApp(stage: "league-hall"), hall)
      assertAnyExists(launchApp(stage: "league-matrix"), reports)
    #else
      throw XCTSkip("The league launch stages exist only in Debug builds")
    #endif
  }

  // MARK: - Helpers

  private func launchApp(stage: String) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = [
      "--surrealpolitik-seed", "1924", "--surrealpolitik-stage", stage,
      // Debug override: a closed loopback port, so no test reaches the live server.
      "--surrealpolitik-server-url", "http://127.0.0.1:9",
    ]
    app.launch()
    return app
  }

  /// The League's failure notice covers its tab bar, so close it before the next tab tap.
  private func dismissNoticeIfShown(_ app: XCUIApplication) {
    let dismiss = app.buttons["Dismiss notice"]
    guard dismiss.waitForExistence(timeout: 2) else { return }
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "league-notice"
    screenshot.lifetime = .keepAlways
    add(screenshot)
    dismiss.tap()
  }

  /// Plays the debate on screen until the result appears and returns the turns played.
  private func playToResult(_ app: XCUIApplication) -> Int {
    let slices = ["left", "center", "right"].map { app.buttons["pinwheel.slot.\($0)"] }
    let reveal = app.buttons["debate.primaryAction"]
    let result = app.staticTexts["result.outcomeTitle"]

    var turn = 0
    while !result.exists && turn < 19 {
      let slice = slices[turn % slices.count]
      XCTAssertTrue(slice.waitForExistence(timeout: 4), "Missing pinwheel slice on turn \(turn)")
      slice.tap()
      // The app ignores a cast within 250ms of focusing a slice.
      Thread.sleep(forTimeInterval: 0.3)
      slice.tap()
      // Wait for Beat 1 (1.05s) + Beat 2 (2.8s-3.4s) auto-advance without racing self-dismissing buttons.
      XCTAssertTrue(
        waitForNextTurnOrResult(
          nextButton: reveal,
          result: result,
          pinwheelSlice: slices[0],
          timeout: 8
        ),
        "Expected next turn or Match Result after turn \(turn)"
      )
      turn += 1
    }
    return turn
  }

  /// Waits for Beat 1 + Beat 2 reveal choreography to auto-advance into either the next turn's
  /// pinwheel or the Match Result screen, falling back to tapping `nextButton` only if assistive
  /// navigation paused auto-advance. Avoids TOCTOU races against self-dismissing reveal timers.
  private func waitForNextTurnOrResult(
    nextButton: XCUIElement,
    result: XCUIElement,
    pinwheelSlice: XCUIElement,
    timeout: TimeInterval
  ) -> Bool {
    let start = Date()
    let deadline = start.addingTimeInterval(timeout)
    let tapFallbackAt = start.addingTimeInterval(min(5.5, timeout * 0.7))
    var sawTransition = false
    var tappedFallback = false

    while Date() < deadline {
      if result.exists {
        return true
      }
      let sliceVisible = pinwheelSlice.exists
      if !sliceVisible || nextButton.exists {
        sawTransition = true
      }
      if sawTransition && sliceVisible {
        return true
      }
      if !tappedFallback && Date() >= tapFallbackAt && nextButton.exists && nextButton.isHittable {
        tappedFallback = true
        nextButton.tap()
      }
      if !sawTransition && Date().timeIntervalSince(start) >= 1.5 && sliceVisible {
        // Reveal may have completed before the first poll on a heavily loaded CI runner.
        return true
      }
      Thread.sleep(forTimeInterval: 0.15)
    }
    return result.exists || pinwheelSlice.exists
  }

  func testPartyHQBossSpeechBubbleAndNavigation() throws {
    let app = launchApp(stage: "party-hq")
    XCTAssertTrue(app.staticTexts["partyHQ.title"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["partyHQ.bossName"].waitForExistence(timeout: 3))
    XCTAssertTrue(app.staticTexts["partyHQ.chronicleHeadline"].waitForExistence(timeout: 3))
    assertNoFallbacksOrErrors(app)

    // Tap Boss speech bubble to cycle satirical quips & live Rive reaction
    let bubble = app.buttons["partyHQ.bossSpeechBubble"]
    XCTAssertTrue(bubble.waitForExistence(timeout: 3))
    let firstLabel = bubble.label
    bubble.tap()
    XCTAssertTrue(
      waitForLabel(of: bubble, toDifferFrom: firstLabel),
      "Boss quip did not cycle on tap"
    )

    // Verify bottom 2-control action row: Retake Quiz -> Back -> Home -> Party HQ -> Election Race
    let retakeBtn = app.buttons["partyHQ.retakeQuizButton"]
    XCTAssertTrue(retakeBtn.exists)
    retakeBtn.tap()
    XCTAssertTrue(app.buttons["quiz.backButton"].waitForExistence(timeout: 4))
    app.buttons["quiz.backButton"].tap()

    // Re-enter Party HQ via Home Party Pill (now that quiz is completed), verify Election Race
    // prompts sign-in when signed out, dismiss back to Party HQ, and return Home cleanly.
    let partyPill = app.buttons["home.partyBadge"]
    XCTAssertTrue(partyPill.waitForExistence(timeout: 4))
    partyPill.tap()
    XCTAssertTrue(app.staticTexts["partyHQ.title"].waitForExistence(timeout: 4))
    app.buttons["partyHQ.electionRaceButton"].tap()
    let signInCancel = app.buttons["signin.cancelButton"]
    XCTAssertTrue(signInCancel.waitForExistence(timeout: 4))
    signInCancel.tap()
    XCTAssertTrue(app.buttons["partyHQ.backButton"].waitForExistence(timeout: 4))
    app.buttons["partyHQ.backButton"].tap()
    XCTAssertTrue(app.buttons["home.playOnlineButton"].waitForExistence(timeout: 4))
  }

  private func tapSelecting(_ button: XCUIElement) {
    XCTAssertTrue(button.waitForExistence(timeout: 3), "Missing \(button)")
    button.tap()
    XCTAssertTrue(button.isSelected, "Not selected after tap: \(button)")
  }

  /// Selects a Wardrobe Candidate slot via the iPad direct tab when present, or the compact
  /// Gazette stepper (`customizer.slotNext` beside `customizer.slotPicker`) so 13-slot grouped
  /// menus never flake on iOS Simulator menu scrolling.
  private func selectWardrobeSlot(_ app: XCUIApplication, id: String, label: String) {
    let direct = app.buttons["customizer.slot.\(id)"]
    if direct.exists && direct.isHittable {
      direct.tap()
      return
    }
    let picker = app.buttons["customizer.slotPicker"]
    XCTAssertTrue(picker.waitForExistence(timeout: 3), "Missing customizer.slotPicker")
    let nextButton = app.buttons["customizer.slotNext"]
    XCTAssertTrue(nextButton.waitForExistence(timeout: 3), "Missing customizer.slotNext")
    let targetGrid = app.descendants(matching: .any)["customizer.itemGrid.\(id)"]
    for _ in 0..<14 {
      if targetGrid.exists {
        return
      }
      nextButton.tap()
    }
    XCTAssertTrue(
      targetGrid.waitForExistence(timeout: 2), "Could not step to slot \(label) (\(id))")
  }

  @discardableResult
  private func tapVisibleQuizChoice(_ app: XCUIApplication) -> XCUIElement {
    let choices = ["radical", "liberal", "moderate", "conservative", "reactionary"].map {
      app.buttons["quiz.choice.\($0)"]
    }
    XCTAssertTrue(choices[0].waitForExistence(timeout: 4))
    guard let choice = choices.first(where: \.isHittable) else {
      XCTFail("No visible quiz choice")
      return choices[0]
    }
    choice.tap()
    return choice
  }

  private func waitForLabel(of element: XCUIElement, toContain text: String) -> Bool {
    wait(for: element, matching: NSPredicate(format: "label CONTAINS %@", text))
  }

  private func waitForLabel(
    of element: XCUIElement, toDifferFrom text: String, timeout: TimeInterval = 4
  ) -> Bool {
    wait(
      for: element,
      matching: NSPredicate(format: "exists == true AND label != %@", text),
      timeout: timeout
    )
  }

  private func wait(
    for element: XCUIElement, matching predicate: NSPredicate, timeout: TimeInterval = 4
  ) -> Bool {
    let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
    return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
  }

  private func assertAnyExists(
    _ app: XCUIApplication, _ identifiers: [String], file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let match = app.descendants(matching: .any).matching(
      NSPredicate(format: "identifier IN %@", identifiers))
    XCTAssertTrue(
      match.firstMatch.waitForExistence(timeout: 5), "None of \(identifiers) exist", file: file,
      line: line)
  }

  /// `AvatarView` hides its fallback badge text from accessibility, so also check its label.
  private func assertNoFallbacksOrErrors(
    _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertFalse(app.staticTexts["STATIC PORTRAIT"].exists, file: file, line: line)
    XCTAssertFalse(app.staticTexts["UNKNOWN PART"].exists, file: file, line: line)
    let fallbacks = app.descendants(matching: .any).matching(
      NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "fallback for", "unknown part"))
    XCTAssertFalse(fallbacks.firstMatch.exists, "Avatar fallback shown", file: file, line: line)
    XCTAssertFalse(app.otherElements["surreal.errorBanner"].exists, file: file, line: line)
    XCTAssertFalse(app.staticTexts["surreal.errorBanner"].exists, file: file, line: line)
  }
}
