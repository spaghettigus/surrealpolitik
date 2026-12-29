import Foundation
import Testing

@testable import GameClient

@Suite("TurnDeadlineAnchor")
struct TurnDeadlineAnchorTests {
  @Test("Reveal delay anchors opensAt after receivedAt and closesAt after opensAt")
  func revealDelayAnchoring() {
    let base = ContinuousClock.now
    let deadline = TurnDeadlineAnchor.anchor(
      turnIndex: 2,
      receivedAt: base,
      opensInMs: 1_500,
      remainingMs: 15_000,
      limitMs: 15_000
    )

    #expect(deadline.turnIndex == 2)
    #expect(deadline.limitMs == 15_000)
    #expect(base.duration(to: deadline.opensAt) == .milliseconds(1_500))
    #expect(deadline.opensAt.duration(to: deadline.closesAt) == .milliseconds(15_000))
    #expect(base.duration(to: deadline.closesAt) == .milliseconds(16_500))

    // During reveal delay: not yet open, full 15 seconds remain.
    let midReveal = base.advanced(by: .milliseconds(750))
    #expect(!TurnDeadlineAnchor.isOpen(deadline, at: midReveal))
    #expect(!TurnDeadlineAnchor.isExpired(deadline, at: midReveal))
    #expect(TurnDeadlineAnchor.remainingWholeSeconds(deadline, at: midReveal) == 15)

    // At open instant: open, 15 seconds remain.
    let atOpen = base.advanced(by: .milliseconds(1_500))
    #expect(TurnDeadlineAnchor.isOpen(deadline, at: atOpen))
    #expect(TurnDeadlineAnchor.remainingWholeSeconds(deadline, at: atOpen) == 15)

    // 4.2s after open -> 10.8s left -> rounds up to 11 whole seconds.
    let midTurn = atOpen.advanced(by: .milliseconds(4_200))
    #expect(TurnDeadlineAnchor.remainingWholeSeconds(deadline, at: midTurn) == 11)

    // At and past close -> expired, 0 seconds.
    let atClose = base.advanced(by: .milliseconds(16_500))
    #expect(TurnDeadlineAnchor.isExpired(deadline, at: atClose))
    #expect(TurnDeadlineAnchor.remainingWholeSeconds(deadline, at: atClose) == 0)
  }

  @Test("Open turn with opensInMs == 0 anchors opensAt == receivedAt")
  func openTurnAnchoring() {
    let base = ContinuousClock.now
    let deadline = TurnDeadlineAnchor.anchor(
      turnIndex: 0,
      receivedAt: base,
      opensInMs: 0,
      remainingMs: 9_400,
      limitMs: 15_000
    )

    #expect(deadline.opensAt == base)
    #expect(base.duration(to: deadline.closesAt) == .milliseconds(9_400))
    #expect(TurnDeadlineAnchor.isOpen(deadline, at: base))
    #expect(TurnDeadlineAnchor.remainingWholeSeconds(deadline, at: base) == 10)
  }

  @Test("Snapshot re-anchoring replaces deadline from new arrival instant")
  func snapshotReanchoring() {
    let t0 = ContinuousClock.now
    let initial = TurnDeadlineAnchor.anchor(
      turnIndex: 3,
      receivedAt: t0,
      opensInMs: 0,
      remainingMs: 15_000,
      limitMs: 15_000
    )

    // Reconnect snapshot arrives 6s later with server reporting 8_500ms left.
    let t1 = t0.advanced(by: .seconds(6))
    let reanchored = TurnDeadlineAnchor.anchor(
      turnIndex: 3,
      receivedAt: t1,
      opensInMs: 0,
      remainingMs: 8_500,
      limitMs: 15_000
    )

    #expect(reanchored.opensAt == t1)
    #expect(t1.duration(to: reanchored.closesAt) == .milliseconds(8_500))
    #expect(reanchored.closesAt < initial.closesAt)
    #expect(TurnDeadlineAnchor.remainingWholeSeconds(reanchored, at: t1) == 9)
  }
}
