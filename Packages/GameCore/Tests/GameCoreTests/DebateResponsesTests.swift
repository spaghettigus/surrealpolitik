import Foundation
import GameCore
import Testing

@Suite("DebatePrompts & DebateResponses")
struct DebateResponsesTests {
  @Test("All 30 prompts have complete 5x3 ideology-loyalty matrices within length & voice rules")
  func catalogCompletenessAndLimits() {
    #expect(DebatePrompts.all.count == 30)

    for prompt in DebatePrompts.all {
      #expect(prompt.headline.hasSuffix("?"), "Prompt \(prompt.id) must end with '?'")
      #expect(
        prompt.headline.count <= 85,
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

  @Test("DebatePrompt Codable round-trip preserves exact wire JSON keys")
  func debatePromptCodableWireCompatibility() throws {
    let prompt = try #require(DebatePrompts.all.first)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let data = try encoder.encode(prompt)
    let json = try #require(String(data: data, encoding: .utf8))

    #expect(json.contains("\"category\""))
    #expect(json.contains("\"detail\""))
    #expect(json.contains("\"headline\""))
    #expect(json.contains("\"id\""))

    let decoded = try JSONDecoder().decode(DebatePrompt.self, from: data)
    #expect(decoded == prompt)
  }

  @Test("previewResponse is deterministic and reflects loyalty tiers and overall alignment")
  func previewResponseDeterminismAndTiers() throws {
    let prompt = try #require(DebatePrompts.all.first)

    let trueBeliever = DebateResponses.previewResponse(
      prompt: prompt,
      selectedIdeology: .liberal,
      yourCategoryBase: .liberal,
      yourOverallAlignment: .liberal,
      opponentPublicCategoryBase: .conservative,
      lastRevealedTurn: nil,
      turnIndex: 0
    )
    let repeated = DebateResponses.previewResponse(
      prompt: prompt,
      selectedIdeology: .liberal,
      yourCategoryBase: .liberal,
      yourOverallAlignment: .liberal,
      opponentPublicCategoryBase: .conservative,
      lastRevealedTurn: nil,
      turnIndex: 0
    )
    #expect(trueBeliever == repeated)
    #expect(trueBeliever.loyaltyTier == .trueBeliever)

    let pivot = DebateResponses.previewResponse(
      prompt: prompt,
      selectedIdeology: .moderate,
      yourCategoryBase: .liberal,
      yourOverallAlignment: .liberal,
      opponentPublicCategoryBase: .conservative,
      lastRevealedTurn: nil,
      turnIndex: 0
    )
    #expect(pivot.loyaltyTier == .pivot)
    #expect(pivot.line != trueBeliever.line)

    let betrayal = DebateResponses.previewResponse(
      prompt: prompt,
      selectedIdeology: .conservative,
      yourCategoryBase: .liberal,
      yourOverallAlignment: .liberal,
      opponentPublicCategoryBase: .conservative,
      lastRevealedTurn: nil,
      turnIndex: 0
    )
    #expect(betrayal.loyaltyTier == .betrayal)
    #expect(betrayal.line != pivot.line)

    // Breaking with overall party alignment while loyal to a single-category base changes the line.
    let partyBreak = DebateResponses.previewResponse(
      prompt: prompt,
      selectedIdeology: .liberal,
      yourCategoryBase: .liberal,
      yourOverallAlignment: .conservative,
      opponentPublicCategoryBase: .conservative,
      lastRevealedTurn: nil,
      turnIndex: 0
    )
    #expect(partyBreak.loyaltyTier == .trueBeliever)
    #expect(partyBreak.line != trueBeliever.line)
    #expect(!partyBreak.line.contains("—"))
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

    let tieResolution = VisibleTurnResolution(
      turnIndex: 2,
      isSuddenDeath: false,
      category: .celestialCustoms,
      prompt: customPrompt,
      yourBase: .moderate,
      opponentBase: .liberal,
      yourMove: .radical,
      opponentMove: .radical,
      yourAnchorAfter: .radical,
      opponentAnchorAfter: .radical,
      yourDeltaHalfPoints: 0,
      opponentDeltaHalfPoints: 0,
      yourTotalHalfPoints: 2,
      opponentTotalHalfPoints: 2
    )
    let punchline = DebateResponses.revealResponse(
      prompt: customPrompt,
      resolution: tieResolution,
      yourOverallAlignment: .moderate,
      opponentOverallAlignment: .liberal
    )
    #expect(punchline.speaker == .none)
    #expect(punchline.loyaltyTier == nil)
    #expect(!punchline.line.isEmpty)
    #expect(!punchline.line.contains("—"))
  }
}
