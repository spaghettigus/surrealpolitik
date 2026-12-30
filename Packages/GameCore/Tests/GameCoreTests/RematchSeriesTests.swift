import Foundation
import GameCore
import Testing

@Suite("RematchSeries — Double Down 2x -> REALPOLITIK 3x Best-of-3 Ladder")
struct RematchSeriesTests {
  @Test("Game 1 -> Double Down 2x -> 1-1 split unlocks REALPOLITIK 3x -> Game 3 ends series")
  func fullThreeGameLadder() throws {
    let g1 = RematchSeriesState.start(seriesId: "series-01")
    #expect(g1.stage == .opening)
    #expect(g1.gameNumber == 1)
    #expect(g1.stakesMultiplier == 1)
    #expect(g1.stage.title == "Opening Debate")
    #expect(g1.stage.subtitle == "1× Stakes")

    let nextAfterG1 = g1.nextAvailableStage(
      after: .winner(.playerOne), endReason: .completed, isComputerMatch: false)
    #expect(nextAfterG1 == .doubleDown)

    let g2 = try #require(
      g1.advancing(
        after: .winner(.playerOne),
        endReason: .completed,
        playedPromptIds: ["p1", "p2", "p3"]
      ))
    #expect(g2.stage == .doubleDown)
    #expect(g2.gameNumber == 2)
    #expect(g2.stakesMultiplier == 2)
    #expect(g2.p1Wins == 1)
    #expect(g2.p2Wins == 0)
    #expect(g2.usedPromptIds == ["p1", "p2", "p3"])
    #expect(g2.stage.title == "DOUBLE DOWN")
    #expect(g2.stage.subtitle == "2× Stakes · Fresh Topics")

    // P2 wins Game 2 -> 1-1 tie unlocks REALPOLITIK!
    let g3 = try #require(
      g2.advancing(
        after: .winner(.playerTwo),
        endReason: .completed,
        playedPromptIds: ["p3", "p4", "p5"]
      ))
    #expect(g3.stage == .realpolitik)
    #expect(g3.gameNumber == 3)
    #expect(g3.stakesMultiplier == 3)
    #expect(g3.p1Wins == 1)
    #expect(g3.p2Wins == 1)
    #expect(g3.usedPromptIds == ["p1", "p2", "p3", "p4", "p5"])
    #expect(g3.stage.title == "REALPOLITIK")
    #expect(g3.stage.subtitle == "3× Winner Take All!")

    // Game 3 ends the series regardless of winner
    #expect(
      g3.nextAvailableStage(
        after: .winner(.playerOne), endReason: .completed, isComputerMatch: false) == nil)
    #expect(
      g3.advancing(
        after: .winner(.playerOne), endReason: .completed, playedPromptIds: ["p6"]) == nil)

    // Visible projection mirrors wins for each seat
    let p1Vis = g2.visible(for: .playerOne, nextStage: .realpolitik)
    let p2Vis = g2.visible(for: .playerTwo, nextStage: .realpolitik)
    #expect(p1Vis.yourWins == 1 && p1Vis.opponentWins == 0)
    #expect(p2Vis.yourWins == 0 && p2Vis.opponentWins == 1)
    #expect(p1Vis.nextAvailableStage == .realpolitik)
  }

  @Test("2-0 sweep locks out Game 3 REALPOLITIK")
  func twoZeroSweepEndsSeries() throws {
    let g1 = RematchSeriesState.start(seriesId: "sweep")
    let g2 = try #require(
      g1.advancing(after: .winner(.playerOne), endReason: .completed, playedPromptIds: ["p1"]))

    // P1 wins Game 2 as well -> 2-0 sweep -> nil!
    #expect(
      g2.nextAvailableStage(
        after: .winner(.playerOne), endReason: .completed, isComputerMatch: false) == nil)
    #expect(
      g2.advancing(after: .winner(.playerOne), endReason: .completed, playedPromptIds: ["p2"])
        == nil)
  }

  @Test("Forfeits and online computer matches block rematch, while offline practice allows it")
  func forfeitAndComputerGuards() {
    let g1 = RematchSeriesState.start(seriesId: "guard-test")

    for nonCompleted in [MatchEndReason.forfeitQuit, .forfeitMissedTurns, .doubleForfeit] {
      #expect(
        g1.nextAvailableStage(
          after: .winner(.playerOne), endReason: nonCompleted, isComputerMatch: false) == nil)
    }

    // Online computer match blocked by default
    #expect(
      g1.nextAvailableStage(
        after: .winner(.playerOne), endReason: .completed, isComputerMatch: true,
        allowPracticeRematch: false) == nil)

    // Offline practice allowed when allowPracticeRematch == true
    #expect(
      g1.nextAvailableStage(
        after: .winner(.playerOne), endReason: .completed, isComputerMatch: true,
        allowPracticeRematch: true) == .doubleDown)
  }

  @Test("RematchSeriesState and VisibleRematchSeries round-trip Codable")
  func codableRoundTrip() throws {
    let state = RematchSeriesState(
      seriesId: "s-42",
      gameNumber: 2,
      p1Wins: 1,
      p2Wins: 0,
      draws: 0,
      usedPromptIds: ["gold-standard-butter", "clockwork-tram"]
    )
    let decoded = try JSONDecoder().decode(
      RematchSeriesState.self, from: JSONEncoder().encode(state))
    #expect(decoded == state)

    let visible = state.visible(for: .playerOne, nextStage: .realpolitik)
    let decodedVis = try JSONDecoder().decode(
      VisibleRematchSeries.self, from: JSONEncoder().encode(visible))
    #expect(decodedVis == visible)
  }
}
