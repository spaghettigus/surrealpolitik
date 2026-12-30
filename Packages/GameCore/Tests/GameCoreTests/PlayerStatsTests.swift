import Foundation
import GameCore
import Testing

@Suite("PlayerStats — 10-Match Privacy Gate, Auto-Pick & Computer Exclusions, and O(1) Accumulator")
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
      latencyMilliseconds: latencyMs
    )
  }

  @Test(
    "10-match privacy gate hides all tendency optionals through 9 matches and reveals them at 10")
  func tenMatchPrivacyGate() {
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
    let match = CompletedHumanMatchRecord(
      isComputerMatch: false,
      outcome: .youWon,
      endReason: .completed,
      yourTotalHalfPoints: 6,
      opponentTotalHalfPoints: 2,
      turns: sampleTurns
    )

    for _ in 0..<9 {
      acc.record(match)
    }
    let card9 = acc.reportCard()
    #expect(card9.completedHumanMatches == 9)
    #expect(card9.hasEnoughData == false)
    #expect(card9.strongestCategory == nil)
    #expect(card9.weakestCategory == nil)
    #expect(card9.loyaltyRateBps == nil)
    #expect(card9.holdRateBps == nil)
    #expect(card9.averagePickMilliseconds == nil)
    #expect(card9.postWinHoldRateBps == nil)
    #expect(card9.postLossShiftRateBps == nil)

    // 10th human match unlocks all tendencies!
    acc.record(match)
    let card10 = acc.reportCard()
    #expect(card10.completedHumanMatches == 10)
    #expect(card10.hasEnoughData == true)
    #expect(card10.strongestCategory == .monetarySurrealism)
    #expect(card10.weakestCategory == .impossibleTransit)
    #expect(card10.loyaltyRateBps != nil)
    #expect(card10.holdRateBps != nil)
    #expect(card10.averagePickMilliseconds != nil)
    #expect(card10.postWinHoldRateBps != nil)
    #expect(card10.postLossShiftRateBps != nil)
  }

  @Test("Computer matches and auto-picked turns are strictly excluded from all stats")
  func excludesComputerMatchesAndAutoPicks() {
    var acc = PlayerStatsAccumulator()

    // Record 15 computer matches -> must be 100% ignored!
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

    // Record 1 human match with 1 manual turn and 2 auto-pick/nil turns
    let humanMatch = CompletedHumanMatchRecord(
      isComputerMatch: false,
      outcome: .youWon,
      endReason: .completed,
      yourTotalHalfPoints: 12,
      opponentTotalHalfPoints: 8,
      turns: [
        makeManualTurn(yourDelta: 4, opponentDelta: 0, latencyMs: 5_000),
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
          latencyMilliseconds: 20_000
        ),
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

  @Test("Comeback wins, close matches, speed buckets, and O(1) incremental vs batch equality")
  func comebackCloseGamesAndIncrementalEquality() throws {
    let comebackMatch = CompletedHumanMatchRecord(
      isComputerMatch: false,
      outcome: .youWon,
      endReason: .completed,
      yourTotalHalfPoints: 8,
      opponentTotalHalfPoints: 6,  // margin = 2 <= 4 (close match!)
      turns: [
        // Deficit reaches 6 - 0 = 6 >= 4 (comeback!)
        makeManualTurn(yourDelta: 0, opponentDelta: 4, latencyMs: 2_000),
        makeManualTurn(yourDelta: 0, opponentDelta: 2, latencyMs: 7_000),
        makeManualTurn(yourDelta: 4, opponentDelta: 0, latencyMs: 11_000),
        makeManualTurn(yourDelta: 4, opponentDelta: 0, latencyMs: 3_000),
      ]
    )
    let lossMatch = CompletedHumanMatchRecord(
      isComputerMatch: false,
      outcome: .opponentWon,
      endReason: .completed,
      yourTotalHalfPoints: 4,
      opponentTotalHalfPoints: 8,  // margin = 4 <= 4 (close match!)
      turns: [
        makeManualTurn(
          category: .parlorBureaucracy, yourDelta: 4, opponentDelta: 0, latencyMs: 4_000),
        makeManualTurn(
          category: .parlorBureaucracy, yourDelta: 0, opponentDelta: 4, latencyMs: 10_000),
        makeManualTurn(
          category: .parlorBureaucracy, yourDelta: 0, opponentDelta: 4, latencyMs: 10_001),
      ]
    )

    let matches = [comebackMatch, lossMatch]
    let batchSummary = PlayerStatsAggregator.buildSummary(from: matches)

    var incremental = PlayerStatsAccumulator()
    for m in matches {
      incremental.record(m)
      // Verify accumulator round-trips through Codable cleanly mid-stream
      let data = try JSONEncoder().encode(incremental)
      incremental = try JSONDecoder().decode(PlayerStatsAccumulator.self, from: data)
    }
    let incSummary = incremental.summary()

    #expect(incSummary == batchSummary)
    #expect(incSummary.closeMatches == 2)
    #expect(incSummary.closeMatchWins == 1)
    #expect(incSummary.comebackWins == 1)
    #expect(incSummary.expectedHalfPointsScored > 0)
    #expect(
      incSummary.halfPointsAboveExpected == incSummary.actualHalfPointsScored
        - incSummary.expectedHalfPointsScored)

    // Speed buckets check: lightning (<4000): 2000, 3000 (2); measured (4000...10000): 7000, 4000, 10000 (3); deliberate (>10000): 11000, 10001 (2)
    let byBucket = Dictionary(
      uniqueKeysWithValues: incSummary.speedBucketStats.map { ($0.bucket, $0) })
    #expect(byBucket[.lightning]?.turnsPlayed == 2)
    #expect(byBucket[.measured]?.turnsPlayed == 3)
    #expect(byBucket[.deliberate]?.turnsPlayed == 2)
  }
}
