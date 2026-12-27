import Foundation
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
    for preset in [AvatarLook.boarMagnate, AvatarLook.vultureSenator] {
      #expect(AvatarLook.heads.contains(preset.head))
      #expect(AvatarLook.eyes.contains(preset.eyes))
      #expect(AvatarLook.appendages.contains(preset.appendage))
      #expect(AvatarLook.hats.contains(preset.hat))
    }
  }

  @Test("AvatarLook round-trips through JSON Codable")
  func codableRoundTrip() throws {
    let original = AvatarLook.boarMagnate
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(AvatarLook.self, from: data)
    #expect(decoded == original)
  }
}
