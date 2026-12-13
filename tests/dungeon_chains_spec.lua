-- Run from the repository root: luajit tests/dungeon_chains_spec.lua
-- The dungeon card gathers every quest of the instance it can still reach (docs/design.md §2.21): whole prerequisite
-- chains, through branches, before it sends the player to the entrance, and it says how its quests split into chains
-- and single quests (#557).
local harness = dofile("tests/harness.lua")
local characters = dofile("tests/fixtures/characters.lua")
local checks = 0
local function equal(actual, expected, label)
	checks = checks + 1
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)), 2)
	end
end

local ns = {}
ns.Data = harness.data()
harness.model(ns)
local Model, data = ns.Model, ns.Data

local fixture
for _, value in ipairs(characters.list) do
	fixture = value.name == "ne17_westfall_deadmines" and value or fixture
end
assert(fixture, "the Deadmines fixture is in tests/fixtures/characters.lua")
local player, completed, log, prefs, inputs = characters.Resolve(data, fixture)
-- The fixture's log holds dungeon quests past the default ceiling; the widest one keeps them on the card (#846).
player.maxQuestLevelOffset = 10
local route = Model.Plan(data, player, completed, log, prefs, nil, nil, nil, inputs)
local card
for _, journey in ipairs(route.journeys) do
	card = journey.key == "dungeon:36" and journey or card
end
assert(card, "the Deadmines card is offered")

local function Has(step, list, id)
	for _, value in ipairs(step[list] or {}) do
		if value == id then
			return true
		end
	end
	return false
end

local function StepWith(list, id)
	for index, step in ipairs(card.steps) do
		if Has(step, list, id) then
			return step, index
		end
	end
end

-- The Destruction in Deadmines chain forks before it reaches the instance: both of its starts are offered now.
local start, startAt = StepWith("pickups", 92742)
local other = StepWith("pickups", 92744)
equal(start ~= nil, true, "Testing the Wells is a pickup on the card")
equal(other ~= nil, true, "Murloc Gills is a pickup on the card")
equal(start ~= nil and other ~= nil, true, "the branching chain's starts are both offered")
equal(startAt ~= nil and startAt <= #card.steps, true, "its pickup is a step")

-- The Defias Brotherhood step 1 is handed in on the card; the rest of its chain follows on later builds.
local handin
for _, step in ipairs(card.steps) do
	handin = (Has(step, "handins", 65) or (step.kind == "turnin" and Has(step, "quests", 65))) and step or handin
end
equal(handin ~= nil, true, "The Defias Brotherhood is handed in on the card")

-- The entrance is after every chain and pickup step that leads to more of the dungeon's quests.
local entranceAt
for index, step in ipairs(card.steps) do
	entranceAt = step.key == "entrance:36" and index or entranceAt
end
equal(entranceAt, #card.steps, "Go to entrance is the last step")
equal(
	entranceAt ~= nil and card.steps[entranceAt].reason:find("%d dungeon quests are still to pick up") ~= nil,
	true,
	"the entrance says what the chains leave behind"
)

-- Each chain is a labelled group with its progress; single quests carry no chain label.
local labels = {}
for _, step in ipairs(card.steps) do
	if step.chapter then
		labels[step.chapter] = true
	end
end
local defias, destruction
for label in pairs(labels) do
	defias = label:find("^The Defias Brotherhood, %d+ of %d+$") and label or defias
	destruction = label:find("^Destruction in Deadmines, %d+ of %d+$") and label or destruction
end
equal(defias ~= nil, true, "The Defias Brotherhood chain is labelled with its progress")
equal(destruction ~= nil, true, "Destruction in Deadmines is labelled with its progress")
equal(defias, "The Defias Brotherhood, 1 of 8", "the Defias chain counts its one handed-in step")
equal(destruction, "Destruction in Deadmines, 0 of 10", "the Destruction chain counts its ten quests")
local single = StepWith("quests", 167)
equal(single ~= nil and single.chapter == nil, true, "a single dungeon quest has no chain label")

-- The card tells the same split in its own lines: two chains, and nothing for the single quests.
equal(card.chains ~= nil and #card.chains, 2, "the card lists its two chains")
equal(card.chains and card.chains[1].label, defias, "the first chain's label")
equal(card.chains and card.chains[2].label, destruction, "the second chain's label")

-- Nothing ineligible is offered and every step has a place, as on every card.
for _, step in ipairs(card.steps) do
	equal(
		step.map > 0 and step.x >= 0 and step.x <= 1 and step.y >= 0 and step.y <= 1,
		true,
		step.key .. " has a place"
	)
	for _, id in ipairs(step.quests) do
		equal(
			log[id] ~= nil or Model.Eligible(data, player, completed, log, id),
			true,
			step.key .. " offers " .. id .. " only when it is eligible or in the log"
		)
	end
end

-- #557: an Alliance night elf's Wailing Caverns card counts only the instance's quests they could ever take. It does
-- not count the Horde-only quests (914, 962, 1489 and 1490) or 6981, which has no start. The ceiling reaches 6981, so
-- its missing start, not the orange rule, is what keeps it out. One neutral quest under way places the entrance step.
local wailing = {
	name = "ne17_wailing_caverns",
	level = 17,
	side = 1,
	raceBit = 8,
	classBit = 4,
	map = 1413,
	x = 0.5200,
	y = 0.3000,
	completed = {},
	log = { { id = 1486, title = "Deviate Hides", level = 17, complete = false } },
	prefs = { dungeons = true, journey = "dungeon:43" },
	inputs = { dungeonEntrances = { [43] = { map = 1413, x = 0.46, y = 0.36 } } },
}
local wplayer, wcompleted, wlog, wprefs, winputs = characters.Resolve(data, wailing)
wplayer.maxQuestLevelOffset = 9
local wroute = Model.Plan(data, wplayer, wcompleted, wlog, wprefs, nil, nil, nil, winputs)
local wcard
for _, journey in ipairs(wroute.journeys) do
	wcard = journey.key == "dungeon:43" and journey or wcard
end
assert(wcard, "the Wailing Caverns card is offered")
local wentrance
for _, step in ipairs(wcard.steps) do
	wentrance = step.key == "entrance:43" and step or wentrance
end
assert(wentrance, "the Wailing Caverns card has an entrance")
equal(
	wentrance.reason,
	"3 dungeon quests are still to pick up",
	"the entrance counts only the instance's quests this player could take"
)

-- A full log still takes the Defias hand-in before entering the Deadmines. Its freed slot takes one pickup.
local fullPlayer, fullDone, fullLog, fullPrefs, fullInputs = characters.Resolve(data, fixture)
fullPlayer.logMax, fullPlayer.maxQuestLevelOffset = 4, 10
local fullPlan = Model.Plan(data, fullPlayer, fullDone, fullLog, fullPrefs, nil, nil, nil, fullInputs)
local function DungeonSteps(plan)
	for _, journey in ipairs(plan.journeys) do
		if journey.key == "dungeon:36" then
			return journey.steps
		end
	end
	error("missing Deadmines card")
end
local full = DungeonSteps(fullPlan)
equal(full[1].key, "turnin:65", "the full log frees a slot before entering the Deadmines")
equal(full[#full].key, "entrance:36", "the full log enters after its pickups")
equal(#Model.Pickups(full[2]), 1, "the freed slot is used for one of the two offered pickups")

-- #574: the reported Deadmines card. Oh Brother's two objectives are under way, and the card used to put them (and
-- the Sentinel Hill pickup) before the Defias Brotherhood hand-in that opens the next part of its chain. The pinned
-- corpus leaves a dungeon quest's own objectives unplaced, so the spec supplies the two kill areas the client shows.
data.quests[167].need = { [0] = 6, [1] = 4 }
data.quests[167].kinds = { [0] = "monster", [1] = "monster" }
data.quests[167].names = { [0] = "riverpaw miner", [1] = "kobold digger" }
data.quests[167].obj = { { 0, 563, 475, 50, 1436, 16 }, { 1, 350, 350, 50, 1436, 16 } }
local reported = {}
for key, value in pairs(fixture) do
	reported[key] = value
end
reported.log = {
	{ id = 65, title = "The Defias Brotherhood", level = 18, complete = true },
	{
		id = 167,
		title = "Oh Brother. . .",
		level = 20,
		complete = false,
		objectives = {
			{ type = "monster", done = false, have = 0, need = 6, text = "Riverpaw Miner slain: 0/6" },
			{ type = "monster", done = false, have = 0, need = 4, text = "Kobold Digger slain: 0/4" },
		},
	},
	{ id = 168, title = "Collecting Memories", level = 18, complete = false },
	{ id = 2040, title = "Underground Assault", level = 20, complete = false },
}
local rplayer, rcompleted, rlog, rprefs, rinputs = characters.Resolve(data, reported)
rplayer.maxQuestLevelOffset = 9
local rroute = Model.Plan(data, rplayer, rcompleted, rlog, rprefs, nil, nil, nil, rinputs)
local rcard
for _, journey in ipairs(rroute.journeys) do
	rcard = journey.key == "dungeon:36" and journey or rcard
end
assert(rcard, "the reported Deadmines card is offered")
local function At(key)
	for index, step in ipairs(rcard.steps) do
		if step.key == key then
			return index
		end
	end
end
local handinAt, riverAt, koboldAt = At("turnin:65"), At("area:167:0"), At("area:167:1")
equal(handinAt ~= nil, true, "the Defias Brotherhood hand-in is a step")
equal(riverAt ~= nil, true, "the Riverpaw Miner objective is a step")
equal(koboldAt ~= nil, true, "the Kobold Digger objective is a step")
equal(
	handinAt ~= nil and riverAt ~= nil and handinAt < riverAt,
	true,
	"the Defias Brotherhood hand-in comes before the Riverpaw Miner objective"
)
equal(
	handinAt ~= nil and koboldAt ~= nil and handinAt < koboldAt,
	true,
	"the Defias Brotherhood hand-in comes before the Kobold Digger objective"
)
equal(At("entrance:36"), #rcard.steps, "the reported card still sends the player to the entrance last")

-- The Blackrock Depths chain offers A Taste of Flame at Cyrus until Trinkets is handed in.
local function CorpusQuests(ids)
	local world = harness.data()
	local subset = {}
	for _, id in ipairs(ids) do
		subset[id] = assert(world.quests[id])
	end
	world.quests = subset
	return world
end
local blackrock = CorpusQuests({ 3463, 3481, 4022, 4023, 4024 })
local cyrus = blackrock.quests[4023].start
local visitor =
	{ level = 55, maxLevel = 60, side = 1, raceBit = 1, classBit = 1, map = cyrus.map, x = cyrus.x, y = cyrus.y }
local function LogQuest(world, id, complete)
	local quest = world.quests[id]
	return { id = id, level = quest.level, title = quest.title, complete = complete, objectives = {} }
end
local readyTrinkets = { [3481] = LogQuest(blackrock, 3481, true) }
local depth = Model.Plan(blackrock, visitor, { [3463] = true }, readyTrinkets, {
	quests = true,
	dungeons = true,
	journey = "dungeon:230",
	skipped = {},
})
local atCyrus, atHoard
for index, step in ipairs(depth.steps) do
	atCyrus = Has(step, "pickups", 4023) and index or atCyrus
	for _, id in ipairs(Model.Handins(step)) do
		atHoard = id == 3481 and index or atHoard
	end
end
equal(atCyrus ~= nil and atHoard ~= nil and atCyrus < atHoard, true, "Cyrus offers 4023 before handing in 3481")

-- Uldaman's Replacement Phial is the only remaining member of a completed necklace chain.
local uldaman = CorpusQuests({ 2198, 2199, 2200, 2201, 2204, 2361, 3375, 2240 })
local restored = { [2198] = true, [2199] = true, [2200] = true, [2201] = true, [2204] = true, [2361] = true }
local ulog = { [2240] = LogQuest(uldaman, 2240, true) }
local function PhialChain()
	local plan = Model.Plan(uldaman, visitor, restored, ulog, {
		quests = true,
		dungeons = true,
		journey = "dungeon:70",
		skipped = {},
	})
	for _, journey in ipairs(plan.journeys) do
		if journey.key == "dungeon:70" then
			for _, chain in ipairs(journey.chains or {}) do
				if chain.title == "Replacement Phial" then
					return chain.label
				end
			end
			return nil
		end
	end
	error("missing Uldaman card")
end
equal(PhialChain(), nil, "the closed Replacement Phial no longer advertises an unfinished chain")
ulog[3375] = LogQuest(uldaman, 3375, false)
equal(PhialChain(), "Replacement Phial, 7 of 7", "a phial already in the log keeps its chain")

-- With one slot free, the nearby pickup fits before the hand-in town. Promoting that town would give both
-- slots to its own pickups and displace the nearby quest, even though either order would accept two quests.
local near = { map = 1, x = 0.1, y = 0.5, name = "Near", hub = "near" }
local town = { map = 1, x = 0.85, y = 0.5, name = "Town", hub = "1:0" }
local twoTowns = {
	quests = {},
	zones = { [1] = { name = "Zone", min = 10, max = 20 } },
	maps = { [1] = { name = "Zone", continent = 0, cx = 0, cy = 0, sx = 1000, sy = 1000 } },
	continents = { [0] = { x = 0, y = 0 } },
	instances = { [36] = { name = "Deadmines" } },
}
for _, id in ipairs({ 1, 2, 3, 10, 11 }) do
	local place = id == 1 and near or town
	twoTowns.quests[id] = {
		title = "Quest " .. id,
		level = 15,
		min = 10,
		side = 1,
		zone = 1,
		dungeon = 36,
		start = place,
		finish = place,
	}
end
twoTowns.quests[11].pre = { 10 }
local twoLog = { [10] = LogQuest(twoTowns, 10, true) }
twoLog[10].poi = town
local twoPlayer = {
	side = 1,
	raceBit = 1,
	classBit = 1,
	level = 15,
	maxLevel = 60,
	logMax = 2,
	map = near.map,
	x = near.x,
	y = near.y,
}
local two = DungeonSteps(
	Model.Plan(
		twoTowns,
		twoPlayer,
		{},
		twoLog,
		{ quests = true, dungeons = true, skipped = {}, journey = "dungeon:36" }
	)
)
equal(table.concat(Model.Pickups(two[1]), ","), "1", "promotion preserves the nearby pickup in the original order")
equal(table.concat(Model.Pickups(two[2]), ","), "2", "one more pickup fits at the hand-in town")

print(("dungeon_chains_spec: %d checks passed"):format(checks))
