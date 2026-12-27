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
}
