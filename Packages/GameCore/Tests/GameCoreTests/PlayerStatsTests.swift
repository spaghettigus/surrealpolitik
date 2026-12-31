import Foundation
import GameCore
import Testing

@Suite("PlayerStats — 10-Match Privacy Gate, Auto-Pick & Computer Exclusions, and Exact Tallies")
struct PlayerStatsTests {
  private func makeManualTurn(
    category: TopicCategory = .monetarySurrealism,
    yourBase: Ideology = .radical,
    opponentBase: Ideology = .liberal,
    yourMove: Ideology = .radical,
    opponentMove: Ideology = .liberal,
    yourAnchorBefore: Ideology = .radical,
    yourDelta: Int = 4,
    opponentDelta: Int = 0,
    latencyMs: Int? = 3_000
  ) -> MatchTurnTelemetry {
    MatchTurnTelemetry(
      category: category,
      yourBase: yourBase,
      opponentBase: opponentBase,
      yourMove: yourMove,
      opponentMove: opponentMove,
      yourAnchorBefore: yourAnchorBefore,
      yourDeltaHalfPoints: yourDelta,
      opponentDeltaHalfPoints: opponentDelta,
      isAutoPick: false,
      opponentIsAutoPick: false,
      latencyMilliseconds: latencyMs
    )
  }

  @Test(
    "10-match privacy gate hides all tendency optionals through 9 matches, ignores forfeits, and reveals at 10"
  )
  func tenMatchPrivacyGateAndForfeitExclusion() {
    var acc = PlayerStatsAccumulator()
    let sampleTurns = [
      makeManualTurn(
        category: .monetarySurrealism, yourMove: .radical, yourAnchorBefore: .radical,
        yourDelta: 4, opponentDelta: 0, latencyMs: 3_500),
      makeManualTurn(
        category: .impossibleTransit, yourMove: .liberal, yourAnchorBefore: .radical,
        yourDelta: 0, opponentDelta: 2, latencyMs: 6_500),
      makeManualTurn(
        category: .impossibleTransit, yourMove: .moderate, yourAnchorBefore: .liberal,
        yourDelta: 2, opponentDelta: 0, latencyMs: 12_000),
    ]
    let completedMatch = CompletedHumanMatchRecord(
      isComputerMatch: false,
      outcome: .youWon,
      endReason: .completed,
      yourTotalHalfPoints: 6,
      opponentTotalHalfPoints: 2,
      turns: sampleTurns
    )

    for _ in 0..<9 {
      acc.record(completedMatch)
    }

    // Forfeits and double forfeits must NOT unlock the 10-match privacy gate
    for nonCompleted in [MatchEndReason.forfeitQuit, .forfeitMissedTurns, .doubleForfeit] {
      acc.record(
        CompletedHumanMatchRecord(
          isComputerMatch: false,
          outcome: .youWon,
          endReason: nonCompleted,
          yourTotalHalfPoints: 4,
          opponentTotalHalfPoints: 0,
          turns: sampleTurns
        ))
    }

    let card9 = acc.reportCard()
    #expect(card9.completedHumanMatches == 9)
    #expect(card9.hasEnoughData == false)
    #expect(card9.wins == 0)
    #expect(card9.losses == 0)
    #expect(card9.draws == 0)
    #expect(card9.recentForm.isEmpty)
    #expect(card9.comebackWins == 0)
    #expect(card9.strongestCategory == nil)
    #expect(card9.weakestCategory == nil)
    #expect(card9.loyaltyRateBps == nil)
    #expect(card9.holdRateBps == nil)
    #expect(card9.averagePickMilliseconds == nil)
    #expect(card9.postWinHoldRateBps == nil)
    #expect(card9.postLossShiftRateBps == nil)

    // 10th completed human match unlocks all tendencies!
    acc.record(completedMatch)
    let card10 = acc.reportCard()
    #expect(card10.completedHumanMatches == 10)
    #expect(card10.hasEnoughData == true)
    #expect(card10.wins == 10)
    #expect(card10.losses == 0)
    #expect(card10.draws == 0)
    #expect(card10.recentForm == [.you, .you, .you, .you, .you])
    #expect(card10.strongestCategory == .monetarySurrealism)
    #expect(card10.weakestCategory == .impossibleTransit)
    #expect(card10.loyaltyRateBps == 3_333)
    #expect(card10.holdRateBps == 3_333)
    #expect(card10.averagePickMilliseconds == 7_333)
    #expect(card10.postWinHoldRateBps == 0)
    #expect(card10.postLossShiftRateBps == 10_000)
  }

  @Test("Single-category history sets weakestCategory to nil instead of duplicating strongest")
  func singleCategoryWeakestIsNil() {
    var acc = PlayerStatsAccumulator()
    let match = CompletedHumanMatchRecord(
      isComputerMatch: false,
      outcome: .youWon,
      endReason: .completed,
      yourTotalHalfPoints: 4,
      opponentTotalHalfPoints: 0,
      turns: [makeManualTurn(category: .celestialCustoms)]
    )
    for _ in 0..<10 {
      acc.record(match)
    }
    let card = acc.reportCard()
    #expect(card.hasEnoughData == true)
    #expect(card.strongestCategory == .celestialCustoms)
    #expect(card.weakestCategory == nil)
  }

  @Test(
    "Computer matches, own auto-picks, and opponent auto-picks are strictly excluded from all stats"
  )
  func excludesComputerMatchesAndAutoPicks() {
    var acc = PlayerStatsAccumulator()

    let computerMatch = CompletedHumanMatchRecord(
      isComputerMatch: true,
      outcome: .youWon,
      endReason: .completed,
      yourTotalHalfPoints: 24,
      opponentTotalHalfPoints: 0,
      turns: [makeManualTurn(latencyMs: 1_000)]
    )
    for _ in 0..<15 {
      acc.record(computerMatch)
    }
    #expect(acc.completedHumanMatches == 0)
    #expect(acc.summary().totalManualTurns == 0)

    let humanMatch = CompletedHumanMatchRecord(
      isComputerMatch: false,
      outcome: .youWon,
      endReason: .completed,
      yourTotalHalfPoints: 16,
      opponentTotalHalfPoints: 8,
      turns: [
        makeManualTurn(yourDelta: 4, opponentDelta: 0, latencyMs: 5_000),
        // Own auto-pick -> excluded
        MatchTurnTelemetry(
          category: .publicSpectacle,
          yourBase: .moderate,
          opponentBase: .conservative,
          yourMove: .moderate,
          opponentMove: .conservative,
          yourAnchorBefore: .moderate,
          yourDeltaHalfPoints: 4,
          opponentDeltaHalfPoints: 0,
          isAutoPick: true,
          opponentIsAutoPick: false,
          latencyMilliseconds: 20_000
        ),
        // Opponent auto-pick -> also excluded from tendency tallies
        MatchTurnTelemetry(
          category: .parlorBureaucracy,
          yourBase: .radical,
          opponentBase: .liberal,
          yourMove: .liberal,
          opponentMove: .liberal,
          yourAnchorBefore: .radical,
          yourDeltaHalfPoints: 0,
          opponentDeltaHalfPoints: 0,
          isAutoPick: false,
          opponentIsAutoPick: true,
          latencyMilliseconds: 1_500
        ),
        // Missed move (nil) -> excluded
        MatchTurnTelemetry(
          category: .celestialCustoms,
          yourBase: .moderate,
          opponentBase: .conservative,
          yourMove: nil,
          opponentMove: .conservative,
          yourAnchorBefore: .moderate,
          yourDeltaHalfPoints: 0,
          opponentDeltaHalfPoints: 2,
          isAutoPick: false,
          opponentIsAutoPick: false,
          latencyMilliseconds: nil
        ),
      ]
    )
    acc.record(humanMatch)
    let summary = acc.summary()
    #expect(summary.completedHumanMatches == 1)
    #expect(summary.totalManualTurns == 1)
    #expect(summary.actualHalfPointsScored == 4)
    #expect(summary.averagePickMilliseconds == 5_000)
    #expect(summary.loyaltyRateBps == 10_000)
    #expect(summary.holdRateBps == 10_000)
  }

  @Test(
    "Hand-verified exact tallies, comebacks, close matches, speed buckets, and Codable persistence")
  func handVerifiedExactTalliesAndPersistence() throws {
    // Match 1 (comeback win, close match margin = 2 <= 4):
    // 4 manual turns, all gap=1 (radical vs liberal -> expected 7515 bps/turn)
    // Actual half-points: 0 + 0 + 4 + 4 = 8; latencies: 2000, 7000, 11000, 3000 (sum 23000)
    let comebackMatch = CompletedHumanMatchRecord(
      isComputerMatch: false,
      outcome: .youWon,
      endReason: .completed,
      yourTotalHalfPoints: 8,
      opponentTotalHalfPoints: 6,
      turns: [
        makeManualTurn(yourDelta: 0, opponentDelta: 4, latencyMs: 2_000),
        makeManualTurn(yourDelta: 0, opponentDelta: 2, latencyMs: 7_000),
        makeManualTurn(yourDelta: 4, opponentDelta: 0, latencyMs: 11_000),
        makeManualTurn(yourDelta: 4, opponentDelta: 0, latencyMs: 3_000),
      ]
    )
    // Match 2 (close loss, margin = 4 <= 4):
    // 3 manual turns, all gap=1; actual half-points: 4 + 0 + 0 = 4; latencies: 4000, 10000, 10001 (sum 24001)
    let lossMatch = CompletedHumanMatchRecord(
      isComputerMatch: false,
      outcome: .opponentWon,
      endReason: .completed,
      yourTotalHalfPoints: 4,
      opponentTotalHalfPoints: 8,
      turns: [
        makeManualTurn(
          category: .parlorBureaucracy, yourDelta: 4, opponentDelta: 0, latencyMs: 4_000),
        makeManualTurn(
          category: .parlorBureaucracy, yourDelta: 0, opponentDelta: 4, latencyMs: 10_000),
        makeManualTurn(
          category: .parlorBureaucracy, yourDelta: 0, opponentDelta: 4, latencyMs: 10_001),
      ]
    )

    var incremental = PlayerStatsAccumulator()
    for match in [comebackMatch, lossMatch] {
      incremental.record(match)
      let data = try JSONEncoder().encode(incremental)
      incremental = try JSONDecoder().decode(PlayerStatsAccumulator.self, from: data)
    }
    let summary = incremental.summary()

    // Independent hand-computed expectations:
    // 7 manual turns, actual = 12 half-pts, expected = round(7 * 7515 / 10000) = round(5.2605) = 5
    // average latency = (23000 + 24001) / 7 = 47001 / 7 = 6714 ms
    #expect(summary.completedHumanMatches == 2)
    #expect(summary.wins == 1)
    #expect(summary.losses == 1)
    #expect(summary.draws == 0)
    #expect(summary.totalManualTurns == 7)
    #expect(summary.actualHalfPointsScored == 12)
    #expect(summary.expectedHalfPointsScored == 5)
    #expect(summary.halfPointsAboveExpected == 7)
    #expect(summary.averagePickMilliseconds == 6_714)
    #expect(summary.loyaltyRateBps == 10_000)
    #expect(summary.holdRateBps == 10_000)
    #expect(summary.closeMatches == 2)
    #expect(summary.closeMatchWins == 1)
    #expect(summary.comebackWins == 1)
    #expect(summary == PlayerStatsAggregator.buildSummary(from: [comebackMatch, lossMatch]))

    let byBucket = Dictionary(
      uniqueKeysWithValues: summary.speedBucketStats.map { ($0.bucket, $0) })
    #expect(byBucket[.lightning]?.turnsPlayed == 2)
    #expect(byBucket[.measured]?.turnsPlayed == 3)
    #expect(byBucket[.deliberate]?.turnsPlayed == 2)
  }
}
