public struct DebatePrompt: Codable, Hashable, Sendable, Identifiable {
  public let id: String
  public let headline: String
  public let detail: String

  public init(id: String, headline: String, detail: String) {
    self.id = id
    self.headline = headline
    self.detail = detail
  }
}

public enum DebatePrompts {
  public static let all: [DebatePrompt] = [
    DebatePrompt(
      id: "clockwork-tram",
      headline: "The Clockwork Tramway Strike",
      detail: "Automaton conductors demand Tuesdays off for existential maintenance."
    ),
    DebatePrompt(
      id: "mustard-tariff",
      headline: "Tariff on Imported Mustaches",
      detail: "Domestic waxers warn of a surrealist surplus at the docks."
    ),
    DebatePrompt(
      id: "zeppelins-over-opera",
      headline: "Midnight Zeppelin Berths",
      detail: "Should dirigibles moor to the municipal opera spire after curfew?"
    ),
    DebatePrompt(
      id: "telegraph-censorship",
      headline: "The Metaphorical Telegraph Act",
      detail: "Regulators propose taxing adverbs sent across provincial wires."
    ),
    DebatePrompt(
      id: "gold-standard-butter",
      headline: "Pegging Currency to Salted Butter",
      detail: "Economists split over whether churns can back the treasury."
    ),
    DebatePrompt(
      id: "monocle-subsidy",
      headline: "Universal Monocle Endowment",
      detail: "Critics argue one-eyed clarity leaves half the electorate squinting."
    ),
    DebatePrompt(
      id: "phantom-census",
      headline: "Counting Mirrors in the Census",
      detail: "Reflected citizens threaten to double representation in parlor districts."
    ),
    DebatePrompt(
      id: "espresso-ration",
      headline: "Parliamentary Espresso Ration",
      detail: "Filibusters now run on steam pressure rather than constitutional law."
    ),
    DebatePrompt(
      id: "umbrella-licensing",
      headline: "Compulsory Umbrella Signals",
      detail: "Pedestrians must indicate left turns with brass ferrule taps."
    ),
    DebatePrompt(
      id: "dream-zoning",
      headline: "Municipal Zoning for Daydreams",
      detail: "Industrialists want surrealist reveries confined to the harbor ward."
    ),
    DebatePrompt(
      id: "phonograph-ballot",
      headline: "Wax Cylinder Ballots",
      detail: "Voters may sing their preferences into the brass horn at noon."
    ),
    DebatePrompt(
      id: "pigeon-post",
      headline: "Abolishing the Pigeon Ministry",
      detail: "Carrier birds insist on diplomatic immunity for rooftop dispatches."
    ),
    DebatePrompt(
      id: "calendar-reform",
      headline: "The Thirteen-Month Compromise",
      detail: "Adding an extra Thursday in November to balance the municipal ledger."
    ),
    DebatePrompt(
      id: "gaslamp-curfew",
      headline: "Dimming the Boulevard Gaslamps",
      detail: "Poets petition for twilight; merchants demand full wattage."
    ),
  ]

  public static func draw(
    count: Int,
    using rng: inout some RandomNumberGenerator,
    from pool: [DebatePrompt] = all
  ) -> [DebatePrompt] {
    guard count > 0, !pool.isEmpty else { return [] }
    var result: [DebatePrompt] = []
    result.reserveCapacity(count)
    while result.count < count {
      var shuffled = pool
      shuffled.shuffle(using: &rng)
      let needed = min(shuffled.count, count - result.count)
      result.append(contentsOf: shuffled.prefix(needed))
    }
    return result
  }
}
