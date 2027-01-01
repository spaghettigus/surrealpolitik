extension DebateResponses {
  /// Expansion response matrices for Taxes & Currency (`monetarySurrealism`) and
  /// Labor & Infrastructure (`impossibleTransit`) — 16 prompts × 5 ideologies × 3 tiers × 2 lines.
  static func expansionMonetaryAndTransit() -> [String: [Ideology: ResponseTiers]] {
    var map: [String: [Ideology: ResponseTiers]] = [:]
    map.merge(expansionMonetary()) { _, new in new }
    map.merge(expansionTransit()) { _, new in new }
    return map
  }

  private static func expansionMonetary() -> [String: [Ideology: ResponseTiers]] {
    [
      "boudoir-tax-deduction": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Seize every velvet love-nest and turn senator suites into worker dorms!",
            "Bill the aristocrats double and auction their satin pillows for bread!",
          ],
          pivot: [
            "Fine, ban velvet write-offs first, then audit every parlor mattress.",
            "Tax every silk chaise at 90% before we seize the whole penthouse.",
          ],
          betrayal: [
            "My donors are fainting as I yell to burn every silk senator couch!",
            "Forget my plush chambers! Hand the workers the keys to the boudoir!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Cap official chaise deductions and publish every senator's pillow log!",
            "Pass a Sunshine Boudoir Act so voters see what upholstery they fund!",
          ],
          pivot: [
            "Require itemized receipts before any sofa qualifies as legislative work.",
            "Let an ethics board inspect every gilded daybed once per quarter.",
          ],
          betrayal: [
            "I promised chaos, yet now I am auditing sofa tassels by subcommittee!",
            "My wild base is groaning while I draft a polite cushion deduction cap!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Allow one sensible wool loveseat per office and tax extra velvet.",
            "Keep basic parlors deductible, but senators buy their own silk drapes.",
          ],
          pivot: [
            "Cap boudoir deductions at fifty bucks and move on to the budget.",
            "Split the difference: plain oak desks yes, satin canopies no.",
          ],
          betrayal: [
            "My firebrands want pitchforks, yet I am pricing parlor throw pillows!",
            "Both wings hate me for suggesting a reasonable loveseat allowance!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Private suites build diplomatic charm! Keep inspectors out of bedrooms!",
            "Slash red tape on hospitality expenses; high society oils commerce!",
          ],
          pivot: [
            "Trim obvious feather-boa abuse, but protect legitimate parlor hosting.",
            "Let senators self-certify their chaises without noisy auditors.",
          ],
          betrayal: [
            "My own comrades are gasping while I defend velvet senator write-offs!",
            "I spent years cursing elites, and now I am saving their satin couches!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Noble ministers deserve royal parlors! Peasants should stop peeking!",
            "A lord's private salon is sacred tradition, not a ledger for clerks!",
          ],
          pivot: [
            "Restore hereditary palace stipends so ministers never file receipts.",
            "Only titled statesmen should enjoy tax-free velvet suites.",
          ],
          betrayal: [
            "I threw away my entire manifesto to crown senators with silk daybeds!",
            "My revolutionary friends are weeping as I bow to aristocratic lounges!",
          ]
        ),
      ],
      "corset-luxury-tax": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Tax imported silk corsets to the moon and burn the whalebone trusts!",
            "Make duchesses pay triple for lace while seamstresses breathe free!",
          ],
          pivot: [
            "Slap a luxury surcharge on Parisian silk, spare everyday cotton stays.",
            "Soak the opera boxes on French lace to fund garment worker co-ops.",
          ],
          betrayal: [
            "My high-society pals are choking as I cheer a crushing corset tax!",
            "Forget free trade! Let the lace barons cough up every gold franc!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Use a fair luxury tier on French silk to fund breathable fashion grants!",
            "Tax gilded couture stays softly and invest in local tailor guilds!",
          ],
          pivot: [
            "Keep modest lace affordable while taxing diamond-studded corsets.",
            "Pair a gentle fashion tariff with health labels on tight lacing.",
          ],
          betrayal: [
            "I swore to smash every loom, and here I am drafting a neat lace tier!",
            "My zealots are furious at my sensible boutique customs schedule!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Put a small 5% stamp on imported silk and keep homegrown lace free.",
            "Tax only gilded ballroom corsets; let everyday shoppers breathe easy.",
          ],
          pivot: [
            "Try a one-season fashion levy and watch what parlor prices do.",
            "Balance local seamstresses and Parisian chic with a tiny customs fee.",
          ],
          betrayal: [
            "My radical pals wanted a bonfire, not my polite 5% ribbon tax!",
            "I just annoyed puritans and libertines alike with a timid silk compromise!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Hands off shoppers' wardrobes! Bureaucrats have no place near lingerie!",
            "Free markets decide hemlines and laces, never meddling tax clerks!",
          ],
          pivot: [
            "Keep fashion tariffs low so department stores stay bustling all spring.",
            "No new taxes on glamour; let honest competition price every corset.",
          ],
          betrayal: [
            "My puritan base is clutching pearls as I champion untaxed French silk!",
            "I mocked fancy parlors all week, yet now I defend tax-free lingerie!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Ban scandalous French silk outright and mandate sturdy domestic wool!",
            "Foreign lace corrupts civic virtue! Lock the ports against Parisian sin!",
          ],
          pivot: [
            "Tax decadent imports sky-high until parlors return to proper modesty.",
            "Only stern domestic tailoring preserves the republic's posture.",
          ],
          betrayal: [
            "I ditched my bohemian crowd to preach wool modesty and border bans!",
            "My jazz-age friends think I lost my mind banning French lace!",
          ]
        ),
      ],
      "oyster-vat-subsidy": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Free public oyster bars on every corner! Romance belongs to the workers!",
            "Nationalize the shellfish piers and serve every tenement a spicy platter!",
          ],
          pivot: [
            "Subsidize neighborhood clam shacks before giving bankers caviar breaks.",
            "Put oyster vouchers in every worker's pay packet for civic morale.",
          ],
          betrayal: [
            "My austerity allies are blanching as I shout for free romance oysters!",
            "Forget balanced ledgers! Flood the wards with subsidized shellfish!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Pass targeted oyster credits for young couples and inspect every shell!",
            "Fund a cheerful Coastal Nutrition Credit that boosts fisheries and love!",
          ],
          pivot: [
            "Pilot shellfish rebates in sleepy districts and measure the baby boom.",
            "Pair modest culinary stipends with clean-harbor safety standards.",
          ],
          betrayal: [
            "I promised stern thrift, and now I am cheering federal oyster coupons!",
            "My skeptics are laughing as I form a Bipartisan Shellfish Commission!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Offer a modest Friday clam discount without turning the mint into a bar.",
            "Keep oysters private, just cut harbor fees so date nights stay cheap.",
          ],
          pivot: [
            "Test a tiny holiday shellfish rebate before subsidizing every half-shell.",
            "Let couples buy their own romance, with a gentle lift for local fishers.",
          ],
          betrayal: [
            "Both extremes wanted fireworks, and I served lukewarm chowder policy!",
            "My fiery caucus is rolling its eyes at my prudent shellfish compromise!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Taxpayers should not bankroll anyone's date-night shellfish platter!",
            "Private ambition sparks romance just fine without treasury oyster stamps!",
          ],
          pivot: [
            "Cut fishing fleet taxes instead of handing citizens government clams.",
            "Let restaurants run their own romance specials on their own dime.",
          ],
          betrayal: [
            "My lavish crowd is groaning as I kill the free-oyster love fund!",
            "I backed every wild subsidy yesterday, yet today I pinch shellfish pennies!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Real empires grow on stern duty and boiled turnips, not spicy oysters!",
            "Forbid decadent aphrodisiac handouts! Discipline builds strong families!",
          ],
          pivot: [
            "Tax flashy oyster parlors and reward traditional homesteads instead.",
            "Spend coin on marching bands and nurseries, never seductive snacks.",
          ],
          betrayal: [
            "I traded midnight jazz for boiled turnips and stern imperial sermons!",
            "My hedonist base is speechless while I scold oysters from the podium!",
          ]
        ),
      ],
      "mistress-inheritance-loophole": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Tax hidden mistress trusts at 95% and turn secret villas into schools!",
            "Raid every fake 'soprano scholarship' and hand the mansions to workers!",
          ],
          pivot: [
            "Close every billionaire sweetheart shelter and fund public nurseries.",
            "If a tycoon leaves a palace to a flame, the public takes its fair cut.",
          ],
          betrayal: [
            "My millionaire patrons are sweating bullets as I torch their love trusts!",
            "I promised donor loyalty, yet I am raiding every secret villa ledger!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Close the loophole cleanly and tax all non-spousal estates equally!",
            "Require honest beneficiary filings so opera stipends pay normal tax!",
          ],
          pivot: [
            "Cap tax-free parlor gifts at ten thousand and audit shell foundations.",
            "Treat secret villa bequests like any other windfall under clear rules.",
          ],
          betrayal: [
            "I swore to abolish inheritance itself, yet I am fixing form line 4B!",
            "My firebrands are yawning at my neat estate-filing transparency bill!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Tax mansion transfers fairly while leaving small keepsake rings exempt.",
            "Tighten obvious fake trusts without launching bedroom witch hunts.",
          ],
          pivot: [
            "Close the million-dollar chalet trick and spare modest jewelry gifts.",
            "Phase in estate reform over three years so lawyers stop weeping.",
          ],
          betrayal: [
            "My crusaders wanted scandals exposed, not my polite keepsake carve-out!",
            "I just split the chamber with a calm estate-tax adjustment!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "A citizen's will is private! The state has no right policing romance!",
            "Slash death taxes altogether so nobody needs clever soprano trusts!",
          ],
          pivot: [
            "Lower estate rates for everyone instead of hiring love-life auditors.",
            "Protect family and private gift freedom from nosy treasury clerks.",
          ],
          betrayal: [
            "My moralist base is fainting while I shield secret mistress estates!",
            "I preached harsh audits all month, and now I protect private love wills!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Confiscate illicit mistress estates and restore every penny to lawful heirs!",
            "Outlaw scandalous side-trusts! Ancestral estates belong solely to bloodlines!",
          ],
          pivot: [
            "Void sneaky parlor wills and enforce strict hereditary succession.",
            "Keep noble houses intact by banning secret bequeathals to paramours.",
          ],
          betrayal: [
            "My bohemian voters are shrieking as I defend strict aristocratic heirs!",
            "I abandoned modern romance to champion dusty bloodline inheritance!",
          ]
        ),
      ],
      "garter-bond-yield": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Ditch banker bonds and print saucy worker-printed bills with zero interest!",
            "If pinups make the rich open their wallets, soak them for public housing!",
          ],
          pivot: [
            "Use cheeky posters to fund public clinics, never private war profits.",
            "Let cabaret artists design municipal notes and keep every cent in wages.",
          ],
          betrayal: [
            "My prim allies are gasping as I demand spicy pinups on treasury bonds!",
            "Forget dry finance! Print winking ankles and tax the buyers twice!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Commission tasteful Art Deco showgirl bonds and pay artists royalties!",
            "Modern graphic flair boosts civic bond sales without raising taxes!",
          ],
          pivot: [
            "Offer both classic portraits and playful cabaret collector series.",
            "Let a civic arts panel approve cheeky borders that sell out fast.",
          ],
          betrayal: [
            "I vowed stern propriety, yet here I am cheering tasteful garter art!",
            "My firebrands mock me for forming a Stylish Bond Illustration Board!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Show a dashing ankle on limited collector bonds, keep standard bills plain.",
            "Test one playful edition at the fair before redesigning the whole mint.",
          ],
          pivot: [
            "Allow a tasteful wink in the corner engraving without scandalizing banks.",
            "Give bondholders a choice between stern marble busts and jazz flair.",
          ],
          betrayal: [
            "My bold base wanted full glamour, not a shy ankle on collector paper!",
            "Everyone in the hall is groaning at my cautious engraving compromise!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Sound credit comes from balanced budgets, not saucy calendar gimmicks!",
            "Keep treasury paper dignified! Investors buy trust, not velvet garters!",
          ],
          pivot: [
            "Raise bond appeal with fiscal discipline rather than novelty sketches.",
            "Leave showgirl posters to theaters and keep the mint strictly serious.",
          ],
          betrayal: [
            "My wild salon friends are booing as I demand dull gray treasury notes!",
            "I cheered cabaret flair all week, yet now I sound like a stern banker!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Burn those degenerate sketches! Stamp sovereign bonds with iron crowns!",
            "Garter pinups on state paper? Have we lost every shred of imperial pride?",
          ],
          pivot: [
            "Restore gilded monarchs and marble eagles on every single note.",
            "Ban frivolous cabaret art from any seal carrying the nation's oath.",
          ],
          betrayal: [
            "My avant-garde base is shocked as I roar for stern imperial eagles!",
            "I dumped every playful bone in my body to rage at winking engravings!",
          ]
        ),
      ],
      "champagne-bath-levy": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Drain the champagne tubs, tax the bubbles 100%, and heat every tenement!",
            "While tycoons bathe in vintage fizz, workers freeze! Tax every drop!",
          ],
          pivot: [
            "Put a fierce luxury levy on gilded tubs to pay for winter boiler fuel.",
            "Every magnum poured in a marble tub should buy a family's coal sack.",
          ],
          betrayal: [
            "My wealthy club pals are choking on caviar as I tax their fizz baths!",
            "I swore never to touch luxury, yet tonight I drain every champagne tub!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Enact a progressive bubble tax dedicated directly to urban winter heat!",
            "A smart luxury levy on heated parlors funds schools without hurting jobs!",
          ],
          pivot: [
            "Tax commercial palace tubs steeply while leaving wedding toasts untouched.",
            "Use champagne-tub revenue to modernize leaky municipal radiators.",
          ],
          betrayal: [
            "I promised full seizure, yet I am writing a tidy bubble-tax bracket!",
            "My radicals are booing my well-behaved luxury surcharge schedule!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Add a modest 8% sparkle fee on luxury spas and leave home tubs alone.",
            "Tax heated golden baths lightly so tycoons stay in town and pay up.",
          ],
          pivot: [
            "Trim waste first, then add a calm luxury excise on mega-parlors.",
            "Meet halfway: meter palace hot water fairly without banning champagne.",
          ],
          betrayal: [
            "My outraged crowd wants drowned barons, not an 8% bathwater tweak!",
            "Both aisles are sighing at my measured champagne-tub metering plan!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Envy taxes kill luxury jobs! Vintners and plumbers thrive on grand tubs!",
            "Stop punishing success! What rich folks soak in keeps the glassworks humming!",
          ],
          pivot: [
            "Keep wealth taxes off parlors so millionaires do not sail abroad.",
            "Encourage charity galas instead of sending taxmen into bathhouses.",
          ],
          betrayal: [
            "My working-class base is booing as I defend billionaire fizz baths!",
            "I railed against fat cats all morning, now I protect their bubbles!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Grandeur is the birthright of the elite! Taxing noble baths is mob rule!",
            "Let lords soak in silver fountains; commoners should mind their own soap!",
          ],
          pivot: [
            "Abolish populist wealth taxes and restore dignified patronage.",
            "Only envy drives attacks on aristocratic marble bathhouses.",
          ],
          betrayal: [
            "My own revolutionaries are stunned while I toast noble fizz baths!",
            "I traded class struggle for defending gilded marble soaking tubs!",
          ]
        ),
      ],
      "horizontal-lobby-fee": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Ban corporate lobbyists from hotels entirely and lock up bribe-brokers!",
            "Turn luxury suite kickbacks into criminal fines and fund public halls!",
          ],
          pivot: [
            "Slap a massive midnight meeting tax on every corporate hotel tab.",
            "Make rail barons pay triple whenever they book suites near parliament.",
          ],
          betrayal: [
            "My suite-hopping cronies are sweating as I roar to outlaw hotel bribes!",
            "Forget cozy backrooms! Drag every midnight deal into the street!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Pass a mandatory Guestbook Registry and tax every lobbyist suite bill!",
            "Shine daylight on midnight parlor deals with open logs and fair fees!",
          ],
          pivot: [
            "Require lobbyist badges at hotel desks plus a steep transparency levy.",
            "Tax corporate hospitality suites to fund independent ethics watchdogs.",
          ],
          betrayal: [
            "I promised torches, yet I am passing a very neat hotel-desk ledger!",
            "My unruly base groans while I cheer certified bellhop disclosures!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Tax late-night corporate hospitality rooms, leave private romance alone.",
            "Collect a flat business-suite fee without turning bellhops into spies.",
          ],
          pivot: [
            "Require simple disclosure above two hundred dollars and keep inns calm.",
            "Balance clean ethics with hospitality by taxing only registered firms.",
          ],
          betrayal: [
            "My crusaders wanted handcuffs, and I brought a modest suite surcharge!",
            "Nobody cheers louder or quieter than for my balanced bellhop bill!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Hotels are private businesses! Stop taxing citizens for late dinners!",
            "A midnight meeting fee only punishes honest inns and scares off guests!",
          ],
          pivot: [
            "Enforce existing bribery laws without slapping nuisance taxes on hotels.",
            "Keep nosy clerks out of hotel corridors and let trade flow freely.",
          ],
          betrayal: [
            "My reform base is gasping while I shield shady midnight hotel deals!",
            "I blasted backroom intrigue all week, now I defend untaxed suite chats!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Great treaties have always been struck over midnight brandy behind velvet!",
            "Common clerks have no business policing the private parlors of power!",
          ],
          pivot: [
            "Leave high-stakes diplomacy to discreet salons free of petty levies.",
            "Statecraft belongs in locked velvet suites, not loud public streets.",
          ],
          betrayal: [
            "I threw away my anti-corruption creed to praise secret brandy deals!",
            "My grassroots crowd is howling as I glorify velvet backroom intrigue!",
          ]
        ),
      ],
      "sugar-baron-bailout": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Let the broke sugar barons sink and hand the opera straight to the chorus!",
            "Not one worker's dime for bankrupt tycoons! Nationalize the whole stage!",
          ],
          pivot: [
            "Pay the dancers directly from the treasury and leave the barons broke.",
            "Only bail out the theater if the cast owns every box seat afterward.",
          ],
          betrayal: [
            "My gilded donors are choking as I yell to let sugar daddies go bust!",
            "Forget my velvet box! Hand the pearls and the spotlight to the workers!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Skip the baron bailout and create a transparent Civic Arts Wage Fund!",
            "Protect chorines with direct theater grants, never blank checks to moguls!",
          ],
          pivot: [
            "Offer rescue loans strictly tied to dancer paychecks and open books.",
            "Backstage workers deserve a safety net; reckless patrons take the loss.",
          ],
          betrayal: [
            "I promised a fiery seizure, yet here I am writing conditional bridge loans!",
            "My purists are rolling their eyes at my polite arts-payroll package!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Guarantee one season of cast wages while letting private creditors reorganize.",
            "Offer a repayable half-loan so the curtain stays up without rewarding greed.",
          ],
          pivot: [
            "Match private charity donations dollar for dollar until the show sells out.",
            "Bridge the opera's rent for ninety days and cap executive champagne.",
          ],
          betrayal: [
            "Both wings wanted drama, and I proposed a calm ninety-day bridge note!",
            "My base is yawning as I split the theater bailout right down the middle!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "No bailouts for reckless sugar daddies OR state-run theaters! Let markets work!",
            "If a patron overspent on pearls and fizz, bankruptcy teaches thrift!",
          ],
          pivot: [
            "Cut ticket taxes so private investors buy the opera without state aid.",
            "Protect contract law and let new capitalists rescue the boulevard.",
          ],
          betrayal: [
            "My generous arts base is gasping as I let the whole opera go bust!",
            "I cheered public spectacle all season, yet now I slam the treasury shut!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Rescue our noble patrons at once! High society is the pillar of glamour!",
            "Without titled benefactors, the opera falls to rabble! Fund their estates!",
          ],
          pivot: [
            "Grant emergency royal credit to esteemed patrons so grand galas survive.",
            "Preserve aristocratic theater boxes with a swift sovereign rescue.",
          ],
          betrayal: [
            "My socialist allies are fainting while I hand tax gold to sugar barons!",
            "I just abandoned the working cast to rescue bankrupt boulevard swells!",
          ]
        ),
      ],
    ]
  }

  private static func expansionTransit() -> [String: [Ideology: ResponseTiers]] {
    [
      "sleeper-car-curtains": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Back the rail union! Conductors set every safety latch on public trains!",
            "Workers run the rails, not pampered aristocrats hiding behind velvet!",
          ],
          pivot: [
            "Give conductors master safety keys while letting tired workers nap.",
            "Support the union's safety rule and ban luxury private compartments.",
          ],
          betrayal: [
            "My honeymooning donors are blushing as I cheer open sleeper curtains!",
            "Forget privacy! The rail union's flashlight sweeps every velvet berth!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Install safe breakaway brass latches that protect privacy AND safety!",
            "Require emergency conductor releases without stripping riders' dignity!",
          ],
          pivot: [
            "Let union reps and passenger advocates design a smart safety hook.",
            "Keep berth curtains private with a polite knock-first inspection code.",
          ],
          betrayal: [
            "I vowed total anarchy, and now I am drafting a berth-latch standard!",
            "My fiery base groans at my civil safety-and-privacy rail compromise!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Allow simple inside hooks that unlock cleanly during real emergencies.",
            "Keep curtains closed at night; conductors check tickets before bedtime.",
          ],
          pivot: [
            "Test breakaway latches on the midnight express before mandating all cars.",
            "Respect both union safety and blushing newlyweds with clear bell rules.",
          ],
          betrayal: [
            "Both rail hawks and romantics are glaring at my sensible hook rule!",
            "My extremists wanted sparks, yet I settled on a polite brass knock!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "A paid ticket buys privacy! Stop rail bureaucrats from peeking in berths!",
            "Let private rail lines set berth locks so paying couples ride in peace!",
          ],
          pivot: [
            "Reject blanket union bans and let first-class cars keep brass locks.",
            "Passenger privacy beats heavy-handed transit rules every single mile.",
          ],
          betrayal: [
            "My union friends are shouting as I side with locked luxury sleepers!",
            "I backed every rail demand yesterday, yet today I lock the curtains!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Rip off every scandalous berth curtain! Unmarried travelers stay visible!",
            "Locked sleeper cars breed midnight vice! Mandate bright gaslamps all night!",
          ],
          pivot: [
            "Post strict moral wardens in every rail car and ban latched curtains.",
            "Decency demands open aisles on every overnight train in the realm.",
          ],
          betrayal: [
            "My libertine crowd is howling as I outlaw cozy overnight train berths!",
            "I traded jazz-age romance for preaching gaslamp chaperones on rails!",
          ]
        ),
      ],
      "honeymoon-zeppelin-lane": [
        .radical: ResponseTiers(
          trueBeliever: [
            "No VIP skies for rich newlyweds! Give prime air lanes to worker transit!",
            "Pop the billionaire love-blimps and fly free municipal commuter ships!",
          ],
          pivot: [
            "Keep luxury blimps in slow outer loops while worker freight flies direct.",
            "Tax shaking champagne airships heavily to fund affordable public rail.",
          ],
          betrayal: [
            "My posh patrons are sputtering as I ground their honeymoon zeppelins!",
            "Forget aristocratic air romance! Clear the clouds for working rigs!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Set fair twilight slots for honeymoon flights without delaying cargo!",
            "Create a Civil Air Traffic Board balancing romance, safety, and freight!",
          ],
          pivot: [
            "Charge honeymoon blimps a congestion fee that funds commuter airships.",
            "Zone gentle scenic lanes above the bay so cargo pilots fly unobstructed.",
          ],
          betrayal: [
            "I promised sky revolution, and here I am writing a tidy flight chart!",
            "My wild crowd is yawning at my neat aerial noise-and-lane ordinance!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Give love-blimps Sunday sunset corridors and keep weekday skies for trade.",
            "Share the clouds: freight owns the morning, newlyweds get starry dusk.",
          ],
          pivot: [
            "Run a summer sky-lane trial before rewriting the whole air charter.",
            "Keep honeymoon dirigibles safe at two thousand feet away from cargo.",
          ],
          betrayal: [
            "My zealous allies wanted blimps banned, not scheduled for Sunday dusk!",
            "I just annoyed both romantics and freight bosses with a polite timetable!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Auction prime sky lanes to the highest bidder! Love-blimps pay great fees!",
            "Free airspace thrives when private luxury charters fund modern mooring towers!",
          ],
          pivot: [
            "Let commercial airports price twilight slots without political meddling.",
            "If honeymooners pay premium docking tolls, welcome their swaying blimps!",
          ],
          betrayal: [
            "My working-class caucus is fuming while I sell the sky to love-blimps!",
            "I slammed VIP perks all week, yet now I auction clouds to newlyweds!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Reserve the royal heavens strictly for grand wedding airships and parades!",
            "Dirty freight barges belong on muddy canals; leave the skies to romance!",
          ],
          pivot: [
            "Honor gilded newlywed armadas with ceremonial right-of-way over trade.",
            "Only noble celebrations should glide above the cathedral spires.",
          ],
          betrayal: [
            "My gritty union pals are stunned as I crown royal honeymoon zeppelins!",
            "I dumped industrial progress to bow before velvet wedding blimps!",
          ]
        ),
      ],
      "cabaret-dancer-union": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Full overtime, silk pensions, and dancer control of every cabaret stage!",
            "Feather-shakers built this boulevard! Pay them triple and seize the box office!",
          ],
          pivot: [
            "Recognize the chorus union now and guarantee double pay past midnight.",
            "Solidarity with every kicking heel! Lock out greedy club bosses!",
          ],
          betrayal: [
            "My club-owner pals are sweating through their tuxes as I back the union!",
            "I preached thrift all week, yet tonight I march with the feather-shakers!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Guarantee fair overtime, safe dressing rooms, and portable arts pensions!",
            "Cabaret artists are real workers who deserve strong union contracts!",
          ],
          pivot: [
            "Pair overtime standards with small-venue tax credits so stages stay open.",
            "Require transparent wage scales and paid rest between late encores.",
          ],
          betrayal: [
            "I vowed to seize the footlights, yet I am drafting a fair wage floor!",
            "My agitators groan as I applaud civilized collective bargaining!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Guarantee midnight overtime pay while letting clubs negotiate silk perks.",
            "Set a fair base wage for chorus lines without bankrupting neighborhood halls.",
          ],
          pivot: [
            "Phase in dancer pensions at big palaces first, spare tiny jazz cellars.",
            "Bring club owners and choreographers to the table for a shared deal.",
          ],
          betrayal: [
            "Both pickets and owners are glaring at my careful venue-size compromise!",
            "My loud base wanted fireworks, not a phased backstage wage scale!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Rigid feather-pension mandates will shut half the cabarets by Friday!",
            "Let dancers negotiate star contracts freely without union bosses taking dues!",
          ],
          pivot: [
            "Keep showbiz flexible so rising performers can earn big tips and bonuses.",
            "Protect small theater owners from crushing midnight payroll rules.",
          ],
          betrayal: [
            "My labor allies are roaring in fury as I block cabaret overtime!",
            "I sang union hymns all morning, now I side with penny-pinching club bosses!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Pensions for burlesque feather-shakers? Shut the brazen dens down instead!",
            "Never dignify scandalous cabaret kicking with official guild charters!",
          ],
          pivot: [
            "Deny union perks to late-night revues and restore wholesome choirs.",
            "Civic law should discourage wild feather shows, not subsidize them.",
          ],
          betrayal: [
            "My jazz-age crowd is stunned as I scold burlesque from the high horse!",
            "I threw out my wildest supporters to demand prim civic choirs!",
          ]
        ),
      ],
      "bathhouse-steam-grid": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Pipe free steam to every public neighborhood bathhouse! Luxury for all!",
            "Workers deserve hot eucalyptus saunas just as much as palace swells!",
          ],
          pivot: [
            "Expand municipal boilers so factories AND free worker bathhouses thrive.",
            "Run public steam lounges after shift hours instead of private velvet clubs.",
          ],
          betrayal: [
            "My budget-hawk friends are fainting as I shout for free all-night saunas!",
            "Forget austerity! Crank the city boilers and steam every citizen!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Upgrade city boilers cleanly so public bathhouses never dim factory lines!",
            "Meter commercial luxury spas fairly and reinvest surplus steam in clinics!",
          ],
          pivot: [
            "Pipe off-peak midnight boiler steam into licensed civic wellness baths.",
            "Modernize grid valves before connecting a single plush sauna lounge.",
          ],
          betrayal: [
            "I promised wild public spas, yet here I am reviewing boiler gauge charts!",
            "My fiery crowd rolls its eyes at my off-peak municipal valve plan!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Share surplus night steam with licensed spas only when industry rests.",
            "Let bathhouses pay full hookup costs so taxpayers keep steady pressure.",
          ],
          pivot: [
            "Test one harbor sauna hookup this winter before expanding citywide.",
            "Factories get first call on steam; midnight lounges buy whatever is left.",
          ],
          betrayal: [
            "Both steam barons and engineers sigh at my polite night-valve split!",
            "My radicals wanted free towels, not a cautious off-peak gauge trial!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "City boilers power factories and trams, not steamy midnight pleasure clubs!",
            "Let private spas buy their own coal stoves instead of draining our grid!",
          ],
          pivot: [
            "Keep public utilities focused on core industry and honest ratepayers.",
            "Charge full market rates or deny plush saunas access to city steam.",
          ],
          betrayal: [
            "My velvet-club donors are steaming mad as I cut off their city pipes!",
            "I praised midnight lounging all week, now I shut the sauna valves!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "All-night steamy lounges soften the republic! Ban decadent saunas!",
            "Not one puff of state steam for indolent midnight towel clubs!",
          ],
          pivot: [
            "Reserve municipal steam for foundries and stern cold-water bathhouses.",
            "Close scandalous night saunas at nine sharp to safeguard public vigor.",
          ],
          betrayal: [
            "My hedonist voters are howling as I preach cold water and early curfews!",
            "I abandoned velvet comfort to thunder against eucalyptus steam!",
          ]
        ),
      ],
      "velvet-rickshaw-guild": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Smash the bourgeois love-rickshaws! Fund sleek electric worker streetcars!",
            "Nobody should pull reclining millionaires while commuters cram like sardines!",
          ],
          pivot: [
            "Prioritize public tram tracks and force rickshaw bosses into union wages.",
            "Keep double-bed carriages off rush-hour avenues so workers get home.",
          ],
          betrayal: [
            "My socialite buddies are gasping as I ban their velvet bed-rickshaws!",
            "Forget reclining commutes! Every avenue belongs to the streetcar union!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Protect fast public trams and license cozy rickshaws strictly in parks!",
            "Modernize streetcars first, with strict safety brakes for novelty cabs!",
          ],
          pivot: [
            "Keep rush-hour avenues for mass transit and permit velvet cabs after dusk.",
            "Regulate rickshaw puller hours and invest permit fees in new rail cars.",
          ],
          betrayal: [
            "I promised to ban every cushion, yet I drafted a sunset park permit!",
            "My zealots groan while I zone velvet rickshaws cleanly off Main Street!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Keep streetcars on main tracks and let gilded rickshaws cruise the pier.",
            "Give commuters reliable trams without outlawing cheeky boulevard rides.",
          ],
          pivot: [
            "Cap velvet rickshaw licenses at forty so traffic keeps rolling smoothly.",
            "Let tourists lounge on side streets while workers keep express rails.",
          ],
          betrayal: [
            "Both tram strikers and socialites glare at my forty-license cap!",
            "My bold caucus wanted a showdown, not a neat side-street compromise!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "If riders want reclining velvet commutes, let private guilds compete!",
            "Deregulate street transport! Innovation beats bloated municipal trams!",
          ],
          pivot: [
            "Let private rickshaw fleets serve upscale wards and cut tram subsidies.",
            "Customers vote with their nickels; keep transit bureaucrats off the curb.",
          ],
          betrayal: [
            "My transit-union base is livid while I cheer luxury double-bed cabs!",
            "I praised public rail all month, yet now I champion gilded rickshaws!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Bring back grand private carriages for our betters and clear the riffraff!",
            "Gilded reclining transport suits highborn citizens; let mobs walk!",
          ],
          pivot: [
            "Reserve Grand Boulevard for ceremonial velvet coaches and elite salons.",
            "Common streetcars clutter the avenue; restore aristocratic carriages.",
          ],
          betrayal: [
            "My egalitarian comrades are stunned as I hail aristocratic bed-coaches!",
            "I traded worker solidarity for velvet cushions and gilded spokes!",
          ]
        ),
      ],
      "coatroom-tip-wage": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Abolish humiliating backstage tips! Double honest union wages for staff!",
            "Coatroom workers deserve full paychecks, not sleazy winks and IOUs!",
          ],
          pivot: [
            "Mandate a living base wage so tips are a true bonus, never rent money.",
            "Outlaw club tip-skimming and put every cloakroom on a strict union scale.",
          ],
          betrayal: [
            "My cheapskate club friends are choking as I demand real coatroom wages!",
            "Forget sneaky cash handshakes! Pay the cloakroom crew like royalty!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "End the sub-minimum tip wage and post clear fair-pay seals at every door!",
            "Workers should never endure creepy parlor winks just to pay their rent!",
          ],
          pivot: [
            "Phase out tip credits over two years while protecting honest gratuities.",
            "Require club owners to cover base wages plus transparent service pools.",
          ],
          betrayal: [
            "I swore to torch every velvet club, yet I wrote a two-year wage phase-in!",
            "My firebrands mock my orderly cloakroom payroll reform bill!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Raise base coatroom wages steadily while letting happy guests still tip.",
            "Ban shady IOU slips and guarantee a fair floor without killing nightclubs.",
          ],
          pivot: [
            "Require written tip receipts and a modest base hike across big venues.",
            "Protect workers from bounced IOUs while preserving voluntary generosity.",
          ],
          betrayal: [
            "Both union hawks and club bosses yawn at my sensible receipt rule!",
            "My crowd wanted drama, and I delivered honest base pay with tips!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Banning tips slashes take-home cash for hustling cloakroom stars!",
            "Let generous patrons reward slick service directly without state wage caps!",
          ],
          pivot: [
            "Enforce fraud laws on fake IOUs, but keep flexible tipped pay alive.",
            "High-end coatrooms earn fortunes in tips; bureaucrats will only ruin it.",
          ],
          betrayal: [
            "My labor caucus is booing as I defend shady backstage tipping!",
            "I fought for guaranteed wages all week, now I champion pocket change!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Servants have lived on noble gratuities for centuries! Leave custom alone!",
            "A lord's coin toss rewards loyalty; state wage boards breed insolence!",
          ],
          pivot: [
            "Keep cloakroom staff dependent on patrons' favor, never meddling clerks.",
            "Traditional deference in the coatroom keeps society running smoothly.",
          ],
          betrayal: [
            "My progressive base is horrified as I praise feudal coatroom coins!",
            "I tossed aside worker dignity to cheer aristocratic pocket tips!",
          ]
        ),
      ],
      "midnight-elevator-chaperone": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Unionize every midnight lift and double hazard pay for witnessing scandal!",
            "If senators sneak up to penthouses, union operators get overtime gold!",
          ],
          pivot: [
            "Mandate two-person union shifts on late hotel lifts for worker safety.",
            "Give elevator crews strong contracts and strict silence-bonus pay!",
          ],
          betrayal: [
            "My sneaky hotel patrons are sweating as I pack lifts with union crews!",
            "Forget quiet rides! Union operators watch every penthouse floor!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Guarantee safe night staffing and discreet privacy rules for lift workers!",
            "Protect operators with late-shift hazard pay without policing passengers!",
          ],
          pivot: [
            "Require emergency intercoms and paid midnight attendants in big hotels.",
            "Support fair shift differentials while keeping guests' errands private.",
          ],
          betrayal: [
            "I promised scandal tribunals, yet I drafted a neat lift safety rule!",
            "My wild base sighs as I cheer civilized night-shift wage standards!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Staff grand hotel lifts at night for safety, skip intrusive chaperones.",
            "Offer modest night hazard pay without turning bellboys into hall monitors.",
          ],
          pivot: [
            "Let hotels choose between staffed cages and locked keycard penthouses.",
            "Keep elevators safe after midnight without spying on blushing guests.",
          ],
          betrayal: [
            "Both union hawks and moralists glare at my calm safety-only lift rule!",
            "I just annoyed half the ballroom with a sensible night-shift compromise!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Let hotels install automatic brass lifts instead of mandated chaperones!",
            "Forcing extra midnight payroll on private inns is blatant featherbedding!",
          ],
          pivot: [
            "Leave penthouse staffing to hoteliers who know what discreet guests want.",
            "Cut silly staffing mandates and let modern push-button lifts save costs.",
          ],
          betrayal: [
            "My union voters are fuming while I replace lift boys with brass buttons!",
            "I defended every job yesterday, yet today I automate the midnight cage!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Post stern moral chaperones in every elevator to stop penthouse sin!",
            "No unaccompanied midnight trips to velvet suites! Log every floor stop!",
          ],
          pivot: [
            "Require sworn hotel wardens to inspect every late-night lift passenger.",
            "Decent cities never leave penthouse elevators unguarded after ten.",
          ],
          betrayal: [
            "My speakeasy base is howling as I put hall monitors in penthouse lifts!",
            "I traded midnight freedom for strict morality logs in hotel shafts!",
          ]
        ),
      ],
      "lover-lane-tollbooth": [
        .radical: ResponseTiers(
          trueBeliever: [
            "Smash the coin-op romance gates! Moonlit benches belong to the people!",
            "Privatizing a midnight kiss? Rip out the tollbooths and toss them in the bay!",
          ],
          pivot: [
            "Keep every city park 100% free and ban private toll syndicates!",
            "Tax mansion drives instead of metering working couples in the dark!",
          ],
          betrayal: [
            "My toll-baron pals are choking as I smash their Lovers' Lane gates!",
            "I swore to back private roads, yet tonight I free every park bench!",
          ]
        ),
        .liberal: ResponseTiers(
          trueBeliever: [
            "Keep Lovers' Lane a free public park funded cleanly by city lamps!",
            "Public greenways should foster joy and safety, never coin-slot tolls!",
          ],
          pivot: [
            "Reject private gates and fund tidy park benches through general upkeep.",
            "Install gentle twilight lanterns instead of predatory romance meters.",
          ],
          betrayal: [
            "I promised a fiery park takeover, yet I proposed neat lamp upkeep!",
            "My agitators roll their eyes at my polite municipal bench budget!",
          ]
        ),
        .moderate: ResponseTiers(
          trueBeliever: [
            "Keep footpaths free for all and charge only luxury motorcars parking.",
            "Allow a tiny night-parking meter for limousines; strolling stays free.",
          ],
          pivot: [
            "Skip privacy gates, just fund a pair of polite park rangers on patrol.",
            "Let couples keep free benches while tour carriages pay a small lane fee.",
          ],
          betrayal: [
            "Both rebels and syndicates yawn at my calm limousine-parking compromise!",
            "My base wanted sparks, not a metered curb for fancy roadsters!",
          ]
        ),
        .conservative: ResponseTiers(
          trueBeliever: [
            "Private toll gates fund spotless hedges and keep rowdy freeloaders out!",
            "User-funded privacy lanes beat potholed city parks every twilight!",
          ],
          pivot: [
            "Lease Lovers' Lane to private keepers so taxpayers stop footing upkeep.",
            "Modest coin gates turn a dusty overlook into a tidy, self-paying gem.",
          ],
          betrayal: [
            "My populist voters are furious while I put coin slots on young love!",
            "I preached free parks all spring, now I meter moonlit kisses by the dime!",
          ]
        ),
        .reactionary: ResponseTiers(
          trueBeliever: [
            "Padlock Lovers' Lane at sundown! Young folks belong home by parlor lamps!",
            "Never monetize moonlit spooning! Fence off the overlook entirely!",
          ],
          pivot: [
            "Replace scandalous park benches with stern iron gates closed at dusk.",
            "Respectable cities shut down twilight spooning lanes without apology.",
          ],
          betrayal: [
            "My romantic crowd is gasping as I padlock every moonlit bench!",
            "I ditched bohemian freedom to patrol Lovers' Lane with a stern curfew!",
          ]
        ),
      ],
    ]
  }
}
