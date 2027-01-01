extension DebateResponses {
  /// Expansion response matrices for Speech & Culture (`publicSpectacle`) and
  /// Power & Courts (`parlorBureaucracy`) — 16 prompts × 5 ideologies × 3 tiers × 2 lines.
  static func expansionSpectacleAndBureaucracy() -> [String: [Ideology: ResponseTiers]] {
    var map: [String: [Ideology: ResponseTiers]] = [:]
    map.merge(expansionSpectacle()) { _, new in new }
    map.merge(expansionBureaucracy()) { _, new in new }
    return map
  }

  private static func expansionSpectacle() -> [String: [Ideology: ResponseTiers]] {
    [
      "naked-statue-brass-leaf": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Melt the censors' brass fig leaves and sculpt even bolder marble rebels!",
            "Unbolt every prude's shield! Free art should make stiff aldermen blush!",
          ],
          pivot: [
            "Keep wrenches off public art and spend the metal on neighborhood fountains.",
            "Reject morality censors; marble anatomy never hurt a single citizen.",
          ],
          betrayal: [
            "My prim allies are fainting as I cheer gloriously unshielded statues!",
            "Forget modesty shields! Let every plaza hero pose proud in pure marble!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Defend artistic freedom! Classical sculpture needs zero hinged hardware!",
            "Taxpayers should fund museums, not municipal squads bolting brass leaves!",
          ],
          pivot: [
            "Leave historic statues untouched and post helpful art plaques instead.",
            "Let museum curators, never panicked censors, guide plaza exhibitions.",
          ],
          betrayal: [
            "I vowed bold street murals, yet here I am proposing tasteful art plaques!",
            "My firebrands groan at my polite Curatorial Independence Charter!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Leave classical statues bare in museums, plant tall hedges near schools.",
            "Skip clanking brass hinges; tasteful ivy around the pedestal is plenty.",
          ],
          pivot: [
            "Let each ward vote on its own plaza hedges without citywide wrench squads.",
            "Respect classic art while keeping civic squares welcoming for all ages.",
          ],
          betrayal: [
            "Both sculptors and prudes are glaring at my diplomatic boxwood hedges!",
            "My base wanted a culture war, and I offered tasteful garden landscaping!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Family plazas deserve tasteful drapes! Bolt tidy bronze leaves on the bold ones!",
            "Public squares belong to modest families, not shocking Parisian studios!",
          ],
          pivot: [
            "Add discreet sculpted drapery to central fountains and keep peace in town.",
            "Preserve community decency without smashing classic stonework.",
          ],
          betrayal: [
            "My bohemian base is booing as I haul out bronze modesty leaves!",
            "I hailed fearless art all month, yet now I am dressing marble statues!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Weld heavy iron aprons onto every shameless statue before sundown!",
            "Nude marble in broad daylight? Cover every inch or haul them to the cellar!",
          ],
          pivot: [
            "Replace scandalous pagan figures with stern clothed generals immediately.",
            "Civic morals demand riveted brass shields on every bold plaza carving.",
          ],
          betrayal: [
            "My avant-garde pals are shrieking as I weld iron aprons onto marble!",
            "I abandoned every bohemian oath to lead the brass fig-leaf brigade!",
          ]
        ),
      ],
      "ankle-hemline-inspector": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Snap every warden's yardstick! Flappers hike hems as high as they please!",
            "Burn the dress codes! Liberation starts right above the dancing knee!",
          ],
          pivot: [
            "Fire the hemline patrols and spend those wages on paved dance halls.",
            "No state clerk gets to wave a ruler at any free citizen's ankles.",
          ],
          betrayal: [
            "My stern moralist pals are gasping as I cheer sky-high flapper skirts!",
            "Forget yardsticks! Let the whole boulevard flash scandalous silk knees!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Outlaw hemline policing! Wardens belong directing traffic, not measuring knees!",
            "Personal wardrobe freedom is a basic liberty in any modern republic!",
          ],
          pivot: [
            "Abolish street dress fines and focus police strictly on real street crime.",
            "Respect every citizen's right to dress for jazz nights without harassment.",
          ],
          betrayal: [
            "I promised wild rebellions, yet I am writing a tidy police-priority memo!",
            "My radicals yawn as I cite municipal liberty statutes against yardsticks!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Ban street yardsticks, just let private tea rooms post their own dress rules.",
            "Keep police out of fashion; polite norms settle hemlines faster than fines.",
          ],
          pivot: [
            "Skip city hemline inspectors and trust sensible neighborhood standards.",
            "Neither side wants sidewalk rulers; let tailors and shoppers work it out.",
          ],
          betrayal: [
            "Both flappers and censors roll their eyes at my calm tea-room carve-out!",
            "My zealous crowd wanted fireworks, not polite dress-code federalism!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Dignified avenues need decent standards! Fine brazen knee-flashing on Main!",
            "Modest attire protects public grace; clear dress ordinances keep order!",
          ],
          pivot: [
            "Post polite municipal dress guidelines along family promenades and parks.",
            "Keep cabaret fashions inside clubs instead of parading by city hall.",
          ],
          betrayal: [
            "My wild jazz base is booing as I hand yardsticks to sidewalk wardens!",
            "I danced at every speakeasy all week, now I scold bare knees on Main!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Deploy brass-ruler squads at dawn! Bare ankles herald the fall of empire!",
            "Mandatory floor-length wool for all! Jail anyone flashing a saucy knee!",
          ],
          pivot: [
            "Enforce traditional Victorian hemlines with swift fines on every corner.",
            "Decadent flapper skirts rot civic discipline; bring back strict wardens!",
          ],
          betrayal: [
            "My flapper voters are speechless as I demand ankle-to-chin wool!",
            "I ditched the jazz age to lead a brass-ruler crusade against knees!",
          ]
        ),
      ],
      "bodice-ripper-library": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Put the steamiest romance novels front and center! Free passion for all!",
            "Smash the locked censorship shelves! Every worker deserves swooning pulp!",
          ],
          pivot: [
            "Stock bold romances beside classics and let readers pick their own thrills.",
            "Fund neighborhood libraries to buy double copies of every spicy bestseller!",
          ],
          betrayal: [
            "My prude allies are clutching pearls as I stack steamy pulps eye-high!",
            "Forget dry lectures! Give every taxpayer a scandalous hardcover tonight!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Trust trained librarians, not panicked censors, to shelve adult fiction!",
            "Open access beats book bans! Label romance aisles clearly and step back!",
          ],
          pivot: [
            "Keep adult romance in its own clearly marked lounge away from primers.",
            "Defend every reader's freedom to borrow swooning novels without shame.",
          ],
          betrayal: [
            "I promised a fiery book parade, yet I proposed neat Dewey decimal tags!",
            "My wild crowd groans as I celebrate sensible library aisle signage!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Keep spicy romances on the upper adult shelf, never banned, never forced.",
            "Let librarians carry popular pulp behind a calm adult card check.",
          ],
          pivot: [
            "Put swooning paperbacks in the evening reading room where teens skip them.",
            "Zero book burnings, just sensible shelving so grandparents stop fainting.",
          ],
          betrayal: [
            "Both pulp fans and censors frown at my polite top-shelf compromise!",
            "My base wanted a bonfire or a parade, and I handed them a stepladder!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Taxpayers fund history and math, not breathless dime-store bodice-rippers!",
            "Let private bookshops sell spicy pulp; keep public libraries wholesome!",
          ],
          pivot: [
            "Spend tight library budgets on timeless classics over fleeting romance rags.",
            "Place racy fiction behind the desk by request only, not at eye level.",
          ],
          betrayal: [
            "My pulp-loving voters are gasping as I hide their favorite romances!",
            "I cheered free reading all week, yet today I lock the romance stacks!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Confiscate every scandalous bodice-ripper and roast marshmallows over the ash!",
            "Trashy romance melts civic virtue! Purge the stacks down to Latin grammars!",
          ],
          pivot: [
            "Ban lurid love stories from every civic building and fine smut printers.",
            "Libraries exist for stern heritage, never breathless velvet daydreaming.",
          ],
          betrayal: [
            "My bohemian base is horrified while I raid the romance aisle with matches!",
            "I traded free speech for demanding dusty Latin grammars on every shelf!",
          ]
        ),
      ],
      "tango-hip-gap-law": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Crush the hip-calipers! Dance cheek-to-cheek until the floorboards melt!",
            "Let lovers dip to the floor! No alderman dictates the rhythm of passion!",
          ],
          pivot: [
            "Repeal dance-floor spacing laws and let bands play twice as loud!",
            "Keep moral bouncers off the parquet; tango belongs to breathless rebels!",
          ],
          betrayal: [
            "My prim caucus is fanning itself as I cheer close-grip midnight tangos!",
            "Forget six inches of daylight! Let the whole ballroom dip as one!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Throw out silly caliper laws! Cities regulate fire exits, never tango hips!",
            "Consensual dancing is free expression; disband the rhythm police today!",
          ],
          pivot: [
            "Let each dance hall choose its own lively vibe without municipal rulers.",
            "Focus ballroom inspectors on sturdy floors and clean air, not hip gaps.",
          ],
          betrayal: [
            "I swore to turn the hall upside down, yet I cited fire-exit capacity!",
            "My jazz pals yawn at my reasonable ballroom ventilation speech!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Skip brass calipers; keep family halls modest and let late clubs tango wild.",
            "No spacing police on the dance floor, just polite house rules before nine.",
          ],
          pivot: [
            "Leave hip distance to bandleaders instead of wasting court dockets.",
            "Separate daytime waltz teas from midnight tango clubs and call it peace.",
          ],
          betrayal: [
            "Both tango fans and moralists roll eyes at my nine-o'clock split!",
            "My fiery crowd wanted rebellion, not separate shifts for waltz and tango!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Respectable ballrooms need wholesome space! Keep six inches of decorum!",
            "Wild hip-dipping wrecks family dance halls; clear floor rules keep grace!",
          ],
          pivot: [
            "Enforce dignified spacing at civic dances so parents feel proud visiting.",
            "Support traditional waltz etiquette over scandalous foreign tango dips.",
          ],
          betrayal: [
            "My speakeasy base is howling as I march out with brass hip-calipers!",
            "I led the tango line last night, yet today I demand six inches of air!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Six inches? Make it two feet and outlaw the wicked tango altogether!",
            "Breathless ballroom dips invite ruin! Restore solemn square marches now!",
          ],
          pivot: [
            "Revoke licenses of any hall allowing dipped embraces or dim gaslamps.",
            "Inspect every dance floor with stern wardens armed with two-foot staves.",
          ],
          betrayal: [
            "My wildest jazz fans are stunned as I ban tango for solemn marches!",
            "I threw away my dancing shoes to measure ballroom virtue with a yardstick!",
          ]
        ),
      ],
      "gossip-rag-libel": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Print EVERY dirty minister secret on the front page! Humiliate the elites!",
            "No gag orders for crooked officials! Let gossip presses expose the lot!",
          ],
          pivot: [
            "Shield whistleblowing tabloids whenever cabinet hypocrites get caught.",
            "If a senator preaches virtue by day and sneaks out by night, print it!",
          ],
          betrayal: [
            "My scandalous cabinet pals are sweating as I yell to print every affair!",
            "Forget gentlemanly silence! Spill every velvet secret to the newsboys!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Protect a fierce free press! Only proven malicious lies belong in court!",
            "Never gag papers over true cabinet gossip; sunlight cures hypocrisy!",
          ],
          pivot: [
            "Allow civil libel suits for pure fiction while keeping real scoops free.",
            "Public officials accept tougher press scrutiny when they take the oath.",
          ],
          betrayal: [
            "I swore to print wild rumors, yet I cited strict truth-defense libel law!",
            "My agitators sigh at my textbook First Amendment newsroom balance!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Keep papers free on public corruption, but let private families sue lies.",
            "Require one verified witness before printing spicy bedroom headlines.",
          ],
          pivot: [
            "No prior gag orders, just fast printed retractions when rags get it wrong.",
            "Protect honest investigative ink without rewarding brazen rumor mills.",
          ],
          betrayal: [
            "Both muckrakers and ministers glare at my one-witness retraction rule!",
            "My base wanted juicy headlines, not a calm journalistic standards clause!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Fine gutter gossip rags that wreck marriages just to sell nickel papers!",
            "Strengthen libel penalties so yellow sheets respect private household honor!",
          ],
          pivot: [
            "Let wronged spouses collect hefty damages from reckless scandal sheets.",
            "Decent journalism covers policy, not peeping through ministerial drapes.",
          ],
          betrayal: [
            "My muckraking base is shouting as I muzzle the spicy scandal sheets!",
            "I bought three tabloids this morning, yet now I fine the gossip press!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Padlock every insolent scandal press! Defaming ministers is near treason!",
            "Seize the gossip type-blocks at dawn! State honor outranks street chatter!",
          ],
          pivot: [
            "Require royal censor stamps before any paper prints a statesman's name.",
            "Whip yellow-press editors who dare mock noble cabinet households.",
          ],
          betrayal: [
            "My free-speech rebels are horrified as I padlock the newsboy presses!",
            "I ditched open debate to demand royal censors guarding cabinet gossip!",
          ]
        ),
      ],
      "peep-show-nickelodeon": [
        .radical: ResponseTiers(
          trueBeliever: [
            "License every winking shadow-parlor and let puppet artists run co-ops!",
            "Workers crave cheeky nickel laughs after twelve hours at the mill!",
          ],
          pivot: [
            "Legalize playful silhouette arcades so shady gangsters lose their racket.",
            "Tax fancy operas instead of harassing penny-arcade shadow-puppeteers!",
          ],
          betrayal: [
            "My prim allies are blushing furiously as I champion winking arcades!",
            "Forget respectable theaters! Put naughty shadow puppets on Main Street!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "License adult shadow-arcades cleanly in theater districts with age doors!",
            "Smart zoning beats secret back-alley parlors every single evening!",
          ],
          pivot: [
            "Allow tasteful silhouette revues after dusk with honest safety licenses.",
            "Regulate arcade doorways fairly instead of wasting police on puppets.",
          ],
          betrayal: [
            "I promised wild boulevards, yet I drafted a crisp adult-zoning map!",
            "My radicals roll their eyes at my polite theater-district age check!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Keep winking parlors down by the harbor midway, away from Main Street.",
            "Issue a few strict licenses in the nightlife strip and keep shops calm.",
          ],
          pivot: [
            "Permit cheeky silhouette shows past nine with plain, modest storefronts.",
            "Don't ban nickelodeons outright; just zone them past the opera bridge.",
          ],
          betrayal: [
            "Both arcade fans and shopkeepers sigh at my harbor-midway compromise!",
            "My bold caucus wanted sparks, not a quiet zoning line past the bridge!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Keep Main Street welcoming for respectable merchants, not winking peep boxes!",
            "Deny Main Street permits! Cheeky silhouette dens drag down family trade!",
          ],
          pivot: [
            "Let neighborhood shopkeepers veto sleazy arcades on their own blocks.",
            "Preserve proud retail avenues by refusing adult nickelodeon licenses.",
          ],
          betrayal: [
            "My nightlife crowd is booing as I kick winking puppets off Main Street!",
            "I loved those shadow reels yesterday, yet today I vote with shopkeepers!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Smash every wicked shadow-box to splinters! Ban winking puppets citywide!",
            "Silhouette vice corrodes the soul! Raid the nickelodeons with axes!",
          ],
          pivot: [
            "Outlaw all provocative puppetry and replace arcades with patriotic dioramas.",
            "Zero tolerance for sneaky coin-slot titillation anywhere in the realm!",
          ],
          betrayal: [
            "My cabaret base is stunned as I swing an axe at shadow puppets!",
            "I tossed aside playful satire to preach stern patriotic dioramas!",
          ]
        ),
      ],
      "scandalous-opera-encore": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Let the soprano's corset burst! If the high C shatters lace, cheer louder!",
            "Free the singers from stifling silk! Smash stuffy aristocratic dress rules!",
          ],
          pivot: [
            "Back the singers' right to ditch tight stays and blow the roof off!",
            "If rich box-holders fog their monocles, that means the art is working!",
          ],
          betrayal: [
            "My Victorian allies are fainting as I cheer exploding soprano corsets!",
            "Forget opera manners! Let every encore pop brass buttons off the stage!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Never censor live opera! Give vocalists breathable costumes by choice!",
            "State stages must protect artistic passion, not fine breathless high notes!",
          ],
          pivot: [
            "Keep censors out of costume rooms and let directors stage bold encores.",
            "Upgrade opera tailoring for singer comfort without banning dramatic flair.",
          ],
          betrayal: [
            "I vowed theatrical mayhem, yet here I am praising ergonomic tailoring!",
            "My unruly fans yawn at my respectful costume-room autonomy memo!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Keep censors away; just stitch one extra safety clasp for matinees.",
            "Let evening gala encores thrill the gallery while Sunday shows stay tame.",
          ],
          pivot: [
            "No state fines for popped laces; leave wardrobe mishaps to the stagehand.",
            "Offer a cheerful program advisory without policing the soprano's lungs.",
          ],
          betrayal: [
            "Both divas and prudes groan at my sensible Sunday-matinee clasp!",
            "My loud base wanted an encore riot, not a spare sewing-kit button!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Taxpayer opera houses must uphold refined grace, not burlesque stunts!",
            "Keep state symphony nights dignified! Save popping stays for rowdy clubs!",
          ],
          pivot: [
            "Require sturdy costume clasps at state-funded performances to keep class.",
            "Preserve family prestige in the opera boxes without banning great music.",
          ],
          betrayal: [
            "My wild arts base is booing as I demand reinforced soprano clasps!",
            "I applauded that encore three times, yet now I call it undignified!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Drop the velvet curtain on shameless sopranos! Enforce strict iron modesty!",
            "Popping stays in the Grand Opera is pure decadence! Fine the whole cast!",
          ],
          pivot: [
            "Mandate solemn robes on the state stage and expel theatrical exhibitionists.",
            "Restore noble restraint to our opera hall before civilization unravels!",
          ],
          betrayal: [
            "My cabaret voters are horrified as I drape sopranos in solemn wool!",
            "I ditched dramatic glamour to scold high notes from the censor's chair!",
          ]
        ),
      ],
      "boudoir-portrait-grant": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Fund sultry velvet portraits of EVERY dockworker! Glamour is for the masses!",
            "Why should only dukes lounge on satin canvases? Give workers bold oil grants!",
          ],
          pivot: [
            "Pay struggling artists fairly to paint cheeky portraits of everyday folk.",
            "Redirect pompous statue budgets into vibrant neighborhood portrait studios.",
          ],
          betrayal: [
            "My frugal caucus is choking as I champion taxpayer fainting-couch art!",
            "Forget dull realism! Paint every baker reclining on crimson velvet!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Let an independent Arts Council award grants on talent, cheeky or classic!",
            "Politicians make awful art critics! Fund bold painters without meddling!",
          ],
          pivot: [
            "Support diverse studio fellowships as long as paintings tour public halls.",
            "Modest artist stipends spark culture and tourism far beyond their cost.",
          ],
          betrayal: [
            "I promised spicy gallery riots, yet I defended peer-reviewed arts grants!",
            "My firebrands groan at my tidy museum-touring fellowship rules!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Match private gallery patrons halfway instead of funding chaises outright.",
            "Keep small civic art grants for public murals; boudoir oils stay private.",
          ],
          pivot: [
            "Cap bold studio fellowships at five percent of the museum fund.",
            "Support young painters with public gallery space rather than sofa stipends.",
          ],
          betrayal: [
            "Both painters and penny-pinchers frown at my 5% velvet-canvas cap!",
            "My base wanted passion, and I brought a quiet matching-grant formula!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "If socialites want sultry velvet portraits, let them pay painters themselves!",
            "Not a single taxpayer penny for swooning satin sofa paintings!",
          ],
          pivot: [
            "Cut boutique art stipends and let private collectors patronize studios.",
            "Public funds belong on bridges and roofs, not cheeky parlor oils.",
          ],
          betrayal: [
            "My artist base is roaring in fury as I slash their portrait grants!",
            "I posed on a velvet chaise last Tuesday, yet today I defund the canvas!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Burn those decadent sofa studies! State coin paints only stern founders!",
            "Funding languid velvet portraits? We need marble heroes, not blushing lounges!",
          ],
          pivot: [
            "Redirect every art shilling strictly toward heroic historical battle murals.",
            "Forbid public exhibition of suggestive parlor paintings on state walls.",
          ],
          betrayal: [
            "My salon crowd is speechless as I demand stern battle murals instead!",
            "I traded avant-garde romance for commissioning dusty marble portraits!",
          ]
        ),
      ],
    ]
  }

  private static func expansionBureaucracy() -> [String: [Ideology: ResponseTiers]] {
    [
      "pillow-talk-subpoena": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Zero velvet immunity for crooked ministers! Drag every bribed confidant to court!",
            "If oligarchs brag about looting the vault in bed, print the transcript at dawn!",
          ],
          pivot: [
            "Force testimony on stolen treasury gold while leaving ordinary lovers alone.",
            "Subpoena the bribe ledgers AND whichever paramour signed the yacht deed!",
          ],
          betrayal: [
            "My chatty cabinet buddies are sweating through their silk as I subpoena everyone!",
            "Forget bedroom discretion! Drag every gilded whisper straight before the jury!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Due process bars bedroom fishing trips! Subpoena bank ledgers, not lovers!",
            "Courts must prove graft with real audits, never coerced parlor gossip!",
          ],
          pivot: [
            "Allow subpoenas only with a judge's narrow writ tied to concrete felony proof.",
            "Protect civil intimacy so prosecutors chase money trails instead of romance.",
          ],
          betrayal: [
            "I promised spicy hearings, yet here I am lecturing the chamber on due process!",
            "My radicals groan as I demand a narrow judicial warrant for pillow whispers!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Hear spicy testimony privately in chambers and admit only cold bribery facts.",
            "Shield innocent sweethearts while letting judges subpoena paid accomplices.",
          ],
          pivot: [
            "Keep romance out of the press unless a ledger proves a joint conspiracy.",
            "Let a bipartisan bench screen every whisper before a single blush hits print.",
          ],
          betrayal: [
            "Both muckrakers and romantics hiss at my sealed-chambers evidence filter!",
            "My loud base wanted blood, and I handed them a calm courtroom screen!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Sacred household walls stop prosecutors cold! Keep state snoops out of homes!",
            "Turning domestic partners into state informers rots the bedrock of family order!",
          ],
          pivot: [
            "Uphold ancient domestic privilege and ban sweeping courtroom parlor raids.",
            "Prove graft on paper like gentlemen instead of grilling private households.",
          ],
          betrayal: [
            "My anti-graft hawks are choking while I slam the bedroom courtroom door shut!",
            "I demanded ruthless trials all week, now I shield every parlor whisper!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Haul every illicit paramour before the Star Chamber! Sinners get zero privilege!",
            "Only wedded noble vows earn legal shield; secret flames sing or face the cells!",
          ],
          pivot: [
            "Strip privacy rights from unlawful affairs and purge decadent cabinet rot.",
            "Iron tribunals care nothing for blushing whispers when state loyalty is at stake.",
          ],
          betrayal: [
            "My bohemian allies are fainting as I drag every paramour to the tribunal!",
            "I burned my civil-rights pamphlet to cheer Star Chamber interrogation!",
          ]
        ),
      ],
      "keyhole-wiretap-warrant": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Smash the keyhole spy squads! No state peeping without iron warrants!",
            "Blindfold the secret police! Hotel doors stay shut to warrantless eyes!",
          ],
          pivot: [
            "Require strict public warrants and jail detectives caught hallway-peeping.",
            "Disarm snooping agents before they wiretap every union parlor in town.",
          ],
          betrayal: [
            "My tough-cop pals are sweating as I outlaw warrantless keyhole spying!",
            "Forget state sleuthing! Put a lock on every hallway brass keyhole!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Every keyhole peek requires a signed judicial warrant and probable cause!",
            "Constitutional privacy applies in grand hotels just as much as homes!",
          ],
          pivot: [
            "Throw out warrantless hallway evidence so detectives respect the bench.",
            "Pair fast emergency judge review with strict penalties for illegal peeping.",
          ],
          betrayal: [
            "I promised to fire every detective, yet I praised prompt warrant desks!",
            "My agitators yawn at my textbook Fourth Amendment hallway briefing!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Require warrants for private rooms, allow quick action only in active crimes.",
            "Keep hotel halls warrant-protected while giving judges 24-hour clerks.",
          ],
          pivot: [
            "Demand judicial sign-off on planned stings without tying cops' hands.",
            "Respect bedroom doors while keeping real felony warrants fast and fair.",
          ],
          betrayal: [
            "Both privacy hawks and detectives frown at my 24-hour clerk compromise!",
            "My base wanted fireworks, not a tidy judicial duty roster!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Public hotel hallways are open ground! Don't handcuff detectives chasing crooks!",
            "Honest guests have nothing to hide behind keyholes; let lawmen work!",
          ],
          pivot: [
            "Keep warrant red tape slim so graft rings cannot flush ledgers in time.",
            "Trust vetted investigators to monitor public corridors during live cases.",
          ],
          betrayal: [
            "My libertarian voters are shrieking as I endorse hallway keyhole peeking!",
            "I championed private liberty all month, yet now I hand out brass scopes!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "State detectives need ZERO warrants! Peer through every suspicious keyhole!",
            "Only plotters and libertines fear the sovereign eye in the corridor!",
          ],
          pivot: [
            "Authorize sweeping palace surveillance to crush subversion before dawn.",
            "Order outranks hotel privacy; give inspectors master keys and free rein.",
          ],
          betrayal: [
            "My rebel base is stunned while I hand master keys to secret police!",
            "I abandoned every freedom slogan to cheer warrantless corridor spies!",
          ]
        ),
      ],
      "blindfold-ballot-booth": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Rip off the boss-rigged blindfolds! Workers need floodlights to evict crooks!",
            "Blindfold voting is a Tammany scam so renters accidentally endorse landlords!",
          ],
          pivot: [
            "Junk the velvet gimmicks and fund automatic registration plus free poll trams!",
            "Real secrecy uses solid booths and sunlit ballots, never aristocratic props!",
          ],
          betrayal: [
            "My theatrical caucus is gasping as I shred their satin ballot blindfolds!",
            "Forget operatic mystery! Aim a factory searchlight straight at every ballot!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Mandate bright accessible booths and large-print ballots, never silk blindfolds!",
            "Voting rights mean clear visibility, strict curtains, and audited paper trails!",
          ],
          pivot: [
            "Scrap novelty blindfolds and install standardized steel privacy shields.",
            "Guarantee clean ink, quiet curtains, and bilingual instructions at every ward.",
          ],
          betrayal: [
            "I promised wild carnival polls, yet I drafted a crisp booth-lighting code!",
            "My flamboyant crew groans at my sensible civic-accessibility checklist!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Keep ordinary cloth curtains mandatory and let eccentric voters bring eye-masks.",
            "Split the difference: plain wooden booths standard, zero tax dime on satin.",
          ],
          pivot: [
            "Let each precinct board pick its curtain fabric while barring forced blindfolds.",
            "Skip the satin theater and spend half the budget greasing sticky curtain rods.",
          ],
          betrayal: [
            "Both rebels and purists yawn at my sturdy brass curtain-rod compromise!",
            "My crowd wanted fireworks, and I delivered sensible precinct draperies!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Taxpayer satin blindfolds are fiscal lunacy! Enforce sober paper rolls instead!",
            "Cut frivolous booth theatrics and keep voting strictly verified and orderly!",
          ],
          pivot: [
            "Preserve solemn paper booths and tight precinct rolls without velvet bloat.",
            "Stop spending public coin on cabaret props inside serious polling halls.",
          ],
          betrayal: [
            "My masquerade-club donors are booing as I outlaw their velvet voting masks!",
            "I cheered masked balls all week, yet today I demand bone-dry paper booths!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Blindfold the impulsive mob! Better yet, let only landed elders see the slate!",
            "Wrap common voting in thick silk and mystery so riffraff stop reading closely!",
          ],
          pivot: [
            "Require blindfolded oaths of deference so mass ballots stay duly reverent.",
            "Only property peers deserve clear ink; the noisy rabble can vote by feel!",
          ],
          betrayal: [
            "My transparent-voting crowd is shrieking as I cheer blindfolded ballot boxes!",
            "I torched plain democracy to applaud velvet-masked aristocratic elections!",
          ]
        ),
      ],
      "bathhouse-caucus-quorum": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Drag the sweating senators out of the steam room onto the public floor!",
            "Passing tax cuts in wet towels? Abolish every backroom steam deal today!",
          ],
          pivot: [
            "Nullify any bill voted in a sauna and open every caucus to workers!",
            "If politicians want quorum, they can put their trousers on in public!",
          ],
          betrayal: [
            "My towel-clad allies are blushing madly as I void their sauna bills!",
            "Forget sweaty shortcuts! Put every vote under the public gallery clock!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Pass ironclad Open Meetings laws! Quorum exists strictly in the chamber!",
            "Voters deserve stenographers and sunlight, never foggy eucalyptus votes!",
          ],
          pivot: [
            "Require roll-call votes in public halls; saunas are strictly off-duty.",
            "Publish full visitor logs whenever three senators share a steam bench.",
          ],
          betrayal: [
            "I vowed to raid the bathhouse, yet I wrote a crisp roll-call statute!",
            "My firebrands groan at my polite Sunshine Quorum Amendment!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Let senators chat informally in saunas, but formal votes stay on the floor.",
            "Talking over steam builds compromise; passing laws takes proper coats.",
          ],
          pivot: [
            "Ban towel-quorum votes while allowing friendly bipartisan sauna lunches.",
            "Keep debate informal in parlors and strictly recorded in parliament.",
          ],
          betrayal: [
            "Both sunshine hawks and sauna whips glare at my talk-only compromise!",
            "My base wanted a bathhouse raid, not a rule separating chats from votes!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Informal steam-room sessions break gridlock faster than grandstanding!",
            "Stop micromanaging where statesmen hammer out pragmatic compromises!",
          ],
          pivot: [
            "Allow flexible committee quorums so urgent bills pass before recess.",
            "Private camaraderie in the bathhouse keeps partisan theater in check.",
          ],
          betrayal: [
            "My transparency base is booing as I defend wet-towel senate votes!",
            "I railed against secret clubs all month, now I count eucalyptus quorum!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Roman senators ruled empires from marble baths! Wet towels are tradition!",
            "True statesmen need no gaping gallery; steam-room quorum honors antiquity!",
          ],
          pivot: [
            "Restore ancient patrician bathhouse councils far from noisy crowds.",
            "Governance works best behind locked marble steam doors among peers.",
          ],
          betrayal: [
            "My grassroots comrades are stunned as I hail Roman bathhouse rule!",
            "I ditched open assembly to glorify patrician towel-wrapped quorums!",
          ]
        ),
      ],
      "love-letter-redaction": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Release every unredacted pet name! Voters deserve to read 'Snookums'!",
            "No black ink covering elite folly! Print the whole spicy treaty raw!",
          ],
          pivot: [
            "Keep diplomatic secrets zero! If envoys wrote poetry, let voters laugh!",
            "Ban clerks from censoring anything except genuine military coordinates.",
          ],
          betrayal: [
            "My blushing diplomat pals are sweating as I unseal their pet names!",
            "Forget state dignity! Publish 'Velvet Muffin' in the official gazette!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Public treaties belong to citizens! Never let redaction hide real deals!",
            "Limit black ink strictly to personal addresses, never spicy rhetoric!",
          ],
          pivot: [
            "Publish full treaty text and put embarrassing pet names in an open appendix.",
            "Force clerks to justify every redacted word before an open-records judge.",
          ],
          betrayal: [
            "I promised full gossip leaks, yet I proposed an orderly archival appendix!",
            "My wild base yawns at my balanced Freedom of Information standard!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Keep every policy clause public, just trim pure bedroom endearments.",
            "Show citizens every dollar and border line without printing love poems.",
          ],
          pivot: [
            "Let an archival clerk trim private nicknames after thirty days of review.",
            "Preserve serious treaty records without turning archives into tabloids.",
          ],
          betrayal: [
            "Both transparency hawks and diplomats sigh at my policy-only trim!",
            "My crowd wanted juicy leaks, not a polite thirty-day clerk review!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Redact childish nicknames! Serious state archives need dignity and poise!",
            "Foreign crowns laugh at us when clerks publish ministers' blushing notes!",
          ],
          pivot: [
            "Protect diplomatic embarrassment with discreet black-ink editing.",
            "Publish clean legal treaties and spare families needless public ridicule.",
          ],
          betrayal: [
            "My muckraker voters are booing as I black out the juiciest treaty lines!",
            "I laughed at those letters all morning, yet now I reach for black ink!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Seal the entire diplomatic vault! Common eyes never read royal cables!",
            "Redaction is too mild; lock every treaty note away for a hundred years!",
          ],
          pivot: [
            "Classify all ministerial correspondence to uphold imperial majesty.",
            "Public scrutiny weakens the crown; keep state archives bolted shut.",
          ],
          betrayal: [
            "My open-government allies are horrified as I seal the whole archive!",
            "I threw away transparency to demand century-long royal cable locks!",
          ]
        ),
      ],
      "alimony-filibuster": [
        .radical: ResponseTiers(
          trueBeliever: [
            "March the bailiff right up to the podium and garnish the deadbeat live!",
            "No politician hides behind speech immunity to dodge family support!",
          ],
          pivot: [
            "Strip floor immunity for civil debts so lawmakers face the exact same law!",
            "Dock delinquent senators' pay automatically before they open their mouths!",
          ],
          betrayal: [
            "My twice-divorced donors are panicking as I invite bailiffs to the floor!",
            "Forget legislative shields! Hand the jilted spouse the gavel and the check!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Enforce court support orders automatically through treasury payroll!",
            "Nobody sits above family court, without turning debates into circus raids!",
          ],
          pivot: [
            "Garnish wages cleanly at the clerk's office while keeping floor order.",
            "End deadbeat loopholes for officials with automatic civil deductions.",
          ],
          betrayal: [
            "I promised dramatic floor arrests, yet I proposed clean payroll forms!",
            "My rowdy base groans at my orderly automatic-withholding statute!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Garnish pay right after adjournment so justice wins without floor brawls.",
            "Enforce every dime of alimony at the treasury window, not mid-sentence.",
          ],
          pivot: [
            "Hold bailiffs at the lobby door until the roll call wraps up.",
            "No immunity from debts, just orderly civil collection outside debate.",
          ],
          betrayal: [
            "Both bailiffs and senators glare at my wait-in-the-lobby compromise!",
            "My base wanted a dramatic gavel chase, not a calm clerk window!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Floor immunity protects free debate from political ambush writs!",
            "Settle marital spats in family court, never by hijacking senate speeches!",
          ],
          pivot: [
            "Preserve parliamentary decorum; civil writs wait until session ends.",
            "Weaponizing bailiffs mid-filibuster opens the door to partisan stunts.",
          ],
          betrayal: [
            "My family-values base is shouting as I shield deadbeat speechmakers!",
            "I blasted floor obstruction all week, now I defend filibuster shields!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Bailiffs interrupting noble statesmen? Lock up the insolent writ-servers!",
            "A senator's solemn privilege outranks private parlor quarrels every day!",
          ],
          pivot: [
            "Shield high office from humiliating domestic garnishes during sessions.",
            "Restore august parliamentary immunity against unruly civil meddling.",
          ],
          betrayal: [
            "My egalitarian crowd is stunned as I put statesmen above civil courts!",
            "I traded equal justice for protecting privileged floor immunity!",
          ]
        ),
      ],
      "secret-admirer-lobbyist": [
        .radical: ResponseTiers(
          trueBeliever: [
            "A diamond garter from a rail baron IS felony bribery! Cuff them both!",
            "Throw every orchid-toting lobbyist and blushing senator straight in jail!",
          ],
          pivot: [
            "Ban ALL gifts over five dollars from corporate moguls, romantic or not!",
            "If a tycoon falls in love with a lawmaker, they can buy wild daisies!",
          ],
          betrayal: [
            "My jeweled patrons are choking as I call diamond garters a felony!",
            "Forget parlor romance! Every gifted pearl necklace buys a prison cell!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Treat pricey gifts from regulated barons as strict ethics violations!",
            "Cap gifts at twenty dollars and require public disclosure of sweethearts!",
          ],
          pivot: [
            "Recuse any senator from rail votes if a rail tycoon sends them orchids.",
            "Clear bright-line gift caps beat courtroom debates over true love!",
          ],
          betrayal: [
            "I vowed prison stripes, yet I drafted a crisp recusal-and-cap ledger!",
            "My fiery crowd yawns at my tidy twenty-dollar flower disclosure rule!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Allow a modest bouquet, but anything sparkling triggers automatic recusal.",
            "Cap corporate gifts tightly without prosecuting genuine courtroom romance.",
          ],
          pivot: [
            "Ban diamond trinkets from lobbyists while leaving dinner roses legal.",
            "Require full reporting on gifts over fifty bucks and let voters judge.",
          ],
          betrayal: [
            "Both ethics hawks and romantics sigh at my roses-yes-diamonds-no rule!",
            "My base wanted handcuffs, and I brought a fifty-dollar florist threshold!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Criminalizing romance without proof of a rigged vote is pure overreach!",
            "Prove an actual corrupt quid-pro-quo before jailing flirty admirers!",
          ],
          pivot: [
            "Rely on voters and disclosure rather than felony charges over orchids.",
            "Keep clumsy prosecutors out of senators' personal courtships.",
          ],
          betrayal: [
            "My clean-government base is livid as I defend diamond lobbyist gifts!",
            "I roared against graft all spring, yet today I call orchids pure love!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Generous courtly tokens between industrialists and lords are high culture!",
            "Petty clerks calling diamond garters 'felonies' just envy grand manners!",
          ],
          pivot: [
            "Repeal puritanical gift bans that insult aristocratic hospitality.",
            "Noble patronage and gilded tokens built this capital's finest salons.",
          ],
          betrayal: [
            "My populist allies are howling as I praise gilded baron courtships!",
            "I dumped every anti-bribery vow to toast diamond garters in parliament!",
          ]
        ),
      ],
      "bedpost-notary-stamp": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Hurl the state notary out the bedroom window! Free people need zero wax seals!",
            "Burn the midnight permit books! Smash every boss and clerk policing affection!",
          ],
          pivot: [
            "Abolish snooping parlor clerks and pour their salaries into tenant clinics.",
            "Consenting adults make midnight pacts without a state bureaucrat taking notes.",
          ],
          betrayal: [
            "My red-tape pals are choking as I hurl the notary desk down three flights!",
            "Forget state ledgers! Let citizens whisper past ten gloriously un-notarized!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Strike down bedroom notaries under constitutional privacy! Courts stay in court!",
            "Civil liberty ends the second a salaried clerk leans over a citizen's bedpost!",
          ],
          pivot: [
            "Restrict notary seals strictly to real estate deeds and civil court filings.",
            "Enact a Privacy Charter banning municipal clerks from private residences.",
          ],
          betrayal: [
            "I promised a fiery uprising, yet I drafted a neat Civil-Deed Privacy Charter!",
            "My wild base yawns at my clean boundary between property deeds and dates!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Offer voluntary daytime notaries for odd pacts, zero forced midnight stamps.",
            "Keep wax seals for mortgages and wills; leave twilight parlors peacefully alone.",
          ],
          pivot: [
            "Cap notary hours at 6 PM sharp so both commerce and romance get breathing room.",
            "No clerks in bedrooms, just standard daylight registries for written deals.",
          ],
          betrayal: [
            "Both libertines and clerks groan at my 6 PM business-hours notary truce!",
            "My loud base wanted chaos, and I handed them a sensible office schedule!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Private property is a man's castle! Slash bloated midnight clerk payrolls now!",
            "Big government creeping past the porch with notary ink is peak tax waste!",
          ],
          pivot: [
            "Trust family conscience and church pews instead of hiring salaried bedpost clerks.",
            "Shrink city hall payrolls rather than inventing intrusive midnight stamp fees.",
          ],
          betrayal: [
            "My law-and-order caucus is fainting as I fire every midnight notary clerk!",
            "I championed iron oversight all week, now I chase city clerks off the porch!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Stamp EVERY midnight pact in scalding red wax! Unregistered passion breeds rot!",
            "Station sworn royal notaries on every landing to log every whisper after ten!",
          ],
          pivot: [
            "Require crowned moral witnesses on all late-night parlor vows without appeal.",
            "Strict ledger surveillance keeps the populace obedient past the curfew bell.",
          ],
          betrayal: [
            "My free-spirit crowd is shrieking as I station wax-seal clerks by bedposts!",
            "I torched household privacy to double midnight moral-notary patrols!",
          ]
        ),
      ],
    ]
  }
}
