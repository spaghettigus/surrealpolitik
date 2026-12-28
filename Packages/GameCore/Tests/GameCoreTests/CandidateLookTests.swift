import Foundation
import GameCore
import Testing

@Suite("CandidateLook")
struct CandidateLookTests {
  @Test("All 9 slots expose curated allowed values and AccessoryPalette colors")
  func canonicalParts() {
    #expect(CandidatePartSlot.allCases.count == 9)
    #expect(
      AccessoryPalette.allCases.map(\.rawValue)
        == ["vermilion", "gold", "cobalt", "emerald", "plum", "ivory"]
    )
    #expect(CandidateLook.accessoryColors == AccessoryPalette.allCases.map(\.rawValue))

    for slot in CandidatePartSlot.allCases {
      let allowed = CandidateLook.allowedValues(for: slot)
      #expect(!allowed.isEmpty)
      #expect(Set(allowed).count == allowed.count)
    }
  }

  @Test("All 4 presets are distinct and valid")
  func presets() {
    let presets: [CandidateLook] = [
      .boarMagnate,
      .vultureSenator,
      .octopusDiva,
      .elephantPomp,
    ]
    #expect(Set(presets).count == 4)
    for preset in presets {
      #expect(preset.isValid)
      #expect(preset.unknownParts.isEmpty)
    }
  }

  @Test("JSON Codable round-trips, including unknown part names and colors")
  func codableRoundTrip() throws {
    let unknown = CandidateLook(
      face: "kraken",
      eyes: "monocle",
      ears: "tusked",
      mouth: "snout_cigar",
      arms: "claws",
      legs: "spats",
      outfit: "morning_coat",
      accessory: "fez",
      accessoryColor: "chartreuse"
    )
    for original in [CandidateLook.boarMagnate, .octopusDiva, unknown] {
      let data = try JSONEncoder().encode(original)
      let decoded = try JSONDecoder().decode(CandidateLook.self, from: data)
      #expect(decoded == original)
    }
  }

  @Test("unknownParts reports each invalid slot on its own", arguments: CandidatePartSlot.allCases)
  func singleUnknownSlot(slot: CandidatePartSlot) {
    var look = CandidateLook.boarMagnate
    switch slot {
    case .face: look.face = "kraken"
    case .eyes: look.eyes = "kraken"
    case .ears: look.ears = "kraken"
    case .mouth: look.mouth = "kraken"
    case .arms: look.arms = "kraken"
    case .legs: look.legs = "kraken"
    case .outfit: look.outfit = "kraken"
    case .accessory: look.accessory = "kraken"
    case .accessoryColor: look.accessoryColor = "chartreuse"
    }
    let expectedInvalid = slot == .accessoryColor ? "chartreuse" : "kraken"
    #expect(look.value(for: slot) == expectedInvalid)
    #expect(look.unknownParts == [slot: expectedInvalid])
    #expect(!look.isValid)
  }

  @Test("unknownParts reports invalid parts and invalid accessoryColor together without mutation")
  func multipleUnknownSlots() {
    let look = CandidateLook(
      face: "kraken",
      eyes: "monocle",
      ears: "tusked",
      mouth: "snout_cigar",
      arms: "",
      legs: "spats",
      outfit: "morning_coat",
      accessory: "Bowler",
      accessoryColor: "neon_pink"
    )
    #expect(
      look.unknownParts
        == [
          .face: "kraken",
          .arms: "",
          .accessory: "Bowler",
          .accessoryColor: "neon_pink",
        ]
    )
    #expect(look.face == "kraken")
    #expect(look.accessoryColor == "neon_pink")
    #expect(!look.isValid)
  }
}
