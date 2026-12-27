import Foundation
import GameCore
import GameUI
import Testing

@Suite("GameUI Skeleton")
struct GameUITests {
  @Test("AvatarLook exposes canonical parts")
  func canonicalPartsMatchSpec() {
    #expect(AvatarLook.heads == ["boar", "vulture", "octopus", "elephant"])
    #expect(AvatarLook.eyes == ["monocle", "clockwork", "staring"])
    #expect(AvatarLook.appendages == ["tentacles", "claws", "hooves", "mechanical"])
    #expect(AvatarLook.hats == ["top_hat", "bowler", "slicked_part"])
  }

  @Test("AvatarLook presets use canonical parts")
  func presetsMatchCanonicalParts() {
    let boar = AvatarLook.boarMagnate
    #expect(boar == AvatarLook(head: "boar", eyes: "monocle", appendage: "claws", hat: "top_hat"))
    #expect(AvatarLook.heads.contains(boar.head))
    #expect(AvatarLook.eyes.contains(boar.eyes))
    #expect(AvatarLook.appendages.contains(boar.appendage))
    #expect(AvatarLook.hats.contains(boar.hat))

    let vulture = AvatarLook.vultureSenator
    #expect(
      vulture
        == AvatarLook(head: "vulture", eyes: "clockwork", appendage: "tentacles", hat: "bowler")
    )
    #expect(AvatarLook.heads.contains(vulture.head))
    #expect(AvatarLook.eyes.contains(vulture.eyes))
    #expect(AvatarLook.appendages.contains(vulture.appendage))
    #expect(AvatarLook.hats.contains(vulture.hat))
  }

  @Test("AvatarLook round-trips through JSON Codable")
  func codableRoundTrip() throws {
    let original = AvatarLook.boarMagnate
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(AvatarLook.self, from: data)
    #expect(decoded == original)
  }

  @Test("GameUI links to GameCore ideologies and prompts")
  func gameCoreLinkage() {
    #expect(Ideology.allCases.count == 5)
    #expect(DebatePrompts.all.count >= 12)
  }

  @Test("DebateStagePreviewModel derives payoff badges from GameCore Scoring")
  func previewModelPayoffBadgesMatchScoring() {
    let model = DebateStagePreviewModel()
    #expect(model.selectedIdeology == .radical)
    #expect(model.topRowIdeologies == [.radical, .liberal, .moderate])
    #expect(model.bottomRowIdeologies == [.conservative, .reactionary])
    #expect(model.payoffBadge(for: .radical) == "2x")
    #expect(model.payoffBadge(for: .liberal) == "1x")
    #expect(model.payoffBadge(for: .moderate) == "0.5x")
    #expect(model.payoffBadge(for: .conservative) == "0.5x")
    #expect(model.payoffBadge(for: .reactionary) == "1x")
  }

  @Test("DebateStagePreviewModel tracks selection and ballot cast counts")
  func previewModelSelectionAndCastCounters() {
    let model = DebateStagePreviewModel()
    #expect(model.playerScoreText == "2.0")
    #expect(model.opponentScoreText == "1.5")

    model.select(.radical)
    #expect(model.selectionFeedbackCount == 0)

    model.select(.conservative)
    #expect(model.selectedIdeology == .conservative)
    #expect(model.selectionFeedbackCount == 1)

    model.castBallot()
    #expect(model.lastCastIdeology == .conservative)
    #expect(model.castFeedbackCount == 1)
    #expect(model.playerShoutCount == 1)
  }
}
