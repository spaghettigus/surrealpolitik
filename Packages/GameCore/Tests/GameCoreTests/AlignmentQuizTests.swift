import Foundation
import GameCore
import Testing

@Suite("AlignmentQuiz")
struct AlignmentQuizTests {
  @Test("Question bank meets per-category counts and distinct ideology choice invariants")
  func questionBankInvariants() {
    #expect(AlignmentQuiz.questions(for: .monetarySurrealism, count: 10).count >= 5)
    #expect(AlignmentQuiz.questions(for: .impossibleTransit, count: 10).count >= 5)
    #expect(AlignmentQuiz.questions(for: .publicSpectacle, count: 10).count >= 5)
    #expect(AlignmentQuiz.questions(for: .parlorBureaucracy, count: 10).count >= 3)
    #expect(AlignmentQuiz.questions(for: .celestialCustoms, count: 10).count >= 3)

    let allIDs = AlignmentQuiz.allQuestions.map(\.id)
    #expect(Set(allIDs).count == allIDs.count)

    for question in AlignmentQuiz.allQuestions {
      #expect(!question.prompt.isEmpty)
      #expect(question.choices.count >= 3 && question.choices.count <= 5)
      let ideologies = question.choices.map(\.ideology)
      #expect(Set(ideologies).count == ideologies.count)
      let choiceIDs = question.choices.map(\.id)
      #expect(Set(choiceIDs).count == choiceIDs.count)
    }
  }

  @Test("questions(for:count:) clamps bounds and returns deterministic order")
  func deterministicClamping() {
    let first3 = AlignmentQuiz.questions(for: .monetarySurrealism, count: 3)
    let repeat3 = AlignmentQuiz.questions(for: .monetarySurrealism, count: 3)
    #expect(first3 == repeat3)
    #expect(first3.count == 3)
    #expect(AlignmentQuiz.questions(for: .monetarySurrealism, count: 0).isEmpty)
    #expect(AlignmentQuiz.questions(for: .monetarySurrealism, count: -2).isEmpty)
    #expect(AlignmentQuiz.questions(for: .monetarySurrealism, count: 99).count == 5)
  }

  @Test(
    "computeBase tallies highest count, breaks ties by most recent answer, and falls back when empty"
  )
  func computeBaseDeterministicTally() {
    // Empty answers -> fallback
    #expect(AlignmentQuiz.computeBase(answers: []) == .moderate)
    #expect(AlignmentQuiz.computeBase(answers: [], fallback: .radical) == .radical)

    // Clear majority
    #expect(
      AlignmentQuiz.computeBase(answers: [.liberal, .conservative, .liberal]) == .liberal
    )

    // Tie broken by most recently chosen leader
    #expect(
      AlignmentQuiz.computeBase(answers: [.radical, .conservative]) == .conservative
    )
    #expect(
      AlignmentQuiz.computeBase(answers: [.conservative, .radical]) == .radical
    )
    #expect(
      AlignmentQuiz.computeBase(answers: [.radical, .liberal, .radical, .liberal]) == .liberal
    )
    #expect(
      AlignmentQuiz.computeBase(answers: [.liberal, .radical, .liberal, .radical]) == .radical
    )
  }

  @Test("computeProfile maps each category independently and falls back for unanswered categories")
  func computeProfileAcrossCategories() {
    let profile = AlignmentQuiz.computeProfile(
      answersByCategory: [
        .monetarySurrealism: [.radical, .radical, .moderate],
        .impossibleTransit: [.conservative, .reactionary],
        .publicSpectacle: [.liberal, .moderate, .liberal],
      ],
      defaultBase: .moderate
    )

    #expect(profile.base(for: .monetarySurrealism) == .radical)
    #expect(profile.base(for: .impossibleTransit) == .reactionary)
    #expect(profile.base(for: .publicSpectacle) == .liberal)
    #expect(profile.base(for: .parlorBureaucracy) == .moderate)
    #expect(profile.base(for: .celestialCustoms) == .moderate)
  }
}
