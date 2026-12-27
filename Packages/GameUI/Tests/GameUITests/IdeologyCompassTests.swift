import CoreGraphics
import GameCore
import GameUI
import Testing

@Suite("IdeologyCompass Layout & Logic")
struct IdeologyCompassTests {
  private static let testCases: [(width: CGFloat, compact: Bool)] = [
    (347, true),
    (362, false),
    (560, false),
  ]

  @Test("Circular ordering invariants hold across compact, standard, and iPad widths")
  func circularOrderingInvariants() throws {
    for testCase in Self.testCases {
      let layout = IdeologyCompassLayout.compute(in: testCase.width, compact: testCase.compact)
      let radical = try #require(layout.nodeCenters[.radical])
      let liberal = try #require(layout.nodeCenters[.liberal])
      let moderate = try #require(layout.nodeCenters[.moderate])
      let conservative = try #require(layout.nodeCenters[.conservative])
      let reactionary = try #require(layout.nodeCenters[.reactionary])

      #expect(radical.x < liberal.x)
      #expect(liberal.x < moderate.x)
      #expect(moderate.x < conservative.x)
      #expect(conservative.x < reactionary.x)

      #expect(moderate.y < liberal.y)
      #expect(liberal.y < radical.y)

      #expect(moderate.y < conservative.y)
      #expect(conservative.y < reactionary.y)
    }
  }

  @Test("Node hit targets stay at or above 44pt across all widths")
  func minimumHitTargetSize() {
    for testCase in Self.testCases {
      let layout = IdeologyCompassLayout.compute(in: testCase.width, compact: testCase.compact)
      #expect(layout.nodeDiameter >= 44)
    }
  }

  @Test("Zero label clipping and zero pairwise label or circle collisions across all widths")
  func zeroLabelClippingAndZeroCollisions() throws {
    for testCase in Self.testCases {
      let layout = IdeologyCompassLayout.compute(in: testCase.width, compact: testCase.compact)
      let canvasBounds = CGRect(origin: .zero, size: layout.size)
      let radius = layout.nodeDiameter / 2

      for ideology in Ideology.allCases {
        let labelFrame = try #require(layout.labelFrames[ideology])
        let nodeCenter = try #require(layout.nodeCenters[ideology])

        // Label sits completely inside canvas bounds with >= 4pt horizontal inset.
        #expect(canvasBounds.contains(labelFrame))
        #expect(labelFrame.minX >= 4)
        #expect(labelFrame.maxX <= layout.size.width - 4)

        // Label sits strictly above its own circle.
        #expect(labelFrame.maxY < nodeCenter.y - radius)
      }

      let ideologies = Ideology.allCases
      for i in ideologies.indices {
        let frameA = try #require(layout.labelFrames[ideologies[i]])

        // No pairwise label intersections.
        for j in (i + 1)..<ideologies.count {
          let frameB = try #require(layout.labelFrames[ideologies[j]])
          #expect(!frameA.intersects(frameB))
        }

        // No label intersects any node circle bounding box.
        for other in ideologies {
          let center = try #require(layout.nodeCenters[other])
          let circleBox = CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: layout.nodeDiameter,
            height: layout.nodeDiameter
          )
          #expect(!frameA.intersects(circleBox))
        }
      }
    }
  }

  @Test("defeatsReadout matches GameCore Ideology.defeats for all 5 ideologies")
  func defeatsReadoutMatchesGameCore() {
    #expect(
      IdeologyCompassView.defeatsReadout(for: .radical)
        == "RADICAL DEFEATS LIBERAL & CONSERVATIVE"
    )
    #expect(
      IdeologyCompassView.defeatsReadout(for: .liberal)
        == "LIBERAL DEFEATS MODERATE & REACTIONARY"
    )
    #expect(
      IdeologyCompassView.defeatsReadout(for: .moderate)
        == "MODERATE DEFEATS CONSERVATIVE & RADICAL"
    )
    #expect(
      IdeologyCompassView.defeatsReadout(for: .conservative)
        == "CONSERVATIVE DEFEATS REACTIONARY & LIBERAL"
    )
    #expect(
      IdeologyCompassView.defeatsReadout(for: .reactionary)
        == "REACTIONARY DEFEATS RADICAL & MODERATE"
    )

    for ideology in Ideology.allCases {
      let readout = IdeologyCompassView.defeatsReadout(for: ideology)
      for other in Ideology.allCases where other != ideology {
        let mentioned = readout.contains(other.displayName.uppercased())
        #expect(mentioned == ideology.defeats(other))
      }
    }
  }

  @Test("multiplierLabel matches GameCore Scoring.halfPointsForWin for all 25 pairs")
  func multiplierLabelMatchesScoring() {
    for base in Ideology.allCases {
      for pick in Ideology.allCases {
        let halfPoints = Scoring.halfPointsForWin(pick: pick, base: base)
        let expected: String =
          switch halfPoints {
          case 4: "2x"
          case 2: "1x"
          case 1: "0.5x"
          default: "\(halfPoints)"
          }
        #expect(IdeologyCompassView.multiplierLabel(for: pick, base: base) == expected)
      }
    }
  }
}
