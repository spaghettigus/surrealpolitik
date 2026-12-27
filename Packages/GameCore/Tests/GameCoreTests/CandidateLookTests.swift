import Foundation
import GameCore
import Testing

@Suite("CandidateLook")
struct CandidateLookTests {
  @Test("Canonical part lists match the rig contract")
  func canonicalParts() {
    #expect(CandidateLook.heads == ["boar", "vulture", "octopus", "elephant"])
    #expect(CandidateLook.eyes == ["monocle", "clockwork", "staring"])
    #expect(CandidateLook.appendages == ["tentacles", "claws", "hooves", "mechanical"])
    #expect(CandidateLook.hats == ["top_hat", "bowler", "slicked_part"])
    #expect(CandidateLook.allowedValues(for: .head) == CandidateLook.heads)
    #expect(CandidateLook.allowedValues(for: .eyes) == CandidateLook.eyes)
    #expect(CandidateLook.allowedValues(for: .appendage) == CandidateLook.appendages)
    #expect(CandidateLook.allowedValues(for: .hat) == CandidateLook.hats)
  }

  @Test("Presets are valid")
  func presets() {
    #expect(CandidateLook.boarMagnate.isValid)
    #expect(CandidateLook.vultureSenator.isValid)
    #expect(CandidateLook.boarMagnate != CandidateLook.vultureSenator)
  }

  @Test("JSON Codable round-trips, including unknown part names")
  func codableRoundTrip() throws {
    let unknown = CandidateLook(head: "kraken", eyes: "monocle", appendage: "claws", hat: "fez")
    for original in [CandidateLook.boarMagnate, unknown] {
      let data = try JSONEncoder().encode(original)
      let decoded = try JSONDecoder().decode(CandidateLook.self, from: data)
      #expect(decoded == original)
    }
  }

  @Test("unknownParts reports each invalid slot on its own", arguments: CandidatePartSlot.allCases)
  func singleUnknownSlot(slot: CandidatePartSlot) {
    var look = CandidateLook.boarMagnate
    switch slot {
    case .head: look.head = "kraken"
    case .eyes: look.eyes = "kraken"
    case .appendage: look.appendage = "kraken"
    case .hat: look.hat = "kraken"
    }
    #expect(look.value(for: slot) == "kraken")
    #expect(look.unknownParts == [slot: "kraken"])
    #expect(!look.isValid)
  }

  @Test("unknownParts reports every invalid slot together")
  func multipleUnknownSlots() {
    let look = CandidateLook(head: "kraken", eyes: "monocle", appendage: "", hat: "Bowler")
    #expect(look.unknownParts == [.head: "kraken", .appendage: "", .hat: "Bowler"])
    #expect(!look.isValid)
  }

  @Test("All 144 canonical combinations are valid")
  func everyCombinationIsValid() {
    var combinations: Set<CandidateLook> = []
    for head in CandidateLook.heads {
      for eyes in CandidateLook.eyes {
        for appendage in CandidateLook.appendages {
          for hat in CandidateLook.hats {
            let look = CandidateLook(head: head, eyes: eyes, appendage: appendage, hat: hat)
            #expect(look.isValid)
            combinations.insert(look)
          }
        }
      }
    }
    #expect(combinations.count == 144)
  }
}
