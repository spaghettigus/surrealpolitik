extension DebateResponses {
  /// Expansion response matrices for Borders & Empire (`celestialCustoms`),
  /// Land & Industry (`landAndIndustry`), and Health & Welfare (`healthAndWelfare`)
  /// — 24 prompts × 5 ideologies × 3 tiers × 2 lines.
  static func expansionCustomsIndustryAndWelfare() -> [String: [Ideology: ResponseTiers]] {
    var map: [String: [Ideology: ResponseTiers]] = [:]
    map.merge(expansionCustoms()) { _, new in new }
    map.merge(expansionIndustry()) { _, new in new }
    map.merge(expansionWelfare()) { _, new in new }
    return map
  }

  private static func expansionCustoms() -> [String: [Ideology: ResponseTiers]] {
    [
      "french-kiss-quarantine": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Tear down postcard borders! Workers of the world deserve spicy French mail!",
            "Customs guards 'studying' postcards for two weeks? Fire the peeping prudes!",
          ],
          pivot: [
            "Deliver Parisian mail uncut and stop wasting port budgets on postcard bans.",
            "Borders exist for contraband cannons, never cheeky watercolor greetings.",
          ],
          betrayal: [
            "My puritan pals are fanning themselves as I free spicy French postcards!",
            "Forget port censorship! Flood every mailbox with Parisian romance cards!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "End arbitrary mail quarantines! Postal inspectors move mail, not morals!",
            "Free cultural exchange across borders beats fourteen days of peeping clerks!",
          ],
          pivot: [
            "Deliver foreign art cards promptly with plain sealed envelopes.",
            "Set transparent customs rules so inspectors stop hogging Parisian mail.",
          ],
          betrayal: [
            "I promised wild border bonfires, yet I proposed neat sealed mail sleeves!",
            "My firebrands yawn at my sensible postal-efficiency reform speech!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Skip fourteen-day holds; slip cheeky cards into brown envelopes at port.",
            "Keep customs focused on smuggled weapons and let postcards travel free.",
          ],
          pivot: [
            "Require plain wrappers on spicy imports and clear mail within one day.",
            "No postcard prison, just discreet packaging so postal clerks focus.",
          ],
          betrayal: [
            "Both artists and hawks groan at my polite brown-paper-wrapper rule!",
            "My base wanted sparks, and I brought a bundle of plain craft sleeves!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Inspect foreign smut at the pier! Strong borders defend community morals!",
            "Give customs wardens two weeks to screen out decadent Parisian imports!",
          ],
          pivot: [
            "Screen commercial crates of racy cards while sparing personal letters.",
            "Enforce sober decency standards at every international mail dock.",
          ],
          betrayal: [
            "My bohemian base is shrieking as I lock French postcards in quarantine!",
            "I collected Parisian art all summer, yet now I hand it to port censors!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Quarantine? Incinerate every wicked French postcard right on the pier!",
            "Foreign romance corrupts patriotic grit! Seal the ports against Paris!",
          ],
          pivot: [
            "Ban all provocative European prints and double customs morality patrols.",
            "A proud empire never imports blushing nonsense from rival capitals.",
          ],
          betrayal: [
            "My free-trade friends are stunned as I torch Parisian postcards at dock!",
            "I ditched open borders to roar for bonfires of foreign watercolor mail!",
          ]
        ),
      ],
      "diplomatic-boudoir-bag": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Rip open the aristocratic silk pouches! No immune smuggling for elites!",
            "Dockworkers pay tax on boots while envoys sneak satin? Seize the trunks!",
          ],
          pivot: [
            "End diplomatic duty-free abuse for luxury lingerie and vintage bubbly!",
            "Keep treaty papers sealed, but tax every lace trunk like regular cargo!",
          ],
          betrayal: [
            "My embassy gala buddies are sweating as I raid their satin pouches!",
            "Forget gilded protocol! Shake out every diplomat's silk luggage on pier!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Negotiate reciprocal treaty limits so embassy bags hold memos, not lace!",
            "Respect diplomatic law while billing embassies for clear luxury smuggling!",
          ],
          pivot: [
            "Keep official pouches sealed by treaty, just flag blatant commercial abuse.",
            "Pair polite diplomatic reciprocity with strict audits of embassy resale.",
          ],
          betrayal: [
            "I vowed to dump their trunks in the bay, yet I cited Vienna reciprocity!",
            "My radicals roll eyes at my courteous foreign-ministry customs protocol!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Honor sealed treaty bags for real dispatches, cap personal silk luggage.",
            "Send a stern diplomatic note on luxury smuggling without starting a row.",
          ],
          pivot: [
            "Allow modest personal wardrobes while barring black-market lace crates.",
            "Protect our own envoys abroad by keeping pouch checks calm and mutual.",
          ],
          betrayal: [
            "Both dock hawks and ambassadors sigh at my polite luggage-weight cap!",
            "My loud base wanted a harbor raid, not a mutual suitcase agreement!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Never breach diplomatic pouches! If we peek in theirs, they raid ours!",
            "Sovereign treaty immunity protects our envoys far more than lace duties!",
          ],
          pivot: [
            "Uphold strict diplomatic pouch law and settle wardrobe abuse privately.",
            "A few untaxed silk slips are tiny compared to breaking global protocol.",
          ],
          betrayal: [
            "My tough-border caucus is fuming while I wave silk embassy trunks past!",
            "I preached iron customs all week, yet today I wink at diplomat lace!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Expel any cheeky foreign envoy who insults our docks with silk smuggling!",
            "Search every foreign trunk at bayonet point! Our sovereignty bows to none!",
          ],
          pivot: [
            "Strip customs immunity from rival embassies caught hauling velvet vice.",
            "A mighty realm never lets foreign dandies mock its harbor tariff laws.",
          ],
          betrayal: [
            "My internationalist base is horrified as I threaten embassies at bayonets!",
            "I tossed aside global diplomacy to raid velvet trunks on the wharf!",
          ]
        ),
      ],
      "seductive-spy-visa": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Open the border to tango masters! If admirals spill codes on dance floors, fire them!",
            "Workers want fiery foreign rhythms, not paranoid generals blaming dancers!",
          ],
          pivot: [
            "Welcome immigrant artists freely and teach brass hats to zip their lips!",
            "Banning tango teachers won't stop leaks; abolishing secret wars will!",
          ],
          betrayal: [
            "My hawkish buddies are fainting as I welcome charming foreign dancers!",
            "Forget spy paranoia! Let seductive tango masters teach the whole harbor!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Judge visas on real security facts, never xenophobic panic over charm!",
            "Keep cultural artist visas open and train naval officers in basic discretion!",
          ],
          pivot: [
            "Screen actual foreign agents cleanly without blacklisting honest dancers.",
            "Cultural exchange enriches our dance halls; real counter-spies catch spies.",
          ],
          betrayal: [
            "I promised borderless fiestas, yet I endorsed tidy visa vetting boards!",
            "My fiery crowd yawns at my sensible artist-visa security distinction!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Grant standard artist visas and simply ban admirals from tango basements.",
            "Keep borders welcoming for dancers while tightening naval ballroom rules.",
          ],
          pivot: [
            "Approve touring dance troupes with routine checks and zero witch hunts.",
            "Solve leaks inside the admiralty instead of profiling charming guests.",
          ],
          betrayal: [
            "Both tango fans and generals glare at my admirals-only ballroom ban!",
            "My base wanted drama, and I gave them a polite officer curfew!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Tighten specialty visas! National defense outranks foreign ballroom dips!",
            "Screen charming foreign instructors closely before handing out coastal permits!",
          ],
          pivot: [
            "Keep dance-hall permits strictly away from naval ports and shipyards.",
            "Better a cautious visa desk than leaked battleship blueprints at midnight!",
          ],
          betrayal: [
            "My cultural-exchange base is booing as I block foreign tango visas!",
            "I took three tango lessons last week, yet now I call dancers spy risks!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Deport every dangerously smooth foreign dancer before sundown!",
            "Charming outsiders steal both hearts and naval charts! Slam the borders!",
          ],
          pivot: [
            "Freeze all foreign entertainment visas and mandate homegrown brass bands.",
            "Only native-born dance instructors can be trusted near our fleet.",
          ],
          betrayal: [
            "My jazz-loving voters are speechless as I deport every tango master!",
            "I abandoned open salons to thunder against smooth foreign footwork!",
          ]
        ),
      ],
      "offshore-pleasure-barge": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Don't raid the jazz barges, municipalize them for free worker weekend cruises!",
            "Rich yachts party past the buoy while city curfews choke workers? End curfews!",
          ],
          pivot: [
            "Repeal stuffy onshore blue laws so neighborhoods keep the party and wages.",
            "Tax millionaire yacht clubs instead of chasing floating brass bands!",
          ],
          betrayal: [
            "My buttoned-up allies are gasping as I cheer wild offshore jazz barges!",
            "Forget city curfews! Let every worker dance three miles past the pier!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Respect maritime law! Fix outdated onshore curfews instead of gunboat raids!",
            "Negotiate coastal safety treaties so floating venues carry real lifeboats!",
          ],
          pivot: [
            "Require ferry safety inspections at our piers without illegal annexation.",
            "Modernize mainland nightlife permits so jazz stays safely in harbor.",
          ],
          betrayal: [
            "I vowed floating anarchy, yet I lectured on three-mile maritime treaties!",
            "My radicals roll their eyes at my polite coastal lifeboat inspection plan!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Leave international waters alone; just check shore shuttles for safety.",
            "Relax onshore curfew by two hours and watch offshore barges fade away.",
          ],
          pivot: [
            "Avoid maritime rows by taxing shore tenders instead of annexing barges.",
            "Keep Coast Guard rescues focused on storms, not midnight saxophones.",
          ],
          betrayal: [
            "Both partygoers and admirals frown at my ferry-ticket compromise!",
            "My bold caucus wanted cannonballs or champagne, not shuttle safety rules!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Crack down on lawless vice barges dodging our city's taxes and curfews!",
            "Patrol the breakwater tightly and fine every shuttle feeding floating dens!",
          ],
          pivot: [
            "Deny municipal dock access to rogue cabaret boats flouting our statutes.",
            "Honest onshore clubs follow the law; offshore dodgers must play fair.",
          ],
          betrayal: [
            "My libertine voters are howling as I blockade the floating jazz barges!",
            "I toasted midnight saxophones all month, yet now I call the Coast Guard!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Extend our border to twelve miles and board every floating den at dawn!",
            "Annex the waves, confiscate the trumpets, and tow those barges to drydock!",
          ],
          pivot: [
            "Declare sovereign coastal authority over all pleasure craft off our shore.",
            "No decadent jazz hull escapes imperial jurisdiction on our horizon!",
          ],
          betrayal: [
            "My free-sea base is horrified while I dispatch gunboats after saxophones!",
            "I ditched bohemian nights to cheer annexing rowdy floating dance halls!",
          ]
        ),
      ],
      "imported-perfume-ban": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Tax pricey Parisian musk for dukes, keep affordable rosewater duty-free!",
            "Workers smell like honest sweat and jazz; soak luxury scent importers!",
          ],
          pivot: [
            "Break up domestic scent monopolies instead of blaming foreign perfume!",
            "Let everyday shoppers buy fragrant bottles without corporate price-gouging.",
          ],
          betrayal: [
            "My protectionist pals are choking as I blast perfume tariff schemes!",
            "Forget trade walls! Let workers spritz whatever wild scent they love!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Keep fair trade flowing! Label ingredients honestly instead of perfume bans!",
            "Voters are smart enough to resist a charming French cologne at the polls!",
          ],
          pivot: [
            "Drop goofy musk panic and sign balanced reciprocal cosmetic tariffs.",
            "Support homegrown perfumers through craft grants, never border bans.",
          ],
          betrayal: [
            "I promised spicy salon drama, yet I proposed clean bottle-label standards!",
            "My wild crew groans at my sensible reciprocal cosmetic trade talk!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Keep standard cosmetic tariffs steady and skip absurd musk hysteria.",
            "Trim rates slightly on raw floral oils so local blenders compete cleanly.",
          ],
          pivot: [
            "No outright perfume bans; just modest duties on ultra-luxury crystal vials.",
            "Let shoppers choose their own cologne without starting a scent trade war.",
          ],
          betrayal: [
            "Both distillers and dandies sigh at my calm floral-oil duty trim!",
            "My loud base wanted fireworks, not a measured glass-bottle tariff!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Consumers deserve open markets! Keep customs noses out of vanity tables!",
            "Free competition makes domestic perfumers sharper than clumsy tariff walls!",
          ],
          pivot: [
            "Reject nanny-state scent bans and let honest retail shelves decide.",
            "Lower duties on luxury goods so department stores boom all season.",
          ],
          betrayal: [
            "My nationalist allies are fuming while I welcome foreign musk imports!",
            "I cheered domestic pine soap all week, yet now I back Parisian perfume!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Ban intoxicating foreign musk at the piers! Patriots wear stout pine tar!",
            "Seductive rival scents dull civic resolve! Protect native soap-boilers!",
          ],
          pivot: [
            "Slap 200% fortress tariffs on Parisian musk to guard homeland virtues.",
            "Outlaw dizzying foreign colognes before another senator swoons in session.",
          ],
          betrayal: [
            "My dandy voters are fainting as I mandate patriotic pine-tar soap!",
            "I traded gilded velvet salons for roaring against foreign lavender!",
          ]
        ),
      ],
      "royal-elopement-extradition": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Grant asylum to love-struck runaways and tell foreign kings to pound sand!",
            "Never hand a swooning opera star over to some pompous crowned tyrant!",
          ],
          pivot: [
            "Reject royal extradition writs unless real violent crimes were committed.",
            "If a duke ditches his throne for an opera diva, let them keep the cape!",
          ],
          betrayal: [
            "My royalist friends are gasping as I mock crowned kings over elopements!",
            "Forget noble treaties! Hide the runaway lovers behind the opera curtain!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Uphold modern asylum law! Eloping for love is never an extraditable crime!",
            "Protect our opera stars' liberty while resolving crown rows peacefully!",
          ],
          pivot: [
            "Return any stolen crown jewels cleanly, but keep the lovers 100% free.",
            "Apply neutral judicial extradition rules free of foreign royal pressure.",
          ],
          betrayal: [
            "I promised dramatic cape chases, yet I drafted a neutral treaty brief!",
            "My firebrands groan as I propose returning borrowed tiaras politely!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Let the lovers stay put, just mediate a calm dowry settlement with the crown.",
            "No forced extradition for romance, and no stealing foreign palace silver.",
          ],
          pivot: [
            "Send a smooth envoy to calm the rival court while the diva sings on.",
            "Keep trade ships sailing by settling royal elopements out of court.",
          ],
          betrayal: [
            "Both romantics and dukes glare at my calm palace-envoy compromise!",
            "My base wanted a sword duel, and I suggested polite mediation!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Honor signed treaties! Don't spark a trade war over one theatrical fling!",
            "Send the runaway duke back to face his court and keep border peace solid!",
          ],
          pivot: [
            "Enforce reciprocal extradition clauses so neighboring powers trust our word.",
            "National stability matters far more than gossip-column opera elopements.",
          ],
          betrayal: [
            "My romantic voters are booing as I ship the runaway duke home in cuffs!",
            "I cheered that elopement all week, yet today I sign the return writ!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Never bow to rival crowns! Keep the opera star AND claim the duke's lands!",
            "Let foreign monarchs rattle tin sabers! Our empire dictates its own guests!",
          ],
          pivot: [
            "Defy rival royal ultimatums with iron fleet patrols along the straits.",
            "A proud sovereign answers foreign threats with brass cannons, not apologies.",
          ],
          betrayal: [
            "My peacenik allies are stunned as I dare foreign kings over a diva!",
            "I ditched quiet diplomacy to roar about iron fleets and velvet capes!",
          ]
        ),
      ],
      "champagne-smuggler-amnesty": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Pardon the wedding rum-runners and end elitist dry laws for good!",
            "Rich clubs sip stocked cellars while workers get cuffed for bubbly? Free them!",
          ],
          pivot: [
            "Stop jailing moonlight captains hauling toast fizz and repeal prohibition!",
            "Tax legal vintage openly instead of funding futile harbor boat chases.",
          ],
          betrayal: [
            "My temperance allies are fainting as I pardon champagne rum-runners!",
            "Forget dry patrols! Pop every smuggled wedding cork right on the pier!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Replace reckless dry raids with licensed, taxed, and safe bubbly trade!",
            "Grant smart amnesty to nonviolent wedding crews and focus on real gangs!",
          ],
          pivot: [
            "Reduce harsh smuggling sentences for harmless banquet fizz deliveries.",
            "Modernize outdated harbor dry laws so honest captains stop dodging cutters.",
          ],
          betrayal: [
            "I vowed wild pier parties, yet I proposed regulated excise licensing!",
            "My wild base groans at my orderly nonviolent-amnesty commission!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Swap jail time for stiff customs back-taxes on wedding bubbly boats.",
            "Fine nonviolent smuggler crews instead of clogging harbor prisons.",
          ],
          pivot: [
            "Offer one-time amnesty for captains who register their hulls and pay duty.",
            "Keep patrols chasing armed syndicates, not frantic wedding caterers.",
          ],
          betrayal: [
            "Both rum-runners and dry hawks glare at my customs-fine compromise!",
            "My crowd wanted fireworks, and I handed them a back-tax ledger!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Smuggling is smuggling! Pardoning lawbreakers mocks every honest merchant!",
            "Enforce harbor law evenly; wedding confetti is no license to dodge duty!",
          ],
          pivot: [
            "No blanket amnesty for rum-runners; change the statute properly first.",
            "Coastal cutters lose all authority when politicians wink at smugglers.",
          ],
          betrayal: [
            "My speakeasy base is howling as I lock up wedding champagne boats!",
            "I drank smuggled fizz last night, yet today I cheer coastal cutters!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Sink the impudent smuggling skiffs and dump every wicked bottle overboard!",
            "Zero mercy for drunken border-runners! Double the naval blockade tonight!",
          ],
          pivot: [
            "Impose harsh fortress penalties on anyone slipping bubbly past our guns.",
            "Order and sobriety demand iron coastal enforcement without exception.",
          ],
          betrayal: [
            "My party-crowd base is speechless as I cheer dumping vintage bubbly!",
            "I traded midnight jazz to demand naval blockades against wedding toasts!",
          ]
        ),
      ],
      "honeymoon-passport-stamp": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Shred the ring-check visas! Free lovers cross any beach without clerks!",
            "Borders inspecting wedding bands? Smash the moral passport booth today!",
          ],
          pivot: [
            "End intrusive ferry ring checks and guarantee equal travel for all adults.",
            "No border clerk gets to lecture citizens on romance before a beach trip.",
          ],
          betrayal: [
            "My traditional pals are blushing furiously as I abolish ring visas!",
            "Forget marriage papers! Let unwed lovers stroll straight onto the pier!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Travel freedom never depends on marital status! Ban ring checks at port!",
            "Keep border desks focused on genuine passports, never personal romance!",
          ],
          pivot: [
            "Protect single and partnered travelers alike from discriminatory pier rules.",
            "Outlaw intrusive personal questioning at seaside customs windows.",
          ],
          betrayal: [
            "I promised coastal rebellion, yet I cited neutral travel-document codes!",
            "My radicals yawn at my tidy anti-discrimination passport amendment!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Drop mandatory ring checks and keep seaside ferry customs brisk and civil.",
            "Check regular IDs at the pier; nobody wants clerks grilling honeymooners.",
          ],
          pivot: [
            "Keep normal travel visas simple and let resort hotels set house policy.",
            "Tourism pays harbor wages; scaring couples off the ferry hurts everyone.",
          ],
          betrayal: [
            "Both rebels and moralists sigh at my tourism-friendly ferry compromise!",
            "My base wanted a dramatic border clash, not brisk tourist lines!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Family seaside resorts thrive on wholesome standards! Keep firm pier checks!",
            "Protect coastal communities from reckless weekend scandal with clear visas!",
          ],
          pivot: [
            "Let traditional resort towns enforce married-guest guidelines at docks.",
            "Respectable borders support stable families over casual ferry flings.",
          ],
          betrayal: [
            "My bohemian base is booing as I demand wedding rings at the ferry!",
            "I sneaked off to the beach last month, yet now I check marriage bands!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "No ring, no boarding pass! Turn unwed pleasure-seekers back at the gangplank!",
            "Post strict marriage registrars at every pier to crush seaside license!",
          ],
          pivot: [
            "Require stamped church banns before issuing any coastal holiday visa.",
            "An honorable nation guards its shores against shameless weekend trysts.",
          ],
          betrayal: [
            "My libertine crowd is horrified as I demand marriage seals at ferries!",
            "I abandoned seaside freedom to patrol gangplanks for shiny gold bands!",
          ]
        ),
      ],
    ]
  }

  private static func expansionIndustry() -> [String: [Ideology: ResponseTiers]] {
    [
      "silk-stocking-cartel": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Smash the hosiery trust and hand every silk mill straight to the weavers!",
            "Price-fixing sheer garters? Seize the cartel looms and free the seams!",
          ],
          pivot: [
            "Break up the silk monopoly tonight and jail every price-rigging baron!",
            "Workers should never pay monopoly prices just to strut on Saturday night.",
          ],
          betrayal: [
            "My hosiery-baron donors are sweating as I smash their stocking trust!",
            "Forget cartel profits! Let every loom run for workers at fair coin!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Enforce iron antitrust law and split the silk-stocking cartel in four!",
            "Fair competition brings down garter prices and raises mill wages cleanly!",
          ],
          pivot: [
            "Fine price-fixing mills steeply and open credit for independent weavers.",
            "Protect shoppers and seamstresses alike with sharp anti-monopoly courts.",
          ],
          betrayal: [
            "I vowed to seize the looms, yet I filed a textbook antitrust decree!",
            "My agitators yawn at my orderly four-way corporate divestiture plan!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Ban secret garter price-fixing without dismantling honest big textile mills.",
            "Audit cartel pricing agreements and lower tariffs so rivals keep them honest.",
          ],
          pivot: [
            "Stop shady price collusion with stiff fines while keeping factories humming.",
            "Balance stable mill payrolls with open entry for nimble rival tailors.",
          ],
          betrayal: [
            "Both trust-busters and moguls glare at my audit-only silk compromise!",
            "My base wanted smashed trusts, not a polite hosiery price inquiry!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Big efficient silk mills deliver finer seams cheaper than clumsy regulators!",
            "Don't shatter successful domestic industry over populist antitrust slogans!",
          ],
          pivot: [
            "Let rival synthetic rayons naturally undercut high silk prices on their own.",
            "Breaking up top mills risks thousands of textile jobs for cheap applause.",
          ],
          betrayal: [
            "My populist voters are furious as I defend the silk-stocking cartel!",
            "I cursed monopoly moguls all week, now I protect their garter empire!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Grant ONE royal silk guild sole charter so noble quality never slips!",
            "Cutthroat upstart mills ruin fine craft! Back the grand hosiery syndicate!",
          ],
          pivot: [
            "Shield our flagship silk lords from vulgar competition and cheap imports.",
            "A disciplined guild monopoly guarantees dignified hosiery for elites.",
          ],
          betrayal: [
            "My free-market pals are stunned as I crown a royal silk monopoly!",
            "I ditched fair trade to defend aristocratic hosiery guild charters!",
          ]
        ),
      ],
      "hot-spring-resort-seizure": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Mineral hot springs belong to the public, NEVER private billionaire love clubs!",
            "Kick out the wildcat pumps and build a free steaming people's bathhouse!",
          ],
          pivot: [
            "Protect town water rights first and ban commercial siphoning of springs.",
            "If tycoons want velvet spas, they can boil their own bathwater at home!",
          ],
          betrayal: [
            "My spa-tycoon buddies are steaming mad as I cut their mineral pipes!",
            "Forget private resorts! Every bubbling spring belongs to the town!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Protect public aquifers with strict water permits and open town bath access!",
            "Never drain a working town's natural springs for exclusive private clubs!",
          ],
          pivot: [
            "Cap commercial pumping strictly and dedicate spa royalties to public parks.",
            "Guarantee town bathers permanent first flow before private resorts get drops.",
          ],
          betrayal: [
            "I swore to tear down the spa gates, yet I wrote a neat aquifer cap!",
            "My radicals groan at my measured hydrological permit schedule!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Reserve half the spring flow for free town baths and meter private spas.",
            "Let resorts buy surplus mineral overflow only when town pools stay full.",
          ],
          pivot: [
            "Split the hillside fairly: public bathhouse below, paying resort above.",
            "Charge wildcatters real water royalties to pave the town's muddy roads.",
          ],
          betrayal: [
            "Both town bathers and resort barons frown at my 50/50 spring split!",
            "My zealous crowd wanted sparks, not an engineering flow divider!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Luxury hot-spring clubs bring booming tourist gold and steady local jobs!",
            "Private resorts invest in gleaming pipes while city pools crumble in rust!",
          ],
          pivot: [
            "Lease surplus mineral rights to developers and watch town tax coffers grow.",
            "Protect private property claims so bold investors keep building resorts.",
          ],
          betrayal: [
            "My grassroots base is booing as I pipe public springs into love clubs!",
            "I praised free town baths all spring, yet now I back velvet tycoons!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Reserve the healing royal waters for noble estates, not rowdy mobs!",
            "Grand private spas honor classic European luxury; clear out the rabble!",
          ],
          pivot: [
            "Award exclusive spring charters to esteemed patrons who uphold prestige.",
            "Common bathers spoil the serenity of ancestral mineral sanctuaries.",
          ],
          betrayal: [
            "My egalitarian comrades are stunned as I reserve hot springs for lords!",
            "I traded public commons for defending velvet-roped mineral spas!",
          ]
        ),
      ],
      "mattress-spring-monopoly": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Bust the squeaky-coil cartel! Workers deserve silent, sturdy union beds!",
            "Thin tenement walls shaking all night? Force the steel barons to oil every coil!",
          ],
          pivot: [
            "Mandate quiet, durable mattress standards and fine cheap cartel junk!",
            "If steel tycoons sell squeaky springs, make them sleep in tenements!",
          ],
          betrayal: [
            "My steel-boss allies are grinding teeth as I slam their noisy bedsprings!",
            "Forget factory shortcuts! Oil every single coil for peaceful worker sleep!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Set clean consumer durability standards and open coil patents to rivals!",
            "Honest noise-and-quality labels let families buy sturdy silent mattresses!",
          ],
          pivot: [
            "Require five-year squeak warranties so the steel trust quits cutting corners.",
            "Promote small bedding makers with fair steel access and consumer grading.",
          ],
          betrayal: [
            "I promised cartel raids, yet I pitched five-year silent-spring warranties!",
            "My fiery crowd sighs at my polite acoustic-bedding consumer grade!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Publish simple mattress durability grades without dictating coil design.",
            "Keep antitrust eyes on steel wire while letting makers innovate quietly.",
          ],
          pivot: [
            "Encourage voluntary quiet-coil seals so buyers skip squeaky bargain traps.",
            "Fix blatant defective batches without bloating a federal bedroom board.",
          ],
          betrayal: [
            "Both sleepers and steel mills roll eyes at my voluntary squeak seal!",
            "My loud base wanted revolution, and I brought a mattress rating tag!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "A federal Mattress Squeak Bureau? Let angry shoppers switch brands!",
            "Keep bureaucrats out of bedding factories; competition silences bad coils!",
          ],
          pivot: [
            "Mandating fancy tempered coils only doubles mattress prices for newlyweds.",
            "Cheap springs beat sleeping on floors; let markets offer every price tier.",
          ],
          betrayal: [
            "My bleary-eyed tenement base is booing as I defend squeaky steel coils!",
            "I complained about noisy walls all month, now I shield the steel cartel!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Soft silent beds breed lazy softness! Hardy folk sleep on firm straw!",
            "Back our mighty steel cartel! A little nightly creaking builds character!",
          ],
          pivot: [
            "Shield strategic steel mills from petty consumer complaints over bedsprings.",
            "Heavy industry outranks parlor comfort; tell tenements to buy earplugs.",
          ],
          betrayal: [
            "My comfort-loving salon base is horrified as I praise creaky straw beds!",
            "I tossed aside soft living to cheer mighty rattling cartel coils!",
          ]
        ),
      ],
      "velvet-factory-heat": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Mandate cool fans, paid breaks, and worker committees in every silk loft!",
            "Seamstresses fainting so bosses count velvet gold? Shut down sweatshops!",
          ],
          pivot: [
            "Enforce strict loft temperature caps and fine every owner who cooks staff!",
            "No garment leaves the press until workers have fresh air and cool water!",
          ],
          betrayal: [
            "My textile-mogul pals are sweating as I mandate iced fans in silk lofts!",
            "Forget profit margins! Cool down every steam press before noon today!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Pass modern indoor heat standards and surprise factory safety audits!",
            "Cooler, safer garment lofts protect health AND boost honest productivity!",
          ],
          pivot: [
            "Pair strict ventilation mandates with low-interest loans for small shops.",
            "Require shaded skylights, brass fans, and water stations on every floor.",
          ],
          betrayal: [
            "I vowed factory takeovers, yet I offered ventilation upgrade loans!",
            "My agitators groan at my orderly brass-fan financing program!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Require basic exhaust fans in big mills and give tiny shops two summers.",
            "Set a sensible maximum loft heat rule without strangling small tailors.",
          ],
          pivot: [
            "Offer tax credits to owners installing modern blowers by July.",
            "Fix dangerous steam-press heat cleanly while keeping seamstresses hired.",
          ],
          betrayal: [
            "Both union pickets and mill bosses glare at my two-summer phase-in!",
            "My bold base wanted factory locks, not a gentle skylight tax credit!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Expensive cooling mandates will drive textile jobs straight out of town!",
            "Let skilled seamstresses pick the best shops without meddling thermostats!",
          ],
          pivot: [
            "Encourage voluntary summer shift adjustments instead of rigid heat fines.",
            "Heavy-handed factory rules hike silk prices and shrink honest payrolls.",
          ],
          betrayal: [
            "My working-women base is roaring in fury as I block loft cooling fans!",
            "I praised safe workshops all week, yet now I side with roasting lofts!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Factory owners rule their own roofs! State inspectors stay off private floors!",
            "Warm steam presses build resilient hands; coddling workers ruins output!",
          ],
          pivot: [
            "Abolish meddling sweatshop boards and restore traditional master authority.",
            "No pampered fan mandates will slow our textile empire's production.",
          ],
          betrayal: [
            "My labor friends are speechless as I call fainting lofts 'resilient'!",
            "I abandoned every worker vow to defend roasting velvet sweatshops!",
          ]
        ),
      ],
      "aphrodisiac-oyster-dredge": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Ban industrial trawlers from our bay! Save the reefs from gourmet greed!",
            "Rich supper clubs stripping the harbor bare? Sink the corporate dredges!",
          ],
          pivot: [
            "Reserve oyster beds for small local hand-tongers and restore the bay!",
            "No millionaire banquet platter is worth killing a living coastal reef!",
          ],
          betrayal: [
            "My supper-club patrons are choking as I ban industrial oyster dredges!",
            "Forget endless shellfish towers! Protect the living harbor beds first!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Set science-backed harvest quotas so reefs thrive for future generations!",
            "Ban destructive bottom-dredges and invest in sustainable oyster farming!",
          ],
          pivot: [
            "Create marine sanctuary zones while licensing clean, low-impact harvesters.",
            "Healthy bays keep fishers employed far longer than one reckless boom.",
          ],
          betrayal: [
            "I promised to chain myself to trawlers, yet I cited marine yield curves!",
            "My firebrands yawn at my sensible sustainable-aquaculture chart!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Close half the bay each season so beds regrow while supper clubs stay fed.",
            "Limit heavy trawlers to deep outer waters and keep inner reefs protected.",
          ],
          pivot: [
            "Rotate harvest zones annually so fishers earn wages and oysters rebound.",
            "Balance dining-hall supply with sensible seasonal closing dates.",
          ],
          betrayal: [
            "Both green activists and trawlers sigh at my alternating-zone map!",
            "My loud base wanted a harbor clash, not a calm seasonal crop rotation!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Let licensed fishing fleets harvest full quotas and feed booming markets!",
            "Over-regulating coastal trawlers drives up food bills and idles sailors!",
          ],
          pivot: [
            "Grant private seabed leases so companies protect their own oyster plots.",
            "Trust experienced captains over desk-bound biologists who never haul nets.",
          ],
          betrayal: [
            "My conservationist base is livid as I unleash industrial bay dredges!",
            "I toasted clean coasts all month, yet today I open the reefs wide!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Strip the bay dry if it fills imperial coffers and grand banquet tables!",
            "Nature exists to serve great civilizations, never sentimentality for clams!",
          ],
          pivot: [
            "Sweep aside green delays and award full dredging charters immediately.",
            "A hungry metropolis takes its bounty from the sea without timid apology.",
          ],
          betrayal: [
            "My eco-minded allies are horrified as I cheer scraping the harbor bare!",
            "I tossed away reef conservation to serve endless gilded banquet platters!",
          ]
        ),
      ],
      "perfume-whale-quota": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Zero whaling quotas! Let rare leviathans swim free and use lavender oil!",
            "Harpooning majestic whales so aristocrats smell fancy? Outlaw it now!",
          ],
          pivot: [
            "Ban ambergris hunting completely and fund botanical plant-scent co-ops!",
            "No ballroom perfume bottle is worth wiping out the ocean's giants!",
          ],
          betrayal: [
            "My perfumed salon pals are fainting as I outlaw ambergris whaling!",
            "Forget luxury musk! Save every whale and spritz honest garden lilac!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Sign an international whaling ban and invest in clean synthetic scents!",
            "Modern chemistry makes finer perfume without driving rare whales extinct!",
          ],
          pivot: [
            "Permit only naturally washed-up beach ambergris, never harpoon ships!",
            "Retrain whaling crews in coastal conservation and botanical distilling.",
          ],
          betrayal: [
            "I promised harpoon bonfires, yet I cheered modern aromatic chemistry!",
            "My radicals roll eyes at my neat beachcombing-only ambergris clause!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Phase out whaling quotas over three years while perfumers switch recipes.",
            "Protect endangered pods strictly and encourage shoreline ambergris finds.",
          ],
          pivot: [
            "Cut quotas by 80% immediately so port towns adjust without sudden ruin.",
            "Give scent houses a brief window to adopt floral substitutes cleanly.",
          ],
          betrayal: [
            "Both whale defenders and whalers glare at my three-year phase-out!",
            "My base wanted instant bans, not a graceful scent-recipe transition!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Keep modest sustainable whaling permits so historic port fleets survive!",
            "Unilateral bans only hand the luxury scent trade to rival foreign fleets!",
          ],
          pivot: [
            "Maintain tight traditional quotas rather than bankrupting coastal whalers.",
            "Let free laboratories invent cheaper alternatives instead of rigid bans.",
          ],
          betrayal: [
            "My nature-loving base is roaring as I back rare ambergris whaling!",
            "I cheered ocean sanctuaries all week, yet now I sign harpoon permits!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Send out the grand whaling armadas! Noble salons demand genuine ambergris!",
            "Romantic whimsy over ocean beasts will not dim our empire's glamour!",
          ],
          pivot: [
            "Lift timid hunting caps and restore our proud seafaring perfume trade.",
            "True luxury uses real ambergris, never cheap laboratory imitations.",
          ],
          betrayal: [
            "My green caucus is stunned as I launch royal ambergris harpoon fleets!",
            "I ditched wildlife stewardship to keep aristocratic parlors fragrant!",
          ]
        ),
      ],
      "burlesque-neon-power": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Lights in every worker kitchen FIRST! Let cabaret moguls pedal dynamos!",
            "Dimming tenement stoves so showbiz marquees dazzle? Seize the power grid!",
          ],
          pivot: [
            "Guarantee household heat and light before one watt goes to flashy signs!",
            "Tax glittering marquee kilowatts triple to upgrade tenement wiring!",
          ],
          betrayal: [
            "My Broadway-baron friends are choking as I pull their neon switches!",
            "Forget dazzling marquees! Keep every working kitchen glowing all night!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Expand clean public grid capacity so homes AND theaters shine together!",
            "Residential power always gets legal priority during peak evening loads!",
          ],
          pivot: [
            "Keep tenement voltage 100% protected and charge showbiz surge pricing!",
            "Use marquee electric surcharges to build modern neighborhood substations.",
          ],
          betrayal: [
            "I vowed to smash neon bulbs, yet I proposed neat evening surge pricing!",
            "My agitators yawn at my balanced substation-modernization chart!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Protect kitchen lights at dinner; let cabarets sparkle full-blast after nine.",
            "Dim giant marquee bulbs 30% on peak winter nights so nobody loses power.",
          ],
          pivot: [
            "Split the evening clock: families first till nine, tourism glitters late.",
            "Keep the boulevard festive without letting a single tenement go dark.",
          ],
          betrayal: [
            "Both showmen and tenants sigh at my nine-o'clock dimmer-switch rule!",
            "My loud base wanted fireworks, not a polite 30% bulb-dimming schedule!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Dazzling theater marquees fuel booming tourist cash that lifts every ward!",
            "Let commercial buyers bid freely for power so utilities build new plants!",
          ],
          pivot: [
            "Prioritize high-revenue business strips to keep city jobs humming fast.",
            "Sell peak commercial wattage at premium rates to fund grid expansion.",
          ],
          betrayal: [
            "My working-class base is fuming as I dim kitchens for cabaret lights!",
            "I promised bright tenements all month, now I power glittering marquees!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Shut off the shameless burlesque neon completely! Save coal for foundries!",
            "Glittering cabaret marquees lure youth astray! Keep the boulevard dark!",
          ],
          pivot: [
            "Cut frivolous showbiz power and direct every kilowatt to heavy industry.",
            "An iron state illuminates steel mills, never winking burlesque signs.",
          ],
          betrayal: [
            "My nightlife voters are horrified as I black out the whole theater strip!",
            "I traded glittering boulevards for preaching stern foundry wattage!",
          ]
        ),
      ],
      "feather-boa-reserve": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Protect wild ostriches 100%! Showgirls rock velvet ribbons just as fiercely!",
            "Plucking endangered birds for tycoon galas? Jail the boa barons tonight!",
          ],
          pivot: [
            "Turn ostrich sanctuaries into permanent parks and ban wild plume poaching.",
            "No gala boa is worth silencing our last wild bird preserves!",
          ],
          betrayal: [
            "My gala-loving pals are gasping as I lock down every ostrich feather!",
            "Forget wild plumes! Save the sanctuaries and dance in spun silk instead!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Guard wild sanctuaries strictly and certify humane shed-feather farms!",
            "Strong conservation laws protect rare ostriches while supporting ethical craft!",
          ],
          pivot: [
            "Keep wild preserves off-limits and fund vibrant silk-fringe fashion labs.",
            "Fine wild plume poachers heavily so real sanctuaries stay thriving forever.",
          ],
          betrayal: [
            "I promised to ban every feather, yet I cheered humane shed-plume tags!",
            "My fiery crew groans at my neat certified-millinery sustainability plan!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Keep core wild preserves untouched and license farmed ostrich ranches.",
            "Protect nesting grounds while letting showgirls keep ethical boa supply.",
          ],
          pivot: [
            "Require provenance tags on gala feathers so wild sanctuaries stay safe.",
            "No plucking wild reserves; sustainable ranch plumes keep theaters happy.",
          ],
          betrayal: [
            "Both eco-hawks and plume barons glare at my ranch-tag compromise!",
            "My base wanted a dramatic gala boycott, not feathered paperwork!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Overbroad sanctuary locks cripple fashion trades and ranching towns!",
            "Let private landowners manage ostrich flocks; owners guard what pays!",
          ],
          pivot: [
            "Trim rigid wildlife locks and permit carefully managed plume harvests.",
            "Glamour industries employ thousands of milliners; don't choke their supply.",
          ],
          betrayal: [
            "My wildlife base is shouting as I open sanctuaries to boa barons!",
            "I hugged wild birds all spring, yet today I sign commercial plume deeds!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Grand opera boas require magnificent plumes! Clear out timid park wardens!",
            "Human splendor outranks flightless birds! Auction the sanctuary leases!",
          ],
          pivot: [
            "Grant royal fashion charters across the reserves to uphold imperial style.",
            "Sentimental bird locks must never dim the grandeur of courtly galas.",
          ],
          betrayal: [
            "My conservationist allies are stunned as I auction ostrich preserves!",
            "I tossed aside wild parks to keep aristocratic feather boas fluffy!",
          ]
        ),
      ],
    ]
  }

  private static func expansionWelfare() -> [String: [Ideology: ResponseTiers]] {
    [
      "love-potion-fda": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Arrest every snake-oil cupid peddler! Workers deserve real clinics, not radish!",
            "Pour those fraudulent parlor potions in the gutter and fund free medicine!",
          ],
          pivot: [
            "Outlaw fake aphrodisiac tonics and throw crooked apothecaries in jail!",
            "No working family should blow rent money on fiery horseradish scams!",
          ],
          betrayal: [
            "My tonic-peddling pals are coughing hard as I ban their cupid syrups!",
            "Forget buyer beware! Smash every fake love-potion bottle on sight!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Require honest ingredient labels and safety testing on every parlor elixir!",
            "Strong food-and-drug boards protect consumers from fiery quack syrups!",
          ],
          pivot: [
            "Ban hazardous spikes and force apothecaries to prove every bold claim.",
            "Let safe herbal teas stay legal while shutting down bogus cupid scams.",
          ],
          betrayal: [
            "I vowed midnight apothecary raids, yet I pitched crisp label rules!",
            "My radicals sigh as I cheer scientific consumer-protection testing!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Ban toxic adulterants and make sellers print 'horseradish' in big ink.",
            "Keep harmless novelty tonics legal if buyers know exactly what they sip.",
          ],
          pivot: [
            "Fine dangerous quacks hard without policing innocent ginger-beer novelties.",
            "Honest labels cure hiccup scams faster than raiding every corner shop.",
          ],
          betrayal: [
            "Both doctors and peddlers frown at my big-print horseradish label!",
            "My base wanted sparks, and I delivered sensible ingredient typography!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Adults can spot a cheeky horseradish love-potion without a nanny board!",
            "Prosecute real poisoning in court, not harmless novelty parlor bottles!",
          ],
          pivot: [
            "Skip bloated tonic bureaus; common sense and bad reviews sink quacks fast.",
            "Small apothecaries drown in red tape when clerks test every spice blend.",
          ],
          betrayal: [
            "My safety-hawk voters are gasping as I defend fiery fake love potions!",
            "I slammed snake oil all month, yet now I call radish tonic 'free enterprise'!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Ban love potions AND shutter the wicked parlor dens that sell them!",
            "Fiery cupid tonics stir sinful folly! Whip quacks out of the district!",
          ],
          pivot: [
            "Outlaw all provocative apothecary elixirs to safeguard public temperance.",
            "Decent citizens drink cold spring water, never scandalous spicy syrups.",
          ],
          betrayal: [
            "My bohemian base is howling as I raid apothecaries for temperance!",
            "I abandoned jazz-age fun to preach cold water over spicy elixirs!",
          ]
        ),
      ],
      "cold-shower-stipend": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Dignified stipends with ZERO puritan plumbing strings! Passion is a human right!",
            "Forcing icy showers on poor families? Toss the moral trustees in the river!",
          ],
          pivot: [
            "Fund unconditional housing and hot baths instead of humiliating relief rules!",
            "Welfare should warm homes, never police working folks' private romance!",
          ],
          betrayal: [
            "My stern budget pals are shivering as I torch their cold-shower mandate!",
            "Forget icy discipline! Give every citizen warm water and zero lectures!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Base relief strictly on economic need, never absurd Victorian plumbing tests!",
            "Modern welfare lifts families with dignity, hot water, and real opportunity!",
          ],
          pivot: [
            "Scrap invasive lifestyle rules that cost more to police than they ever save.",
            "Respect poor citizens' privacy just as fiercely as rich parlor privacy.",
          ],
          betrayal: [
            "I promised fiery riots, yet I cited administrative cost efficiency!",
            "My radicals groan at my calm anti-paternalism welfare briefing!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Skip silly cold-shower rules; tie aid to simple job-search steps instead.",
            "Keep relief practical and fair without turning caseworkers into plumbers.",
          ],
          pivot: [
            "Drop intrusive moral plumbing rules and focus aid on rent and groceries.",
            "Taxpayers want sensible results, not bizarre freezing-water experiments.",
          ],
          betrayal: [
            "Both rebels and trustees roll eyes at my calm rent-and-groceries pitch!",
            "My crowd wanted fireworks, not practical household budget forms!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Public relief must encourage sturdy habits, work ethic, and strict thrift!",
            "Skip bizarre shower rules, just tighten work requirements and trim handouts!",
          ],
          pivot: [
            "Focus charity through local churches and work programs over cash stipends.",
            "Taxpayers deserve firm accountability whenever state aid flows out.",
          ],
          betrayal: [
            "My generous welfare base is booing as I demand strict work conditions!",
            "I cheered easy stipends all week, yet today I tighten the charity purse!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Icy morning showers build iron willpower! No warm handouts for idle passions!",
            "Cut the soft stipends! Cold water and stern discipline forge real grit!",
          ],
          pivot: [
            "Require brisk cold-water regimens and curfew pledges for all public relief.",
            "Pampered aid weakens civic character; brace the poor with brisk plumbing!",
          ],
          betrayal: [
            "My luxury-loving base is stunned as I prescribe freezing moral showers!",
            "I traded warm velvet parlors for preaching icy plumbing to the poor!",
          ]
        ),
      ],
      "midwife-whisper-clinic": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Open free modern family clinics on every block and chase the censors off!",
            "Working women deserve honest medical advice, never whispered back-alley fear!",
          ],
          pivot: [
            "Fund neighborhood nurse clinics fully and protect every pamphlet printed!",
            "Healthcare belongs to doctors and patients, never pamphlet-burning mobs!",
          ],
          betrayal: [
            "My puritan patrons are clutching collars as I cheer modern ward clinics!",
            "Forget censorship! Print honest family health guides on public presses!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Fund discreet public health clinics staffed by trained nurses and doctors!",
            "Confidential medical advice saves lives and strengthens modern families!",
          ],
          pivot: [
            "Protect nurse clinics from street harassment and guarantee full privacy.",
            "Public health works best when citizens trust calm, scientific guidance.",
          ],
          betrayal: [
            "I vowed bold street protests, yet I pitched quiet certified nurse rooms!",
            "My agitators sigh at my textbook clinical-confidentiality charter!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Let licensed hospitals offer discreet family guidance by patient request.",
            "Fund practical maternal care cleanly without turning clinics into billboards.",
          ],
          pivot: [
            "Keep family health advice inside regular ward offices with quiet respect.",
            "Support nurses and doctors while letting local parishes speak their piece.",
          ],
          betrayal: [
            "Both activists and censors glare at my quiet hospital-wing compromise!",
            "My base wanted a fierce culture clash, not calm clinic signage!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Keep tax dollars out of controversial clinics! Let private doctors handle it!",
            "Families and private physicians decide intimate advice, not state bureaus!",
          ],
          pivot: [
            "Fund basic maternity wards while leaving modern advice books to private care.",
            "Respect taxpayers' diverse consciences by staying out of whisper clinics.",
          ],
          betrayal: [
            "My progressive base is shouting as I defund public family clinics!",
            "I praised open ward care all month, yet today I pull the clinic budget!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Padlock those scandalous pamphlet clinics! Traditional duty needs no booklets!",
            "Not one brass penny for subversive clinics undermining grand old customs!",
          ],
          pivot: [
            "Ban modern family booklets from civic halls and uphold ancestral norms.",
            "State funds support traditional large families, never sneaky advice rooms.",
          ],
          betrayal: [
            "My modern-minded voters are horrified as I padlock nurse advice rooms!",
            "I ditched public science to thunder against discreet medical pamphlets!",
          ]
        ),
      ],
      "corset-rib-insurance": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Ban mandatory tight corsets at work AND bill bosses double for every faint!",
            "Department stores squeezing clerks breathless? Unionize the floor today!",
          ],
          pivot: [
            "Make employers pay 100% of dress-code injuries and abolish rib-crushing uniforms!",
            "Workers' lungs outrank floor managers' snooty mannequin fantasies!",
          ],
          betrayal: [
            "My retail-baron pals are choking as I bill them for every fainting clerk!",
            "Forget stiff shop uniforms! Let clerks breathe free on company coin!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Cover uniform-caused injuries under workers' comp and ban unsafe lacing!",
            "If a store mandates a costume, that store owns the health bill cleanly!",
          ],
          pivot: [
            "Require breathable work attire options alongside fair employer health plans.",
            "Protect shop clerks from fainting injuries with clear workplace medical rules.",
          ],
          betrayal: [
            "I swore to picket every store, yet I wrote a crisp workers'-comp clause!",
            "My fiery crowd groans at my polite occupational-attire addendum!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Cover true job-mandated injuries while letting stores keep neat dress codes.",
            "Give clerks a choice of loose blazers so nobody faints OR sues the shop.",
          ],
          pivot: [
            "Split workplace coverage fairly for big stores and spare tiny boutiques.",
            "Encourage sensible uniforms so fainting-couch claims vanish naturally.",
          ],
          betrayal: [
            "Both clerks and shop owners sigh at my breathable-blazer compromise!",
            "My base wanted fireworks, and I handed them a sensible uniform catalog!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Forcing shops to insure fashion choices invites endless bogus fainting claims!",
            "Let workers choose comfortable jobs without piling mandates on retailers!",
          ],
          pivot: [
            "Keep workers' comp strictly for factory accidents, never wardrobe woes.",
            "Adding boutique insurance rules squeezes small shops harder than any corset.",
          ],
          betrayal: [
            "My shop-clerk base is booing as I block fainting-couch health claims!",
            "I defended store workers all week, yet today I side with tight dress codes!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Proper posture builds poise! Never reward delicate swooning with state claims!",
            "Shop owners dictate dignified attire; fragile clerks should find other posts!",
          ],
          pivot: [
            "Uphold strict grand-emporium standards without coddling every sigh.",
            "Classic elegance demands discipline, never soft employer sofa-insurance.",
          ],
          betrayal: [
            "My labor caucus is stunned as I tell fainting clerks to sit up straight!",
            "I tossed aside workplace health to praise stern Victorian rib posture!",
          ]
        ),
      ],
      "lonely-bachelor-tax": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Never tax single workers! Tax billionaire mansions and fund free dances for all!",
            "Why punish broke bachelors when factory wages barely cover one bowl of soup?",
          ],
          pivot: [
            "Abolish marital tax penalties and throw open free community jazz halls!",
            "Want more happy couples? Raise wages and cut rent instead of taxing singles!",
          ],
          betrayal: [
            "My matchmaker buddies are gasping as I kill the stubborn-bachelor tax!",
            "Forget wedding penalties! Let single folks dance free without treasury fines!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Treat single and married taxpayers fairly! Fund voluntary civic socials cleanly!",
            "Never use tax penalties to bully consenting adults into hasty weddings!",
          ],
          pivot: [
            "Support community dance halls through general parks budgets, not bachelor fines.",
            "Keep the tax code neutral on romance while helping young families afford rent.",
          ],
          betrayal: [
            "I promised wild public romance balls, yet I preached neutral tax brackets!",
            "My rowdy base yawns at my sensible marriage-neutral revenue code!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Skip punitive bachelor taxes; just toss modest civic grants to charity balls.",
            "Offer gentle wedding tax breaks without fining happy singles for living solo.",
          ],
          pivot: [
            "Keep the tax code calm and let neighborhood clubs run their own mixers.",
            "Reward families softly rather than chasing confirmed bachelors with bills.",
          ],
          betrayal: [
            "Both singles and matchmakers glare at my mild charity-ball grant!",
            "My zealous crowd wanted sparks, not a gentle community mixer stipend!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Keep the taxman out of citizens' love lives! Never invent new romance levies!",
            "Strong families grow from free choice and thriving jobs, not bachelor fines!",
          ],
          pivot: [
            "Cut taxes for everyone so young folks can afford rings without state balls.",
            "Government matchmaking dances are peak bureaucratic bloat; cancel the bill!",
          ],
          betrayal: [
            "My traditionalist base is fuming as I defend carefree untaxed bachelors!",
            "I preached marriage values all month, now I slash the matchmaking fund!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Tax every shirking bachelor double! Civic duty means rings, heirs, and waltzes!",
            "Confirmed solo dandies dodge family duty! Fund grand state matchmaking balls!",
          ],
          pivot: [
            "Impose a brisk celibacy levy on unwed gentlemen past thirty to swell halls.",
            "A vigorous nation rewards wedlock and nudges reluctant bachelors to dance!",
          ],
          betrayal: [
            "My fiercely single base is shrieking as I levy a bachelor waltz tax!",
            "I ditched personal liberty to herd grumpy singles onto state dance floors!",
          ]
        ),
      ],
      "hangover-tonic-ward": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Open free Sunday hangover lounges with ice packs, broth, and brass jazz!",
            "Harm reduction saves lives! Workers deserve gentle care after wild nights!",
          ],
          pivot: [
            "Fund free city recovery clinics so shaky revelers stay out of crowded ERs!",
            "Tomato juice and nurses beat jail cells every single Sunday morning!",
          ],
          betrayal: [
            "My stern dry-league pals are fainting as I cheer Sunday hangover parlors!",
            "Forget morning lectures! Pour free spiced tomato juice for the whole ward!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Staff calm Sunday nurse triage lounges to keep emergency rooms free for trauma!",
            "Smart public harm-reduction clinics save hospital coin and treat folks kindly!",
          ],
          pivot: [
            "Pair voluntary recovery wards with discreet counseling for folks who ask.",
            "Fund hangover hydration stations using existing nightlife license fees!",
          ],
          betrayal: [
            "I vowed endless jazz brunches, yet I cited ER triage cost savings!",
            "My party crew groans at my sensible license-funded hydration clinic!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Charge a five-buck recovery copay so revelers fund their own ice packs.",
            "Run one small downtown triage tent on holidays without bloating city wards.",
          ],
          pivot: [
            "Let nightclubs chip into a modest Sunday nurse fund for their own guests.",
            "Offer basic electrolyte care at cost so taxpayers don't foot champagne tabs.",
          ],
          betrayal: [
            "Both partygoers and scolds frown at my five-buck tomato-juice copay!",
            "My loud base wanted drama, not a self-funding Sunday clinic ledger!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "If you danced till four on bathtub gin, buy your own pickle juice and aspirin!",
            "Taxpayer hospitals treat real illness, not self-inflicted speakeasy headaches!",
          ],
          pivot: [
            "Let private pharmacies sell Sunday tonics instead of opening city lounges.",
            "Personal responsibility beats taxpayer-funded velvet recovery couches!",
          ],
          betrayal: [
            "My roaring-twenties base is groaning as I slam Sunday tonic wards shut!",
            "I needed two ice packs last Sunday, yet today I preach personal grit!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Pamper Sunday hangovers? March tipsy revelers straight to street-sweeping!",
            "A throbbing skull is nature's sermon against vice! Zero mercy wards!",
          ],
          pivot: [
            "Shutter speakeasies instead of cushioning sinners with chilled tomato juice.",
            "Public coin must never comfort dissolute midnight revelry.",
          ],
          betrayal: [
            "My cabaret allies are stunned as I sentence hangovers to broom duty!",
            "I traded velvet brunches for thunderous sermons against speakeasy gin!",
          ]
        ),
      ],
      "velvet-bed-housing": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Heat every honeymoon flat to toasty perfection or seize the slumlord's mansion!",
            "Freezing newlyweds while landlords hike rents? Crank the boilers and freeze rent!",
          ],
          pivot: [
            "Enforce iron winter heat laws and fine greedy landlords triple every cold night!",
            "Warm radiators are a basic human right, never a luxury honeymoon upgrade!",
          ],
          betrayal: [
            "My landlord buddies are sweating through fur coats as I mandate full heat!",
            "Forget passive rental income! Warm every drafty bedroom by sundown!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Pass enforceable winter habitability codes with fast tenant heat relief!",
            "If a landlord collects rent in January, working radiators are non-negotiable!",
          ],
          pivot: [
            "Offer weatherproofing grants to small landlords and fine chronic slumlords.",
            "Let tenants legally deduct emergency coal costs whenever boilers go cold.",
          ],
          betrayal: [
            "I vowed landlord evictions, yet I proposed neat weatherproofing grants!",
            "My radicals roll eyes at my calm rent-escrow radiator standard!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Mandate safe 65-degree winter minimums while letting fair leases cover fuel.",
            "Inspect repeat slumlord offenders cleanly without crushing honest duplexes.",
          ],
          pivot: [
            "Set clear heat floors and give small owners low-cost boiler repair loans.",
            "Keep newlyweds warm and honest building keepers solvent through frost.",
          ],
          betrayal: [
            "Both tenant unions and landlords glare at my 65-degree compromise!",
            "My base wanted sparks, and I handed them a sensible thermostat dial!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Rigid heat mandates and rent caps stop new flats from ever getting built!",
            "Enforce written lease promises in court without piling costly city inspections!",
          ],
          pivot: [
            "Encourage booming new housing supply so bad slumlords lose every tenant.",
            "Cut coal taxes so landlords afford full steam without hiking parlor rents.",
          ],
          betrayal: [
            "My shivering tenant base is booing as I block winter radiator laws!",
            "I wore four sweaters last night, yet today I defend chilly lease terms!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Property owners rule their brick halls! Tell shivering tenants to buy quilts!",
            "State meddling in private leases destroys noble estate rights! Hands off!",
          ],
          pivot: [
            "Uphold absolute landlord autonomy and reject populist housing interference.",
            "Brisk winter air toughens young newlyweds better than pampered steam.",
          ],
          betrayal: [
            "My working-class allies are horrified as I tell newlyweds to knit quilts!",
            "I abandoned warm homes to champion absolute feudal landlord rights!",
          ]
        ),
      ],
      "scandal-clinic-privacy": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Seize the scandal rags bribing orderlies! Healthcare is a right, never tabloid bait!",
            "Burn the gossip press's bribe funds and lock every worker's medical chart tight!",
          ],
          pivot: [
            "Guarantee ironclad clinic privacy so terrified workers never dodge treatment!",
            "Universal wards collapse the instant millionaire tabloids peek in doctor files!",
          ],
          betrayal: [
            "My muckraker buddies are sobbing as I padlock every spicy ward chart!",
            "Forget front-page gossip! Patient dignity beats juicy whispers every day!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Pass a strict Patient Secrecy Act and fine any editor caught bribing nurses!",
            "Confidential public clinics beat silent epidemics better than moral panic ever will!",
          ],
          pivot: [
            "Seal individual patient names by statute and release only anonymous ward counts.",
            "Protect medical records under binding civil-rights law with real court penalties.",
          ],
          betrayal: [
            "I promised wild tabloid scoops, yet I drafted a crisp Medical Secrecy Statute!",
            "My noisy crowd yawns at my clean anonymized-epidemiology ordinance!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Seal private names while letting city doctors publish anonymous outbreak tallies.",
            "Fine bribed orderlies sharply without gagging reporters on real hospital graft.",
          ],
          pivot: [
            "Split the difference: lock personal charts, keep public-health totals open.",
            "Guard patients from humiliation while letting watchdogs audit clinic budgets.",
          ],
          betrayal: [
            "Both gossip hawks and secrecy purists sigh at my anonymous-tallies truce!",
            "My crowd wanted fireworks, and I handed them clean clinical bookkeeping!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Let private hospitals enforce contract secrecy and jail bribers for plain theft!",
            "Skip new health-privacy bureaus! Existing property and contract laws already work!",
          ],
          pivot: [
            "Private clinics guard paying clients fiercely without meddling city chart boards.",
            "Prosecute orderly bribery under theft law and leave honest physicians alone.",
          ],
          betrayal: [
            "My gossip-column donors are furious as I lock up every spicy clinic ledger!",
            "I chuckled at clinic rumors yesterday, yet today I jail chart-leakers for theft!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Nail the parlor-ailment ledger to the courthouse door! Public shame cures vice!",
            "Only guilty libertines beg for sealed charts! Post every name at high noon!",
          ],
          pivot: [
            "Hand city moral wardens full ward rolls so wicked habits cannot hide behind ink.",
            "Private embarrassment bows to stern civic policing of unseemly parlor conduct.",
          ],
          betrayal: [
            "My privacy-loving base is fainting as I nail clinic charts to courthouse oak!",
            "I ditched doctor secrecy to roar for public shaming of every blushing patient!",
          ]
        ),
      ],
    ]
  }
}
