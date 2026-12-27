import Foundation
import GameUI
import Testing

@Suite("GameUI Skeleton")
struct GameUITests {
  @Test("CandidateLook exposes canonical parts")
  func canonicalPartsMatchSpec() {
    #expect(CandidateLook.heads == ["boar", "vulture", "octopus", "elephant"])
    #expect(CandidateLook.eyes == ["monocle", "clockwork", "staring"])
    #expect(CandidateLook.appendages == ["tentacles", "claws", "hooves", "mechanical"])
    #expect(CandidateLook.hats == ["top_hat", "bowler", "slicked_part"])
  }

  @Test("CandidateLook presets use canonical parts")
  func presetsMatchCanonicalParts() {
    for preset in [CandidateLook.boarMagnate, CandidateLook.vultureSenator] {
      #expect(CandidateLook.heads.contains(preset.head))
      #expect(CandidateLook.eyes.contains(preset.eyes))
      #expect(CandidateLook.appendages.contains(preset.appendage))
      #expect(CandidateLook.hats.contains(preset.hat))
    }
  }

  @Test("CandidateLook round-trips through JSON Codable")
  func codableRoundTrip() throws {
    let original = CandidateLook.boarMagnate
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(CandidateLook.self, from: data)
    #expect(decoded == original)
  }
}
