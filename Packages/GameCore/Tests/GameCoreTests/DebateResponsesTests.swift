import Foundation
import GameCore
import Testing

@Suite("DebatePrompts & DebateResponses")
struct DebateResponsesTests {
  @Test("All 119 prompts have complete 5x3 ideology-loyalty matrices within length & voice rules")
  func catalogCompletenessAndLimits() {
    #expect(DebatePrompts.all.count == 119)
    for category in TopicCategory.allCases {
      #expect(
        DebatePrompts.prompts(for: category).count == 17,
        "Expected 17 prompts in \(category)"
      )
    }

    for prompt in DebatePrompts.all {
      #expect(prompt.headline.hasSuffix("?"), "Prompt \(prompt.id) must end with '?'")
      #expect(
        prompt.headline.count <= 68,
        "Prompt \(prompt.id) headline too long (\(prompt.headline.count)): \(prompt.headline)"
      )
      #expect(
        !prompt.headline.contains("—"), "Prompt \(prompt.id) headline must not contain em dash")
      #expect(!prompt.detail.contains("—"), "Prompt \(prompt.id) detail must not contain em dash")

      let ideologyMap = DebateResponses.catalog[prompt.id]
      #expect(ideologyMap != nil, "Missing DebateResponses catalog entry for \(prompt.id)")

      for ideology in Ideology.allCases {
        let tiers = ideologyMap?[ideology]
        #expect(tiers != nil, "Missing \(ideology) tiers for \(prompt.id)")

        for tier in LoyaltyTier.allCases {
          let lines = tiers?.lines(for: tier) ?? []
          #expect(!lines.isEmpty, "Empty \(tier) lines for \(prompt.id) / \(ideology)")
          #expect(
            Set(lines).count == lines.count,
            "Duplicate variants in \(prompt.id) / \(ideology) / \(tier)"
          )
          for line in lines {
            #expect(
              line.count <= 110,
              "Line too long (\(line.count)) for \(prompt.id)/\(ideology)/\(tier): \(line)"
            )
            #expect(
              !line.contains("—"),
              "Em dash not allowed in \(prompt.id)/\(ideology)/\(tier): \(line)"
            )
          }
        }
      }
    }
  }

  @Test("DebatePrompt Codable round-trip preserves exact wire JSON key set")
  func debatePromptCodableWireCompatibility() throws {
    let prompt = try #require(DebatePrompts.all.first)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let data = try encoder.encode(prompt)
    let rawDict = try #require(
      JSONSerialization.jsonObject(with: data) as? [String: String]
    )

    // Strict key-set check catches any accidental added, removed, or renamed wire field.
    #expect(Set(rawDict.keys) == Set(["category", "detail", "headline", "id"]))

    let decoded = try JSONDecoder().decode(DebatePrompt.self, from: data)
    #expect(decoded == prompt)
  }

  @Test("previewResponse always draws from the exact requested tier and preserves bespoke lines")
  func previewResponseMatchesExactCatalogTiers() throws {
    let tramPrompt = try #require(DebatePrompts.all.first { $0.id == "clockwork-tram" })
    let tiersForConservative = try #require(
      DebateResponses.catalog["clockwork-tram"]?[.conservative])

    // Even when overall alignment differs by distance 2 (e.g. Radical vs Conservative base),
    // a True Believer pick must return the bespoke clockwork-tram trueBeliever line.
    let trueBeliever = DebateResponses.previewResponse(
      prompt: tramPrompt,
      selectedIdeology: .conservative,
      yourCategoryBase: .conservative,
      yourOverallAlignment: .radical,
      opponentPublicCategoryBase: .liberal,
      lastRevealedTurn: nil,
      turnIndex: 0
    )
    let repeated = DebateResponses.previewResponse(
      prompt: tramPrompt,
      selectedIdeology: .conservative,
      yourCategoryBase: .conservative,
      yourOverallAlignment: .radical,
      opponentPublicCategoryBase: .liberal,
      lastRevealedTurn: nil,
      turnIndex: 0
    )
    #expect(trueBeliever == repeated)
    #expect(trueBeliever.loyaltyTier == .trueBeliever)
    #expect(tiersForConservative.trueBeliever.contains(trueBeliever.line))

    let pivot = DebateResponses.previewResponse(
      prompt: tramPrompt,
      selectedIdeology: .conservative,
      yourCategoryBase: .moderate,
      yourOverallAlignment: .moderate,
      opponentPublicCategoryBase: .liberal,
      lastRevealedTurn: nil,
      turnIndex: 0
    )
    #expect(pivot.loyaltyTier == .pivot)
    #expect(tiersForConservative.pivot.contains(pivot.line))

    let betrayal = DebateResponses.previewResponse(
      prompt: tramPrompt,
      selectedIdeology: .conservative,
      yourCategoryBase: .liberal,
      yourOverallAlignment: .liberal,
      opponentPublicCategoryBase: .conservative,
      lastRevealedTurn: nil,
      turnIndex: 0
    )
    #expect(betrayal.loyaltyTier == .betrayal)
    #expect(tiersForConservative.betrayal.contains(betrayal.line))
  }

  @Test("revealResponse handles wins, betrayals, ties, and double timeouts distinctly")
  func revealResponseCoversAllOutcomes() throws {
    let prompt = try #require(DebatePrompts.all.first)

    func makeResolution(
      yourBase: Ideology,
      oppBase: Ideology,
      yourMove: Ideology?,
      oppMove: Ideology?,
      yourDelta: Int,
      oppDelta: Int
    ) -> VisibleTurnResolution {
      VisibleTurnResolution(
        turnIndex: 1,
        isSuddenDeath: false,
        category: prompt.category,
        prompt: prompt,
        yourBase: yourBase,
        opponentBase: oppBase,
        yourMove: yourMove,
        opponentMove: oppMove,
        yourAnchorAfter: yourMove ?? yourBase,
        opponentAnchorAfter: oppMove ?? oppBase,
        yourDeltaHalfPoints: yourDelta,
        opponentDeltaHalfPoints: oppDelta,
        yourTotalHalfPoints: yourDelta,
        opponentTotalHalfPoints: oppDelta
      )
    }

    // 1. You win via shameless betrayal (distance 2)
    let yourBetrayalWin = makeResolution(
      yourBase: .radical,
      oppBase: .moderate,
      yourMove: .conservative,
      oppMove: .moderate,
      yourDelta: 1,
      oppDelta: 0
    )
    let betrayalPunchline = DebateResponses.revealResponse(
      prompt: prompt,
      resolution: yourBetrayalWin,
      yourOverallAlignment: .radical,
      opponentOverallAlignment: .moderate
    )
    #expect(betrayalPunchline.speaker == .you)
    #expect(betrayalPunchline.loyaltyTier == .betrayal)
    #expect(
      DebateResponses.catalog[prompt.id]?[.conservative]?.betrayal.contains(betrayalPunchline.line)
        == true
    )

    // 2. Opponent wins cleanly on their 2x base
    let oppWin = makeResolution(
      yourBase: .liberal,
      oppBase: .moderate,
      yourMove: .liberal,
      oppMove: .moderate,
      yourDelta: 0,
      oppDelta: 4
    )
    let oppPunchline = DebateResponses.revealResponse(
      prompt: prompt,
      resolution: oppWin,
      yourOverallAlignment: .liberal,
      opponentOverallAlignment: .moderate
    )
    #expect(oppPunchline.speaker == .opponent)
    #expect(oppPunchline.loyaltyTier == .trueBeliever)
    #expect(
      DebateResponses.catalog[prompt.id]?[.moderate]?.trueBeliever.contains(oppPunchline.line)
        == true
    )

    // 3. Same-stance tie vs Double-timeout (both missed)
    let sameStanceTie = makeResolution(
      yourBase: .liberal,
      oppBase: .moderate,
      yourMove: .liberal,
      oppMove: .liberal,
      yourDelta: 0,
      oppDelta: 0
    )
    let doubleTimeoutTie = makeResolution(
      yourBase: .liberal,
      oppBase: .moderate,
      yourMove: nil,
      oppMove: nil,
      yourDelta: 0,
      oppDelta: 0
    )
    let tieLine = DebateResponses.revealResponse(
      prompt: prompt,
      resolution: sameStanceTie,
      yourOverallAlignment: .liberal,
      opponentOverallAlignment: .moderate
    )
    let timeoutLine = DebateResponses.revealResponse(
      prompt: prompt,
      resolution: doubleTimeoutTie,
      yourOverallAlignment: .liberal,
      opponentOverallAlignment: .moderate
    )
    #expect(tieLine.speaker == .none)
    #expect(timeoutLine.speaker == .none)
    #expect(timeoutLine.line != tieLine.line)
    #expect(timeoutLine.line.lowercased().contains("silent"))
  }

  @Test("overallAlignment computes deterministic circular median of a 5-category profile")
  func overallAlignmentCircularMedian() {
    let profile = CategoryBaseProfile(
      bases: [
        .monetarySurrealism: .conservative,
        .impossibleTransit: .conservative,
        .publicSpectacle: .moderate,
        .parlorBureaucracy: .reactionary,
        .celestialCustoms: .conservative,
      ],
      defaultBase: .moderate
    )
    #expect(DebateResponses.overallAlignment(for: profile) == .conservative)
  }

  @Test("Unknown prompt id falls back cleanly without crashing or em dashes")
  func unknownPromptFallback() {
    let customPrompt = DebatePrompt(
      id: "unregistered-test-prompt",
      category: .celestialCustoms,
      headline: "Should comets pay harbor tolls?",
      detail: "Test prompt."
    )
    let rebuttal = DebateResponses.previewResponse(
      prompt: customPrompt,
      selectedIdeology: .radical,
      yourCategoryBase: .moderate,
      yourOverallAlignment: .moderate,
      opponentPublicCategoryBase: .liberal,
      lastRevealedTurn: nil,
      turnIndex: 2
    )
    #expect(rebuttal.loyaltyTier == .betrayal)
    #expect(!rebuttal.line.isEmpty)
    #expect(!rebuttal.line.contains("—"))
    #expect(rebuttal.line.count <= 110)
  }
}
