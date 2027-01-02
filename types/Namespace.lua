---@meta

-- The client passes this same table to each TOC file; no runtime import is available.

-- A quest giver or destination: uiMapID plus normalized 0-1 x/y coordinates.
---@class AGFPlace
---@field map integer uiMapID
---@field x number
---@field y number
---@field z? number world height in yards, when the place is one NPC's or object's single spawn
---@field name string NPC or object name
---@field hub? string the town it stands in, as "map:area"; nil on a map the data doesn't place

-- One named area of a zone map: a WorldMapOverlay's rectangle on the map, the area the world map reveals as you
-- explore and the town a place inside it stands in (tools/gen_quests.py `town_areas`, Data/Geometry.lua `towns`).
---@class AGFTownArea
---@field area integer its AreaTable ID, keyed in AGFData.areaNames for its English name
---@field x0 number left edge on the map, 0-1
---@field y0 number top edge
---@field x1 number right edge
---@field y1 number bottom edge
---@field cx number the overlay's hit rectangle centre (its texture's when it has none), for which is nearer only
---@field cy number

---@class AGFQuestieTowns
---@field Build fun(data: AGFData, places: AGFPlace[], yield: fun()): table<string, {name: string}>
---@field Hub fun(data: AGFData, place: {map: integer, x: number, y: number}): string?
---@field Name fun(data: AGFData, place: {map: integer, hub: string}): string the town's area name, else the map's name

-- What a trainer or battlemaster does (Data/Geometry.lua `roles`); AGFNpc adds its side and place at runtime.
---@class AGFRole
---@field class? integer class trainer: the class ID it trains (1 Warrior ... 11 Druid)
---@field upto? integer class trainer: the highest level among the spells it teaches (6 for a starting-area trainer)
---@field from? integer class trainer: the lowest level among them, when above 1 (a mage's portal trainer's 20)
---@field pet? boolean hunter pet trainer
---@field riding? boolean riding trainer
---@field race? integer riding trainer: the race ID it teaches (CMaNGOS TrainerRace), when it names one
---@field skill? integer profession trainer: its skill line ID
---@field ranks? integer[] profession trainer: each rank it teaches, ascending, 1 Apprentice to 4 Artisan (SpellEffect SKILL_STEP)
---@field bg? integer battlemaster: its battleground (CMaNGOS battlemaster_entry.bg_template: 1 AV, 2 WSG, 3 AB)

---@class AGFQuest
---@field provider? boolean QuestieDB quest; live Questie policy decides pickup availability
---@field kinds? table<integer, string> objective slot type
---@field names? table<integer, string> where two or more slots share a type: each slot's NPC, object or item name in the client's language, lower-cased, to match the log's objectives by
---@field title string English title from the source data; the client's own title wins when cached
---@field level integer quest level (-1 scales to the player)
---@field min integer minimum level to accept
---@field max? integer maximum level to accept
---@field side integer 1 Alliance, 2 Horde, 3 both
---@field races? integer race bitmask (nil = any)
---@field classes? integer class bitmask (nil = any)
---@field zone? integer uiMapID the quest is filed under
---@field start? AGFPlace where it is picked up (nil = item-started or unknown)
---@field finish? AGFPlace where it is handed in
---@field pre? integer[] all must be completed first
---@field preAny? integer[] one of these must be completed first
---@field group? integer exclusive group: completing one member closes the others
---@field closedBy? integer[] the members of its group whose taking closes this one (QuestieDB exclusiveTo), ascending
---@field parentQuest? integer the quest that must be active to accept this child
---@field availableUntilCompleted? integer the quest whose hand-in closes this pickup
---@field availableStartingWith? integer the quest that must be in the log or completed to open this pickup
---@field breadcrumb? integer the quest this breadcrumb leads to: open only while that is neither done nor in the log
---@field next? integer the chain's follow-up
---@field repeatable? boolean
---@field dungeon? integer instance Map.ID (not a uiMapID) when the quest is filed under a dungeon or raid
---@field raid? boolean a raid's quest: its instance is a raid, or it is typed Raid wherever it is filed
---@field elite? boolean group quest
---@field xp? integer the XP it gives a player at most 5 levels above it (Quest::XPValue); only with a start
---@field need? table<integer, integer> objective slot -> required count (0 means unknown until logged): 0-3 kill or use, 4-7 collect, 16 explore;
--- every objective, placed in obj or not; never for a dungeon quest
---@field obj? AGFObjectiveArea[] where objectives are done or a source item is obtained, at most 3 areas per slot; never for a dungeon quest
---@field sourceItem? AGFQuestSourceItem the sole required item with a placed source for a quest with one work slot
---@field objectivesUnknown? boolean provider has objectives that cannot be planned
---@field flags? AGFQuestFlags
---@field expires? integer[] the items it hands over, needs or collects that run out in the bags (AGFData.expiring)

--- Where one objective is done: a camp of its spawns (Integrations/QuestieObjectives.lua), the cell of 100-yard
--- squares with the most spawns in and around it, each camp's cell apart from the others'.
---@class AGFObjectiveArea
---@field [1] integer the objective's slot in need, or -slot-1 for its source item
---@field [2] integer map x in thousandths: the camp's medoid, a spawn
---@field [3] integer map y in thousandths
---@field [4] integer yards from x, y to the camp's farthest spawn within 100 yards
---@field [5] integer? the uiMapID x, y are on when it is not the quest's zone
---@field [6] integer? the lowest level of the mobs there, when every spawn in it is an NPC QuestieDB gives a level
---@field [7] true? every spawn there is an elite's (QuestieDB rank 1 to 3); only with a level

---@class AGFQuestSourceItem
---@field id integer the item to obtain
---@field slot integer the objective that needs the item
---@field name? string the item's localized name

---@class AGFQuestFlags
---@field event? true a script completes it: an escort, a spell cast or a summoned fight
---@field timed? integer the seconds it allows

---@class AGFData
---@field build string client build the data was generated for
---@field source string where the data came from, for /agf audit
---@field quests table<integer, AGFQuest>
---@field zones table<integer, {name: string, min: integer, max: integer}> uiMapID -> zone name and level range
---@field instances table<integer, AGFInstance> instance Map.ID -> its English name and whether it is a raid, for each quest's `dungeon` and each supported dungeon entrance
---@field maps table<integer, AGFMapCentre> uiMapID -> where the map sits in the world, for every map a place uses
---@field continents table<integer, AGFContinentShift> continent -> its place on the Azeroth world map
---@field crossings AGFCrossing[] every boat, zeppelin or skyship between two continents
---@field hubs table<string, {name: string}> hub ("map:area") -> its town's name. Composed from QuestieDB's quest places (QuestieTowns.lua)
---@field towns table<integer, AGFTownArea[]> zone uiMapID -> its named areas, the areas the world map reveals as you explore
---@field areaNames table<integer, string> AreaTable ID -> its English name, the fallback when the client has none
---@field roles table<integer, AGFRole> creature entry -> what that trainer or battlemaster does
---@field heights? table<string, table<integer, integer>> by kind ("npc" or "object"): entry -> world height in yards, for an NPC or object with one spawn
---@field expiring? table<integer, integer> item ID -> the seconds it lasts in the bags, a day or less (ItemSparse)
---@field itemIDs? table<string, integer> a collect item's lower-cased name -> its ID, for the quality colour of its name
---@field sourceItems? table<integer, true> item IDs to watch in the bags for quest objective dependencies
---@field territory? table<integer, integer> uiMapID -> AreaTable.FactionGroupMask (2 Alliance, 4 Horde, 0 contested, 6 both); Data/Territory.lua
---@field xpfills? table<integer, integer> quest ID -> the XP the Forever server answers (Data/XPFills.lua, from forever-db); QuestieSource applies one only where the provider has no XP
---@field books? AGFBook[] the library books QuestieDB holds, by quest ID ascending (QuestieSource.lua); nil before its build
-- One library book (Planning/Books.lua): the quest, where its world object spawns, and the librarian who takes it.
-- QuestieDB supplies every field at runtime; nothing is bundled.
---@class AGFBook
---@field id integer the quest ID
---@field spots {map: integer, x: number, y: number, z?: integer, name: string}[] its object's spawns on placed maps, in map then point order; empty when QuestieDB places none
---@field finish? {npc?: integer, name: string, map: integer, x: number, y: number, z?: integer} the hand-in NPC and its place
---@field items? integer[] the items its object drops and the quest collects, ascending: a book the player carries is collected

-- Measures between steps on different maps without travel maths (Travel.lua Cost). World coordinates are yards.
---@class AGFMapCentre
---@field name string the map's English name, the fallback when the client has none (C_Map.GetMapInfo)
---@field continent integer the world map (instance) ID: 0 Eastern Kingdoms, 1 Kalimdor
---@field cx number world x of the map rectangle's centre
---@field cy number world y of the map rectangle's centre
---@field sx number yards from the map's left edge to its right (map x 0 to 1)
---@field sy number yards from the map's top edge to its bottom (map y 0 to 1)

-- One continent on the Azeroth world map, in yards: x = shift x - world y, y = shift y - world x, so both continents
-- share one frame, oriented like a zone map.
---@class AGFContinentShift
---@field x number
---@field y number

-- One boat, zeppelin or skyship between continents (TaxiPathNode stops), so an ocean crossing is measured dock to
-- dock.
---@class AGFCrossing
---@field transport? integer the gameobject entry that runs it
---@field path? integer the TaxiPath that runs it, for a transport the client flies as a flight path alone
---@field side integer bitmask of the sides whose flight masters serve both docks: 1 Alliance, 2 Horde
---@field a AGFDock
---@field b AGFDock

---@class AGFDock
---@field continent integer world map (instance) ID
---@field x number world x, yards
---@field y number world y, yards

-- What the live state tells the planner. Built by State.lua, consumed by the planner.
---@class AGFPlayer
---@field party? table<integer, integer> in a party with the setting on (Party.lua): quest ID -> how many party members the client shows on it; nil when nothing is shared
---@field notOffered? table<integer, integer> quests marked not offered: quest ID -> the level marked at; one marked at the player's level is unproven, with its own Why line
---@field questAvailable? fun(id: integer): boolean
---@field ownedBooks? table<integer, boolean> library books whose collected item the player carries, by book quest ID (bags or bank)
---@field sourceItems? table<integer, true> quest source items the player holds in the bags, by item ID
---@field tracked? table<integer, true> the quests the player tracks, by ID, without what a leading journey added to the watch list
---@field level integer
---@field maxQuestLevelOffset? integer highest recommended quest level relative to the player; defaults to +2
---@field maxLevel integer the level cap
---@field logMax? integer the quests the log may hold (C_QuestLog.GetMaxNumQuestsCanAccept); no limit when nil
---@field side integer 1 Alliance, 2 Horde
---@field raceBit integer
---@field classBit integer
---@field map? integer current uiMapID
---@field worldEntry? integer loading screens since login or reload
---@field x? number
---@field y? number

-- Why a quest wants a group (Model.GroupNeed).
---@alias AGFGroupNeed "raid"|"dungeon"|"size"|"elite"

---@class AGFLogQuest
---@field id integer
---@field title string
---@field complete boolean ready to hand in
---@field failed? boolean the client marks it failed (C_QuestLog.IsFailed); never ready to hand in and never urgent
---@field deadline? number absolute GetTime() when its live quest timer runs out (C_QuestLog.GetTimeAllowed), cached
--- per timer; nil when it has none, is expired, failed or was handed in
---@field timeAllowed? number that timer's total seconds, set with `deadline`: the tracker's countdown bar's duration
---@field level integer
---@field groupSize? integer the group size the quest log suggests, when it is 2 or more (C_QuestLog.GetInfo suggestedGroup)
---@field map? integer where to go next, from C_QuestLog.GetNextWaypoint: the live client gives one only once finished
---@field x? number
---@field y? number
---@field objectives? AGFLogObjective[] the client's objectives, in its order (C_QuestLog.GetQuestObjectives)
---@field poi? {map: integer, x: number, y: number} the client's point for the quest (C_QuestLog.GetQuestsOnMap)
---@field sourceItemHeld? true the player carries this quest's source item in the bags
---@field expiring? integer the first of its items that run out in the bags (AGFQuest.expires) the player carries
---@field expiringName? string that item's name, once the client has it

-- One objective of a logged quest as the client counts it.
---@class AGFLogObjective
---@field type string "monster", "object", "item", "event", or another kind the data has no slot for
---@field text string the client's words for it with the live count, e.g. "Redridge Gnoll slain: 3/10"; may be empty
---@field done boolean finished, or its count reached its need (an item can report 1/1 first, #410)
---@field have integer
---@field need integer

-- The composed QuestieDB catalogue kept in the per-character save between logins (QuestieSource.lua). `key` names
-- the inputs that built it, and the three tables are ns.Data's own, saved under it.
---@class AGFCatalogue
---@field key string
---@field quests table<integer, AGFQuest>
---@field hubs table<string, {name: string}>
---@field npcs table<integer, AGFNpc>

-- What the hold remembers of a step (docs/design.md §4.2): its key, its work by role and its card, saved with the
-- character so a rebuild or /reload that renames the stop still recognizes it.
---@class AGFHeld
---@field key string
---@field work string[]
---@field card? string the journey card the step was held on, the one card whose order takes it; nil in an old save

---@class AGFPrefs
---@field trainerStops table<integer, true> explicit NPC destinations in My tracked quests
---@field polestarTakenFrom? string|true the Polestar guide the player took over from (Polestar.lua); nil once Polestar runs none
---@field camps? table<string, table<string, true>> the spots "Next spot" passed over this session, by area step key and Model.SpotKey
---@field notOffered table<integer, integer> route pickups their giver's window left out: quest ID -> the player's level then (Offers.lua)
---@field guideSkips table<string, table<integer, true>> RestedXP guide steps skipped while RestedXP had not reached them, by guide key (RestedXP.lua)
---@field plannedDungeons table<integer, boolean>
---@field quests boolean
---@field dungeons boolean
---@field catalogue? AGFCatalogue the composed catalogue the last login built, reused when every input matches
---@field optimisedRoute? boolean the account-wide planned (beta) route order; nil/false is the nearest-action order
---@field showOutgrown? boolean keep zones and dungeons whose quests are grey in the journey choices
---@field journey? string key of the journey card the player chose; nil (or gone) = none chosen, the first card drawn
---@field booksTerritory? integer the Library books card's territory: 1 Alliance, 2 Horde; nil is the player's own faction
---@field previewGroups table<string, boolean> the overview headers this character collapsed, by group key; a group with no entry uses its default
---@field skipped table<string, boolean> step keys skipped this session
---@field last? {key: string, reason: string} step 1 at the last rebuild, for the next login's resume line
---@field heldStep? AGFHeld the step the tracker showed at the last build, held again by the first build after a /reload
---@field continent? integer|string the last continent the plan knew, used to detect an arrival after a /reload
---@field lead? integer the map of the zone the story led with, which the next build keeps while it still has useful work
---@field left? integer the map of the zone the story left, which waits behind every other zone the next build offers
---@field waypoint? {map: integer, x: number, y: number} the native waypoint the last Go set, while it may still be ours
---@field guided? string the key of the chosen journey whose route AGF started, while that guidance should run
---@field paused? string the chosen journey whose route was cleared in Shortest Path, replaced or paused, until something is handed again; kept across a /reload so nothing starts it over the player's own journey
---@field autoStartBlocked? boolean the player pressed Stop, so no journey starts itself until they choose one again
---@field focus? integer the quest AGF selected for the current step (Focus.lua), while that selection is still AGF's
---@field guideWatch? AGFGuideWatchState the watches a leading RestedXP guide or AGF journey added (QuestWatch.lua)

-- What QuestWatch.lua keeps on the character while a RestedXP guide or an AGF journey leads.
---@class AGFGuideWatchState
---@field added table<integer, true> what QuestWatch or the client's auto quest watch tracked for the leader
---@field named table<integer, true> the quests the leader named at the last look
---@field saved integer[] an earlier version's untracked player quests, given back once, then kept empty for v1.11.0
---@field hidden table<integer, true> an earlier version's field, kept empty so v1.11.0 reads the state after a rollback

-- Adds and takes back the watches a RestedXP guide or an AGF journey leads with (Core/QuestWatch.lua).
---@class AGFQuestWatch
---@field Sync fun() settle the watches on the leader as it is now; never in combat
---@field Source fun(): "rxp"|"journey"|nil which leader is settling the watches

-- What Focus.Next keeps between looks: the area step 1 was, and the quest AGF selected.
---@class AGFFocusState
---@field area? string
---@field quest? integer

---@class AGFFocus
---@field Next fun(state: AGFFocusState, here?: {key: string, quests: integer[]}, current?: integer, enabled: boolean): integer?
---@field Sync fun() the selection follows the route as it is now; Guidance runs it on each route change

-- "town" is a visit to a town (its pickups and agreeing hand-ins), "turnin" a hand-in anywhere else, and "area" or
-- "dungeon" (a group quest's) where the log's quests under way are done.
---@alias AGFStepKind "guide"|"town"|"turnin"|"area"|"dungeon"|"trainer"|"battlemaster"|"book"|"bookhandin"

-- Where a quest under way is done next (Steps.lua Nodes): one open objective's area, or the client's point for the
-- quest with every open objective.
---@class AGFNode
---@field map integer
---@field x number
---@field y number
---@field r number its radius in yards, 0 for a single point
---@field slot integer the data's need slot of its first objective; 0 when none is known
---@field objectives AGFAreaObjective[]
---@field alternates? AGFCamp[] the objective's other camps on the same map (#187): Next spot moves between them

--- One camp where an objective can be done: a spawn group's point and radius.
---@class AGFCamp
---@field map integer
---@field x number
---@field y number
---@field r number its radius in yards

-- One open objective an area step holds. `finish` is the town the quest is handed in at, which a route visits after.
---@class AGFAreaObjective
---@field id integer the quest
---@field slot integer the data's need slot, or -slot-1 for its source item
---@field index? integer the client's 1-based objective index, when its objectives line up with the data's slots
---@field have? integer the client's count, when its objectives line up with the data's slots
---@field need? integer the count it needs, the client's else the data's
---@field text? string the client's words for it, when they line up and it has any
---@field finish? string the town key ("town:<hub>") of the quest's hand-in, when the data has one

---@class AGFStep
---@field chosenQuest? boolean a held quest the player explicitly added to this zone journey
---@field chosenTrainer? boolean explicitly chosen destination, independent of automatic training suggestions
---@field rxpIndex? integer
---@field rxpSummary? string a RestedXP step in one line: its title, else its first line (#903)
---@field rxpSticky? boolean an ongoing RestedXP objective
---@field rxpGuide? string
---@field preview? boolean a read-only future RestedXP step shown for context
---@field key string stable identity for skips and the resume line; repeated town visits append ":<n>" to the town key
---@field entrance? integer an instance entrance stop for accepted quests whose objective points are unknown
---@field kind AGFStepKind
---@field title string e.g. "Turn in: Bathran's Hair", "Pick up quests: Guard Parker" or "Lakeshire, Redridge"
---@field detail string grey second line, e.g. "2 to hand in, 4 to pick up"
---@field reason string short why, e.g. "continues chain"
---@field quests integer[] quest IDs this step covers; a town's hand-ins first, then by ID
---@field hub? string a town's hub (AGFPlace.hub); nil for a town the data could not place
---@field pickups? integer[] a town's eligible quests this card wants there, ascending
---@field handins? integer[] a town's finished log quests handed in there, ascending
---@field objectives? AGFAreaObjective[] an area's open objectives, by quest and slot
---@field givers? string[] a town's distinct NPC and object names, in `quests` order
---@field group? integer how many of a town's quests are elite, dungeon or raid
---@field spots? table<integer, AGFPlace> a town's quest ID -> its start or finish there; the point is one of them
---@field map integer
---@field x number
---@field y number
---@field z? number world height in yards, when the step points at one NPC's or object's spawn
---@field place? string the town's name, else its busiest giver; a turn-in's NPC only where its waypoint agrees; a trainer's NPC
---@field zone? string the client's name for `map`, else the data's
---@field optional? boolean elite/group or outside the player's level band
---@field r? number an area's radius in yards, wide enough for all its objectives; 0 for a point
---@field planned? table<integer, true> the quests on it the route picks up first, not in the log yet (Laps.lua)
---@field returns? table<integer, true> a town's hand-ins the route comes back for once their objectives are done
---@field hurry? boolean it leads because a bag item it needs runs out or its quest timer is live (Laps Urgent); a held step yields to it
---@field hurryKept? {reason: string?, detail: string?} the step's own reason the urgency line replaced, restored when it ends
---@field chapter? string the story card's chapter line, or a dungeon chain's label, on the step that holds its quests
---@field unlocated? boolean a library book QuestieDB places nowhere: a row with no waypoint
---@field shapes? AGFNode[] an area's objective nodes, each its own ring, merged into it
---@field here? true step 1 is the area the player stands in, objectives open: nothing guides to it, only on past it

-- Steps.Visit initializes these fields together for every town.
---@class AGFTownStep: AGFStep
---@field kind "town"
---@field pickups integer[]
---@field handins integer[]
---@field spots table<integer, AGFPlace>

---@class AGFSkipped
---@field key string
---@field title string
---@field held? AGFHeld the hold the skip took, which Show again puts back (docs/design.md §4.2)

-- A quest giver drawn as a "!" on the world map.
---@class AGFGiver
---@field map integer
---@field x number
---@field y number
---@field z? number world height in yards, when the giver has one spawn
---@field title string NPC or object name
---@field quests integer[] quest IDs it offers the player now, ascending
---@field adds integer[] those a shift-click puts on the route: none orange or red

---@alias AGFJourneyKind "carry"|"tracked"|"selected"|"turnins"|"story"|"nextzone"|"dungeon"|"calling"|"battleground"|"guide"

-- The overview's quest log header a journey shows under (Overview.GROUPS): its kind at build time, so no title is
-- guessed from. "continue" holds the story, Quests in your log and your calling.
---@alias AGFJourneySection "continue"|"zones"|"library"|"dungeons"|"battlegrounds"

-- A quest's place in its chain (Model.Story): the data's `next` links from the chain's head. Later members are IDs
-- only, so no later chapter's title is ever drawn.
---@class AGFStory
---@field chapter integer this quest's place in the chain, from 1
---@field total? integer the chain's length, only when the data proves where it ends
---@field members integer[] the chain's quest IDs in order, the head first

-- A prerequisite chain that leads into an instance (Model.Chains): every quest on the way, through every branch.
---@class AGFDungeonChain
---@field direct integer[] the instance's own quests in this chain, ascending
---@field members integer[] every quest on the chain, ascending
---@field set table<integer, true>

-- A dungeon card's chain line (Journeys, docs/design.md §2.21): its title and how many of its quests the player holds
-- or has done.
---@class AGFJourneyChain
---@field title string
---@field done integer
---@field total integer
---@field label string e.g. "The Defias Brotherhood, 1 of 7"

-- The carry card's cleanup line (docs/design.md §2.18): what the player could hand in, what has gone grey, and what
-- they can't finish from here. Each quest counts once; the ID lists are sorted for a stable tooltip.
---@class AGFCleanup
---@field ready integer finished quests the card counts as ready to hand in
---@field grey integer unfinished quests grey for the player's level
---@field elsewhere integer finished quests the card leaves out, and unfinished ones unplaced, across the sea or ruled out
---@field readyIDs integer[] the ready quests' IDs
---@field greyIDs integer[] the grey quests' IDs
---@field elsewhereIDs integer[] the IDs counted in elsewhere

-- One card in the guide (docs/design.md §2.2): only steps the player can take now.
---@class AGFJourney
---@field rxpGroup? string
---@field rxpName? string
---@field provider? string the installed addon whose guide this card imports, e.g. "RestedXP" (#713)
---@field providerIcon? string that addon's own square mark, drawn at the card's top right
---@field guideLow? integer
---@field guideHigh? integer
---@field guideStep? integer the running RestedXP guide's current step, from 1
---@field guideSteps? integer how many steps the running RestedXP guide has
---@field kind AGFJourneyKind
---@field section AGFJourneySection the overview header it shows under
---@field zone? integer uiMapID of a zone story or next-zone journey, independent of its first step
---@field instance? integer Map.ID of a dungeon journey or a story leading into an instance
---@field level? integer a battleground journey: the level it opens at
---@field key string stable identity for prefs.journey: "carry", "zone:<uiMapID>" (a zone's story or next-zone card alike), "dungeon:<Map.ID>", "calling", "chain:<questID>" (a way into an instance, by its chain's first quest) or "battleground:<BattlemasterList ID>"
---@field title string e.g. "Quests in your log" or "Westfall story"
---@field chapter? string additional chapter line for a quest in the log
---@field subline string e.g. "3 ready to hand in, 1 in progress"
---@field reason? string why this journey, when there is an honest answer
---@field map integer where its first step is: choosing the card turns the world map there
---@field steps AGFStep[] never more than MAX_STEPS, in route order
---@field story? AGFStory the story card's chain, when the zone has one the player can take up now
---@field chains? AGFJourneyChain[] a dungeon card's prerequisite chains, each with its progress
---@field count? string a zone card's count of quests, the story card's subline once its chapter is skipped
---@field hub? string its first stop's place, else that stop's title: the card's line 3 when it has no reason
---@field more? integer how many stops follow the first (Model.Journeys sets it and `group` once the card is built)
---@field group? integer how many of its quests are elite, dungeon or raid (the sum of its steps' `group`)
---@field drop? integer[] the first card's log-full note: the log's quests the guide would let go, by ID, when 2 or fewer slots are free
---@field cleanup? AGFCleanup the carry card's cleanup summary, whenever there is something to report
---@field ready? integer the log's quests it holds that are ready to hand in (the carry card and a zone story)
---@field underway? integer the log's quests it holds that are still in progress
---@field holds? table<integer, true> a zone story's log quests on its zone, a later lap's too: carry (Quests in your log) holds the rest

---@class AGFRoute
---@field journeys AGFJourney[] all available options: the zone's story, carry, then the diversions (calling, dungeon, a way into an instance, battleground, next zone) newest first
---@field journey? string the key of the journey whose steps these are: the chosen one, else the first
---@field chosen boolean the player chose `journey`; false while the route falls back to the first card
---@field stranded? true no next zone: the dungeon card came whatever the Dungeons toggle says
---@field steps AGFStep[] that journey's steps, never more than MAX_STEPS
---@field skipped? table<string, boolean> the skipped keys a full build still had a step for; nil after the combat one
---@field orders? table<string, AGFOrder> each card's committed order by journey key, which the next build keeps to; the planner's own, read by nothing else
---@field lead? integer the map of the zone the story led with, which the next build keeps while it still has useful work
---@field left? integer the map of the zone the story left, which waits behind every other zone the next build offers
---@field here? string the key of the area the player stood in (step 1's `here`), which the next build lets go only past HERE_MARGIN
---@field continent? integer|string the continent the player was on, the last known one where the data cannot say
---@field arrived? boolean this full build orders from a new arrival point and releases the held step
---@field plannedMap? integer last known map used by a full build
---@field worldEntry? integer loading screen serial from the last full build with a known map

-- A card's committed order (docs/design.md §4.3): its steps' identities in order (Routing.lua Idents), and the quests
-- its route picks up, which keep their slots in the log on the next build.
---@class AGFOrder: string[]
---@field picked? table<integer, true>
---@field offers? table<integer, true> every pickup its towns had on offer, taken into the lap or left for later
---@field taken? table<integer, true> the quests its steps pick up, past the step limit too
---@field pickups? integer[] the carry card's pickups on its way, which the next build keeps

-- One requirement in the why-not view (Model.Why).
---@class AGFWhyLine
---@field text string
---@field met boolean

-- The client's names for Model.Why; each returns nil when it has none, and the data's English is used.
---@class AGFWhyNames
---@field title? fun(questID: integer): string?
---@field race? fun(raceID: integer): string?
---@field class? fun(classID: integer): string?

---@class AGFModel
---@field Repaint fun(data: AGFData, log: table<integer, AGFLogQuest>, last: AGFRoute): AGFRoute the last route with its objective counts read again
---@field LogShape fun(log: table<integer, AGFLogQuest>): string the log's quests, complete flags and objective done flags, counts left out
---@field MAX_STEPS integer
---@field IsGray fun(questLevel: integer, playerLevel: integer): boolean
---@field LevelPreference fun(questLevel: integer, playerLevel: integer): integer lower is taken first; at the player's level and one or two below are free, each level above costs twice its distance, and each level further below costs one
---@field EXPLORE_SLOT integer the data's need slot for an explore objective (tools/gen_quests.py)
---@field ValidPlace fun(place?: {map?: integer, x?: number, y?: number}): boolean? true when `place` has a positive map and x, y in 0..1
---@field ForCharacter fun(quest: AGFQuest, player: AGFPlayer): boolean its side, race and class fit the character, whatever the data says of its start
---@field Remaining fun(quest: AGFQuest, id: integer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>): boolean unfinished and still available or held
---@field CouldTake fun(quest: AGFQuest, player: AGFPlayer): boolean the player could ever take it: the side, race and class fit, and the data places its start
---@field Shortlisted fun(quest: AGFQuest, player: AGFPlayer, showOutgrown?: boolean): boolean the static half of the zone choices' offer rule: its level and colour fit, and the player could ever take it
---@field Choosable fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, id: integer, pinned: table<integer, boolean>, showOutgrown?: boolean, groups: table<integer, integer[]>, engaged?: table<integer, boolean>): boolean the other half of that rule for one build: not done or ruled out, not past the level ceiling, and open now
---@field Hub fun(data: AGFData, place: {map: integer, x: number, y: number}): string? the town `place` stands in, as "map:area"
---@field ChainStart fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, questID: integer): integer? a locked quest's earliest prerequisite open now and not orange or red
---@field Engaged fun(data: AGFData, log: table<integer, AGFLogQuest>): table<integer, boolean> the instances the log holds a quest of: their other quests ignore the level ceiling
---@field Hard fun(quest: AGFQuest, player: AGFPlayer): boolean above the chosen quest level ceiling
---@field AboveCeiling fun(level: integer, player: AGFPlayer): boolean `level` is past the player's quest level ceiling (maxQuestLevelOffset)
---@field OwnedShape fun(owned: table<integer, boolean>?): string the carried library books as one comparable string
---@field Eligible fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, questID: integer): boolean
---@field Closes fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, questID: integer): integer[] what taking the quest closes for good that the character could still do, ascending
---@field GroupNeed fun(data: AGFData, log: table<integer, AGFLogQuest>, questID: integer): AGFGroupNeed?, integer? why a quest wants a group: its raid or dungeon (with the instance), the log's suggested size, or the elite tag
---@field Why fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, questID: integer, names?: AGFWhyNames): AGFWhyLine[] every requirement, met or not; eligible exactly when all are met
---@field Search fun(data: AGFData, player: AGFPlayer, query: string, title?: (fun(questID: integer): string?), completed?: table<integer, boolean>, log?: table<integer, AGFLogQuest>): integer[] up to 10 quest IDs whose title holds every word of `query`, best match first
---@field Givers fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, mapID: integer): AGFGiver[]
---@field Story fun(data: AGFData, questID: integer): AGFStory? the chain the quest belongs to; nil when it is in none, or the way back forks
---@field Leads fun(data: AGFData, questID: integer): table<integer, true> the instances the quest's prerequisite chain leads into
---@field Chains fun(data: AGFData, instance: integer): AGFDungeonChain[] the instance's quests grouped into the prerequisite chains that reach them
---@field Journeys fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, prefs: AGFPrefs, mapName?: (AGFMapName), instanceName?: (fun(id: integer): string?), skippedQuests?: table<string, integer[]>, lead?: integer, left?: integer, entrances?: table<integer, AGFPoint>): AGFJourney[], boolean
---@field Plan fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, prefs: AGFPrefs, mapName?: (AGFMapName), instanceName?: (fun(id: integer): string?), last?: AGFRoute, inputs?: AGFPlanInputs): AGFRoute
---@field Here fun(data: AGFData, where?: {map?: integer, x?: number, y?: number}, steps: AGFStep[], held?: string, camps?: table<string, table<string, true>>): integer? the open area step `where` stands in: the head when it is one, else the first; `held`, the key of the one stood in last, lets go past a margin; a spot `camps` passed over doesn't count
---@field NearAction fun(from?: AGFPosition, log: table<integer, AGFLogQuest>, steps: AGFStep[], at: (fun(step: AGFStep): AGFPosition?)): AGFStep? the ready hand-in or pickup beside the player that goes before the head, or nil
---@field Yards fun(data: AGFData, a: {map: integer, x: number, y: number}, b: {map: integer, x: number, y: number}): number? yards between two places on one continent the data places; nil otherwise
---@field Refresh fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, prefs: AGFPrefs, last: AGFRoute, mapName?: (AGFMapName), inputs?: AGFPlanInputs): AGFRoute the cheap in-combat rebuild: the log's steps fresh, the rest from `last`

-- What the player's order and skips ask of a build, as plain values (Shown.Build gathers them); Model.Plan
-- reads no other module.
---@class AGFPlanInputs
---@field dungeonEntrances? table<integer, AGFPoint> known instance entrance points
---@field skippedQuests? table<string, integer[]> the quests of each skipped giver, by skipped key: no route offers them
---@field forget? table<string, true> journeys whose committed order (`AGFRoute.orders`) this build lets go
---@field held? AGFHeld the step the tracker holds (`ns.Guidance.CurrentStep`): a re-plan keeps it at the head (docs/design.md §4.2)

---@class AGFState
---@field Level fun(): integer the player's level: UnitLevel, or PLAYER_LEVEL_UP's level while UnitLevel still lags behind it
---@field Player fun(): AGFPlayer
---@field Tracked fun(): table<integer, boolean> the quests the player tracks, by ID, without a leading journey's own
---@field OwnedBooks fun(): table<integer, boolean> the library books whose collected item the player carries, by book quest ID
---@field Where fun(): integer?, number?, number? the player's map and point on it; nil where the client places them nowhere
---@field Completed fun(): table<integer, boolean>
---@field CompletedVersion fun(): integer how many times the completed set has grown, for a cheap "did it move?"
---@field Log fun(): table<integer, AGFLogQuest>
---@field OnChange fun(callback: fun(countsOnly: boolean)) countsOnly: a burst of quest-log events only, which may have moved only counts
---@field QuestChanged fun() a quest changed outside the client's own events (Questie's live updates), coalesced with them
---@field ChangePending fun(): boolean a change was heard and its listeners hear of it on the next frame
---@field QuestUpdateChanged fun(id: integer): boolean whether a Questie update moved the quest's live availability since the last plan
---@field WatchProvider fun() Questie reports quest updates, so a turn-in is awaited until it does
---@field ProviderHeard fun(id: integer): boolean Questie reported `id`: true when a turn-in was waiting on it
---@field ProviderPending fun(): boolean a turn-in's policy has not caught up, so the plan may lack what Questie is about to open
---@field ProviderSettled fun() a plan judged nothing wrong: nothing is awaited any more
---@field OnInitialLogin fun(callback: fun()) called on a login's PLAYER_ENTERING_WORLD, never on a /reload
---@field Ready fun(): boolean completion data has loaded
---@field MapName fun(map: integer): string? the client's localised map name, nil when it has none
---@field ZoneName fun(map: integer, data?: AGFData): string? the client's name for the map, else the bundled data's zone or map name
---@field InstanceName fun(id: integer): string? the client's localised name for an instance Map.ID, nil when it has none
---@field QuestTitle fun(questID: integer): string? the client's cached title, nil until it has one
---@field RaceName fun(raceID: integer): string?
---@field ClassName fun(classID: integer): string?

-- The Shortest Path Forever API members AGF uses, mirrored from its types/API.lua (SPFAPIStop, SPFPublicAPI) at
-- the sha tests/contract_spec.lua pins; that spec fails on any drift. Integrations.lua's REQUIRED lists exactly
-- the non-optional functions. Descriptions go after `--` so the type is the whole first token. The members a
-- Shortest Path before 1.2 lacks are optional here, and checked where they are used.
---@alias AGFSPFMode "walk"|"flight"|"boat"|"zeppelin"|"lift"|"tram"|"portal"|"passage"|"teleport"
---@alias AGFSPFNoRoute "combat"|"invalid"|"unreachable"|"loading" -- why an estimate has no answer
---@alias AGFSPFNotReady "loading"|"none"
---@alias AGFSPFEnded "arrived"|"cleared"|"replaced"|"cancelled" -- reached the last stop; the player cleared it; another journey took over; the owner's own Cancel

-- What stands at a stop; Shortest Path draws the game's own mark for it on the stop's pin.
---@alias AGFSPFStopKind "pickup"|"turnin"|"objective"|"trainer"|"innkeeper"|"flightmaster"|"battlemaster"|"dungeon"|"boat"|"zeppelin"|"lift"|"tram"|"portal"|"vendor"

--- An objective area a held stop stands for: its outline is drawn, and the stop and its line step aside, while the
-- player stands inside.
---@class AGFSPFShape
---@field map integer -- uiMapID
---@field x number -- normalized 0-1
---@field y number -- normalized 0-1
---@field radius number -- yards

---@class AGFSPFStop
---@field map integer -- uiMapID
---@field x number -- normalized 0-1
---@field y number -- normalized 0-1
---@field z? number -- world height in yards, when the stop is one NPC's or object's spawn; an older Shortest Path ignores it
---@field title? string
---@field kind? AGFSPFStopKind -- a Shortest Path before kinds ignores it
---@field tooltip? string optional quest level/chain detail for the stop tooltip
---@field hold? boolean keep guidance until the owner replaces the route after quest progress
---@field radius? number yards around a held stop where travel cues pause
---@field questID? number the one quest this area stands for, so Shortest Path can use the client's own inside-area state
---@field questIDs? number[] every quest this area covers, for the game's own quest area on the map; a Shortest Path before it ignores it
---@field handins? number[] quests whose hand-in pins Shortest Path hides while this stop is drawn
---@field shapes? AGFSPFShape[] the objective areas a held stop stands for

---@class AGFSPFLeg
---@field mode AGFSPFMode
---@field to string -- where the leg ends, named as Shortest Path's tracker names it
---@field seconds number -- from the previous leg's arrival (the first from the start), waits included
---@field wait? number -- seconds waiting for a boat, zeppelin, lift or tram; present only from 60 up
---@field newFlightPath? boolean -- a walk to a flight master this character has not discovered

---@class AGFSPFDetail
---@field seconds number -- equal to Estimate's answer
---@field legs AGFSPFLeg[] -- fresh copies on every call

---@class AGFSPFJourneyState
---@field reach number -- the player's arrival distance in yards
---@field blocked? "combat"|"corpse"

---@class AGFSPFAPI
---@field version integer -- AGF accepts 1 and 2 for the shared navigation contract
---@field minor? integer -- 1 from Subscribe; absent before
---@field Estimate fun(fromMap: integer, fromX: number, fromY: number, toMap: integer, toX: number, toY: number): number?, AGFSPFNoRoute? -- travel seconds; nil comes with the reason
---@field Navigate fun(owner: string, map: integer, x: number, y: number, title?: string, kind?: AGFSPFStopKind): boolean -- starts or replaces guidance
---@field NavigateRoute fun(owner: string, stops: AGFSPFStop[]): boolean -- 1-64 stops in order
---@field CurrentStop fun(owner: string): integer?, AGFSPFNotReady? -- nil unless owner owns the active journey
---@field Cancel fun(owner: string): boolean -- true only when this owner's journey was cancelled
---@field EstimateDetail? fun(fromMap: integer, fromX: number, fromY: number, toMap: integer, toX: number, toY: number): AGFSPFDetail?, AGFSPFNoRoute? -- Estimate leg by leg, sharing its cache
---@field JourneyState? fun(): AGFSPFJourneyState?, AGFSPFNotReady? -- current provider state, including the configured arrival reach
---@field Active? fun(): boolean -- true while any journey is guiding, whoever started it
---@field Ended? fun(owner: string): (AGFSPFEnded|AGFSPFNotReady)?, (number|AGFSPFNotReady)? -- why owner's last journey ended and its GetTime(); nil while it runs, before any, or after a reload
---@field Subscribe? fun(callback: fun(changes: AGFSPFChanges)): fun() -- calls back at most once per burst of journey changes, the next frame; returns the unsubscribe

-- Shortest Path's Subscribe changes: each field true or absent, several at once from one burst.
---@class AGFSPFChanges
---@field started? boolean -- a journey began where none was under way
---@field changed? boolean -- the journey under way now heads somewhere else
---@field ended? boolean -- the journey under way ended, with nothing after it
---@field stop? boolean -- what CurrentStop answers changed
---@field active? boolean -- what Active answers changed

-- Tweaks Forever's public API (its types/API.lua TFPublicAPI and TFAPITrainableSpell), version 1.
---@class AGFTFSpell
---@field spellID integer
---@field name string
---@field level integer the level the trainer teaches it from
---@field cost? integer the fee in copper, when known
---@field line string the spellbook tab, localised, for display only
---@field lineID integer the tab's SkillLine ID (the spell's own when `general`): compare this, not `line`
---@field general boolean it goes on the General tab

---@class AGFTFAPI
---@field version integer 1 or 2, additive
---@field TrainableSpells fun(): AGFTFSpell[]? the spells the player's level allows and they haven't learned; nil before login and in combat
---@field Trainers? fun(): AGFTFTrainer[]? (version 2) the player's class trainers with their places; {} for a class with none

-- The raw shape Tweaks Forever's API v2 answers with (its types/Namespace.lua TFClassTrainer); place is flat here.
---@class AGFTFTrainer
---@field npc integer
---@field name string
---@field map? integer
---@field x? number
---@field y? number

-- One class trainer Tweaks Forever knows, with the place it projects (version 2).
---@class AGFClassTrainer
---@field npc integer the trainer's creature entry
---@field name string
---@field place? AGFPlace where the trainer stands; nil when the data places none

---@class AGFIntegrations
---@field Subscribe fun(fn: fun()): boolean have Shortest Path call `fn` the frame after its guidance changes; false when it has no Subscribe
---@field Kind fun(step: AGFStep|AGFGiver): AGFSPFStopKind? what Shortest Path is told stands at a stop: a town's "?" where a hand-in is its point, else its "!"
---@field TravelLine fun(step: AGFStep): string? asks Shortest Path now, at most one call: "Fly to X · N min" from EstimateDetail, "About N min away" from Estimate, nil without either or an answer
---@field RefreshTravel fun() refetches step 1's line; Core runs it in the frame after each rebuild
---@field Debug fun(guidance: string): string the travel line and guidance state, for /agf travel; `guidance` is Guidance's part
---@field Travel fun(step: AGFStep): string? the last line fetched for this step, without asking again
---@field TravelMinutes fun(step: AGFStep): integer? the whole trip's minutes, fetched with that line
---@field OnTravelChange fun(callback: fun())
---@field ReplacesJourney fun(): boolean Go would replace a Shortest Path journey someone else started (needs Active)
---@field Guiding fun(): boolean Shortest Path is walking our multi-stop route and draws its own numbered stops; held (its "Guide me" off) is not guiding
---@field Provider fun(): string? name of the addon navigating, for copy ("Shortest Path")
---@field AtDestination fun(step: AGFStep|AGFGiver, hold?: boolean): boolean a travel-only stop within Shortest Path's configured reach
---@field Hand fun(steps: (AGFStep|AGFGiver)[], hold?: boolean): boolean hands Shortest Path the steps as one journey of ours; false when it is absent or refuses
---@field Drop fun(): boolean ends Shortest Path's journey by our name; true when it ended one
---@field CurrentStop fun(): integer? the stop of our journey Shortest Path heads for, guiding it or not; nil when it holds none of ours
---@field EndReason fun(last?: AGFStep|AGFGiver): string? why our journey ended: Shortest Path's Ended, else guessed from another journey running or standing in the last stop's town or area
---@field WaypointAt fun(place?: {map: integer, x: number, y: number}): boolean the client's waypoint still sits at the place
---@field YieldedAt fun(place?: {map: integer, x: number, y: number}): boolean Naowh Journeys runs the journey headed for the place Go put the waypoint on
---@field CanWaypoint fun(map: integer): boolean the client allows a waypoint on the map
---@field SetWaypoint fun(place: {map: integer, x: number, y: number, title?: string, place?: string, zone?: string}, track?: boolean) the client's waypoint goes there; `track` points the arrow at it
---@field ClearWaypoint fun(place?: {map: integer, x: number, y: number}) the client's waypoint and its arrow go; `place` names the one Go set, so a Waypoint UI navigation moved elsewhere is left alone
---@field RefreshCards fun(journeys: AGFJourney[]) the cards shown: drops other answers, asks for stale destinations, one a frame
---@field ResumeCards fun() step 1's travel frame is over: the queued cards ask from the next frame
---@field CardTravel fun(journey: AGFJourney): AGFCardTravel? a card's last answer, without asking again
---@field OnCardTravel fun(callback: fun()) called as each card's answer arrives

-- A card's travel from Shortest Path; all nil when it had no answer.
---@class AGFCardTravel
---@field line? string the travel line, as TravelLine gives it
---@field minutes? integer the whole trip
---@field crossing? AGFSPFMode "boat" or "zeppelin" when the way takes one
---@field from? string where the player stood when it was asked ("map:x:y")

-- One region in a layout dump (Dump.lua): plain data, so it survives SavedVariables and JSON.
---@class AGFDumpAnchor
---@field point string
---@field relativeTo? string path of the region it is anchored to
---@field relativePoint string
---@field x number
---@field y number

---@class AGFDumpEntry
---@field path string global name, or the parent's path and the key or type[index] under it
---@field type string object type
---@field anchors AGFDumpAnchor[]
---@field size? number[] width and height set explicitly (GetSize(true)); absent when neither was set
---@field atlas? string
---@field font? string font object name
---@field text? string
---@field onUpdate? boolean frames only: an OnUpdate script is set
---@field stockTemplate? string headless only: the stock template the harness frame stands in for

---@class AGFStrings every line the player reads (ns.L); format strings keep their specifiers
---@field TITLE string the addon's name in the window title, map tab, settings page and chat
---@field AUDIT_BUILD string format: data build, client version, client build
---@field AUDIT_COUNTS string format: bundled, eligible and completed counts
---@field AUDIT_NOT_READY string
---@field HELP_OPEN string
---@field NEXT_CAMP string a step menu's entry: move an area step on to its next objective spot
---@field HELP_AUDIT string
---@field HELP_DUMP string
---@field HELP_TRACKER string
---@field HELP_REPORT string
---@field HELP_ISSUE string
---@field HELP_WHERE string
---@field REPORT_TITLE string the report window's title
---@field HAND_IN_WHEN string format: zone name; the reason on a turn-in the route leaves for another continent
---@field BEFORE_IT_RUNS_OUT string format: expiring quest item name; the reason a route step is hurried
---@field BEFORE_ITEM_RUNS_OUT string the fallback reason when the client has not loaded the item name
---@field BEFORE_TIMER_RUNS_OUT string the reason for prioritizing a quest with an active client timer
---@field NO_WAYPOINT string the error Go shows when nothing can guide the player on the step's map
---@field GO string the step menu's entry that starts guidance
---@field REPLACES_JOURNEY string Go's tooltip line while someone else's Shortest Path journey runs
---@field STOP string ends the guidance Go started
---@field END_JOURNEY string ends the chosen journey, paused or not
---@field SHOW_QUEST string opens the map on a log quest's zone
---@field SKIP string hides the step for this session
---@field SKIPPED string format: how many steps are skipped this session
---@field SHOW_AGAIN string format: a skipped step's title
---@field CHOOSE_JOURNEY string opens the guide
---@field UNAVAILABLE_IN_COMBAT string the guide opener's combat tooltip
---@field SIDEBAR_COLLAPSED string says how to show the quest log when the player collapsed it
---@field SIDEBAR_MAXIMIZED string says how to shrink the map and show the quest log when the map is maximized
---@field ALL_SUGGESTIONS string the header's back arrow tooltip: it chooses none, so the guide shows the overview again
---@field BACK_STOPS_ROUTE string the back arrow's tooltip while AGF's route runs, which going back stops
---@field BACK_TO_ALL string the chosen card's tooltip: the back arrow goes back to every card
---@field CLICK_TO_RESUME string the chosen card's tooltip while its route is paused: the click resumes it
---@field ROUTE_PAUSED string the footer line while the chosen journey's route is paused
---@field TRACKER_PAUSED string the tracker's line under step 1 while the chosen journey's route is paused
---@field HUB_MORE string format: a card's first stop, how many stops follow it
---@field HUB_MORE_ONE string format: a card's first stop, when one stop follows it
---@field CARD_MINUTES string format: a card's minutes to its first stop
---@field CARD_BY_BOAT string format: the same when the way takes a boat
---@field CARD_BY_ZEPPELIN string format: the same when the way takes a zeppelin
---@field GROUP_ONE string a card's tooltip when one of its quests needs a group
---@field GROUP_MANY string format: how many of a card's quests need a group
---@field GROUP_NEED_ELITE string a step quest's line: an elite quest, with no group size from the log
---@field GROUP_NEED_DUNGEON string format: a step quest's line, the dungeon it is done in
---@field GROUP_NEED_RAID string format: a step quest's line, the raid it is done in
---@field GROUP_NEED_RAID_ANY string a step quest's line: a raid quest the data names no instance for
---@field GROUP_NEED_SIZE string format: a step quest's line, the group size the quest log suggests
---@field CLICK_TO_CHOOSE string an unchosen card's tooltip instruction
---@field TRAVEL string format: a leg ("Fly to X"), minutes until it arrives
---@field TRAVEL_ABOUT string format: minutes; the line from a Shortest Path with Estimate only
---@field TRAVEL_NEW_FLIGHT_PATH string appended when a walk leg reaches an undiscovered flight master
---@field TRAVEL_WAIT string format: minutes waiting for the chosen leg's boat, zeppelin, lift or tram; appended
---@field TRAVEL_WALK string format: the place a leg ends; one per AGFSPFMode but "teleport"
---@field TRAVEL_FLIGHT string
---@field TRAVEL_BOAT string
---@field TRAVEL_ZEPPELIN string
---@field TRAVEL_LIFT string
---@field TRAVEL_TRAM string
---@field TRAVEL_PORTAL string
---@field TRAVEL_PASSAGE string
---@field NEXT string format: the step after the tracker's
---@field RESUME string format: the reason saved with step 1 last session
---@field STORY_COMPLETE string the tracker header that glows when a proven chain's last quest is handed in
---@field JOURNEY_COMPLETE string the tracker header that glows when a turn-in ends the chosen journey
---@field CHOOSE_NEXT string its line: the guide has every journey again
---@field JOURNEY_NEXT string format: the next zone journey the guide moved on to
---@field NPC_HIGHLIGHT_HINT string the tracker's one-line hint when friendly nameplates are off
---@field TRACKER_DRAG_TITLE string shared tracker grip title
---@field TRACKER_DRAG_TOOLTIP string shared tracker grip tooltip
---@field TRAINER string
---@field TRAINER_SPELLS string format: spell count
---@field TRAINER_SPELL string
---@field TRAINER_LINE string format: TRAINER, then the spell count
---@field TRACKER_SHOW_WHERE string where the tracker's own show switch lives
---@field TRACKER_UNATTACHED string
---@field TRACKER_LOADING string the tracker's quiet line while QuestieDB's catalogue builds
---@field POLESTAR_GUIDING string the tracker's one line while Polestar runs a guide
---@field POLESTAR_TAKE_OVER string under it: a click takes over again
---@field SETTING_POLESTAR_ASIDE string
---@field SETTING_POLESTAR_ASIDE_TOOLTIP string
---@field SETTING_WARN_CLOSING string
---@field SETTING_WARN_CLOSING_TOOLTIP string
---@field SETTING_UPGRADES string
---@field SETTING_UPGRADES_TOOLTIP string
---@field CLOSES_WARNING string format: the offered quest's title, then the quests it closes, joined by LIST_SEPARATOR
---@field DUMP_SAVED string
---@field TURN_IN string format: quest title
---@field READY_TO_HAND_IN string
---@field OPENS_CHAPTER_HERE string
---@field QUESTS_IN_PROGRESS string
---@field QUESTS_HERE string format: quest count
---@field PICK_UP string format: place name
---@field HUB_HAND_IN string format: a town stop's hand-in count
---@field HUB_PICK_UP string format: a town stop's pickup count
---@field HUB_MORE_QUESTS string format: how many more quests a town's tooltip leaves out
---@field HUB_NPCS_MORE string format: a town's first NPCs, how many more
---@field PLACE string format: a step's place (NPC or town), its zone
---@field NEAR_YOUR_LEVEL string
---@field PARTY_HAS string a pickup's reason when someone in the party has the quest (Party.lua)
---@field SKIP_STEP string
---@field OPTIONAL string
---@field SHORTEST_PATH string
---@field STARTS_AFTER_COMBAT string the footer while a choice made in combat waits to start its route
---@field CLICK_TRAVEL string format: travel addon name
---@field CLICK_WAYPOINT string
---@field CLICK_SHOW_MAP string information mode's stop click: show the stop's quests on the map
---@field PIN_RETURN_STORY string a numbered pin's instruction to route from the story's start
---@field STEP_NUMBERED string format: route index, step title
---@field QUEST_LEVEL string format: quest level, quest title
---@field OVERVIEW_WHERE string format: the overview's line under the title, the player's zone and level
---@field RECOMMENDED string
---@field YOUR_CHOICE string
---@field START_ADVENTURE string
---@field RESUME_ADVENTURE string
---@field DO_THIS_NEXT string
---@field OTHER_ADVENTURES string
---@field SUGGESTED string the overview's first card's tag
---@field READY_OF string format: a Quests in your log card's footer in the overview, ready of all it holds
---@field CHAPTERS_DONE string format: a story card's footer in the overview, chapters done of the chain's
---@field STOPS_ONE string a card's footer in the overview when it has one stop
---@field STOPS string format: the same for several
---@field OBJECTIVE_LINE string format: the client's words for an open objective, with its count
---@field OBJECTIVE_PROGRESS string format: an open objective's count so far, the count it needs
---@field MENU_QUESTS string
---@field MENU_DUNGEONS string
---@field MENU_MAP_PINS string
---@field MENU_HIDE_QUEST_MARKERS string
---@field MENU_GIVERS string
---@field MENU_TRACKER string
---@field MENU_MORE_SETTINGS string
---@field SETTINGS_GROUP_ROUTE string
---@field SETTINGS_GROUP_MAP string
---@field SETTINGS_GROUP_TRACKER string
---@field SETTINGS_GROUP_INTERFACE string
---@field SETTINGS_OPEN string
---@field SETTING_TRACKER string
---@field SETTING_TRACKER_TOOLTIP string
---@field SETTING_LOCK_TRACKER string
---@field SETTING_LOCK_TRACKER_TOOLTIP string
---@field SETTING_MAP_PINS string
---@field SETTING_GIVERS string
---@field SETTING_DUNGEONS_DEFAULT string
---@field SETTING_QUEST_LEVEL string
---@field SETTING_QUEST_LEVEL_VALUE string
---@field SETTING_QUEST_LEVEL_ONE string
---@field SETTING_QUEST_LEVEL_TOOLTIP string
---@field SETTING_TRAINING_REMINDERS string
---@field SETTING_TRAINING_REMINDERS_TOOLTIP string
---@field SETTING_MAP_PINS_TOOLTIP string
---@field SETTING_HIDE_QUEST_MARKERS_TOOLTIP string
---@field SETTING_GIVERS_TOOLTIP string
---@field SETTING_DUNGEONS_DEFAULT_TOOLTIP string
---@field SETTING_TITLE_ROUTE string
---@field SETTING_TITLE_ROUTE_TOOLTIP string
---@field SETTING_AUTO_START string
---@field SETTING_AUTO_START_TOOLTIP string
---@field SETTING_INFORMATION_ONLY string
---@field SETTING_INFORMATION_ONLY_TOOLTIP string
---@field SETTING_AUTO_NEXT_ZONE string starts the next zone after a zone journey is finished
---@field SETTING_AUTO_NEXT_ZONE_TOOLTIP string
---@field SETTING_NPC_HIGHLIGHT string highlight the NPC a talk step names
---@field SETTING_NPC_HIGHLIGHT_TOOLTIP string
---@field SETTING_TRACK_ROUTE string
---@field SETTING_TRACK_ROUTE_TOOLTIP string
---@field SETTING_GUIDE_TRACKS string
---@field SETTING_GUIDE_TRACKS_TOOLTIP string
---@field SETTING_JOURNEY_WATCH string
---@field SETTING_JOURNEY_WATCH_TOOLTIP string
---@field PREVIOUS_PAGE string
---@field NEXT_PAGE string
---@field JOURNEY_PAGE string
---@field JOURNEY_CARRY string
---@field CHOSEN_TRAINER string explicitly selected trainer stop reason
---@field TRAINER_STOPS string the tracked journey menu for choosing specific trainers
---@field VISIT_TRAINER string format: visit the named trainer
---@field JOURNEY_TURNINS string the completed hand-ins card
---@field TURNINS_REASON string the completed hand-ins card explanation
---@field JOURNEY_SELECTED string
---@field SELECTED_QUESTS string
---@field SELECTED_QUESTS_ONE string
---@field QUESTIE_REMOVE_SELECTION string
---@field QUESTIE_NO_ROUTE string
---@field QUESTIE_ADD_TO_ROUTE string
---@field QUESTIE_ROUTE_SELECTED string
---@field JOURNEY_TRACKED string the My tracked quests card's title
---@field TRACKED_QUESTS string format: how many quests the player tracks
---@field TRACKED_QUESTS_ONE string the same for one
---@field TRACKED_REASON string the My tracked quests card's reason
---@field CARRY_EXPLANATION string
---@field PROVIDER_CARD_HINT string
---@field JOURNEY_STORY string format: zone name
---@field JOURNEY_NEXT_ZONE string format: zone name
---@field GROUP_CONTINUE string the overview's quest log header over the story, the log and your calling
---@field GROUP_ZONES string the header over the "Head to <zone>" cards
---@field GROUP_LIBRARY string the header over the Library books card
---@field BOOKS_ALLIANCE string the Library books card in Alliance territory
---@field BOOKS_HORDE string the Library books card in Horde territory
---@field BOOKS_SMALLER_FIRST string the Library books card's reason
---@field BOOKS_THEN_LIBRARIAN string format: count of books the card picks up
---@field BOOKS_THEN_LIBRARIAN_ONE string the same for one book
---@field BOOKS_HANDIN string format: count of books, the NPC who takes them
---@field BOOKS_HANDIN_ONE string format: the NPC who takes one book
---@field BOOKS_UNLOCATED string a book whose object QuestieDB places nowhere
---@field BOOKS_TERRITORY_ALLIANCE string the card menu's Alliance territory radio
---@field BOOKS_TERRITORY_HORDE string the card menu's Horde territory radio
---@field GROUP_DUNGEONS string the header over the dungeon cards
---@field GROUP_BATTLEGROUNDS string the header over the battleground cards
---@field MORE_CARDS string format: how many cards a folded header hides
---@field LEVELS string a card's level range, low then high
---@field LEVELS_FROM string a battleground card's first level
---@field DUNGEON_QUESTS string format: quest count
---@field DUNGEON_QUESTS_ONE string
---@field DUNGEON_INSIDE string format: count of the log's quests filed under the instance, its name
---@field DUNGEON_INSIDE_ONE string format: the instance's name
---@field DUNGEON_LEFT_BEHIND string format: count of the instance's quests still to pick up
---@field DUNGEON_LEFT_BEHIND_ONE string the one-quest line
---@field JOURNEY_INTO string format: the instance a chain leads into
---@field CARRY_READY string format: count of finished quests whose hand-in is on this continent
---@field HAND_IN_WHEN_DONE string a lap's return visit's reason for its one hand-in, a quest the lap does first
---@field AFTER_PICK_UP string an area's reason for its one quest, which the lap picks up first
---@field CARRY_IN_PROGRESS string format: count
---@field CARRY_AWAY string format: count of finished quests whose hand-in is across an ocean
---@field LATER_LAPS string format: count of a story's log quests its later laps take
---@field LIST_SEPARATOR string between the parts of one line
---@field QUESTS_NEAR string format: count
---@field QUESTS_NEAR_ONE string
---@field CHAPTER_OF string format: chapter, total
---@field CHAIN_PROGRESS string format: chain title, done, total
---@field CHAPTER string format: chapter; the chain's length unproven
---@field CHAPTER_QUEST string format: a chapter ("Chapter 3 of 7") and its quest's title
---@field CONTINUES_STORY string
---@field BEGINS_STORY string
---@field NO_JOURNEY string the guide with no journey
---@field WHY_NO_START string the one line for a quest whose start the generator suppressed
---@field WHY_DONE string
---@field WHY_ACTIVE_PARENT string
---@field WHY_STARTING_WITH string format: the quest that must be in the log or completed
---@field WHY_IN_LOG string
---@field WHY_REPEATABLE string
---@field WHY_ALLIANCE string
---@field WHY_HORDE string
---@field WHY_LEVEL string format: minimum level
---@field WHY_COMPLETED string format: the prerequisite's title
---@field WHY_ONE_OF string format: the titles, joined
---@field WHY_CHOSE string format: the exclusive sibling's title
---@field WHY_UNTIL_COMPLETED string format: the quest whose completion closes this pickup
---@field WHY_BREADCRUMB string format: the title of the quest a breadcrumb leads to
---@field WHY_EARLIER_QUEST string a prerequisite the data has no title for
---@field WHY_RACES string format: race names, joined (the client's ITEM_RACES_ALLOWED)
---@field WHY_CLASSES string format: class names, joined (the client's ITEM_CLASSES_ALLOWED)
---@field LOADING string the guide before the completed quests arrive
---@field SEARCH_QUESTS string the search box's instructions
---@field SEARCH_NONE string a search that finds no quest

---@alias AGFGuidanceStatus "queued"|"paused"|"arrived" -- a start waits for combat's end; the route stopped without the player's Stop and can be resumed; it reached its last stop

---@class AGFRXPActionsModule
---@field Refresh fun() rebuild the secure item and target buttons, or queue the change during combat
---@field Reserve fun(module: AGFTrackerModule, base: number): number add the action rows' height below the tracker section's own blocks
---@field Shown fun(): boolean the action rows are on screen, so RestedXP's own item and target windows stay hidden

-- Questie's own visible map icons for information mode (QuestieReveal.lua), feature-detected through QuestieLoader.
---@class AGFQuestieReveal
---@field Available fun(): boolean Questie is ready with map icons on and its flash helpers present
---@field Show fun(step: AGFStep|AGFGiver, quests: integer[], refs: AGFAreaObjective[]?, onFail: fun()?): boolean open the step's map and flash its icons; `onFail` runs if the deferred reveal cannot
-- The guidance lifecycle (Guidance.lua): the one writer of AGFPrefs.guided and AGFPrefs.waypoint. Choosing, starting
-- and stopping are ns.Choose, ns.StartRoute and ns.Stop.
---@class AGFGuidance
---@field ModeChanged fun(enabled: boolean) settle owned guidance when information mode changes
---@field Status fun(): AGFGuidanceStatus? where the chosen journey's guidance stands, when it is not simply running or absent
---@field Owns fun(): boolean Go's guidance is still running: our Shortest Path journey (guided or held), or the waypoint Go set
---@field Navigate fun(step: AGFStep|AGFGiver, follow?: boolean): boolean route there with Shortest Path, else (declined or absent) the native waypoint where the map allows one; true when something now guides
---@field ShowOnMap fun(step: AGFStep|AGFGiver): boolean route, open its zone and ping the destination
---@field Reveal fun(step: AGFStep|AGFGiver): boolean information mode's click: Questie's own icons, else AGF's pin
---@field Running fun(key: string): boolean the card is chosen and its route is ours, running and not paused
---@field Cancel fun() Stop: cancels our Shortest Path journey, and clears the native waypoint only while it is ours
---@field Pause fun(): boolean stops the chosen journey's route but keeps the choice, so its card and the tracker title resume it
---@field StepAside fun() Polestar started guiding: drops a waiting start and cancels only what Go started
---@field Reroute fun() the player reordered the chosen journey: the route AGF runs for it starts again a frame on
---@field CurrentStep fun(route?: AGFRoute): AGFStep? the step the handed route heads for while it guides, else the route's head, which also leads a followed journey from an arrival until a send or a sent route that still stands; nil when that stop is skipped or no step; `route` reads a given route instead of the current one
---@field Landed fun() Core's commit of a build planned from a new arrival: sets aside the followed journey's stop sent before it
---@field Guided fun(): (AGFStep|AGFGiver)[] the stops Shortest Path walks, while it guides; empty otherwise
---@field OnChange fun(callback: fun()) called after every Go that guides, every Stop and the super-tracking events
---@field Stale fun(handed: AGFStep[], index: integer, steps: AGFStep[], far: fun(a: AGFStep, b: AGFStep): boolean): boolean the guidance handed to Shortest Path no longer matches the journey's steps
---@field Ended fun(route: AGFRoute) Core's commit of a full build: a chosen journey the build no longer has ends
---@field RouteChanged fun() Core, ahead of every route listener: a waiting start, a choice that went, the restore, Focus.Sync, then following
---@field Debug fun(): string /agf travel's line

---@class AGFNamespace
---@field Credits ForeverCreditsData the player credits Data/Credits.lua generates for the shared Thanks page
---@field broken? boolean set when an installed ForeverCore is too old, so the addon's files stop
---@field Icon string the one client icon this addon shows for itself in game, from ## X-Forever-Icon
---@field core ForeverCoreAddon the addon's own ForeverCore services: journal, log, report and map canvas
---@field ReportTitle string the localized title shown by the shared report window
---@field Offers AGFOffersModule what a giver's window really offers (Offers.lua)
---@field Closes AGFClosesModule the chat warning before taking a quest that closes another (Closes.lua)
---@field Upgrades AGFUpgrades the upgrade arrow on quest reward choices (Upgrades.lua)
---@field ItemInfo AGFItemInfo waits for named items' client data (Core/ItemInfo.lua)
---@field CreatureEntry fun(guid?: string): integer? a creature's entry from its GUID; nil for anything else or a secret
---@field PanelSearch AGFPanelSearch
---@field QuestieFields {spawns: string[], drops: string[], level: string[], rank: string[]}
---@field TrackerModule fun(): AGFTrackerModule? the AGF tracker section, where RestedXP's secure action buttons attach
---@field RXPActions AGFRXPActionsModule native-styled secure replacements for RestedXP's item and target windows
---@field Geometry AGFGeometry the native-geometry adapter (Geometry.lua)
---@field TITLE string
---@field L AGFStrings
---@field WHATS_NEW_VERSION string the release whose headline WHATS_NEW is; a maintenance release is newer
---@field Data AGFData
---@field Model AGFModel
---@field State AGFState
---@field Integrations AGFIntegrations
---@field QuestieReveal AGFQuestieReveal
---@field Guidance AGFGuidance
---@field Focus AGFFocus
---@field QuestWatch AGFQuestWatch
---@field Print fun(msg: string)
---@field NextCamp fun(step: AGFStep) "Next spot": pass over the spot the area step points at (the one the player is at, inside the area) for this session; the last one starts the round again
---@field Readable fun(value: any): any `value`, or nil when the client keeps it secret (Core/Secret.lua)
---@field Usable fun(frame?: Frame): boolean false for nil and for a forbidden frame (Core/Secret.lua)
---@field WhereLines fun(): string[] /agf where: versions, place and the report's own lines (Core/Report.lua)
---@field ReportLines fun(): string[] Adventure Guide's own lines in the report (Core/Report.lua)
---@field Setting fun(key: string): any
---@field SetSetting fun(key: string, value: any)
---@field Prefs fun(): AGFPrefs
---@field Route fun(): AGFRoute the current route, rebuilt lazily when state or prefs change
---@field Snapshot fun(): AGFSnapshot what the current route was planned from; a fresh read while no build stands behind it
---@field CurrentJourney fun(): AGFJourney? the journey the route shows (the chosen one, else the first card's)
---@field RouteSettled fun(): boolean Route() answers from the committed route, without building one
---@field RouteStale fun(): boolean something changed since the committed route's build began: another build is due
---@field QuestieBuilding fun(): boolean QuestieDB's catalogue is still building: the route holds and the tracker waits
---@field Invalidate fun() mark the route stale and notify views
---@field InvalidateCounts fun() only the quest log moved: the next build is the cheap one when its shape is unchanged (docs/design.md §4.4)
---@field OnRouteChange fun(callback: fun())
---@field Choose fun(key?: string, start?: boolean) choose a journey, or none; `start` sets off on the rebuild with its steps
---@field StartJourney fun(key: string): boolean the guide's Start on a card: choose and start it, or start the chosen card's route when it is not running
---@field StartRoute fun(step?: AGFStep): boolean guidance along the chosen journey (choosing the route's own when none is); waits out combat with Shortest Path
---@field Stop fun() the player's Stop: our route stops and the choice clears
---@field Settling fun(): boolean a rebuild or step 1's travel line is due, whose frames take no card estimate
---@field PanelShown? fun(): boolean whether the guide is open, set once Blizzard_WorldMap has loaded
---@field openButton Button the hidden button Alt-G clicks through Bindings.xml to open the guide
---@field Skip fun(key: string, title: string) hide a step for this session; the menu offers it back by its title
---@field Unskip fun(key: string) Show again: a skipped step or a journey not wanted
---@field Skipped fun(): AGFSkipped[] this session's skipped steps in skip order, then the journeys not wanted, by title
---@field Resume fun(step: AGFStep): string? the reason saved last session, while the resume line stands for this step
---@field InLog fun(step: AGFStep): boolean the step is a quest in the player's log (a turn-in or its objectives)
---@field LogQuests fun(step: AGFStep): integer[] the step's quests in the log: a town's hand-ins, a turn-in's or area's quests
---@field RouteQuests fun(route?: AGFRoute): table<integer, true>, integer[] the route's log quests, and their order
---@field Menu AGFMenuModule
---@field ShowQuest fun(step: AGFStep): boolean open the map on a log step's quest and select it; false for other steps or in combat
---@field OpenMapStitch AGFOpenMapModule OpenMap's stitched canvas: where a stop of a neighbouring zone sits on the shown map (Integrations/OpenMap.lua)
---@field Queston AGFQuestonModule Queston Forever's map page: choosing either addon's page closes the other (Integrations/Queston.lua)
---@field TurnedIn fun(questID: integer) QUEST_TURNED_IN: latched so a chosen journey that ends there is complete, then OnTurnIn
---@field OnJourneyComplete? fun(next?: string) a turn-in ended the chosen journey, optionally moving on to a next zone; set by Tracker.lua
---@field OnTurnIn? fun(questID: integer) QUEST_TURNED_IN: the chapter-end fanfare when the quest ends a proven chain; set by Tracker.lua
---@field TrackRouteQuests fun() track the route's log quests
---@field DumpLayout fun(root: Frame, describe?: fun(region: Region, entry: AGFDumpEntry)): AGFDumpEntry[]
---@field Dump fun() /agf dump: save the layout, route and frames in AdventureGuideForeverDB.dump

-- NPC roles (tools/gen_quests.py `roles`): where trainers, battlemasters and innkeepers stand.

---@class AGFData
---@field npcs? table<integer, AGFNpc> creature entry -> its roles, side and place; absent until QuestieDB publishes its catalogue

---@class AGFNpc : AGFRole
---@field side integer the sides it is friendly to (QuestieDB friendlyToFaction): 1 Alliance, 2 Horde, 3 both
---@field place AGFPlace a QuestieDB spawn on its usual map; its `hub` is the town it stands in
---@field inn? boolean innkeeper (QuestieDB npcFlags)

--[[ What Forever added (tools/diff_forever.py, Data/Forever.lua) and honest coverage ]]

-- The IDs Forever's DB2 tables have and Classic Era's lack, at the pinned builds.
---@class AGFForever
---@field quests table<integer, integer[]> uiMapID -> the added quests whose QuestPOIBlob sits on it; the rest have no zone
---@field areas table<integer, true> the added AreaTable IDs

---@class AGFData
---@field forever? AGFForever nil in specs and benches that load only route geometry and the quest fixture

--[[ The overview's round zone icons (tools/gen_zoneart.py, Data/ZoneArt.lua, docs/design.md §2.2) ]]

---@class AGFData
---@field zoneArt? table<integer, integer[][]> uiMapID -> its world-map overlays, each { offsetX, offsetY, width, height, tile FileDataIDs row-major }; nil when the zone-art data is not loaded

---@class AGFZoneIconModule
---@field Create fun(parent: Frame, size: number, badge: number): AGFZoneIcon a round zone icon, its art `size` across and the kind badge `badge`
---@field Set fun(icon: AGFZoneIcon, atlas: string, map?: integer, x?: number, y?: number, span: number) the zone's art round (x, y), `span` map pixels across; the plain ring with `atlas` centred when there is none

---@class AGFNamespace
---@field ZoneIcon AGFZoneIconModule

---@class AGFModel
---@field SECTIONS AGFJourneySection[] the overview's headers in the order they show
---@field InSection fun(journeys: AGFJourney[], section: AGFJourneySection): AGFJourney[] one header's cards in the order the guide draws them
---@field Cards fun(route: AGFRoute): AGFJourney[] the cards in the order the panel draws them
---@field LevelRange fun(data: AGFData, journey: AGFJourney): integer?, integer? the levels a card shows; high nil for "from low"
---@field Unlisted fun(data: AGFData, map?: integer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>): boolean the log holds a quest the data lacks, or Forever added quests on `map` the data lacks and the player hasn't finished

---@class AGFStrings
---@field UNLISTED string the panel's honest-coverage line

---@class AGFStrings
---@field REASON_GREY string format: how many of a zone card's pickups turn grey at the next level
---@field REASON_CHAIN_GIVER string format: the giver who begins the card's chain
---@field REASON_HANDS string format: the first stop's town, by its area's or map's name
---@field NOT_INTERESTED string a journey card's menu: hide it on this character
---@field RIGHT_CLICK_NOT_INTERESTED string a journey card's tooltip: its right-click

---@class AGFNotInterested
---@field title string the title Show again names the journey by
---@field chosen? boolean it was the chosen journey: Show again chooses it again

---@class AGFPrefs
---@field notInterested table<string, AGFNotInterested> journey keys this character is not interested in, and "quest:<id>" for each quest dropped by "Not this quest"

---@class AGFNamespace
---@field NotInterested fun(key: string, title: string) hide a journey on this character until Show again; a choice of it ends

-- Choice (docs/design.md §2.18): quests the player drops or adds, and the log-full note.

---@class AGFStrings
---@field CARRY_ADDED string format: count of quests the player added that Quests in your log holds
---@field LOG_FULL string format: the log-full note's count of quests the player could drop
---@field LOG_FULL_ONE string the same for one quest
---@field LOG_FULL_LIST string the log-full note's tooltip, over the quests' titles
---@field CLEANUP string format: the carry card's cleanup line, over its counts
---@field CLEANUP_READY string format: count ready to hand in
---@field CLEANUP_GREY string format: count gone grey
---@field CLEANUP_ELSEWHERE string format: count the player can't finish from here
---@field CLEANUP_READY_HEADING string the cleanup tooltip's heading over ready quests
---@field CLEANUP_GREY_HEADING string the cleanup tooltip's heading over grey quests
---@field CLEANUP_ELSEWHERE_HEADING string the cleanup tooltip's heading over the quests that can't be finished here
---@field CLEANUP_MENU_TITLE string the cleanup right-click menu's title
---@field CLEANUP_RIGHT_CLICK string the cleanup tooltip's instruction: right-click opens the list on the card
---@field NOT_THIS_QUEST string a step's menu: drop one of its quests on this character
---@field SHIFT_ADD string a quest giver's or search result's tooltip: its shift-click adds the quests
---@field SHIFT_REMOVE string the same once they are added: its shift-click takes them off
---@field STARTS_WITH string format: a locked search row's tooltip, the quest its chain starts with
---@field SHIFT_ADD_START string
---@field SHIFT_REMOVE_START string

---@class AGFPrefs
---@field questRoutes table<string, table<integer, true>> held quests selected per journey
---@field pinned table<integer, true> quests the player added by shift-click: in the route past the ratio cut

---@class AGFNamespace
---@field NotThisQuest fun(id: integer, title: string) drop a quest on this character until Show again; it stays in the log
---@field Pinned fun(ids: integer[]): boolean every one is added, and there is at least one
---@field TogglePinned fun(ids: integer[]) add them all, or take them all off when every one is added

-- Asides (Asides.lua, docs/design.md §2.11): one-line hints beside the journeys, never a route.
---@class AGFAside
---@field category? AGFRecommendationCategory the kind of useful hint
---@field reason? string why the provider offers this hint
---@field key string stable identity for Skip and Not interested, e.g. "trainer"
---@field text string the whole line, in the game's voice
---@field icon string an atlas the Forever client has (a row of the atlas CSV)
---@field place? AGFPlace where Go takes the player: only a place from the data

---@class AGFAsides
---@field Register fun(provider: fun(): AGFAside?) a domain's provider, asked in step 1's travel frame and never in combat; earlier ones win
---@field Refresh fun() asks every provider again, out of combat; listeners hear only when the shown aside changes
---@field Current fun(): AGFAside? the first answer neither skipped this session nor turned down for this character
---@field All fun(): AGFAside[] every answer neither skipped this session nor turned down, in registration order: the panel's lines
---@field OnChange fun(callback: fun())
---@field Skip fun(key: string) hide it until the next session
---@field Decline fun(aside: AGFAside) Not interested: hide it for this character, remembering its text
---@field Declined fun(): {key: string, text: string}[] the turned-down asides, by text, for Show again: its provider's answer now, else the saved text
---@field Restore fun(key: string) Show again: undo a Decline
---@field Go fun(aside: AGFAside): boolean to its place, as Guidance.Navigate; false without one
---@field Click fun(owner: Region, mouseButton: string, aside: AGFAside?)
---@field Enter fun(owner: Region, aside: AGFAside?)
---@field Menu fun(root: AGFStepMenuRoot, aside: AGFAside, primary: AGFMenuFn)
---@field TrackerMenu fun(menu: ForeverTrackerMenuBuilder, aside: AGFAside)
---@field Open fun(owner: Region, aside: AGFAside) its menu: Go with a place, Skip, Not interested

---@class AGFNamespace
---@field Asides AGFAsides

---@class AGFRecommendation
---@field key string
---@field title string
---@field reason string
---@field icon? string|integer
---@field journey? string
---@field step? AGFStep
---@field aside? AGFAside

---@alias AGFRecommendationCategory "training"|"professions"

---@class AGFRecommendations
---@field Build fun(route: AGFRoute, asides: AGFAside[], player: AGFPlayer): AGFRecommendation[]
---@field Current fun(): AGFRecommendation[]
---@field ActionLabel fun(item: AGFRecommendation): string
---@field CanAct fun(item: AGFRecommendation): boolean
---@field Act fun(item: AGFRecommendation): boolean

---@class AGFNamespace
---@field Recommendations AGFRecommendations

---@class AGFPrefs
---@field asides? table<string, string> the asides this character turned down (Not interested): key -> the text it had

-- Skill- and reputation-gated quests (docs/design.md §2.4).

-- CMaNGOS RequiredSkill/Value: the skill line's rank must be at least `value`.
---@class AGFSkillGate
---@field id integer SkillLine ID
---@field value integer

-- CMaNGOS RequiredMin/MaxRep: the reputation (0 starts Neutral, 3000 Friendly, 42000 Exalted, the client's
-- FactionData.currentStanding) must be at least `min` and below `max`.
---@class AGFRepGate
---@field faction integer Faction ID
---@field min? integer
---@field max? integer

---@class AGFQuest
---@field skill? AGFSkillGate
---@field rep? AGFRepGate

---@class AGFData
---@field skills? table<integer, {name: string}> SkillLine ID -> its English name, for every quest's `skill`
---@field factions? table<integer, {name: string}> Faction ID -> its English name, for every quest's `rep`

---@class AGFPlayer
---@field skills? table<integer, integer> learned skill line -> rank; an absent line has rank 0
---@field reputation? fun(factionID: integer): integer? the standing on AGFRepGate's scale; nil when the client gives none

---@class AGFWhyNames
---@field skill? fun(skillLineID: integer): string?
---@field faction? fun(factionID: integer): string?
---@field standing? fun(reaction: integer): string? 1 Hated to 8 Exalted

---@class AGFState
---@field Reputation fun(factionID: integer): integer? C_Reputation's currentStanding; nil for a faction it gives none for
---@field SkillName fun(skillLineID: integer): string? the client's name for a learned skill line
---@field FactionName fun(factionID: integer): string?
---@field StandingName fun(reaction: integer): string? FACTION_STANDING_LABEL1-8

---@class AGFStrings
---@field WHY_SKILL string format: a skill line's name and the rank a quest needs
---@field WHY_REP_MIN string format: the standing and the faction a quest needs
---@field WHY_REP_BELOW string format: the standing a quest closes at, and the faction
---@field WHY_REPUTATION string format: a faction whose required value falls between standings

-- "Trainers": a step with no quests, and the class trainer's place.

-- Tweaks Forever's spells to train, as the planner and the trainer aside take them.
---@class AGFTraining
---@field count integer how many spells wait
---@field level integer the highest level among them, which the trainer must teach up to

---@class AGFPlayer
---@field train? AGFTraining set by Core while a journey is chosen: its route may stop at a trainer

---@class AGFModel
---@field Trainer fun(data: AGFData, player: AGFPlayer, level: integer): AGFNpc? the nearest class trainer of the player's class and side who teaches from level 1 up to `level`; nil when the data has none or the player has no place
---@field TownName fun(data: AGFData, place: {map: integer, hub?: string}, mapName?: AGFMapName): string the hub's town, else the map's name

---@class AGFIntegrations
---@field Training fun(): AGFTraining?, boolean Tweaks Forever's affordable spells to train, counted; nil without a v1+ Tweaks Forever, its answer, or an affordable spell to train
---@field Trainers fun(): AGFClassTrainer[]? Tweaks Forever's class trainers with their places (API v2), for a class the bundled trainer data does not place (Forever's extra combos); nil without a v2

---@class AGFStrings
---@field TRAINER_IN string format: the trainer aside's lead with the nearest trainer's town
---@field TRAIN_IN string format: a trainer step's title, its town
--[[ The diversion slot and your calling ]]

---@class AGFPlace
---@field trainer? integer a class quest's start only: the class its giver trains (1 Warrior ... 11 Druid)

---@class AGFStrings
---@field JOURNEY_CALLING string the calling card's title
---@field CALLING_QUESTS string format: how many class quests the player can take now
---@field CALLING_QUESTS_ONE string the same for one
---@field CALLING_TRAINER string format: the lead class quest's title, when the data proves its giver trains the player's class
---@field CALLING_TASK string format: the lead class quest's title, from any other giver
-- "NPC tooltip line" (Tooltip.lua, docs/design.md §2.9).

---@class AGFPlace
---@field npc? integer the creature entry of an NPC giver, the ID in its UnitGUID; nil for an object
---@field object? integer the game object entry of an object giver

---@class AGFStrings
---@field NPC_JOURNEY string format: the chosen journey's title, on a unit tooltip of an NPC its steps visit
-- "Something new" (Moments.lua, docs/design.md §2.13).

---@class AGFMoments
---@field Observe fun() step 1's travel frame, out of combat: what is offered joins the seen set; a look armed by a level or a zone marks what the set lacks
---@field IsNew fun(key: string): boolean the journey's card carries the "new" mark
---@field Unseen fun(): boolean something new since the guide last opened: the tab's and the compartment's pips
---@field Line fun(): string? the tracker's line, while unseen and its journey is still offered
---@field Opened fun() the guide shows: the pips and the tracker's line go
---@field Closed fun() the guide hides: the cards' marks go
---@field OnChange fun(callback: fun())

---@class AGFAsides
---@field Answers fun(): AGFAside[] every provider's last answer, skipped or not, in registration order

---@class AGFNamespace
---@field Moments AGFMoments
---@field OnMoment? fun(journey: boolean, aside: boolean) something new: glow the moment's line and/or the aside's; set by Tracker.lua

---@class AGFPrefs
---@field seen? table<string, boolean> journey keys this character has been offered, and "aside:<key>" while a provider gives it

---@class AGFStrings
---@field MOMENT string format: the tracker's line for a new journey: its zone's or dungeon's name
---@field MOMENT_OPEN string format: the tracker's line for a new way into an instance: the card's title

-- QuestieDB as a quest source (QuestieSource.lua, docs/design.md §2.14).

---@class AGFQuestieStatus
---@field state "unavailable"|"building"|"questie" provider unavailable, building, or ready
---@field settled boolean whether the deferred provider startup has completed
---@field version? string QuestieDB's version, once its quests are in use
---@field reason? string why QuestieDB is not used (an ns.L line); nil while it is, or before login
---@field timing AGFLoginTiming the login's catalogue work, for /agf timing

-- When each step of a login's catalogue work happened (debugprofilestop milliseconds), QuestieSource.lua.
---@class AGFLoginTiming
---@field login? number PLAYER_LOGIN
---@field ready? number Questie's ready callback
---@field adopted? number milliseconds the saved catalogue took to adopt, when it was
---@field miss? string the key inputs the saved catalogue was built under that differ, when it was not adopted
---@field built? number the build's first slice
---@field landed? number the build's last slice
---@field work number milliseconds of build work
---@field frames integer frames the build ran in
---@field route? number the first route committed

---@class AGFNamespace
---@field QuestieStatus AGFQuestieStatus

---@class AGFStrings
---@field AUDIT_SOURCE_BUNDLED string
---@field AUDIT_SOURCE_QUESTIE string format: QuestieDB's version
---@field AUDIT_QUESTIE_BUILDING string
---@field AUDIT_QUESTIE_UNUSED string format: one of the QUESTIE_ reasons
---@field QUESTIE_ABSENT string
---@field QUESTIE_CONTRACT string
---@field QUESTIE_FLAVOUR string
---@field QUESTIE_FIELD string format: the entity or field it lacks
---@field QUESTIE_ZONES string
---@field QUESTIE_FAILED string format: the error

-- "PvP" (docs/design.md §2.15) and unspent talent points.

-- A battleground open to the player (State.Battlegrounds, from C_PvP.GetLevelUpBattlegrounds).
---@class AGFBattleground
---@field id integer its BattlemasterList ID, which AGFNpc.bg shares (2 Warsong Gulch, 3 Arathi Basin)
---@field name string the client's name for it
---@field level integer the level it opened at

---@class AGFPlayer
---@field battlegrounds? AGFBattleground[] open to the player, the newest first; the opt-in card's choices

---@class AGFPrefs
---@field battlegrounds? boolean the opt-in Battlegrounds card (the guide's cog), off by default
---@field battled? integer the highest level this character has stood in a battleground at: the aside's acted on

---@class AGFModel
---@field Battlemaster fun(data: AGFData, player: AGFPlayer, bg: integer): AGFNpc?, integer? the nearest battlemaster of the player's side for battleground `bg`, and its creature entry; nil when the data places none or the player has no place

---@class AGFState
---@field Battlegrounds fun(): AGFBattleground[] open to the player, the newest first; empty without C_PvP.GetLevelUpBattlegrounds

---@class AGFAside
---@field renew? integer how often its provider found it news again (a talent point gained): a Skip for now holds while it is unchanged
---@field texture? integer|string a client texture (a reward's icon) drawn in place of `icon`, which stays the fallback

---@class AGFAsides
---@field RefreshOn fun(event: string) ask the providers again on the event, when the client has it

---@class AGFStrings
---@field BATTLEGROUND_OPEN string format: a battleground's name; the aside, and the new card's tracker line
---@field BATTLEGROUND_SUBLINE string the Battlegrounds card's subline
---@field BATTLEMASTER_IN string format: the battlemaster's town; the step's title and the card's reason
---@field BATTLEMASTER_QUEUE string format: the battleground's name; the battlemaster step's reason
---@field MENU_BATTLEGROUNDS string the guide's cog: the opt-in Battlegrounds card
---@field PVP_RANK_REWARD string format: the next rank with a reward, and the reward's description
---@field TALENT_POINTS string format: how many talent points wait to be spent
---@field TALENT_POINT string the same for one

--[[ "Professions" (Hints/Profession.lua, docs/design.md §2.16) ]]

-- A rank a trainer teaches and what its rank spell asks (npc_trainer reqlevel, reqskillvalue; the most any asks).
---@class AGFProfessionRank
---@field rank integer 1 Apprentice to 4 Artisan
---@field level integer
---@field skill integer

---@class AGFProfession
---@field name string SkillLine.DisplayName_lang (English), for a line the character has not learned
---@field secondary? boolean a secondary skill (First Aid, Cooking, Fishing), which takes no profession slot
---@field ranks AGFProfessionRank[] ascending; a rank no trainer teaches (from a book or quest) is absent

---@class AGFData
---@field professions? table<integer, AGFProfession> SkillLine ID -> its trainers' ranks, for each line a trainer here teaches

-- One reason to visit a profession trainer, in Model.Profession's order: "cap" a learned line at its rank's cap whose
-- next rank the player can train now, "slot" a free profession slot, "learn" a secondary skill they lack.
---@alias AGFProfessionNudgeKind "cap"|"slot"|"learn"

---@class AGFProfessionNudge
---@field key string the aside's: "profession:<skill>:<rank>", or "profession:slot"
---@field kind AGFProfessionNudgeKind
---@field rank integer the rank to train: the next for a cap, 1 (Apprentice) otherwise
---@field skill? integer the line, for a cap or a secondary skill
---@field skills? integer[] a free slot: the professions the player lacks and can learn now
---@field npc? AGFNpc the nearest trainer of that rank the data places for the player; nil when none

---@class AGFPlayer
---@field caps? table<integer, integer> learned skill line -> its rank's cap (C_SkillInfo maxRank)
---@field primaries? integer how many professions (SkillLine category 11) the character has; nil when unknown

---@class AGFModel
---@field Profession fun(data: AGFData, player: AGFPlayer, wanted?: fun(key: string): boolean): AGFProfessionNudge? the first nudge `wanted` takes, with its nearest trainer

---@class AGFAsides
---@field NextRank fun(aside: AGFAside): boolean a profession aside for a learned line's next rank, where SkillUp Forever helps
---@field Wanted fun(key: string, renew?: integer): boolean neither skipped this session (at this `renew`) nor turned down: a provider offers the first it still wants

---@class AGFStrings
---@field PROFESSION_CAP string format: a line's name, its rank and its cap
---@field PROFESSION_RANK_IN string format: the next rank's name and the nearest trainer's town
---@field PROFESSION_RANK string format: the next rank's name, without a trainer the data places
---@field PROFESSION_SLOT string a free profession slot
---@field PROFESSION_SLOT_IN string format: the nearest profession trainer's town
---@field PROFESSION_LEARN_IN string format: a secondary skill's name and the nearest trainer's town
---@field PROFESSION_LEARN string format: a secondary skill's name, without a trainer the data places
---@field PROFESSION_LINE string format: the lead, then where to train
---@field PROFESSION_RANK_1 string
---@field PROFESSION_RANK_2 string
---@field PROFESSION_RANK_3 string
---@field PROFESSION_RANK_4 string

-- "Exploration and new lands" (Hints/Explore.lua, docs/design.md §2.11).

-- A zone map's explorable area (tools/gen_quests.py `overlays`): a WorldMapOverlay the client draws once explored.
---@class AGFOverlay
---@field area integer its AreaTable ID, for C_Map.GetAreaInfo
---@field name string its English name, the fallback when the client has none
---@field level integer its ExplorationLevel, never 0
---@field ox integer its offset, as GetExploredMapTextures returns it for an explored one
---@field oy integer
---@field x number its hit rectangle's centre on the map, for which is nearer only: never a place
---@field y number

-- A zone map Forever added (tools/diff_forever.py `lands`): its range and its flight masters.
---@class AGFLand
---@field name string its English name, the fallback when the client has none
---@field min integer the least non-zero ExplorationLevel of its areas
---@field max integer the greatest
---@field taxi AGFLandTaxi[] its Forever flight masters that serve a side, by node ID

---@class AGFLandTaxi : AGFPlace
---@field side integer 1 Alliance, 2 Horde

---@class AGFForever
---@field lands table<integer, AGFLand> uiMapID -> the land; only lands with a level range

---@class AGFData
---@field overlays? table<integer, AGFOverlay[]> zone uiMapID -> its explorable areas

---@class AGFExplore
---@field Explored fun(map: integer): table<string, true>? the map's explored overlays by "ox:oy"; nil without C_MapExplorationInfo
---@field NewLand fun(data: AGFData, player: AGFPlayer, explored: fun(map: integer): table<string, true>?): integer?, AGFLand?, AGFLandTaxi? the land to suggest, and where Go takes the player

---@class AGFNamespace
---@field Explore AGFExplore

---@class AGFStrings
---@field NEW_LAND string format: the land's name, its least and greatest level

-- "Rest and pacing" (docs/design.md §2.17).

---@class AGFPlayer
---@field rested? integer rested XP (GetXPExhaustion, 0 with none); nil where the player's rest is unknown
---@field xpMax? integer the XP the level needs (UnitXPMax), when the client gives it
---@field resting? boolean in an inn or a city (IsResting): the last stop's rest line is ticked off

-- What Model.RestLow reads of the player: an AGFPlayer, or State's own read of the rest.
---@class AGFRest
---@field level integer
---@field maxLevel integer
---@field rested? integer
---@field xpMax? integer

---@class AGFModel
---@field RestLow fun(player: AGFRest): boolean rested XP under one bubble (a twentieth of the level), below the cap; false when unknown

---@class AGFStrings
---@field REST_HERE string the route's last stop, when rest is low and an innkeeper of the player's side stands there
---@field SETTING_WANDERER string hint strength: Wanderer names places and sets no waypoint, route or map mark
---@field SETTING_WANDERER_TOOLTIP string
---@field SETTING_FOLLOW_QUEST string the current step's quest is selected for its area (Focus.lua)
---@field SETTING_FOLLOW_QUEST_TOOLTIP string
---@field SETTING_PARTY_QUESTS string in a party, steps for the party's quests count as nearer (Party.lua)
---@field SETTING_PARTY_QUESTS_TOOLTIP string
---@field SETTING_ROUTE_ORDER string beta: the planned route order (chapter lead, town look-ahead, committed order)
---@field SETTING_ROUTE_ORDER_TOOLTIP string
---@field SETTING_OUTGROWN string
---@field SETTING_OUTGROWN_TOOLTIP string
---@field CONTINUES_AT_LEVEL string
---@field THEN string

---@class AGFStepStyle
---@field Color fun(role?: string, id?: integer): ColorMixin?
---@field Wrap fun(color?: ColorMixin, text?: string): string
---@field Quest fun(text?: string): string
---@field StepParts fun(step?: AGFStep|AGFGiver, extra?: {text: string, kind: string, id?: integer, lower?: string}[]): {text: string, kind: string, id?: integer, lower?: string}[]
---@field Step fun(step?: AGFStep|AGFGiver, text?: string, extra?: {text: string, kind: string, id?: integer, lower?: string}[]): string
---@field StepTitle fun(step?: AGFStep|AGFGiver, text?: string): string
---@field Checklist fun(step?: AGFStep, row?: AGFTownGiver): string

---@class AGFNamespace
---@field Art AGFArt
---@field Overview AGFOverview
---@field StepStyle AGFStepStyle one renderer for every step line
---@field Widgets AGFWidgets shared guide row and popup widgets

---@class AGFStrings
---@field TAB_JOURNEYS string
---@field TAB_ACTIVITIES string
---@field TAB_PROGRESS string
---@field NEXT_REASON_JOURNEY string
---@field NEXT_REASON_ASIDE string
---@field NEXT_REASON_TRAINING string
---@field NEXT_REASON_TALENTS string
---@field NEXT_REASON_PROFESSIONS string
---@field TAB_PROFESSIONS string
---@field SHOW_ON_MAP string
---@field NEXT_STEPS string
---@field OPEN_RECIPES string
---@field NEXT_RECIPES string
---@field REAGENTS string
---@field FROM_SKILLUP string the profession card's source tag
---@field PROFESSION_RANGE string format: from rank, to rank
---@field PROFESSION_RANGE_TITLE string format: rank, cap, the rank's title
---@field PROFESSION_BAR string format: rank, cap
---@field SEPARATOR string between the parts of a detail line
---@field RECIPE_COUNT string format: the recipe, how many crafts
---@field RECIPE_TRAIN_AT string format: the skill a recipe is trained at
---@field RECIPE_LEARNED string
---@field REAGENT_NEED string format: how many, the reagent
---@field REAGENT_HAVE string format: how many the bags and bank hold
---@field REAGENT_VENDOR string
---@field REAGENT_CRAFT string
---@field REAGENT_GATHER string
---@field REAGENT_AUCTION string
---@field CLICK_WAYPOINT_STEP string a profession step's tooltip, when SkillUp can route to it
---@field SKILLUP_OUTDATED string the Professions view with a SkillUp Forever too old for its API
---@field SKILLUP_NONE string the Professions view with no crafting profession to level

---@class AGFTownGiver
---@field key string
---@field name string
---@field text string
---@field rxpTag? string a RestedXP line's kind (AGFRXPElement.tag)
---@field rxpQuest? integer the quest a RestedXP line works on
---@field hint? boolean a RestedXP tip: drawn grey, never the line the step waits on (AGFRXPInstruction.hint)
---@field pickups integer[]
---@field handins integer[]
---@field done boolean
---@field skipped boolean
---@field place AGFPlace

---@class AGFStep
---@field verb? "pickup"|"turnin"|"objective"|"town"|"trainer"|"battlemaster"|"book"
---@field orderKey? string stable identity of this visit, distinguishing repeat visits at a town
---@field questTitle? string undecorated objective quest title
---@field checklist? AGFTownGiver[]
---@field complete? boolean

---@class AGFAreaObjective
---@field type? string

---@class AGFPrefs
---@field customOrders? table<string, string[]>

---@class AGFOrderModule
---@field CanMove fun(data: AGFData, from: integer, to: integer): boolean
---@field Move fun(from: integer, to: integer): boolean
---@field Reset fun()
---@field IsCustom fun(): boolean
---@field SkipGiver fun(stepKey: string, giverKey: string): boolean
---@field SkippedQuests fun(): table<string, integer[]>
---@field Dependencies fun(data: AGFData, steps: AGFStep[]): table<integer, table<integer, boolean>>
---@field Valid fun(data: AGFData, steps: AGFStep[], cap?: integer, log?: table<integer, AGFLogQuest>): boolean
---@field Merge fun(data: AGFData, steps: AGFStep[], keys?: string[], cap?: integer, log?: table<integer, AGFLogQuest>): AGFStep[]

-- One rebuild's read of the client (Core.lua's BuildRoute): the route is planned from it, and it is kept beside the
-- cached route for the views that draw that route (ns.Snapshot). Read-only.
---@class AGFSnapshot
---@field shape? string the log's Model.LogShape, to tell a counts-only change
---@field books? string the carried library books' Model.OwnedShape, which a full plan follows
---@field player AGFPlayer
---@field completed table<integer, boolean>
---@field log table<integer, AGFLogQuest>

-- One build's snapshot of the player (Shown.Build): Core.lua reads the client once and every stage shares it.
---@class AGFShownInput
---@field repaint? boolean only counts moved: Model.Repaint the last route instead of planning
---@field dungeonEntrances? table<integer, AGFPoint> known instance entrance points
---@field data AGFData
---@field player AGFPlayer
---@field completed table<integer, boolean>
---@field log table<integer, AGFLogQuest>
---@field prefs AGFPrefs
---@field held? AGFHeld the step the tracker holds, which the route keeps at its head
---@field mapName? AGFMapName
---@field instanceName? fun(id: integer): string?
---@field last? AGFRoute the full route of the build before
---@field combat? boolean the cheap in-combat build (Model.Refresh), which needs `last`
---@field observe? fun(full: AGFRoute) called with the ordered route

---@class AGFShown
---@field Build fun(input: AGFShownInput): AGFRoute, AGFRoute
---@field Forget fun(journey: string, release?: boolean)
---@field QuestChoice fun()
---@field QuestRevision fun(): integer

---@class AGFSound
---@field ClientEvent fun()
---@field Complete fun(key: string, story?: boolean)
---@field Observe fun(previous: AGFRoute, current: AGFRoute, world: AGFSnapshot, trained?: boolean) the build's own snapshot, never a fresh read
---@class AGFHearth
---@field Advice fun(data: AGFData, player: AGFPlayer, steps: AGFStep[], bind?: string, locale?: string): AGFAside?

---@class AGFModel
---@field Handins fun(step: AGFStep): integer[] a town's hand-ins, or a lone turn-in step's quests
---@field Pickups fun(step: AGFStep): integer[] a town's pickups, or a lone pickup step's quests
---@field Objectives fun(step: AGFStep): integer[] an area step's distinct objective quests, or an objective step's quests
---@field Hold fun(step: AGFStep, card?: string): AGFHeld captures the step's key, work by role and card for holding across rebuilds
---@field ReadHeld fun(value: any): AGFHeld? normalizes a saved hold (a plain string becomes key-only; malformed values drop)
---@field MatchHeld fun(held: AGFHeld, steps: AGFStep[], unnumbered?: boolean): AGFStep?, integer? matches a held stop by shared work in the same role, falling back to the key, and for unnumbered visits its numbered prefix
---@field Spots fun(step: AGFStep): AGFCamp[] an area step's distinct objective spots, in the data's order: each node, then its alternates
---@field SpotKey fun(spot: {map: integer, x: number, y: number}): string a spot's identity for "Next spot"
---@field PlaceCamp fun(data: AGFData, player: AGFPlayer, step: AGFStep, passed?: table<string, true>) where an area step points among its spots once its here is settled
---@field CampAt fun(data: AGFData, player?: AGFPlayer|{map?: integer, x?: number, y?: number}, step: AGFStep): AGFCamp|AGFStep the spot "Next spot" passes over: the arrow's, or the one the player is at while standing in the area
---@field AtPassedSpot fun(data: AGFData, where: {map: integer, x: number, y: number}, step: AGFStep, passed?: table<string, true>, held: boolean): boolean whether the player stands at a spot "Next spot" passed over, which is not standing in the area
---@field Camp fun(data: AGFData, player: AGFPlayer, step: AGFStep, passed: table<string, true>) move an area step off a spot passed over, to the nearest one not passed over
---@field TownArrow fun(data: AGFData, player: AGFPlayer|AGFPosition|{map: integer, x: number, y: number}, rows: AGFTownGiver[], current?: {map: integer, x: number, y: number}): AGFPlace? the giver a town visit's arrow points at, with the switch margin
---@field SWITCH_YARDS number how much nearer another town giver must be before the arrow leaves the one it points at
---@field TownChecklist fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, step: AGFStep, previous?: AGFStep, skipped?: table<string, boolean>)
---@field Visit fun(step: AGFStep): string the visit's identity: `orderKey`, else `key`
---@field GiverSkip fun(step: AGFStep, giverKey: string): string the skipped key of one giver on a town visit
---@field StepTitle fun(data: AGFData, log: table<integer, AGFLogQuest>, step: AGFStep)
---@field ObjectiveText fun(objective: AGFAreaObjective): string?
---@class AGFNamespace
---@field Providers AGFProviders
---@field PvP AGFPvP
---@field Order AGFOrderModule
---@field Shown AGFShown
---@field Sound AGFSound
---@field Hearth AGFHearth

---@class AGFStrings
---@field TAB_PVP string
---@field GO_TO_ENTRANCE string
---@field TWEAKS_OUTDATED string
---@field ENTRANCE_UNKNOWN string
---@field PVP_RANK string
---@field PVP_RANK_POINTS string
---@field PVP_UNRANKED string
---@field PVP_CAPPED string
---@field PVP_UNAVAILABLE string
---@field PVP_NO_BATTLEGROUNDS string
---@field PVP_NO_BATTLEMASTER string
---@field PVP_BATTLEGROUND_LEVEL string
---@field PVP_GO_BATTLEMASTER string
---@field PVP_NEXT_REWARD string
---@field GUIDE_OPEN string
---@field GUIDE_BACK string
---@field MENU_BACK string
---@field MENU_CHECKED string
---@field MENU_UNCHECKED string
---@field MENU_SUBMENU string
---@field GUIDE_OUTLINE string
---@field GUIDE_OUTLINE_INSIDE string
---@field GUIDE_OUTLINE_TOOLTIP string
---@field GUIDE_PAGE string
---@field ORDER_DRAG string
---@field ORDER_SOONER string
---@field ORDER_LATER string
---@field ORDER_NEXT string
---@field ORDER_MOVE string
---@field ORDER_PLACE string
---@field ORDER_RESET string
---@field ORDER_CUSTOM string
---@field TOWN_SKIP_GIVER string
---@field TOWN_GIVER string
---@field TOWN_PICKUPS string
---@field TOWN_HANDINS string
---@field TOWN_COUNTS string
---@field TODAY_MORE string
---@field STOP_VISIT string
---@field SET_HEARTH string
---@field SETTING_STEP_SOUND string
---@field SETTING_STEP_SOUND_TOOLTIP string
---@field STEP_PICKUP string
---@field STEP_OBJECTIVE string
---@field STEP_SHARED_OBJECTIVES string
---@field STEP_COLLECT string
---@field STEP_DEFEAT string
---@field STEP_WORK string
---@field STEP_TOWN string
---@field STEP_BATTLEMASTER string
---@field UPDATED_TO string format: the version, then WHATS_NEW
---@field WHATS_NEW string the newest release's headline, printed once after an update
---@field SETTING_WHATS_NEW string
---@field SETTING_WHATS_NEW_TOOLTIP string

---@class AGFNamespace
---@field WhatsNew fun() on login: print WHATS_NEW once if the version changed since the last one seen
---@field AddOnState fun(folder: string): "on"|"off"|"missing" whether an addon runs, is installed but off, or is not installed

---@class AGFModel
---@field ObjectiveDone fun(data: AGFData, entry?: AGFLogQuest, slot: integer): boolean

---@class AGFEntranceGate
---@field trigger integer
---@field level integer
---@field items? integer[] alternatives; possession of either satisfies the item gate
---@field quest? integer
---@field conditional? boolean server condition the addon cannot establish

---@class AGFInstance
---@field lfg? integer LFGDungeons.ID for client recommended levels
---@field name string
---@field raid? boolean
---@field entrances? AGFEntranceGate[]
---@field low? integer the client's lowest level for the dungeon
---@field high? integer the client's suggested highest level for the dungeon

---@class AGFModel
---@field QuestXP fun(quest: AGFQuest, level: integer): number?

---@class AGFNamespace
---@field Dungeons AGFDungeons
---@field DungeonEntrance fun(instance: integer): AGFPoint?

---@class AGFStrings
---@field DUNGEON_PICKUP string

---@alias AGFMapLookup fun(area: integer): integer?
---@alias AGFYield fun()
---@alias AGFQuestieReads {Npc: table<integer, table|false>, Object: table<integer, table|false>, Item: table<integer, table|false>, camps: table<string, table[]>, levels?: table<integer, integer|false>, elite?: table<integer, boolean>, names: {Npc: table<integer, string|false>, Object: table<integer, string|false>, Item: table<integer, string|false>}}

---@class AGFQuestieNpcRow one Npc's place and service fields for a catalogue build
---@field name string
---@field spots AGFPoint[]
---@field home integer? the uiMapID the NPC is most common on
---@field inn boolean QuestieDB's innkeeper flag
---@field trains boolean QuestieDB's trainer flag
---@field side integer? 1 Alliance, 2 Horde, 3 both, nil neither

---@class AGFNamespace
---@field QuestieTowns AGFQuestieTowns
---@field QuestieLevel fun(value: any): integer|false an NPC's QuestieDB minLevel as a level, false when it has none
---@field QuestieElite fun(value: any): boolean whether an NPC's QuestieDB rank is an elite's (1 to 3)
---@field QuestieObjectives fun(lib: AGFQuestieDB, objectives: table?, trigger: table?, zone: integer?, data: AGFData, mapOf: AGFMapLookup, yield: AGFYield, questID: integer, reads: AGFQuestieReads, required?: table): table?, AGFObjectiveArea[]?, table?, boolean?, table<integer, string>?, table<integer, integer>?, AGFQuestSourceItem?

---@class AGFStrings
---@field WHY_PROVIDER string
---@field WHY_NOT_OFFERED string Why line: the giver's window left the quest out
---@field NOT_OFFERED string format: the chat line when a route quest's giver doesn't offer it

---@class AGFNamespace
---@field SourceHint fun(): string?
---@field LoginTiming fun(): string the login's catalogue timings as one line (/agf timing)
---@class AGFQuestieStatus
---@field catalogueCount? integer
---@field questCount? integer
---@class AGFStrings
---@field QUESTIE_INSTALL string
---@field QUESTIE_ENABLE string
---@field QUESTIE_POLICY string

---@class AGFWidgets
---@field GuideOutline fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, journey: AGFJourney, steps: AGFStep[], log: table<integer, AGFLogQuest>): integer[]
---@field OutlineDetail fun(data: AGFData, journey: AGFJourney, id: integer): string how a future row is labelled, including a dungeon quest picked up inside

---@class AGFStrings
---@field DUNGEON_BOSSES_LOOT string

---@class AGFIndex
---@field ids integer[]
---@field dungeons integer[] dungeon quest IDs in the same stable order as ids
---@field dungeonsByLevel table<integer, integer[]> dungeon IDs that are open by level
---@field choicesByLevel table<integer, table<string, integer[]>> non-grey quest IDs by side, level, race and class
---@field starts table<integer, integer[]> quest IDs by pickup map
---@field folded table<integer, string> each quest title folded for search (Text.Fold), filled lazily by Model.Search
---@field hubs table<string, integer[]> quest IDs by pickup town ("map:area")
---@field groups table<integer, integer[]>
---@field sides table<integer, integer[]> by side, the IDs a player of it could ever take: its own side's or both
---sides', with a start the data places, not repeatable (Check's first lines)

---@class AGFChains
---@field prev table<integer, integer|false>
---@field stories table<integer, AGFStory|false>

-- `continent` is the world map (instance) ID. A continent the world map does not place (Zephras Isle) is framed in its
-- own world coordinates, where its zone maps and its taxi docks agree: steps there are measured in yards and only a
-- crossing measures them against another continent, never a line between two origins.
-- `docks` are the crossings the player's side can take, shared by every position of one plan.

---@class AGFPosition
---@field x number
---@field y number
---@field continent integer|string
---@field known boolean
---@field island? boolean the frame is the continent's own, not the Azeroth map's
---@field docks? AGFFrameCrossing[]

-- One direction of an AGFCrossing, its docks in the shared frame.

---@class AGFFrameCrossing
---@field from integer
---@field to integer
---@field leave {x: number, y: number}
---@field land {x: number, y: number}

-- The areas a card's quests are done in and the first node of each, which a lap's pickups join.
---@class AGFPlanAreas
---@field areas AGFStep[]
---@field anchors table<AGFStep, AGFNode>

---@class AGFAnchor
---@field key string the town's key ("town:<hub>"), or "" for the stops no town reaches, swept around the player
---@field place {map: integer, x: number, y: number} the town's point
---@field pos? AGFPosition
---@field open? AGFStep the town's visit that hands out its quests and takes its finished ones
---@field stops AGFStep[] the areas and stops its laps go out to
---@field hands integer[] the quests a lap hands in back there, once all their objectives are done

---@class AGFLapState
---@field data AGFData
---@field player AGFPlayer
---@field completed table<integer, boolean>
---@field log table<integer, AGFLogQuest>
---@field plan AGFPlanAreas
---@field mapName? AGFMapName
---@field leadID? integer
---@field join? fun(selected: AGFStep[])
---@field card string
---@field held? AGFHeld the step the tracker holds, while this build still has it
---@field docks AGFFrameCrossing[]
---@field hub string? the town the player stands in, its areas' own
---@field origin AGFPosition
---@field planned boolean
---@field showOutgrown? boolean the player's setting that keeps outgrown quests in the guide
---@field rank table<string, integer>
---@field ranked table<integer, integer> each quest's first place in the committed order among its work's areas
---@field skipped table<string, boolean>
---@field pinned table<integer, boolean>
---@field chosen? table<integer, boolean> the card's explicit log quest selections
---@field where table<table, AGFPosition|false>
---@field at fun(place: table): AGFPosition?
---@field towns AGFStep[]
---@field others AGFStep[]
---@field groups AGFStep[]
---@field areas AGFStep[]
---@field picks table<integer, AGFStep>
---@field ids integer[]
---@field nodes table<integer, AGFNode[]> the work each new pickup schedules (none for an outdoor elite, whose work waits for a group)
---@field offered table<string, integer[]>
---@field ratio table<integer, number>
---@field anchors table<string, AGFAnchor>
---@field list AGFAnchor[]
---@field pending table<integer, integer>
---@field cap number
---@field count integer
---@field picked table<integer, true>
---@field onOffer table<integer, true>
---@field pooled? table<integer, true>
---@field taken table<integer, true>
---@field route AGFStep[]
---@field order? AGFOrder
---@field ordered {step: AGFStep, pickups?: integer[], handins?: integer[]}[] each step of `order` as it was committed

---@class AGFLapWalk
---@field done table<integer, integer>
---@field handed table<integer, boolean>
---@field reached table<AGFAnchor, boolean>
---@field lastAnchor? AGFAnchor

---@class AGFLapChoice
---@field step? AGFStep|AGFAnchor
---@field anchor? AGFAnchor
---@field kind? "open"|"stop"|"close"
---@field map? integer the stop's map, so the tier decides only between stops on one map
---@field rank? number
---@field tier? integer 1 for a stop above the player's level, 0 for work now
---@field value? number
---@field key? string

---@class AGFNamespace
---@field Planner AGFPlanner

-- Internal planner seams. Public callers use Model; these functions are cached by each planner file at load time.
---@class AGFPlanner
---@field State AGFPlannerState
---@field Eligibility AGFPlannerEligibility
---@field Travel AGFPlannerTravel
---@field Zones AGFPlannerZones
---@field Steps AGFPlannerSteps
---@field Services AGFPlannerServices
---@field Routing AGFPlannerRouting
---@field Laps AGFPlannerLaps
---@field Journeys AGFPlannerJourneys
---@field Books AGFBooksModule
---@field Decoration AGFPlannerDecoration
---@field Plan AGFPlannerPlan

-- Caches for the full build under way, shared by its cards across coroutine yields; absent outside Plan.
---@class AGFPlannerState
---@field skippedSeen? table<string, boolean>
---@field committedOrders? table<string, AGFOrder>
---@field planDocks? {data: AGFData, [integer]: AGFFrameCrossing[]}
---@field heldHere? string
---@field onOffer? table<integer, true> the pickups any card had on offer in the last build
---@field held? AGFHeld the tracker's current step, which this build keeps at the head
---@field camps? table<string, table<string, true>> one plan's spots "Next spot" passed over, by area step key

---@alias AGFLocation {map?: integer, x?: number, y?: number}
---@alias AGFMapName fun(map: integer): string?

---@class AGFPlannerEligibility
---@field Dropped fun(id: integer): boolean
---@field Eligible fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, id: integer, groups: table<integer, integer[]>): boolean
---@field Index fun(data: AGFData): AGFIndex
---@field ORANGE integer
---@field ReadDropped fun(prefs: AGFPrefs, skippedQuests?: table<string, integer[]>)
---@field SimpleOpen fun(quest: AGFQuest, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, id: integer): boolean

---@class AGFPlannerTravel
---@field CLOSE number
---@field CROSSING number
---@field UNKNOWN number
---@field Continent fun(data: AGFData, place: AGFLocation|AGFPlayer): integer|string|nil
---@field Cost fun(a?: AGFPosition, b?: AGFPosition): number
---@field CostTo fun(a: AGFPosition?, bx: number?, by: number, bContinent: integer|string, bKnown: boolean, bIsland: boolean): number
---@field Distance fun(a: AGFLocation?, b: AGFLocation): number
---@field Docks fun(data: AGFData, side: integer): AGFFrameCrossing[]
---@field Gap fun(a: AGFPosition?, ra: number, b: AGFPosition?, rb: number): number
---@field Oversea fun(data: AGFData, a: AGFLocation, b: AGFLocation): boolean
---@field Point fun(data: AGFData, place: AGFLocation?): number?, number, integer|string, boolean, boolean
---@field Position fun(data: AGFData, place: AGFLocation?, docks?: AGFFrameCrossing[]): AGFPosition?
---@field Yards fun(a: {x: number, y: number}, b: {x: number, y: number}): number

---@class AGFPlannerZones
---@field Choices fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, index: AGFIndex, prefs: AGFPrefs, far: (fun(map: integer): number)): integer[], integer[]
---@field Far fun(data: AGFData, player: AGFPlayer): fun(map: integer): number
---@field InZone fun(zone?: integer): fun(quest: AGFQuest): boolean
---@field OutdoorElite fun(quest: AGFQuest): boolean?

---@class AGFPlannerSteps
---@field Count fun(one: string, many: string, count: integer): string
---@field Describe fun(data: AGFData, log: table<integer, AGFLogQuest>, player: AGFPlayer, step: AGFStep)
---@field Enter fun(data: AGFData, step: AGFStep, from?: AGFPosition)
---@field Gather fun(data: AGFData, areas: AGFStep[], anchors: table<AGFStep, AGFNode>, steps: AGFStep[], node: AGFNode, id: integer, title: string, kind: AGFStepKind, optional: boolean?, near: (fun(a: AGFNode, b: AGFNode): boolean), planned?: boolean): AGFStep
---@field GreyRisk fun(level: integer, player: AGFPlayer): boolean
---@field Hub fun(place: AGFPlace): string
---@field Inside fun(yards: number, a: AGFNode, b: AGFNode): boolean
---@field Locate fun(data: AGFData, step: AGFStep, mapName?: AGFMapName)
---@field LogSteps fun(data: AGFData, player: AGFPlayer, log: table<integer, AGFLogQuest>, ready: table<integer, AGFPlace>, belongs: (fun(id: integer, place?: AGFLocation): boolean), stops: table<string, AGFStep>, steps: AGFStep[], plan: AGFPlanAreas, admit?: (fun(id: integer): boolean)): table<integer, AGFStep|false>
---@field Nodes fun(data: AGFData, entry: AGFLogQuest, level?: integer): AGFNode[]
---@field LiveObjectives fun(data: AGFData, log: table<integer, AGFLogQuest>, objectives: AGFAreaObjective[]): AGFAreaObjective[]
---@field MissingSourceItem fun(quest: AGFQuest?, player: AGFPlayer): AGFQuestSourceItem?
---@field Opens fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, step: AGFStep)
---@field Optional fun(quest: AGFQuest?, level: integer, player: AGFPlayer): boolean?
---@field PickupSteps fun(data: AGFData, eligible: integer[], wanted: (fun(quest: AGFQuest, id: integer): boolean), steps: AGFStep[], stops?: table<string, AGFStep>)
---@field Planned fun(quest: AGFQuest, id: integer, player: AGFPlayer, mode?: "detour"|"value"): AGFNode[]
---@field QuestLevel fun(data: AGFData, log: table<integer, AGFLogQuest>, player: AGFPlayer, id: integer): integer
---@field Ready fun(data: AGFData, log: table<integer, AGFLogQuest>): table<integer, AGFPlace>
---@field Tell fun(area: AGFStep)
---@field TownPoint fun(data: AGFData, step: AGFStep, from?: AGFPosition)
---@field Trim fun(town: AGFStep, handins: integer[], pickups: integer[])
---@field Visit fun(stops: table<string, AGFStep>, steps: AGFStep[], place: AGFPlace, list: "handins"|"pickups", id: integer): AGFStep

---@class AGFPlannerServices
---@field Rest fun(data: AGFData, player: AGFPlayer, steps: AGFStep[])
---@field Choices fun(data: AGFData, player: AGFPlayer): integer[]
---@field ChosenTrainers fun(data: AGFData, player: AGFPlayer, prefs: AGFPrefs): AGFStep[]
---@field TrainerSteps fun(data: AGFData, player: AGFPlayer, prefs: AGFPrefs, key: string): AGFStep[]

---@class AGFPlannerRouting
---@field MarkHead fun(data: AGFData, player: AGFPlayer, head: AGFStep?, held: string?, camps: table<string, table<string, true>>?)
---@field HandInOnly fun(step: AGFStep): boolean
---@field Build fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, candidates: AGFStep[], prefs: AGFPrefs, mapName?: AGFMapName, lead?: AGFStep, join?: (fun(selected: AGFStep[]))): AGFStep[]
---@field Ident fun(step: AGFStep|AGFAnchor): string
---@field Idents fun(route: AGFStep[]): string[]
---@field NearAction fun(from?: AGFPosition, log: table<integer, AGFLogQuest>, steps: AGFStep[], at: (fun(step: AGFStep): AGFPosition?)): AGFStep? the ready hand-in or pickup beside the player that goes before the head, or nil
---@field Stabilise fun(data: AGFData, route: AGFStep[], rank: table<string, integer>, holds: (fun(steps: AGFStep[], original: AGFStep[]): boolean), keeps: (fun(steps: AGFStep[], original: AGFStep[]): boolean), at: (fun(step: AGFStep): AGFPosition?), origin: AGFPosition): AGFStep[]

---@class AGFPlannerLaps
---@field Empty fun(data: AGFData, player: AGFPlayer, prefs: AGFPrefs, card: string): AGFStep[]?
---@field Laps fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, candidates: AGFStep[], plan: AGFPlanAreas, prefs: AGFPrefs, mapName: AGFMapName?, leadID: integer?, join: (fun(selected: AGFStep[]))?, card: string): AGFStep[]?
---@field Pickable fun(quest: AGFQuest): boolean
---@field Urgent fun(log: table<integer, AGFLogQuest>, step: AGFStep): AGFLogQuest?
---@field LeadUrgent fun(steps: AGFStep[], log: table<integer, AGFLogQuest>, valid: fun(steps: AGFStep[], original: AGFStep[]): boolean): AGFStep[]

---@class AGFPlannerJourneys
---@field Added fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, prefs: AGFPrefs, elsewhere: (fun(quest: AGFQuest): boolean)): integer[]
---@field Carry fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, ready: table<integer, AGFPlace>, prefs: AGFPrefs, mapName: AGFMapName?, added: integer[], eligible?: integer[]): AGFJourney?
---@field Turnins fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, ready: table<integer, AGFPlace>, prefs: AGFPrefs, mapName: AGFMapName?): AGFJourney?
---@field Summarise fun(journey: AGFJourney)

---@class AGFBooksModule
---@field Card fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, prefs: AGFPrefs, mapName?: AGFMapName): AGFJourney?

---@class AGFPlannerDecoration
---@field FinishRoute fun(data: AGFData, player: AGFPlayer, completed: table<integer, boolean>, log: table<integer, AGFLogQuest>, route: AGFRoute, last: AGFRoute?, prefs: AGFPrefs, retained?: boolean)

---@class AGFPlannerPlan
---@field Route fun(journeys: AGFJourney[], prefs: AGFPrefs): AGFRoute

---@class AGFModel
---@field Nearest fun(from: AGFPosition?, stops: AGFStep[], at: (fun(step: AGFStep): AGFPosition?), group?: (fun(step: AGFStep): unknown), party?: table<integer, integer>, rank?: (fun(step: AGFStep): integer)): AGFStep[]
---@field PartyCost fun(party: table<integer, integer>?, quests: integer[]?, cost: number): number `cost` less half, at most 300 yards, when the party shares one of `quests` (docs/design.md §4.5)
---@field StopTier fun(data: AGFData, log: table<integer, AGFLogQuest>, player: AGFPlayer, step: AGFStep): integer 1 when a stop holds at least one quest, every one past the player's level ceiling (AboveCeiling) by its quest level or, on an area step, by the highest mob level at the spots it sends the player to, and no ready hand-in; 0 otherwise (docs/design.md §4.1)

---@class AGFDungeonRow : Button
---@field Title FontString
---@field Info FontString
---@field Giver FontString
---@field Selected Texture
---@field Map Button
---@field Expand AGFCollapseButton
---@field value? table

---@class AGFDataProvider
---@field GetSize fun(self: AGFDataProvider): integer
---@field Find fun(self: AGFDataProvider, index: integer): table?

---@class AGFScrollBoxListMixin
---@field GetDerivedScrollOffset fun(self: AGFScrollBoxListMixin): number
---@field ScrollToOffset fun(self: AGFScrollBoxListMixin, offset: number)
---@field SetDataProvider fun(self: AGFScrollBoxListMixin, provider: AGFDataProvider, retainScrollPosition?: boolean)
---@field GetVerticalScroll fun(self: AGFScrollBoxListMixin): number the ScrollFrameTemplate accessor the list keeps for its callers
---@field SetVerticalScroll fun(self: AGFScrollBoxListMixin, value: number)

---@class AGFScrollBox : Frame, AGFScrollBoxListMixin

---@class AGFDungeonListWidget
---@field frame AGFScrollBox
---@field scrollBox AGFScrollBox
---@field scrollBar Frame
---@field rows AGFDungeonRow[]
---@field values table[]
---@field tops number[]
---@field heights number[]
---@field height number
---@field rowHeight number
---@field headingHeight number
---@field paint fun(row: AGFDungeonRow, value: table)

-- What the stop is, in the API's words: a town or a lone pickup or turn-in visit, an objective area, a trainer,
-- a battlemaster or a companion guide's step.
---@alias AGFAPIStopKind "town"|"pickup"|"turnin"|"objective"|"trainer"|"battlemaster"|"guide"

-- The public surface (Core/API.lua, docs/api.md).
---@class AGFAPIStop
---@field map integer uiMapID
---@field x number normalized 0-1
---@field y number normalized 0-1
---@field name string the town, else the step's busiest giver, zone or title
---@field isTown boolean
---@field kind AGFAPIStopKind
---@field handins integer quests the route hands in there; agrees with #turninQuests
---@field pickups integer quests the route picks up there; agrees with #pickupQuests
---@field pickupQuests integer[] fresh ascending quest IDs the route picks up there, empty when none
---@field turninQuests integer[] fresh ascending quest IDs the route hands in there, empty when none
---@field objectiveQuests integer[] fresh ascending quest IDs whose objectives are done there, empty when none

-- One of the guide's cards, as API.Suggestions answers.
---@class AGFAPISuggestion
---@field id string the card's key, for StartSuggestion
---@field title string e.g. "Westfall story"
---@field level? integer the lowest level the card shows
---@field kind AGFJourneyKind
---@field map integer uiMapID of its first stop (where `x`, `y` are), else of the card
---@field x? number normalized 0-1; nil when the first stop has no known place
---@field y? number normalized 0-1; nil when the first stop has no known place

-- Where the chosen journey's guidance stands (Core/API.lua's Status).
---@alias AGFAPIStatus "running"|"queued"|"paused"|"arrived"

-- A read's reason: the kit's not-ready reasons, and "invalid" for an argument that is wrong rather than data unready,
-- so asking again cannot help (Core/API.lua's NextStops and Suggestions limits).
---@alias AGFAPIReadError "loading"|"disabled"|"none"|"invalid"

---@class AGFAPI
---@field RestedXPIntegrated fun(): boolean
---@field RestedXPNativeUI fun(): boolean
---@field version integer
---@field minor integer 1 from Subscribe, 2 from Suggestions and StartSuggestion, 3 from Stats, 4 from Status, Pause, Resume and each stop's quest IDs, 5 from each read's not-ready reason and the shared subscription hub, 6 from the suggestions change and nil and "invalid" for a bad limit, 8 from SuspendMapPins and ResumeMapPins
---@field Stats fun(): AGFActivityRecord[] read-only per-character rows (minor 3)
---@field Suggestions fun(limit?: integer): AGFAPISuggestion[]?, AGFAPIReadError? the panel's cards, at most five; nil and "loading" while the route is being worked out, or "invalid" for a bad limit
---@field StartSuggestion fun(id: string): boolean starts a card as the guide's own Start does
---@field Subscribe fun(callback: fun(changes: AGFAPIChanges)): fun() calls back the frame after the current stop, the cards, the journey or the status changes, at most once per burst; returns the unsubscribe
---@field CurrentStop fun(): AGFAPIStop?, ForeverCoreAPIReason? the tracker's stop; nil and "loading" or "none"
---@field NextStops fun(limit?: integer): AGFAPIStop[]?, AGFAPIReadError? the stops after it; nil and "loading" or "none", or "invalid" for a bad limit
---@field Status fun(): AGFAPIStatus?, ForeverCoreAPIReason? where the chosen journey's guidance stands; nil and "loading", "disabled" or "none" (minor 5)
---@field Pause fun(): boolean stops the chosen journey's route but keeps the choice (minor 5)
---@field Resume fun(): boolean starts the chosen journey's route again as its card does (minor 5)
---@field SuspendMapPins fun(owner: string): boolean, AGFAPIReadError? hides every world-map mark for `owner` until ResumeMapPins, for the session only; false and "invalid" for an owner that is not a non-empty string (minor 8)
---@field ResumeMapPins fun(owner: string): boolean, AGFAPIReadError? releases `owner`; the marks return when no owner holds them (minor 8)

-- What changed since a Subscribe callback was last called; each field true or absent.
---@class AGFAPIChanges
---@field stop? true what CurrentStop answers changed (a stop appeared, moved on, changed or went)
---@field suggestions? true the cards changed (one appeared, went, moved, reordered or changed its level, kind, map or place)
---@field journey? true the journey the route follows changed, or was chosen or let go
---@field status? true what Status answers changed

---@class AGFGlobal
---@field API AGFAPI

---@type AGFGlobal
AdventureGuideForever = nil

---@class AGFActivityRecord
---@field addon "AdventureGuideForever"
---@field metric "quest_turn_ins"|"quest_turn_in"
---@field subject string "all" or the quest ID as a string
---@field value integer observed count
---@field eventUnix? integer timestamp of the most recent observed event

---@class AGFNamespace
---@field ActivityStats fun(): AGFActivityRecord[]
---@field Stats AGFStats Adventure Guide's local activity stats (Core/Stats.lua)

---@class AGFStats
---@field Local fun(): integer, integer? this character's local activity total and latest event

---@class AGFStoryCompletion
---@field Record fun(questID: integer): boolean true only for a new proven final turn-in

---@class AGFNamespace
---@field StoryCompletion AGFStoryCompletion

---@class AGFPrefs
---@field completedStories table<string, {key: string, title: string, quest: integer}> proven story milestones for this character
---@field activity {questTurnIns: integer, lastEventUnix?: integer, quests: table<integer, {count: integer, eventUnix?: integer}>} local observed quest turn-ins

---@class AGFStrings
---@field QUEST_VISIT_WARNING string

-- Shared secure action-button chrome (UI/ActionButton.lua): the item frame, its target macro and its keybind.
---@class AGFActionButtonModule
---@field ITEM_SIZE integer
---@field FRAME_SIZE integer
---@field SetKeybind fun(button: AGFActionButton, name: string)
---@field ShowTargetTooltip fun(button: AGFActionButton)
---@field Chrome fun(button: AGFActionButton)
---@field Create fun(parent: Frame, name: string): AGFActionButton
---@field UpdateTargetVisual fun(button: AGFActionButton, current?: string)
---@field SetTarget fun(button: AGFActionButton, target: AGFRXPTarget, current?: string)

---@class AGFNamespace
---@field ActionButton AGFActionButtonModule

-- The current talk step's NPC (#401): nameplate arrows, secure target button and the friendly-nameplate hint.
---@class AGFNpcTalk
---@field name string the NPC's name, exactly as the client shows it
---@field npc? integer its creature entry, the sixth field of its UnitGUID

---@class AGFNpcHighlightModule
---@field StepNpc fun(step?: AGFStep): AGFNpcTalk? the NPC a talk step names
---@field Matches fun(npc: AGFNpcTalk, unit: string): boolean whether a unit is that NPC, by entry then exact name
---@field ArrowUnit fun(): string? the nameplate unit carrying the arrow
---@field TargetShown fun(): boolean whether the secure target button is shown
---@field Hint fun(step?: AGFStep): string? the friendly-nameplate hint, once a session
---@field Refresh fun() recompute the current NPC, arrow and target button
---@field Reserve fun(module: AGFTrackerModule, base: number): number keep tracker room for the target button

---@class AGFNamespace
---@field NpcHighlight AGFNpcHighlightModule

---@class AGFOverview
---@field VisitWarning fun(journey: AGFJourney, player?: AGFPlayer): string?
---@field GroupNote fun(questID: integer, log?: table<integer, AGFLogQuest>): string? why a quest wants a group, in words; nil for one done alone
---@field GroupNotes fun(step: AGFStep): string[] a step's distinct group notes, in its quest order
---@field CleanupLine fun(journey: AGFJourney): string? the carry card's cleanup summary line
---@field OpenCleanupQuest fun(questID: integer) select a cleanup quest in the quest log and open the map on its zone
---@field PaintOrder fun() the held step's dimming and mark, after a Refresh has set each row's alpha
---@field ReleaseOrder fun() clear a click-to-move hold and restore every row's own alpha
---@field ResetOrder fun() the UI's Back to suggested order, which also releases a hold

---@class AGFNamespace
---@field DungeonLoot {Bosses: fun(instance: integer): AGFLootBoss[], string?}

---@class AGFStrings
---@field DUNGEON_LOOT_INSTALL string
---@field DUNGEON_LOOT_COMBAT string
---@field ITEM_LOADING string
---@field DUNGEON_LOOT_UNKNOWN string
---@field JOURNEY_QUESTS string
---@field JOURNEY_CHOICES string
---@field JOURNEY_CHOOSE string
---@field JOURNEY_PROGRESS_EMPTY string
---@field LEGACY_PROGRESS_LINK string
---@field LEGACY_PROGRESS_NOTE string

---@class AGFNamespace

---@class AGFStrings
---@field SETTING_RXP string
---@field SETTING_RXP_SHOW_TRACKER string
---@field SETTING_RXP_SHOW_TRACKER_TOOLTIP string
---@field SETTING_RXP_TOOLTIP string
---@field RXP_TITLE string
---@field RXP_PREVIOUS string
---@field RXP_NEXT string
---@field RXP_SKIP string
---@field RXP_SKIP_STEP string
---@field RXP_IMPORT string
---@field RXP_SETTINGS string
---@field RXP_ORIGINAL string
---@field RXP_SELECT string
---@field RXP_PROGRESS string
---@field RXP_STEP string
---@field RXP_NO_GUIDE string
---@field RXP_STICKY string
---@field RXP_ONGOING string
---@field RXP_MORE_STEP string
---@field RXP_MORE_STEPS string format: how many ongoing steps did not fit
---@field RXP_RECOMMENDATIONS string
---@field SETTING_HIDE_QUESTIE_TRACKER string
---@field SETTING_HIDE_QUESTIE_TRACKER_TOOLTIP string
---@field QUESTIE_TRACKER_RELOAD string
---@field QUEST_AREAS_OFF string
---@field QUEST_AREAS_SHOW string
---@field TRACKER_QUEST_AREAS_SHOW string
---@field TRACKER_NOTE_HIDE string
---@field TRACKER_NOTE_OPTIONS string
---@field TRACKER_TAKE_OVER string
---@field TRACKER_HINT_SHOW_QUEST string
---@field TRACKER_HINT_OPEN_GUIDE string
---@field TRACKER_HINT_GO string
---@field TRACKER_HINT_QUEST_AREAS string
---@field TRACKER_HINT_TAKE_OVER string
---@field QUEST_AREAS_TOOLTIP string

---@class AGFNamespace
---@field GuideSetup AGFGuideSetup
---@field Polestar AGFPolestarModule
---@field Party AGFPartyModule

---@class AGFStrings
---@field RXP_SETUP_TITLE string
---@field RXP_SETUP_NATIVE_TITLE string
---@field RXP_SETUP_PROMPT string
---@field RXP_SETUP_AGF string
---@field RXP_SETUP_SPF string
---@field RXP_SETUP_HIDDEN_SPF string
---@field RXP_SETUP_HIDDEN string
---@field RXP_SETUP_NATIVE string
---@field RXP_SETUP_SKILLUP_SPF string
---@field RXP_SETUP_SKILLUP string
---@field RXP_SETUP_SETTINGS string

-- Core/Require.lua: QuestieDB's library for contract 6, nil when it is absent or refuses.
---@class AGFNamespace
---@field LibQuestieDB? AGFQuestieDB

-- Integrations/QuestieOptions.lua: Questie's objective type and tracker options the guide sets through Questie.
---@class AGFNamespace
---@field QuestieOptions AGFQuestieOptions
