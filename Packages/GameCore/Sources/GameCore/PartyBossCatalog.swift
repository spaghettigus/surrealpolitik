import Foundation

/// Event key used to select a reactive, in-character satirical quip from a Party Boss across
/// Party HQ, Party Reveal, Match Result, Pass Claim, and Election milestones.
public enum PartyBossQuipEvent: String, CaseIterable, Codable, Hashable, Sendable {
  /// Greeting inside Party Headquarters.
  case hq
  /// Boastful rallying cry when the party leads or scores big.
  case brag
  /// Defensive tirade triggered by the Boss's petty combustion trigger.
  case meltdown
  /// Petty society-page gossip aimed at a rival or secret confidant.
  case gossip
  /// Admission welcome on Party Reveal.
  case welcome
  /// Post-match celebration after a win.
  case win
  /// Post-match spin after a defeat.
  case loss
  /// Post-match euphoria after a 100% Poll Sweep or Mathematical KO.
  case sweep
  /// Post-match glee after toppling a higher-ranked party.
  case upset
  /// Post-match scolding after a Flip-Flop betrayal on a shuttered slice.
  case flipFlop
  /// Post-match dare when Double Down / REALPOLITIK is on the table.
  case doubleDown
  /// Brief celebratory telegram when the player claims an Election Pass reward.
  case passClaim
  /// Rallying pep talk when the party trails in the Electoral College.
  case trailing
}

/// Kind of curated 1920s Front-Page Gazette headline shown when two specific parties collide.
public enum PartyMatchupBannerKind: String, CaseIterable, Codable, Hashable, Sendable {
  case rivalGrudge
  case awkwardFriends
}

/// Curated satirical match-found headline for one of the 10 canon Ballyhoo party rivalries or
/// awkward secret friendships.
public struct PartyMatchupBanner: Codable, Hashable, Sendable, Identifiable {
  public let id: String
  public let partyAId: String
  public let partyBId: String
  public let kind: PartyMatchupBannerKind
  public let kicker: String
  public let headline: String
  public let subhead: String

  public init(
    id: String,
    partyAId: String,
    partyBId: String,
    kind: PartyMatchupBannerKind,
    kicker: String,
    headline: String,
    subhead: String
  ) {
    self.id = id
    self.partyAId = partyAId
    self.partyBId = partyBId
    self.kind = kind
    self.kicker = kicker
    self.headline = headline
    self.subhead = subhead
  }

  public func matches(_ firstPartyId: String, _ secondPartyId: String) -> Bool {
    (partyAId == firstPartyId && partyBId == secondPartyId)
      || (partyAId == secondPartyId && partyBId == firstPartyId)
  }
}

/// Canonical definition of one of the 8 Ballyhoo Party Bosses rendered live through `AvatarView`.
public struct PartyBoss: Codable, Hashable, Sendable, Identifiable {
  public var id: String { partyId }
  public let partyId: String
  public let name: String
  public let shortName: String
  public let epithet: String
  public let headquartersName: String
  public let confidantPartyId: String
  public let confidantSummary: String
  public let rivalPartyId: String
  public let rivalSummary: String
  public let combustionTrigger: String
  public let backstory: String
  public let look: CandidateLook
  public let preferredStageThemeId: String
  public let quips: [PartyBossQuipEvent: String]

  public init(
    partyId: String,
    name: String,
    shortName: String,
    epithet: String,
    headquartersName: String,
    confidantPartyId: String,
    confidantSummary: String,
    rivalPartyId: String,
    rivalSummary: String,
    combustionTrigger: String,
    backstory: String,
    look: CandidateLook,
    preferredStageThemeId: String,
    quips: [PartyBossQuipEvent: String]
  ) {
    self.partyId = partyId
    self.name = name
    self.shortName = shortName
    self.epithet = epithet
    self.headquartersName = headquartersName
    self.confidantPartyId = confidantPartyId
    self.confidantSummary = confidantSummary
    self.rivalPartyId = rivalPartyId
    self.rivalSummary = rivalSummary
    self.combustionTrigger = combustionTrigger
    self.backstory = backstory
    self.look = look
    self.preferredStageThemeId = preferredStageThemeId
    self.quips = quips
  }

  /// Deterministic quip lookup with safe fallback to `.hq`.
  public func quip(for event: PartyBossQuipEvent) -> String {
    quips[event] ?? quips[.hq] ?? "Take the floor and keep the presses warm."
  }

  /// The 4 rotating HQ tap-bubble beats (`hq` -> `brag` -> `meltdown` -> `gossip`).
  public static let hqCycleEvents: [PartyBossQuipEvent] = [.hq, .brag, .meltdown, .gossip]
}

/// Authoritative catalog of the 8 Political Party Bosses of The Gilded Republic of Ballyhoo and
/// the 10 curated Rival Grudge / Awkward Friends match-found banners.
public enum PartyBossCatalog {
  public static let worldName = "The Gilded Republic of Ballyhoo"
  public static let capitalName = "Port Flimflam"
  public static let chamberName = "The Grand Spittoon"
  public static let season1ArcTitle = "The Great Molasses Election"

  // MARK: - The 8 Party Bosses

  public static let chappelleGroans: PartyBoss = {
    var look = CandidateLook(
      head: "octopus",
      arms: "tentacles",
      legs: "coils",
      body: "octopus_ruff",
      outfit: "velvet_cape",
      hair: "none",
      hat: "opera_plume",
      glasses: "cat_eye",
      lapel: "carnation",
      silkColor: AccessoryPalette.vermilion.rawValue,
      bodyBuild: CandidateBodyBuild.classic.rawValue
    )
    look.setValue("octopus_frills", for: .ears)
    look.setValue("vaudeville_starlet", for: .eyes)
    look.setValue("octopus_snub", for: .nose)
    look.setValue("octopus_tentacles", for: .mouth)
    look.setEmoteValue("grand_encore", for: .celebration)
    look.setEmoteValue("dramatic_faint", for: .reaction)
    look.setEmoteValue("cape_flourish_waltz", for: .dance)
    return PartyBoss(
      partyId: PoliticalPartyCatalog.witchesAndStitchesID,
      name: "Chappelle Groans",
      shortName: "Boss Groans",
      epithet: "The Eight-Armed Aria of the Public Purse",
      headquartersName: "Pier Nine Sewing Parlour",
      confidantPartyId: PoliticalPartyCatalog.taurineThicknecksID,
      confidantSummary:
        "Both want Land and Industry seized root and branch, and every Thursday they silently judge other people's hedges from a rented rowboat.",
      rivalPartyId: PoliticalPartyCatalog.cryptoKeepersID,
      rivalSummary: "Radical against Reactionary on Taxes and Transit.",
      combustionTrigger:
        "The collection of tiny European teaspoons includes one from a Port Flimflam souvenir kiosk, stamped MADE LOCALLY.",
      backstory:
        "Chappelle vowed to nationalize Pier Nine after a private tram charged them eight fares, one per tentacle. They demand public power, public soil, and a public fainting couch while stirring coven tea with a spoon from Vienna that came from beside the Sinking Courthouse.",
      look: look,
      preferredStageThemeId: StageCatalog.midnightGrandOperaId,
      quips: [
        .hq: "Wipe your feet, comrade, all of them.",
        .brag: "The trams are yours, the dynamos are yours, the applause is mine!",
        .meltdown: "It IS a Viennese spoon, and Vienna may simply have moved!",
        .gossip: "Yeffery's private tram has one seat, and a hatbox is sitting in it.",
        .welcome: "Grab a thimble and a pamphlet; the public purse is finally in eight good hands.",
        .win: "Splendid! Send the tycoons an invoice for the ink we spent beating them.",
        .loss: "A temporary setback. The private tram lobby clearly bribed the lectern.",
        .sweep: "A total sweep! Ring the factory whistle and fetch the ceremonial fainting couch!",
        .upset: "Toppled the bigwigs! Wait until they see the fare hike on their humble pie!",
        .flipFlop: "You flipped on a shuttered wedge? Even an octopus keeps its arms straight.",
        .doubleDown: "Double the stakes and make them pay eight fares for the rematch!",
        .passClaim: "Fresh regalia stamped! Wear it boldly so the parlour sees our budget.",
        .trailing: "Never mind the standings; the hedges are trimmed and our rowboat turns fast.",
      ]
    )
  }()

  public static let busterSlutes: PartyBoss = {
    var look = CandidateLook(
      head: "boar",
      arms: "claws",
      legs: "spats",
      body: "boar_ruff",
      outfit: "morning_coat",
      hair: "none",
      hat: "bowler",
      glasses: "none",
      lapel: "gilded_gavel",
      silkColor: AccessoryPalette.emerald.rawValue,
      bodyBuild: CandidateBodyBuild.stout.rawValue
    )
    look.setValue("bear_ears", for: .ears)
    look.setValue("fleischer_pie", for: .eyes)
    look.setValue("bear_snout", for: .nose)
    look.setValue("boar_tusks", for: .mouth)
    look.setEmoteValue("inaugural_salute", for: .celebration)
    look.setEmoteValue("steam_kettle", for: .reaction)
    look.setEmoteValue("ragtime_strut", for: .dance)
    return PartyBoss(
      partyId: PoliticalPartyCatalog.taurineThicknecksID,
      name: "Buster Slutes",
      shortName: "Boss Slutes",
      epithet: "Warden of the Wilderness, Bellower at the Gate",
      headquartersName: "The Harbor Gatehouse",
      confidantPartyId: PoliticalPartyCatalog.prairiePansiesID,
      confidantSummary:
        "They agree on public Transit, Power, and Health, and trade pickle recipes in sealed envelopes while calling the other's adequate.",
      rivalPartyId: PoliticalPartyCatalog.honestHairplugsID,
      rivalSummary: "Taxes and Health: Buster wants the clinic funded, Mantis wants a receipt.",
      combustionTrigger:
        "The blue ribbon on Buster's wall is for a prize turkey that was never entered, never judged, and possibly a large hen.",
      backstory:
        "Buster once wrestled a steam shovel to save a meadow, and the meadow has never asked them to stop mentioning it. They want forests for all, doctors for all, and a very sturdy gate at the harbor with the blue ribbon lit by two lamps.",
      look: look,
      preferredStageThemeId: StageCatalog.parlorEmeraldId,
      quips: [
        .hq: "Come in, and mind the turkey ribbon!",
        .brag: "Every acre saved, every cough treated, and the gate stays LATCHED!",
        .meltdown: "That bird was a turkey in every way that matters!",
        .gossip: "Mantis buys floor wax by the barrel, and Mantis rents a room with carpet.",
        .welcome: "Good grip! Stand straight, fund the clinic, and keep one shoulder on the gate.",
        .win: "Ha! Sent them packing like that steam shovel back at the meadow!",
        .loss: "Shake it off. Even a champion hen drops a feather before the fair.",
        .sweep: "Cleared the whole pasture! Two extra lamps on the blue ribbon tonight!",
        .upset: "Knocked down a frontrunner! That calls for a jar of my adequate pickles!",
        .flipFlop: "Never bolt across a shuttered fence! Hold your ground next ballot.",
        .doubleDown: "Latch the gate and double the wager; they are already sweating!",
        .passClaim: "Sturdy kit, freshly stamped! Put it to work at the podium.",
        .trailing: "We are behind on paper, not in spine. Wrestle the next shovel and climb!",
      ]
    )
  }()

  public static let mantisTopbottom: PartyBoss = {
    var look = CandidateLook(
      head: "human",
      arms: "white_gloves",
      legs: "spats",
      body: "pleated_ascot",
      outfit: "morning_coat",
      hair: "none",
      hat: "homburg",
      glasses: "brass_pince_nez",
      lapel: "carnation",
      silkColor: AccessoryPalette.cobalt.rawValue,
      bodyBuild: CandidateBodyBuild.lanky.rawValue
    )
    look.setValue("human_ears", for: .ears)
    look.setValue("vanity_heavy", for: .eyes)
    look.setValue("human_bulbous", for: .nose)
    look.setValue("gold_smirk", for: .mouth)
    look.setEmoteValue("hat_flourish", for: .celebration)
    look.setEmoteValue("monocle_pop", for: .reaction)
    look.setEmoteValue("gentle_sway", for: .dance)
    return PartyBoss(
      partyId: PoliticalPartyCatalog.honestHairplugsID,
      name: "Mantis Topbottom",
      shortName: "Boss Topbottom",
      epithet: "The Gleaming Dome of Reasonable Doubt",
      headquartersName: "The Commission Reading Room",
      confidantPartyId: PoliticalPartyCatalog.cryptoKeepersID,
      confidantSummary:
        "Free Speech, hands off Power, and a shared horror of paying for anyone's tonsils. They meet monthly to compare shoe shine and lie about who won.",
      rivalPartyId: PoliticalPartyCatalog.taurineThicknecksID,
      rivalSummary: "Health and Taxes, plus Buster's habit of wanting all the land at once.",
      combustionTrigger:
        "The famous dome is not naturally radiant. It is two coats of ballroom floor wax.",
      backstory:
        "Mantis founded the Honest Hairplugs on candor, moderation, and a homburg that never comes off in direct sunlight. Their parlor debates run nine hours and conclude that much may be said. During the Molasses Tide a fly landed on the dome and has not been able to leave.",
      look: look,
      preferredStageThemeId: StageCatalog.standardBroadsheetId,
      quips: [
        .hq: "Welcome, sit anywhere sensible.",
        .brag: "Speak freely, plug in freely, and pay your own doctor!",
        .meltdown: "That is a NATURAL gleam, and I have affidavits!",
        .gossip: "Buster's prize turkey clucks, and I shall say no more.",
        .welcome: "A most balanced choice. Sign the ledger and avoid pointing directly at lamps.",
        .win: "Measured, poised, and thoroughly notarized. Much can be said for victory.",
        .loss: "On the one hand we lost; on the other hand, we kept our composure intact.",
        .sweep: "A unanimous committee report! Polish the homburg and archive the minutes!",
        .upset: "Outmaneuvered the frontrunner without raising our voice a single decibel.",
        .flipFlop: "Reversing on a shuttered wedge looks erratic. Submit an addendum next time.",
        .doubleDown: "If you feel certain, double the motion and let the minutes reflect it.",
        .passClaim: "Impeccable tailoring stamped and filed. Most sensible.",
        .trailing: "The polls wobble, yet moderation endures. Steady the subcommittee.",
      ]
    )
  }()

  public static let wolfusDickus: PartyBoss = {
    var look = CandidateLook(
      head: "boar",
      arms: "white_gloves",
      legs: "spats",
      body: "boar_ruff",
      outfit: "morning_coat",
      hair: "none",
      hat: "top_hat",
      glasses: "none",
      lapel: "presidential_sash",
      silkColor: AccessoryPalette.gold.rawValue,
      bodyBuild: CandidateBodyBuild.stout.rawValue
    )
    look.setValue("boar_ears", for: .ears)
    look.setValue("tammany_schemer", for: .eyes)
    look.setValue("boar_snout", for: .nose)
    look.setValue("cigar_smirk", for: .mouth)
    look.setEmoteValue("champagne_pop", for: .celebration)
    look.setEmoteValue("monocle_shatter", for: .reaction)
    look.setEmoteValue("ballot_stuff_shuffle", for: .dance)
    return PartyBoss(
      partyId: PoliticalPartyCatalog.bleachedBrassID,
      name: "Wolfus Dickus",
      shortName: "Boss Dickus",
      epithet: "Grand Gavel of the Machine, Keeper of the Wandering Whisker",
      headquartersName: "The Tilting Courthouse Back Room",
      confidantPartyId: PoliticalPartyCatalog.eyesWideShutID,
      confidantSummary:
        "Both keep Land in old hands, Speech on a short leash, and Power well upstairs. They dine behind a screen and check one another's faces for slippage.",
      rivalPartyId: PoliticalPartyCatalog.witchesAndStitchesID,
      rivalSummary:
        "Power: Wolfus wants one hand on the switch, Chappelle wants it handed to the public.",
      combustionTrigger: "The left sideburn migrates. It was an inch lower on Monday.",
      backstory:
        "Wolfus runs the ward machine with open borders, cheap trams, free bandages, and zero second opinions. Every newcomer at the docks receives a sandwich, a ballot, and instructions. Since the Sinking Courthouse tilted, Wolfus insists the sideburn is level and the masonry slipped.",
      look: look,
      preferredStageThemeId: StageCatalog.midnightGrandOperaId,
      quips: [
        .hq: "You're family now, and family votes early.",
        .brag: "Trams for all, bandages for all, and the gavel for ME!",
        .meltdown: "Who moved my sideburn? SEAL THE BUILDING!",
        .gossip: "Tuckerson's bow tie clicks when they swallow.",
        .welcome: "Have a dock sandwich, take your ballot, and never ask who greased the press.",
        .win: "That's the ward machine humming! Hand the reporters another sandwich.",
        .loss: "Recount the third precinct! Clearly the building tilted onto our tally.",
        .sweep: "Total blowout! Send the brass band down to Pier Nine and double the cigars!",
        .upset: "Look at that upset! The big shots forgot who owns the switches!",
        .flipFlop: "Never flip-flop in public! Do your switching quietly behind the screen.",
        .doubleDown: "Go Double Down! The house always collects when the gavel drops!",
        .passClaim: "Stamped in brass! Look sharp, the precinct captains are watching.",
        .trailing: "Behind in the count? Nonsense, we haven't opened the back-room ballot box yet.",
      ]
    )
  }()

  public static let tuckersonCuckerson: PartyBoss = {
    var look = CandidateLook(
      head: "vulture",
      arms: "feathered_claws",
      legs: "talons",
      body: "vulture_ruff",
      outfit: "opera_tux",
      hair: "none",
      hat: "gilded_fez",
      glasses: "round_shades",
      lapel: "brass_key",
      silkColor: AccessoryPalette.plum.rawValue,
      bodyBuild: CandidateBodyBuild.lanky.rawValue
    )
    look.setValue("vulture_tufts", for: .ears)
    look.setValue("tammany_schemer", for: .eyes)
    look.setValue("vulture_beak", for: .nose)
    look.setValue("magnate_grin", for: .mouth)
    look.setEmoteValue("vaudeville_cane_bow", for: .celebration)
    look.setEmoteValue("classic_gasp", for: .reaction)
    look.setEmoteValue("speakeasy_shimmy", for: .dance)
    return PartyBoss(
      partyId: PoliticalPartyCatalog.eyesWideShutID,
      name: "Tuckerson Cuckerson",
      shortName: "Boss Cuckerson",
      epithet: "High Hush of the Black-Tie Crypt",
      headquartersName: "The Subterranean Crypt",
      confidantPartyId: PoliticalPartyCatalog.bleachedBrassID,
      confidantSummary:
        "Conservative soil, a firm grip on Power, and a mutual belief that the public talks too much. Their secret handshake is so secret that neither will go first.",
      rivalPartyId: PoliticalPartyCatalog.cryptoKeepersID,
      rivalSummary:
        "Speech and Borders: Tuckerson bolts the door and the mouth, Yeffery sells tickets to both.",
      combustionTrigger: "The bow tie is a clip-on.",
      backstory:
        "Tuckerson presides over the Subterranean Crypt, where members swear never to speak of anything, including lunch. They oppose loose talk, loose borders, and loose neckwear. The third position grew awkward when the tie fell into the punch before forty masked notaries.",
      look: look,
      preferredStageThemeId: StageCatalog.midnightGrandOperaId,
      quips: [
        .hq: "You were never here, so do sign the guest book.",
        .brag: "The gates are shut, the lips are sealed, and I am thrilled in silence!",
        .meltdown: "It is HAND-TIED, by a hand at the factory!",
        .gossip: "Wolfus glues that sideburn nightly, never in the same place.",
        .welcome: "Lower your voice, adjust your collar, and forget the staircase you used.",
        .win: "Quietly triumphant. Let us celebrate with forty seconds of stern nodding.",
        .loss: "Strike the minutes. Officially, that debate occurred in another municipality.",
        .sweep: "Utterly silenced them! Not a syllable survived the Crypt's gavel!",
        .upset: "A clandestine upset! The notaries are applauding behind their handkerchiefs!",
        .flipFlop: "Loose footing on a shuttered wedge? Tighten the bolt at once.",
        .doubleDown:
          "Double the silence, double the stakes, and keep your collar clipped straight.",
        .passClaim: "Discreetly stamped into your wardrobe. Speak of it to no one.",
        .trailing: "Let the loud parties celebrate early; the Crypt prefers to emerge last.",
      ]
    )
  }()

  public static let ingallsMilderer: PartyBoss = {
    var look = CandidateLook(
      head: "equine",
      arms: "white_gloves",
      legs: "spats",
      body: "pleated_ascot",
      outfit: "brass_vest",
      hair: "slicked_part",
      hat: "straw_boater",
      glasses: "none",
      lapel: "carnation",
      silkColor: AccessoryPalette.emerald.rawValue,
      bodyBuild: CandidateBodyBuild.classic.rawValue
    )
    look.setValue("donkey_ears", for: .ears)
    look.setValue("fleischer_pie", for: .eyes)
    look.setValue("equine_nostrils", for: .nose)
    look.setValue("donkey_buck", for: .mouth)
    look.setEmoteValue("classic_bow", for: .celebration)
    look.setEmoteValue("classic_gasp", for: .reaction)
    look.setEmoteValue("charleston", for: .dance)
    return PartyBoss(
      partyId: PoliticalPartyCatalog.prairiePansiesID,
      name: "Ingalls Milderer",
      shortName: "Boss Milderer",
      epithet: "The Unsalted Conscience of the Prairie",
      headquartersName: "The Plain-Bread Porch",
      confidantPartyId: PoliticalPartyCatalog.witchesAndStitchesID,
      confidantSummary:
        "Both would tax a fortune until it squeaks and see Health cared for. They swap seed packets by moonlight and deny gardening together.",
      rivalPartyId: PoliticalPartyCatalog.bleachedBrassID,
      rivalSummary:
        "Borders, Power, and Taxes: Ingalls wants the gate barred and the rich billed, Wolfus wants the docks busy and the rich seated.",
      combustionTrigger:
        "Ingalls preaches that salted butter is a moral collapse, and keeps a crock of it under the porch.",
      backstory:
        "Ingalls rode into Port Flimflam on a plan to soak the millionaires, hush the saloons' language, and send the next boat home. Their sermons on plain living have moved thousands. A dog at Pier Nine has moved the butter crock twice and is wanted for questioning.",
      look: look,
      preferredStageThemeId: StageCatalog.parlorEmeraldId,
      quips: [
        .hq: "Sit down, there's bread, and it's plain.",
        .brag: "The millionaires are paying and the language is CLEAN!",
        .meltdown: "That butter was salted by persons unknown!",
        .gossip: "Chappelle's Viennese spoon has a price sticker on the back.",
        .welcome: "Welcome to the porch! Keep your tongue tidy and bill the tycoons promptly.",
        .win: "Clean rhetoric and a clean ledger! Plain bread tastes sweeter after a win.",
        .loss: "Mind your language after a defeat; we shall tax their pride next round.",
        .sweep: "A wholesome landslide! Not one swear word and not one untaxed nickel left!",
        .upset: "Humbled the high-rollers! Even the Pier Nine dog is barking applause!",
        .flipFlop: "Flip-flopping on a shuttered wedge is nearly as improper as salted cream.",
        .doubleDown: "Stand tall, double the wager, and bill the wealthy double too!",
        .passClaim: "Stamped neat and proper! Nothing flashy, just good honest presswork.",
        .trailing: "The prairie endured droughts worse than this tally. Keep billing the rich.",
      ]
    )
  }()

  public static let yefferyBozos: PartyBoss = {
    var look = CandidateLook(
      head: "elephant",
      arms: "mechanical",
      legs: "pistons",
      body: "elephant_ruff",
      outfit: "brass_vest",
      hair: "none",
      hat: "top_hat",
      glasses: "aviator_goggles",
      lapel: "brass_monocle_fob",
      silkColor: AccessoryPalette.gold.rawValue,
      bodyBuild: CandidateBodyBuild.stout.rawValue
    )
    look.setValue("elephant_fans", for: .ears)
    look.setValue("unhinged_dada", for: .eyes)
    look.setValue("elephant_trunk", for: .nose)
    look.setValue("gold_smirk", for: .mouth)
    look.setEmoteValue("victorious_cakewalk", for: .celebration)
    look.setEmoteValue("monocle_pop", for: .reaction)
    look.setEmoteValue("filibuster_rant", for: .dance)
    return PartyBoss(
      partyId: PoliticalPartyCatalog.cryptoKeepersID,
      name: "Yeffery Bozos",
      shortName: "Boss Bozos",
      epithet: "Emperor of Parcels, Liberator of Luggage",
      headquartersName: "The Forty-Suitcase Express Depot",
      confidantPartyId: PoliticalPartyCatalog.honestHairplugsID,
      confidantSummary:
        "Say what you like, plug in where you like, and buy your own splint. They exchange hat brushes and call it a summit.",
      rivalPartyId: PoliticalPartyCatalog.witchesAndStitchesID,
      rivalSummary:
        "Transit: Yeffery would sell you the sidewalk, Chappelle would give you the tram.",
      combustionTrigger:
        "Suitcase #14 holds gin, and the gin has another gentleman's initials on it.",
      backstory:
        "Yeffery abolished their own taxes in principle and then in practice, welcoming all comers provided they tip. They own forty identical suitcases to confuse inspectors, creditors, and themself. When the Mayor's Runaway Balloon passed overhead, they offered to rescue it for a monthly fee.",
      look: look,
      preferredStageThemeId: StageCatalog.standardBroadsheetId,
      quips: [
        .hq: "Welcome, the chair is free for the first minute.",
        .brag: "No tax, no fare, no gag, and no refunds!",
        .meltdown: "STEP AWAY FROM SUITCASE FOURTEEN!",
        .gossip: "Ingalls has butter breath, and it's the expensive kind.",
        .welcome: "Step right up! Membership is free, chairs are metered, and tips are brisk.",
        .win: "Pure profit! Send the loser a monthly subscription to our victory speeches!",
        .loss: "Write it off as depreciation and invoice the stagehands for the lighting.",
        .sweep: "Monopolized the entire floor! Even the sidewalk is toll-only tonight!",
        .upset: "Short-sold the frontrunner and cleared a fortune in Electoral Votes!",
        .flipFlop: "Never pay a 1% flip-flop tax! Always read the fine print on the dial.",
        .doubleDown: "Leverage up! Double Down is just compound interest with trumpets!",
        .passClaim: "Asset acquired, zero shipping fee! Keep the receipt away from Suitcase #14.",
        .trailing: "We are not trailing, we are offering a ground-floor entry price!",
      ]
    )
  }()

  public static let sabrintaCarpetbags: PartyBoss = {
    var look = CandidateLook(
      head: "human",
      arms: "white_gloves",
      legs: "spats",
      body: "velvet_bow",
      outfit: "velvet_cape",
      hair: "none",
      hat: "giant_head_bow",
      glasses: "none",
      lapel: "flip_flop_pinwheel",
      silkColor: AccessoryPalette.vermilion.rawValue,
      bodyBuild: CandidateBodyBuild.lanky.rawValue
    )
    look.setValue("clockwork_antlers", for: .ears)
    look.setValue("unhinged_dada", for: .eyes)
    look.setValue("gramophone_horn", for: .nose)
    look.setValue("magnate_grin", for: .mouth)
    look.setEmoteValue("champagne_pop", for: .celebration)
    look.setEmoteValue("steam_kettle", for: .reaction)
    look.setEmoteValue("filibuster_rant", for: .dance)
    return PartyBoss(
      partyId: PoliticalPartyCatalog.hornedUpID,
      name: "Sabrinta Carpetbags",
      shortName: "Boss Carpetbags",
      epithet: "Her Own Caucus, Majority and Riot",
      headquartersName: "The Brass-Horn Carpetbag Saloon",
      confidantPartyId: PoliticalPartyCatalog.witchesAndStitchesID,
      confidantSummary:
        "On whichever mornings Sabrinta wakes up radical, they share a cape brush and a suspicion that the other one sheds.",
      rivalPartyId: PoliticalPartyCatalog.eyesWideShutID,
      rivalSummary: "Speech: Sabrinta has a gramophone horn and Tuckerson has a vow of silence.",
      combustionTrigger:
        "The distinguished elbow patches are store-bought, and one still has the tag.",
      backstory:
        "Sabrinta has held every position on every arena, twice before luncheon. They entered the Grand Spittoon with clockwork antlers, a giant bow, and a carpet bag containing three platforms and a ham. The scholarly elbows were acquired later for 35 Pearls.",
      look: look,
      preferredStageThemeId: StageCatalog.parlorEmeraldId,
      quips: [
        .hq: "Join today, we may be something else tomorrow!",
        .brag: "I was for it, against it, and NOW I've WON!",
        .meltdown: "These elbows were EARNED in a very short time!",
        .gossip: "Yeffery counts the gin every night and gets a new number.",
        .welcome: "Grab a horn and a ham! Our platform shifts by lunch and twice by tea!",
        .win: "Victory! I drafted three celebratory manifestos and they all contradict!",
        .loss: "Marvelous! Now we can pivot loudly and pretend we backed the opposite!",
        .sweep: "Total riot at the Spittoon! Blast the horn until the chandeliers rattle!",
        .upset: "Chaos beats pedigree! Every frontrunner fears a carpetbag full of surprises!",
        .flipFlop: "A flip-flop? Please, we call that agile mid-sentence reinvention!",
        .doubleDown: "Triple the horn volume and hit Double Down before we change our minds!",
        .passClaim: "Ooh, shiny new gear! Tuck the price tag in better than I did!",
        .trailing: "Last place today, surprise coalition tomorrow! Never let them guess!",
      ]
    )
  }()

  public static let all: [PartyBoss] = [
    chappelleGroans,
    busterSlutes,
    mantisTopbottom,
    wolfusDickus,
    tuckersonCuckerson,
    ingallsMilderer,
    yefferyBozos,
    sabrintaCarpetbags,
  ]

  public static func boss(forPartyId partyId: String) -> PartyBoss {
    all.first { $0.partyId == partyId } ?? wolfusDickus
  }

  public static func boss(for party: PoliticalParty) -> PartyBoss {
    boss(forPartyId: party.id)
  }

  // MARK: - 10 Curated Match-Found Banners (6 Rival Grudges + 4 Awkward Friends)

  public static let matchupBanners: [PartyMatchupBanner] = [
    // 6 Rival Grudges
    PartyMatchupBanner(
      id: "grudge_groans_bozos",
      partyAId: PoliticalPartyCatalog.witchesAndStitchesID,
      partyBId: PoliticalPartyCatalog.cryptoKeepersID,
      kind: .rivalGrudge,
      kicker: "RIVAL GRUDGE · GROANS V. BOZOS",
      headline: "TEASPOON MEETS SUITCASE!",
      subhead: "Who Pays the Tram Fare?"
    ),
    PartyMatchupBanner(
      id: "grudge_slutes_topbottom",
      partyAId: PoliticalPartyCatalog.taurineThicknecksID,
      partyBId: PoliticalPartyCatalog.honestHairplugsID,
      kind: .rivalGrudge,
      kicker: "RIVAL GRUDGE · SLUTES V. TOPBOTTOM",
      headline: "BEAR POKES DOME!",
      subhead: "Clinic Bill Still Unpaid"
    ),
    PartyMatchupBanner(
      id: "grudge_dickus_groans",
      partyAId: PoliticalPartyCatalog.bleachedBrassID,
      partyBId: PoliticalPartyCatalog.witchesAndStitchesID,
      kind: .rivalGrudge,
      kicker: "RIVAL GRUDGE · DICKUS V. GROANS",
      headline: "HANDS OFF THE SWITCH!",
      subhead: "Sideburn Flees Coven"
    ),
    PartyMatchupBanner(
      id: "grudge_cuckerson_bozos",
      partyAId: PoliticalPartyCatalog.eyesWideShutID,
      partyBId: PoliticalPartyCatalog.cryptoKeepersID,
      kind: .rivalGrudge,
      kicker: "RIVAL GRUDGE · CUCKERSON V. BOZOS",
      headline: "CRYPT BOLTS DOOR!",
      subhead: "Tycoon Sells the Keyhole"
    ),
    PartyMatchupBanner(
      id: "grudge_milderer_dickus",
      partyAId: PoliticalPartyCatalog.prairiePansiesID,
      partyBId: PoliticalPartyCatalog.bleachedBrassID,
      kind: .rivalGrudge,
      kicker: "RIVAL GRUDGE · MILDERER V. DICKUS",
      headline: "BUTTER BATTLE AT THE DOCKS!",
      subhead: "Machine Demands a Taste"
    ),
    PartyMatchupBanner(
      id: "grudge_carpetbags_cuckerson",
      partyAId: PoliticalPartyCatalog.hornedUpID,
      partyBId: PoliticalPartyCatalog.eyesWideShutID,
      kind: .rivalGrudge,
      kicker: "RIVAL GRUDGE · CARPETBAGS V. CUCKERSON",
      headline: "HORN BLASTS HUSH!",
      subhead: "Bow Tie Feared Lost"
    ),
    // 4 Awkward Friends
    PartyMatchupBanner(
      id: "friends_groans_slutes",
      partyAId: PoliticalPartyCatalog.witchesAndStitchesID,
      partyBId: PoliticalPartyCatalog.taurineThicknecksID,
      kind: .awkwardFriends,
      kicker: "AWKWARD FRIENDS · GROANS V. SLUTES",
      headline: "HEDGE JUDGES AT WAR!",
      subhead: "Rowboat Booked for One"
    ),
    PartyMatchupBanner(
      id: "friends_slutes_milderer",
      partyAId: PoliticalPartyCatalog.taurineThicknecksID,
      partyBId: PoliticalPartyCatalog.prairiePansiesID,
      kind: .awkwardFriends,
      kicker: "AWKWARD FRIENDS · SLUTES V. MILDERER",
      headline: "PICKLE PACT IN PERIL!",
      subhead: "'Adequate' Withdrawn"
    ),
    PartyMatchupBanner(
      id: "friends_topbottom_bozos",
      partyAId: PoliticalPartyCatalog.honestHairplugsID,
      partyBId: PoliticalPartyCatalog.cryptoKeepersID,
      kind: .awkwardFriends,
      kicker: "AWKWARD FRIENDS · TOPBOTTOM V. BOZOS",
      headline: "SHINE SUMMIT SOURS!",
      subhead: "Both Claim Brighter Shoes"
    ),
    PartyMatchupBanner(
      id: "friends_dickus_cuckerson",
      partyAId: PoliticalPartyCatalog.bleachedBrassID,
      partyBId: PoliticalPartyCatalog.eyesWideShutID,
      kind: .awkwardFriends,
      kicker: "AWKWARD FRIENDS · DICKUS V. CUCKERSON",
      headline: "DINNER SCREEN FALLS!",
      subhead: "Old Chums Forced to Make Eye Contact"
    ),
    PartyMatchupBanner(
      id: "friends_milderer_groans",
      partyAId: PoliticalPartyCatalog.prairiePansiesID,
      partyBId: PoliticalPartyCatalog.witchesAndStitchesID,
      kind: .awkwardFriends,
      kicker: "AWKWARD FRIENDS · MILDERER V. GROANS",
      headline: "BUTTER CHURN MEETS THE COVEN!",
      subhead: "Secret Jam Exchange Exposed"
    ),
    PartyMatchupBanner(
      id: "friends_carpetbags_groans",
      partyAId: PoliticalPartyCatalog.hornedUpID,
      partyBId: PoliticalPartyCatalog.witchesAndStitchesID,
      kind: .awkwardFriends,
      kicker: "AWKWARD FRIENDS · CARPETBAGS V. GROANS",
      headline: "LOANER TEAPOT RECALLED!",
      subhead: "Brass Band Crashes the Seance"
    ),
  ]

  /// Symmetric lookup for any curated Rival Grudge or Awkward Friends banner between two parties.
  public static func matchupBanner(
    partyAId: String,
    partyBId: String?
  ) -> PartyMatchupBanner? {
    guard let partyBId, partyAId != partyBId else { return nil }
    return matchupBanners.first { $0.matches(partyAId, partyBId) }
  }
}
