public enum TopicCategory: String, CaseIterable, Codable, CodingKeyRepresentable, Hashable,
  Sendable, Identifiable
{
  case monetarySurrealism
  case impossibleTransit
  case publicSpectacle
  case parlorBureaucracy
  case celestialCustoms

  public var id: String { rawValue }

  public var displayName: String {
    switch self {
    case .monetarySurrealism: "Monetary Surrealism"
    case .impossibleTransit: "Impossible Transit"
    case .publicSpectacle: "Public Spectacle"
    case .parlorBureaucracy: "Parlor Bureaucracy"
    case .celestialCustoms: "Celestial Customs"
    }
  }

  public var shortName: String {
    switch self {
    case .monetarySurrealism: "Monetary"
    case .impossibleTransit: "Transit"
    case .publicSpectacle: "Spectacle"
    case .parlorBureaucracy: "Bureaucracy"
    case .celestialCustoms: "Customs"
    }
  }
}

public struct CategoryBaseProfile: Codable, Hashable, Sendable {
  public let bases: [TopicCategory: Ideology]
  public let defaultBase: Ideology

  public init(bases: [TopicCategory: Ideology], defaultBase: Ideology = .moderate) {
    self.bases = bases
    self.defaultBase = defaultBase
  }

  public static func uniform(_ ideology: Ideology) -> CategoryBaseProfile {
    let mapping = Dictionary(
      uniqueKeysWithValues: TopicCategory.allCases.map { ($0, ideology) }
    )
    return CategoryBaseProfile(bases: mapping, defaultBase: ideology)
  }

  public func base(for category: TopicCategory) -> Ideology {
    bases[category] ?? defaultBase
  }
}

public struct TopicBlock: Codable, Hashable, Sendable, Identifiable {
  public let category: TopicCategory
  public let prompts: [DebatePrompt]

  public var id: TopicCategory { category }

  public init(category: TopicCategory, prompts: [DebatePrompt]) {
    self.category = category
    self.prompts = prompts
  }
}

public struct TopicSchedule: Codable, Hashable, Sendable {
  public let blocks: [TopicBlock]
  public let suddenDeathCategory: TopicCategory
  public let suddenDeathPrompts: [DebatePrompt]

  public init(
    blocks: [TopicBlock],
    suddenDeathCategory: TopicCategory,
    suddenDeathPrompts: [DebatePrompt]
  ) {
    self.blocks = blocks
    self.suddenDeathCategory = suddenDeathCategory
    self.suddenDeathPrompts = suddenDeathPrompts
  }

  public var standardTurnCount: Int {
    blocks.reduce(0) { $0 + $1.prompts.count }
  }

  public var allStandardPrompts: [DebatePrompt] {
    blocks.flatMap(\.prompts)
  }

  public func category(forTurn turnIndex: Int, isSuddenDeath: Bool = false) -> TopicCategory {
    if isSuddenDeath {
      return suddenDeathCategory
    }
    guard let position = questionPosition(forTurn: turnIndex) else {
      return suddenDeathCategory
    }
    return blocks[position.blockIndex].category
  }

  public func prompt(
    forTurn turnIndex: Int,
    isSuddenDeath: Bool,
    standardTurns: Int? = nil
  ) -> DebatePrompt? {
    guard turnIndex >= 0 else { return nil }
    if isSuddenDeath {
      let baseIndex = standardTurns ?? standardTurnCount
      let suddenDeathIndex = turnIndex - baseIndex
      guard suddenDeathPrompts.indices.contains(suddenDeathIndex) else {
        return nil
      }
      return suddenDeathPrompts[suddenDeathIndex]
    }
    guard let position = questionPosition(forTurn: turnIndex) else {
      return nil
    }
    return blocks[position.blockIndex].prompts[position.questionIndex]
  }

  public func prompt(forTurn turnIndex: Int) -> DebatePrompt? {
    prompt(forTurn: turnIndex, isSuddenDeath: turnIndex >= standardTurnCount)
  }

  public func questionPosition(
    forTurn turnIndex: Int
  ) -> (blockIndex: Int, questionIndex: Int, questionsInBlock: Int)? {
    guard turnIndex >= 0 else { return nil }
    var remaining = turnIndex
    for (blockIndex, block) in blocks.enumerated() {
      if remaining < block.prompts.count {
        return (
          blockIndex: blockIndex,
          questionIndex: remaining,
          questionsInBlock: block.prompts.count
        )
      }
      remaining -= block.prompts.count
    }
    return nil
  }

  public func upcomingCategory(
    afterTurn turnIndex: Int
  ) -> (category: TopicCategory, turnsUntilStart: Int)? {
    guard let position = questionPosition(forTurn: turnIndex) else {
      return nil
    }
    let nextNonEmptyBlock = blocks.dropFirst(position.blockIndex + 1).first { !$0.prompts.isEmpty }
    guard let nextBlock = nextNonEmptyBlock else {
      return nil
    }
    return (
      category: nextBlock.category,
      turnsUntilStart: position.questionsInBlock - position.questionIndex
    )
  }

  public func turnsRemainingInCurrentCategory(atTurn turnIndex: Int) -> Int {
    guard let position = questionPosition(forTurn: turnIndex) else {
      return 1
    }
    return position.questionsInBlock - position.questionIndex
  }
}
