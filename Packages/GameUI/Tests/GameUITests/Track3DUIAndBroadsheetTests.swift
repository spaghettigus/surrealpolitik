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

    // Complete all 21 questions with a split-ticket profile qualifying for Taurine Thicknecks, Crypto Keepers, and Horned Up
    let targets: [TopicCategory: Ideology] = [
      .monetarySurrealism: .conservative,
      .impossibleTransit: .conservative,
      .publicSpectacle: .liberal,
      .parlorBureaucracy: .radical,
      .celestialCustoms: .liberal,
      .landAndIndustry: .liberal,
      .healthAndWelfare: .moderate,
    ]
    for question in model.quizQuestions {
      model.selectQuizAnswer(targets[question.category] ?? .moderate)
      model.advanceQuiz()
    }

    #expect(model.screen == .quizResult)
    let eval = try #require(model.latestQuizEvaluation)
    #expect(eval.compassTotal == 11)
    #expect(eval.qualifiedParties.contains { $0.id == PoliticalPartyCatalog.taurineThicknecksID })
    #expect(eval.qualifiedParties.contains { $0.id == PoliticalPartyCatalog.cryptoKeepersID })
    #expect(eval.qualifiedParties.contains { $0.id == PoliticalPartyCatalog.hornedUpID })

    // Unqualified party selection is ignored
    let beforeSelect = model.selectedPartyIdInReveal
    model.selectPartyInReveal(PoliticalPartyCatalog.eyesWideShutID)
    #expect(model.selectedPartyIdInReveal == beforeSelect)

    // Qualified party selection updates reveal selection and persists on confirm
    model.selectPartyInReveal(PoliticalPartyCatalog.cryptoKeepersID)
    #expect(model.selectedPartyIdInReveal == PoliticalPartyCatalog.cryptoKeepersID)

    model.confirmPartySelectionAndFinishQuiz()
    #expect(model.screen == .home)
    #expect(model.activeParty.id == PoliticalPartyCatalog.cryptoKeepersID)
    #expect(
      store.loadPartyId(accountKey: ProfileAccountKey.guest)
        == PoliticalPartyCatalog.cryptoKeepersID
    )
  }

  @Test(
    "Party ID persists per accountKey and clears cleanly in both UserDefaults and InMemory stores")
  func partyIdPersistenceAndClear() throws {
    let suiteName = "surrealpolitik.test.party.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let udStore = UserDefaultsCandidateProfileStore(defaults: defaults)
    udStore.savePartyId(PoliticalPartyCatalog.taurineThicknecksID, accountKey: "acct-a")
    udStore.savePartyId(PoliticalPartyCatalog.bleachedBrassID, accountKey: "acct-b")
    #expect(udStore.loadPartyId(accountKey: "acct-a") == PoliticalPartyCatalog.taurineThicknecksID)
    #expect(udStore.loadPartyId(accountKey: "acct-b") == PoliticalPartyCatalog.bleachedBrassID)

    udStore.clear(accountKey: "acct-a")
    #expect(udStore.loadPartyId(accountKey: "acct-a") == nil)
    #expect(udStore.loadPartyId(accountKey: "acct-b") == PoliticalPartyCatalog.bleachedBrassID)

    let memStore = InMemoryCandidateProfileStore()
    memStore.savePartyId(PoliticalPartyCatalog.honestHairplugsID, accountKey: "guest")
    #expect(
      memStore.loadPartyId(accountKey: "guest") == PoliticalPartyCatalog.honestHairplugsID)
    memStore.clear(accountKey: "guest")
    #expect(memStore.loadPartyId(accountKey: "guest") == nil)
  }

  @Test(
    "LocalMatchDriver plays v6 Horseshoe Poll scoring and rotates sitting-out categories across Double Down"
  )
  func localDriverV6ScoringAndCategoryRotation() throws {
    let localDriver = LocalMatchDriver(seed: 2026)
    let model = MatchFlowModel(
      seed: 2026,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      driver: localDriver
    )
    model.startMatch(playSound: false)

    let state1 = try #require(model.visibleState)
    #expect(model.rules == .v6Offline)
    #expect(state1.myHalfPoints == 100)
    #expect(state1.opponentHalfPoints == 100)
    #expect(state1.myPartyId != nil)
    #expect(state1.opponentPartyId != nil)
    #expect(state1.myPartyBase != nil)
    #expect(state1.opponentPartyBase != nil)

    let game1Categories = Set(state1.schedule.blocks.map(\.category))
    let sittingOut1 = Set(TopicCategory.allCases).subtracting(game1Categories)
    #expect(game1Categories.count == 5)
    #expect(sittingOut1.count == 2)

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
    let game1PlayedPrompts = Set((model.visibleState?.history ?? []).compactMap { $0.prompt?.id })
    #expect(!game1PlayedPrompts.isEmpty)

    // Verify LocalMatchDriver directly records every played Game 1 prompt in usedPromptIds
    // (mutation-proof even as the total prompt pool grows).
    let nextSeries = try #require(localDriver.nextPracticeSeriesState())
    #expect(
      game1PlayedPrompts.isSubset(of: Set(nextSeries.usedPromptIds)),
      "Rematch series must carry forward every played Game 1 prompt ID in usedPromptIds"
    )

    model.requestRematch()
    #expect(model.screen == .debate)
    let state2 = try #require(model.visibleState)
    let game2Categories = Set(state2.schedule.blocks.map(\.category))
    let game2Prompts = Set(state2.schedule.allStandardPrompts.map(\.id))

    // Both categories that sat out Game 1 MUST appear in Game 2, and 0 played prompts repeat
    #expect(sittingOut1.isSubset(of: game2Categories))
    #expect(game1PlayedPrompts.isDisjoint(with: game2Prompts))
  }

  @Test("HalfPointFormatter formats v6 Poll percentages cleanly while preserving v5 and v4 formats")
  func halfPointFormatterV6V5V4() {
    // RuleSet v6 Poll percentages (0..200 half-points -> 0%..100%)
    #expect(HalfPointFormatter.formatScore(100, rules: .v6Offline) == "50%")
    #expect(HalfPointFormatter.formatScore(200, rules: .v6Offline) == "100%")
    #expect(HalfPointFormatter.formatScore(0, rules: .v6Offline) == "0%")
    #expect(HalfPointFormatter.formatDelta(14, rules: .v6Offline) == "+7%")
    #expect(HalfPointFormatter.formatDelta(-12, rules: .v6Offline) == "-6%")
    #expect(HalfPointFormatter.formatDelta(0, rules: .v6Offline) == "0%")
    #expect(HalfPointFormatter.formatSignedModifier(2) == "+1")
    #expect(HalfPointFormatter.formatSignedModifier(-2) == "-1")
    #expect(HalfPointFormatter.formatSignedModifier(0) == "0")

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

  @Test("Fixed 5-slice compass dial pins exact angles with 72-degree neighbor spacing")
  func fixedCompassAnglesAreExact() {
    #expect(BrassPinwheelView.fixedCompassDegrees(for: .moderate) == 90.0)
    #expect(BrassPinwheelView.fixedCompassDegrees(for: .liberal) == 162.0)
    #expect(BrassPinwheelView.fixedCompassDegrees(for: .radical) == 234.0)
    #expect(BrassPinwheelView.fixedCompassDegrees(for: .reactionary) == 306.0)
    #expect(BrassPinwheelView.fixedCompassDegrees(for: .conservative) == 18.0)

    for ideology in Ideology.allCases {
      let a = BrassPinwheelView.fixedCompassDegrees(for: ideology)
      let next = BrassPinwheelView.fixedCompassDegrees(for: ideology.shifted(by: 1))
      let prev = BrassPinwheelView.fixedCompassDegrees(for: ideology.shifted(by: -1))
      #expect(abs(BrassPinwheelView.shortestAngularDistance(from: a, to: next) - 72.0) < 0.001)
      #expect(abs(BrassPinwheelView.shortestAngularDistance(from: a, to: prev) - 72.0) < 0.001)
    }
  }

  @Test(
    "Front-Page Gazette palette & 4-role 1920s print dial tokens honor WCAG AAA (>= 7.0:1) across all 3 chromes"
  )
  func broadsheetAndWheelTokensMeetWCAGAAA() {
    let stageLooks: [StageLook] = [
      StageLook(
        chromeId: StageCatalog.fineCottonChromeId,
        pinwheelId: StageCatalog.classicVellumPinwheelId
      ),
      StageLook(
        chromeId: StageCatalog.parchmentGildedChromeId,
        pinwheelId: StageCatalog.brassFiligreePinwheelId
      ),
      StageLook(
        chromeId: StageCatalog.velvetPlaybillChromeId,
        pinwheelId: StageCatalog.gildedOperaPinwheelId
      ),
    ]

    for stageLook in stageLooks {
      let theme = SurrealpolitikTheme.resolve(for: stageLook)
      let p = theme.palette
      let w = theme.pinwheel

      // Primary / destructive / secondary ticket buttons
      #expect(contrastRatio(p.inkOnDark, p.hudEspresso) >= 7.0)
      #expect(contrastRatio(p.inkOnDark, p.loseCrimson) >= 7.0)
      #expect(contrastRatio(p.inkPrimary, p.vellumSheet) >= 7.0)
      // Card body & ballot rows
      #expect(contrastRatio(p.inkPrimary, p.vellumElevated) >= 7.0)
      #expect(contrastRatio(p.inkSecondary, p.vellumElevated) >= 7.0)
      #expect(contrastRatio(p.inkSecondary, p.vellumSheet) >= 7.0)
      #expect(contrastRatio(p.inkPrimary, p.controlSelectedFill) >= 7.0)
      #expect(contrastRatio(p.inkPrimary, p.controlInactiveFill) >= 7.0)
      #expect(contrastRatio(p.inkSecondary, p.controlSelectedFill) >= 7.0)
      // 4-role Palette tokens (Oxblood, Party Brass, Prussian Indigo) on vellumElevated & inkOnDark
      #expect(contrastRatio(p.youOxblood, p.vellumElevated) >= 7.0)
      #expect(contrastRatio(p.partyBrass, p.vellumElevated) >= 7.0)
      #expect(contrastRatio(p.oppCobalt, p.vellumElevated) >= 7.0)
      #expect(contrastRatio(p.inkOnDark, p.youOxblood) >= 7.0)
      #expect(contrastRatio(p.inkOnDark, p.partyBrass) >= 7.0)
      #expect(contrastRatio(p.inkOnDark, p.oppCobalt) >= 7.0)
      // Pinwheel 4-role tokens across open wedges, shuttered wedges, focused wedge, and outer seals
      #expect(contrastRatio(w.activeTitleInk, w.activeWedgeFill) >= 7.0)
      #expect(contrastRatio(w.activeTitleInk, w.focusedWedgeFill) >= 7.0)
      #expect(contrastRatio(w.lockedTitleInk, w.shutterFill) >= 7.0)
      #expect(contrastRatio(w.baseMetaInk, w.activeWedgeFill) >= 7.0)
      #expect(contrastRatio(w.partyMetaInk, w.activeWedgeFill) >= 7.0)
      #expect(contrastRatio(w.winInk, w.activeWedgeFill) >= 7.0)
      #expect(contrastRatio(w.loseInk, w.activeWedgeFill) >= 7.0)
      #expect(contrastRatio(w.jewelInk, w.jewelYouFill) >= 7.0)
      #expect(contrastRatio(w.jewelInk, w.jewelPartyFill) >= 7.0)
      #expect(contrastRatio(w.jewelInk, w.jewelOppFill) >= 7.0)
    }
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

  @Test("Zero em dashes and zero retired party IDs across all GameUI/Sources files")
  func zeroEmDashesAndRetiredPartiesInPlayerFacingFiles() throws {
    let thisFile = URL(fileURLWithPath: #filePath)
    let packageRoot =
      thisFile
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    let sourcesRoot = packageRoot.appendingPathComponent("Sources/GameUI")

    let retiredPartyTokens = [
      "bread_and_barricades",
      "civic_lantern_league",
      "velvet_technocrat_caucus",
      "brass_ledger_union",
      "iron_monocle_order",
      "wildcard_libertine_front",
      "fortress_guild_populists",
      "grand_maverick_coalition",
      "breadAndBarricades",
      "civicLanternLeague",
      "velvetTechnocratCaucus",
      "brassLedgerUnion",
      "ironMonocleOrder",
      "wildcardLibertineFront",
      "fortressGuildPopulists",
      "grandMaverickCoalition",
    ]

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
      for retired in retiredPartyTokens {
        #expect(
          !content.contains(retired),
          "Found retired party token '\(retired)' in \(relPath)"
        )
      }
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

  @Test("Mixed chrome and wheel looks keep WCAG AAA across all 9 combinations")
  func mixedChromeAndWheelLooksMeetWCAGAAA() {
    let chromes = [
      StageCatalog.fineCottonChromeId,
      StageCatalog.parchmentGildedChromeId,
      StageCatalog.velvetPlaybillChromeId,
    ]
    let wheels = [
      StageCatalog.classicVellumPinwheelId,
      StageCatalog.brassFiligreePinwheelId,
      StageCatalog.gildedOperaPinwheelId,
    ]

    for chrome in chromes {
      for wheel in wheels {
        let theme = SurrealpolitikTheme.resolve(
          for: StageLook(chromeId: chrome, pinwheelId: wheel))
        let p = theme.palette
        let w = theme.pinwheel
        let look: Comment = "\(chrome) + \(wheel)"

        // Rival anchor chip & non-partisan seat badges
        #expect(contrastRatio(w.jewelInk, w.jewelOppFill) >= 7.0, look)
        #expect(contrastRatio(w.jewelInk, w.jewelYouFill) >= 7.0, look)
        #expect(contrastRatio(w.jewelInk, w.jewelPartyFill) >= 7.0, look)

        // All 5 lit & selected Horseshoe ideology wedge washes across every active ink (including inline Rival score ink)
        for ideology in Ideology.allCases {
          for isSelected in [false, true] {
            let fill = w.wedgeFill(for: ideology, isSelected: isSelected)
            for ink in [
              w.activeTitleInk, w.metaInk, w.baseMetaInk, w.partyMetaInk, w.winInk, w.loseInk,
              w.jewelOppFill,
            ] {
              #expect(contrastRatio(ink, fill) >= 7.0, look)
            }
          }
        }

        // Shuttered wedges, on the plain hood and where both hatch strokes cross (including Flip-Flop inline Rival ink)
        let opacity = BrassPinwheelView.shutterHatchOpacities(isDarkDial: w.isDarkDial)
        let hatched = blend(w.shutterHatchInk, opacity: opacity.primary, over: w.shutterFill)
        let crossed = blend(w.shutterHatchInk, opacity: opacity.cross, over: hatched)
        for ink in [w.winInk, w.loseInk, w.lockedTitleInk, w.jewelOppFill] {
          #expect(contrastRatio(ink, w.shutterFill) >= 7.0, look)
          #expect(contrastRatio(ink, crossed) >= 7.0, look)
        }

        // Party brass surfaces
        for surface in [p.brassSoft, p.youGoldSurface, p.vellumElevated, p.inkOnDark] {
          #expect(contrastRatio(p.partyBrass, surface) >= 7.0, look)
        }
      }
    }
  }

  @Test(
    "StageValanceBannerBar top scrim polarity stays WCAG AAA across all 9 Backdrop × Chrome pairings"
  )
  func stageValanceTopScrimPolarityMatchesBackdrop() {
    let backdrops = [
      StageCatalog.standardBroadsheetId,
      StageCatalog.parlorEmeraldId,
      StageCatalog.midnightGrandOperaId,
    ]
    let chromes = [
      StageCatalog.fineCottonChromeId,
      StageCatalog.parchmentGildedChromeId,
      StageCatalog.velvetPlaybillChromeId,
    ]
    for backdropId in backdrops {
      for chromeId in chromes {
        let look = StageLook(themeId: backdropId, chromeId: chromeId)
        let theme = SurrealpolitikTheme.resolve(for: look)
        let isDarkBackdrop = look.resolvedThemeForRendering.isDarkBackdrop
        let scrim = StageValanceBannerBar<EmptyView, EmptyView, EmptyView>.topScrimColor(
          isDarkStageBackdrop: isDarkBackdrop,
          theme: theme
        )
        let statusBarInk: Color = isDarkBackdrop ? .white : .black
        #expect(
          contrastRatio(statusBarInk, scrim) >= 7.0,
          "Status bar scrim failed AAA for \(backdropId) + \(chromeId)"
        )
      }
    }
  }

  @Test(
    "All 8 RYB PartyColorPalette primaries and same-party Rival Variants meet strict WCAG AAA (>= 7.0:1) across all 9 Chrome × Pinwheel combos"
  )
  func partyColorPaletteMeetsWCAGAAAAndResolvesCollisions() {
    let chromes = [
      StageCatalog.fineCottonChromeId,
      StageCatalog.parchmentGildedChromeId,
      StageCatalog.velvetPlaybillChromeId,
    ]
    let wheels = [
      StageCatalog.classicVellumPinwheelId,
      StageCatalog.brassFiligreePinwheelId,
      StageCatalog.gildedOperaPinwheelId,
    ]

    for chrome in chromes {
      for wheel in wheels {
        let theme = SurrealpolitikTheme.resolve(
          for: StageLook(chromeId: chrome, pinwheelId: wheel)
        )
        let p = theme.palette
        let w = theme.pinwheel
        let opacity = BrassPinwheelView.shutterHatchOpacities(isDarkDial: w.isDarkDial)
        let hatched = blend(w.shutterHatchInk, opacity: opacity.primary, over: w.shutterFill)
        let crossed = blend(w.shutterHatchInk, opacity: opacity.cross, over: hatched)

        for party in PoliticalPartyCatalog.all {
          for isVariant in [false, true] {
            let swatch = PartyColorPalette.swatch(
              for: party.id,
              isDarkChrome: theme.isDarkChrome,
              isDarkDial: w.isDarkDial,
              useRivalVariant: isVariant
            )
            let tag: Comment = "\(party.id) variant=\(isVariant) on \(chrome)+\(wheel)"
            // Fill contrast against plaque text (`inkOnDark`) and paper cards (`vellumElevated`)
            #expect(contrastRatio(p.inkOnDark, swatch.fill) >= 7.0, tag)
            #expect(contrastRatio(swatch.fill, p.vellumElevated) >= 7.0, tag)
            // Dial inlay follows dial polarity (`isDarkDial`) even on mixed light/dark Chrome × Dial combos
            let expectedInlaySurface: Color =
              w.isDarkDial ? Color(red: 0.055, green: 0.063, blue: 0.106) : Color.white
            #expect(contrastRatio(swatch.dialInlay, expectedInlaySurface) >= 7.0, tag)
            // Wheel ink contrast against all 5 Horseshoe wedges (open & selected) + crossed shutter
            for ideology in Ideology.allCases {
              for isSelected in [false, true] {
                let wedgeBg = w.wedgeFill(for: ideology, isSelected: isSelected)
                #expect(contrastRatio(swatch.wheelInk, wedgeBg) >= 7.0, tag)
              }
            }
            #expect(contrastRatio(swatch.wheelInk, w.shutterFill) >= 7.0, tag)
            #expect(contrastRatio(swatch.wheelInk, crossed) >= 7.0, tag)
          }
        }
      }
    }

    // Verify all 64 party × party matchups across BOTH light and dark chromes:
    // - Cross-party (p1 != p2): seat 1's YOU matches seat 2's OPPONENT (primary colors preserved)
    // - Same-party (p1 == p2): both seats see YOU = primary, OPPONENT = distinct opposite variant
    for isDark in [false, true] {
      for p1 in PoliticalPartyCatalog.all {
        for p2 in PoliticalPartyCatalog.all {
          let seat1 = PartyColorPalette.resolveMatchup(
            yourPartyId: p1.id,
            opponentPartyId: p2.id,
            isDarkChrome: isDark,
            isDarkDial: isDark
          )
          let seat2 = PartyColorPalette.resolveMatchup(
            yourPartyId: p2.id,
            opponentPartyId: p1.id,
            isDarkChrome: isDark,
            isDarkDial: isDark
          )
          #expect(seat1.you.fill != seat1.opponent.fill, "\(p1.id) vs \(p2.id) dark=\(isDark)")
          #expect(seat1.you.isRivalVariant == false)
          #expect(seat1.opponent.isRivalVariant == (p1.id == p2.id))
          if p1.id != p2.id {
            #expect(seat1.you.fill == seat2.opponent.fill)
            #expect(seat1.opponent.fill == seat2.you.fill)
          } else {
            #expect(seat1.you.label == seat2.you.label)
            #expect(seat1.opponent.label == seat2.opponent.label)
            #expect(seat1.you.label != seat1.opponent.label)
          }
        }
      }
    }
  }

  @Test(
    "Debate rules help sheet and dynamic activeWheelCue follow modal, reveal & match transitions")
  func debateHelpSheetAndActiveWheelCue() {
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    model.startMatch(playSound: false)

    // Idle state hides static tutorial cue (which now lives inside the bottom-right ? help sheet)
    #expect(model.focusedIdeology == nil)
    #expect(model.activeWheelCue == nil)
    #expect(model.isShowingHelpSheet == false)

    // Focusing an open slice shows rotation cue; focusing a shuttered slice shows Flip-Flop cue
    let openOption = model.availableOptions[0]
    model.tapPinwheelSlice(openOption)
    #expect(model.activeWheelCue != nil)
    if let shuttered = Ideology.allCases.first(where: { !model.availableOptions.contains($0) }) {
      model.tapPinwheelSlice(shuttered)
      #expect(model.activeWheelCue?.contains("Flip-Flop") == true)
    }

    // Prove mutual exclusion in BOTH directions: Help -> Roadmap closes Help, and Roadmap -> Help closes Roadmap
    model.openHelpSheet()
    #expect(model.isShowingHelpSheet == true)
    model.openRoadmap()
    #expect(model.isShowingRoadmap == true)
    #expect(model.isShowingHelpSheet == false)
    model.openHelpSheet()
    #expect(model.isShowingHelpSheet == true)
    #expect(model.isShowingRoadmap == false)

    // Casting a turn (triggering reveal) automatically clears the help sheet
    model.castBallot(openOption)
    #expect(model.isRevealingTurn == true)
    #expect(model.isShowingHelpSheet == false)

    // Leaving practice clears an open help sheet
    model.advanceAfterReveal()
    model.openHelpSheet()
    #expect(model.isShowingHelpSheet == true)
    model.leavePracticeMatch()
    #expect(model.isShowingHelpSheet == false)

    // Verify matchYourParty honors visibleState.myPartyId (e.g. Custom Friend Match round override)
    // while seasonal activeParty remains resolved from playerBases (distinct party!)
    let stageConfig = MatchLaunchConfiguration(
      initialSeed: 1926,
      initialStage: "stage3d-wheel-turn"
    )
    let stagedModel = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer(),
      launchConfiguration: stageConfig
    )
    #expect(stagedModel.matchYourParty.id == PoliticalPartyCatalog.taurineThicknecksID)
    #expect(stagedModel.activeParty.id != stagedModel.matchYourParty.id)
  }

  @Test("Shutter rotation takes the short way across the 0°/360° seam")
  func shutterRotationIsSeamSafe() {
    func delta(_ from: Ideology, _ to: Ideology) -> Double {
      BrassPinwheelView.shortestSignedDelta(
        from: BrassPinwheelView.fixedCompassDegrees(for: from),
        to: BrassPinwheelView.fixedCompassDegrees(for: to)
      )
    }
    #expect(abs(delta(.radical, .reactionary) - 72.0) < 0.001)
    #expect(abs(delta(.conservative, .reactionary) + 72.0) < 0.001)
    #expect(abs(delta(.reactionary, .conservative) - 72.0) < 0.001)
  }

  @Test("Polar taps map to the wedge under the finger, never the hub or outside the rim")
  func polarTapHitTesting() {
    let radius: CGFloat = 100
    let hubRadius: CGFloat = 24
    func hit(_ degrees: Double, distance: CGFloat) -> Ideology? {
      let rad = degrees * .pi / 180.0
      return BrassPinwheelView.polarIdeology(
        at: CGPoint(x: radius + cos(rad) * distance, y: radius + sin(rad) * distance),
        radius: radius,
        hubRadius: hubRadius
      )
    }

    let centroids: [(Double, Ideology)] = [
      (90, .moderate), (162, .liberal), (234, .radical), (306, .reactionary), (18, .conservative),
    ]
    for (degrees, ideology) in centroids {
      #expect(hit(degrees, distance: 62) == ideology)
      #expect(hit(degrees, distance: hubRadius - 2) == nil)
      #expect(hit(degrees, distance: radius + 2) == nil)
    }
    #expect(hit(350, distance: 62) == .conservative)
    #expect(hit(10, distance: 62) == .conservative)
  }

  @Test("Shutter hood covers exactly the two unplayable wedges for every anchor")
  func shutterCoversTheTwoLockedWedges() {
    for anchor in Ideology.allCases {
      let covered = BrassPinwheelView.shutterCoveredIdeologies(for: anchor)
      #expect(covered == [anchor.shifted(by: 2), anchor.shifted(by: 3)])
      #expect(covered.isDisjoint(with: anchor.availableDialOptions))
    }
  }

  @Test("Wheel caption never describes the retired rotating dial")
  func pinwheelCaptionMatchesFixedDial() {
    let model = MatchFlowModel(
      seed: 1926,
      profileStore: InMemoryCandidateProfileStore(),
      soundPlayer: SilentSoundPlayer()
    )
    model.startMatch(playSound: false)

    var anchors: Set<Ideology> = []
    func checkCaption() {
      let caption = model.pinwheelCaption
      #expect(!caption.contains("upper slice"), "\(caption)")
      #expect(!caption.contains("at 12:00"), "\(caption)")
    }

    // Moving one step right each turn visits every anchor.
    for _ in Ideology.allCases {
      let anchor = model.currentAnchor
      anchors.insert(anchor)
      model.clearFocus()
      checkCaption()
      for option in model.availableOptions {
        model.clearFocus()
        model.tapPinwheelSlice(option)
        #expect(model.focusedIdeology == option)
        checkCaption()
      }
      model.castBallot(anchor.shifted(by: 1))
      model.advanceAfterReveal()
    }
    #expect(anchors == Set(Ideology.allCases))
  }

  // MARK: - Contrast Helper

  private func blend(_ fg: Color, opacity: Double, over bg: Color) -> Color {
    var top: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) = (0, 0, 0, 0)
    var base = top
    UIColor(fg).getRed(&top.r, green: &top.g, blue: &top.b, alpha: &top.a)
    UIColor(bg).getRed(&base.r, green: &base.g, blue: &base.b, alpha: &base.a)
    func mix(_ f: CGFloat, _ b: CGFloat) -> Double {
      Double(f) * opacity + Double(b) * (1 - opacity)
    }
    return Color(red: mix(top.r, base.r), green: mix(top.g, base.g), blue: mix(top.b, base.b))
  }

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
