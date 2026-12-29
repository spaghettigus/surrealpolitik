import GameCore
import GameWire
import Testing

@testable import App

@Suite("Elo rating engine")
struct EloTests {
  @Test("Canonical K=32 rating delta table across gaps")
  func canonicalTable() {
    // (gap, favWin, underdogWin, drawShift)
    let cases: [(gap: Int, favWin: Int, underdogWin: Int, drawShift: Int)] = [
      (0, 16, 16, 0),
      (100, 12, 20, 4),
      (200, 8, 24, 8),
      (400, 3, 29, 13),
    ]
    for entry in cases {
      let fav = 1_200 + entry.gap
      let dog = 1_200

      #expect(
        Elo.change(p1: fav, p2: dog, outcome: .winner(.playerOne), reason: .completed)
          == entry.favWin)
      #expect(
        Elo.change(p1: fav, p2: dog, outcome: .winner(.playerTwo), reason: .completed)
          == -entry.underdogWin)
      #expect(
        Elo.change(p1: fav, p2: dog, outcome: .draw, reason: .completed)
          == -entry.drawShift)

      // Symmetry when roles are swapped.
      #expect(
        Elo.change(p1: dog, p2: fav, outcome: .winner(.playerOne), reason: .completed)
          == entry.underdogWin)
      #expect(
        Elo.change(p1: dog, p2: fav, outcome: .winner(.playerTwo), reason: .completed)
          == -entry.favWin)
      #expect(
        Elo.change(p1: dog, p2: fav, outcome: .draw, reason: .completed)
          == entry.drawShift)
    }

    // Gap 720+ yields 0 gain for the favourite.
    for gap in [720, 800, 1_200] {
      #expect(
        Elo.change(p1: 1_200 + gap, p2: 1_200, outcome: .winner(.playerOne), reason: .completed)
          == 0)
    }
  }

  @Test("Zero-sum away from floor and clamps at 0 at the floor")
  func zeroSumAndFloor() {
    let normal = Elo.resolve(
      p1Before: 1_400, p2Before: 1_200, outcome: .winner(.playerTwo), reason: .completed)
    #expect(normal.playerOne == WireRatingChange(before: 1_400, after: 1_376))
    #expect(normal.playerTwo == WireRatingChange(before: 1_200, after: 1_224))
    #expect(
      (normal.playerOne.after - normal.playerOne.before)
        + (normal.playerTwo.after - normal.playerTwo.before) == 0)
    #expect(normal.rating(for: .playerOne) == normal.playerOne)
    #expect(normal.rating(for: .playerTwo) == normal.playerTwo)

    #expect(Elo.apply(-20, to: 10) == 0)
    #expect(Elo.apply(-10, to: 10) == 0)
    #expect(Elo.apply(16, to: 0) == 16)

    let floored = Elo.resolve(
      p1Before: 10, p2Before: 10, outcome: .winner(.playerTwo), reason: .completed)
    #expect(floored.playerOne == WireRatingChange(before: 10, after: 0))
    #expect(floored.playerTwo == WireRatingChange(before: 10, after: 26))
  }

  @Test("All end reasons rate normally except doubleForfeit which is 0")
  func allEndReasons() {
    for reason in [MatchEndReason.completed, .forfeitQuit, .forfeitMissedTurns] {
      let win = Elo.resolve(
        p1Before: 1_200, p2Before: 1_200, outcome: .winner(.playerOne), reason: reason)
      #expect(win.playerOne == WireRatingChange(before: 1_200, after: 1_216))
      #expect(win.playerTwo == WireRatingChange(before: 1_200, after: 1_184))
    }

    // Double forfeit never moves ratings even with a large rating gap.
    let doubleForfeit = Elo.resolve(
      p1Before: 1_600, p2Before: 1_200, outcome: .draw, reason: .doubleForfeit)
    #expect(doubleForfeit.playerOne == WireRatingChange(before: 1_600, after: 1_600))
    #expect(doubleForfeit.playerTwo == WireRatingChange(before: 1_200, after: 1_200))
  }
}
