import Foundation
import GameCore
import SwiftUI
import Testing
import UIKit

@testable import GameUI

@MainActor
@Suite("Stage 3D Track 3 UI — Broadsheet Chrome, Blind 21Q Quiz, Party Reveal & v5 Pinwheel")
struct Track3DUIAndBroadsheetTests {
  @Test(
    "Blind quiz has 21 questions across 7 categories with non-cyclic shuffled choices and transitions to quizResult"
  )
  func blindQuizAndPartyRevealFlow() throws {
    let store = InMemoryCandidateProfileStore()
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: store,
      soundPlayer: SilentSoundPlayer()
    )

    model.openAlignmentQuiz()
    #expect(model.screen == .quiz)
    #expect(model.quizQuestions.count == 21)
    #expect(Set(model.quizQuestions.map(\.category)) == Set(TopicCategory.allCases))

    // Verify shuffledChoices never produces a cyclic ascending or descending order
    for question in model.quizQuestions {
      let shuffled = AlignmentQuiz.shuffledChoices(for: question)
      #expect(shuffled.count == 5)
      let rawOrder = shuffled.map(\.ideology.rawValue)
      let step = (rawOrder[1] - rawOrder[0] + 5) % 5
      let isCyclic =
        (step == 1 || step == 4)
        && (1..<5).allSatisfy { (rawOrder[($0 + 1) % 5] - rawOrder[$0] + 5) % 5 == step }
      #expect(!isCyclic)
    }

    // Complete all 21 questions with a split-left profile qualifying for Civic Lantern League + Wildcard + Maverick
    let targets: [TopicCategory: Ideology] = [
      .monetarySurrealism: .conservative,
      .impossibleTransit: .conservative,
      .publicSpectacle: .radical,
      .parlorBureaucracy: .radical,
      .celestialCustoms: .liberal,
      .landAndIndustry: .liberal,
      .healthAndWelfare: .liberal,
    ]
    for question in model.quizQuestions {
      model.selectQuizAnswer(targets[question.category] ?? .moderate)
      model.advanceQuiz()
    }

    #expect(model.screen == .quizResult)
    let eval = try #require(model.latestQuizEvaluation)
    #expect(eval.compassTotal == 9)
    #expect(eval.qualifiedParties.contains { $0.id == PoliticalPartyCatalog.civicLanternLeagueID })
    #expect(
      eval.qualifiedParties.contains { $0.id == PoliticalPartyCatalog.wildcardLibertineFrontID }
    )
    #expect(
      eval.qualifiedParties.contains { $0.id == PoliticalPartyCatalog.grandMaverickCoalitionID }
    )

    // Unqualified party selection is ignored
    let beforeSelect = model.selectedPartyIdInReveal
    model.selectPartyInReveal(PoliticalPartyCatalog.ironMonocleOrderID)
    #expect(model.selectedPartyIdInReveal == beforeSelect)

    // Qualified party selection updates reveal selection and persists on confirm
    model.selectPartyInReveal(PoliticalPartyCatalog.wildcardLibertineFrontID)
    #expect(model.selectedPartyIdInReveal == PoliticalPartyCatalog.wildcardLibertineFrontID)

    model.confirmPartySelectionAndFinishQuiz()
    #expect(model.screen == .home)
    #expect(model.activeParty.id == PoliticalPartyCatalog.wildcardLibertineFrontID)
    #expect(
      store.loadPartyId(accountKey: ProfileAccountKey.guest)
        == PoliticalPartyCatalog.wildcardLibertineFrontID
    )
  }

  @Test(
    "Party ID persists per accountKey and clears cleanly in both UserDefaults and InMemory stores")
  func partyIdPersistenceAndClear() throws {
    let suiteName = "surrealpolitik.test.party.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let udStore = UserDefaultsCandidateProfileStore(defaults: defaults)
    udStore.savePartyId(PoliticalPartyCatalog.civicLanternLeagueID, accountKey: "acct-a")
    udStore.savePartyId(PoliticalPartyCatalog.brassLedgerUnionID, accountKey: "acct-b")
    #expect(udStore.loadPartyId(accountKey: "acct-a") == PoliticalPartyCatalog.civicLanternLeagueID)
    #expect(udStore.loadPartyId(accountKey: "acct-b") == PoliticalPartyCatalog.brassLedgerUnionID)

    udStore.clear(accountKey: "acct-a")
    #expect(udStore.loadPartyId(accountKey: "acct-a") == nil)
    #expect(udStore.loadPartyId(accountKey: "acct-b") == PoliticalPartyCatalog.brassLedgerUnionID)

    let memStore = InMemoryCandidateProfileStore()
    memStore.savePartyId(PoliticalPartyCatalog.velvetTechnocratCaucusID, accountKey: "guest")
    #expect(
      memStore.loadPartyId(accountKey: "guest") == PoliticalPartyCatalog.velvetTechnocratCaucusID)
    memStore.clear(accountKey: "guest")
    #expect(memStore.loadPartyId(accountKey: "guest") == nil)
  }

  @Test(
    "LocalMatchDriver plays v5 dual scoring and rotates sitting-out categories across Double Down")
  func localDriverV5DualScoringAndCategoryRotation() throws {
    let model = MatchFlowModel(
      seed: 2026,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    model.startMatch(playSound: false)

    let state1 = try #require(model.visibleState)
    #expect(model.rules == .v5Offline)
    #expect(state1.myPartyId != nil)
    #expect(state1.opponentPartyId != nil)
    #expect(state1.myPartyBase != nil)
    #expect(state1.opponentPartyBase != nil)

    let game1Categories = Set(state1.schedule.blocks.map(\.category))
    let sittingOut1 = Set(TopicCategory.allCases).subtracting(game1Categories)
    #expect(game1Categories.count == 5)
    #expect(sittingOut1.count == 2)
    let game1Prompts = Set(state1.schedule.allStandardPrompts.map(\.id))

    var steps = 0
    while model.screen != .result && steps < 25 {
      if let pick = model.availableOptions.first {
        model.castBallot(pick)
        model.advanceAfterReveal()
      }
      steps += 1
    }
    #expect(model.screen == .result)
    #expect(model.canOfferRematch)

    model.requestRematch()
    #expect(model.screen == .debate)
    let state2 = try #require(model.visibleState)
    let game2Categories = Set(state2.schedule.blocks.map(\.category))
    let game2Prompts = Set(state2.schedule.allStandardPrompts.map(\.id))

    // Both categories that sat out Game 1 MUST appear in Game 2, and 0 prompts repeat
    #expect(sittingOut1.isSubset(of: game2Categories))
    #expect(game1Prompts.isDisjoint(with: game2Prompts))
  }

  @Test("HalfPointFormatter formats v5 whole points cleanly while preserving v4 half-points")
  func halfPointFormatterV5VsV4() {
    #expect(HalfPointFormatter.formatScore(30, rules: .v5Offline) == "15")
    #expect(HalfPointFormatter.formatScore(6, rules: .v5Offline) == "3")
    #expect(HalfPointFormatter.formatDelta(6, rules: .v5Offline) == "+3")
    #expect(HalfPointFormatter.formatDelta(4, rules: .v5Offline) == "+2")
    #expect(HalfPointFormatter.formatDelta(2, rules: .v5Offline) == "+1")
    #expect(HalfPointFormatter.formatDelta(0, rules: .v5Offline) == "0")

    #expect(HalfPointFormatter.formatScore(24, rules: .v4Offline) == "12.0")
    #expect(HalfPointFormatter.formatDelta(1, rules: .v4Offline) == "+0.5")
    #expect(HalfPointFormatter.formatDelta(4, rules: .v4Offline) == "+2.0")
    #expect(HalfPointFormatter.formatDelta(0, rules: .v4Offline) == "0.0")
  }

  @Test(
    "BroadsheetFormStyle and RivalWheelStyle honor WCAG AAA (>= 7.0:1) contrast across all 3 chromes"
  )
  func broadsheetAndWheelTokensMeetWCAGAAA() {
    let chromes: [StageLook] = [
      StageLook(chromeId: StageCatalog.fineCottonChromeId),
      StageLook(chromeId: StageCatalog.parchmentGildedChromeId),
      StageLook(chromeId: StageCatalog.velvetPlaybillChromeId),
    ]

    for stageLook in chromes {
      let theme = SurrealpolitikTheme.resolve(for: stageLook)
      let p = theme.palette

      // Primary ticket button: inkOnDark on hudEspresso
      #expect(contrastRatio(p.inkOnDark, p.hudEspresso) >= 7.0)
      // Destructive ticket button: inkOnDark on loseCrimson
      #expect(contrastRatio(p.inkOnDark, p.loseCrimson) >= 7.0)
      // Secondary ticket button: inkPrimary on vellumSheet
      #expect(contrastRatio(p.inkPrimary, p.vellumSheet) >= 7.0)
      // Card body: inkPrimary & inkSecondary on vellumElevated and vellumSheet
      #expect(contrastRatio(p.inkPrimary, p.vellumElevated) >= 7.0)
      #expect(contrastRatio(p.inkSecondary, p.vellumElevated) >= 7.0)
      #expect(contrastRatio(p.inkSecondary, p.vellumSheet) >= 7.0)
      // Ballot rows: inkPrimary & unselected radio/checkbox icon (inkSecondary) on vellumElevated
      #expect(contrastRatio(p.inkPrimary, p.controlSelectedFill) >= 7.0)
      #expect(contrastRatio(p.inkPrimary, p.controlInactiveFill) >= 7.0)
      #expect(contrastRatio(p.inkSecondary, p.controlSelectedFill) >= 7.0)
      // Kicker eyebrow: youGoldDeep on vellumElevated
      #expect(contrastRatio(p.youGoldDeep, p.vellumElevated) >= 7.0)
    }

    #expect(BroadsheetFormStyle.allCases.count == 3)
    #expect(RivalWheelStyle.allCases.count == 2)
  }

  @Test("Dynamic RuleSet v5 bonus values drive reveal subtitle and compact win formatting")
  func dynamicRuleSetBonusFormatting() throws {
    let customRules = RuleSet(
      version: 5,
      categoriesPerMatch: 5,
      questionsPerCategory: 3,
      standardTurns: 15,
      maxSuddenDeathTurns: 3,
      targetHalfPoints: 40,
      useDualPartyScoring: true,
      unalignedWinHalfPoints: 2,
      personalMatchBonusHalfPoints: 4,
      partyMatchBonusHalfPoints: 6
    )

    let unalignedText = HalfPointFormatter.formatCompactWin(customRules.unalignedWinHalfPoints)
    let personalText = HalfPointFormatter.formatCompactWin(
      customRules.unalignedWinHalfPoints + customRules.personalMatchBonusHalfPoints
    )
    let partyText = HalfPointFormatter.formatCompactWin(
      customRules.unalignedWinHalfPoints + customRules.partyMatchBonusHalfPoints
    )
    let stackedText = HalfPointFormatter.formatCompactWin(
      customRules.unalignedWinHalfPoints + customRules.personalMatchBonusHalfPoints
        + customRules.partyMatchBonusHalfPoints
    )

    #expect(unalignedText == "+1")
    #expect(personalText == "+3")
    #expect(partyText == "+4")
    #expect(stackedText == "+6")

    let winStacked = Scoring.halfPointsForWin(
      pick: .radical,
      base: .radical,
      partyBase: .radical,
      rules: customRules
    )
    #expect(HalfPointFormatter.formatCompactWin(winStacked) == "+6")
  }

  @Test("Zero em dashes in player-facing Swift source lines across all GameUI/Sources files")
  func zeroEmDashesInPlayerFacingFiles() throws {
    let thisFile = URL(fileURLWithPath: #filePath)
    let packageRoot =
      thisFile
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    let sourcesRoot = packageRoot.appendingPathComponent("Sources/GameUI")

    let enumerator = try #require(
      FileManager.default.enumerator(
        at: sourcesRoot,
        includingPropertiesForKeys: [.isRegularFileKey],
        options: [.skipsHiddenFiles]
      )
    )

    var scannedFileCount = 0
    for case let fileURL as URL in enumerator where fileURL.pathExtension == "swift" {
      scannedFileCount += 1
      let content = try String(contentsOf: fileURL, encoding: .utf8)
      let relPath = fileURL.path.replacingOccurrences(of: sourcesRoot.path + "/", with: "")
      for (lineIndex, rawLine) in content.components(separatedBy: .newlines).enumerated() {
        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("//") || trimmed.hasPrefix("*") || trimmed.hasPrefix("/*") {
          continue
        }
        #expect(
          !rawLine.contains("\u{2014}"),
          "Found forbidden em dash (—) in \(relPath):\(lineIndex + 1)"
        )
      }
    }
    #expect(scannedFileCount > 20)
  }

  // MARK: - Contrast Helper

  private func contrastRatio(_ fg: Color, _ bg: Color) -> Double {
    let l1 = relativeLuminance(of: fg)
    let l2 = relativeLuminance(of: bg)
    return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
  }

  private func relativeLuminance(of color: Color) -> Double {
    var r: CGFloat = 0
    var g: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 0
    UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
    return DebateCurtainPalette.relativeLuminance(
      red: Double(r),
      green: Double(g),
      blue: Double(b)
    )
  }
}
