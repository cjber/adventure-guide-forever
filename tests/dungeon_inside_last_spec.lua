-- Run from the repository root: luajit tests/dungeon_inside_last_spec.lua
-- A dungeon card does its pickups and hand-ins outside before the visit into the instance (docs/design.md §2.21): a
-- carried quest done inside is a "dungeon" step at the door, and no step of any other kind follows one (SPF #1458).
local harness = dofile("tests/harness.lua")
local characters = dofile("tests/fixtures/characters.lua")
local ns = {}
ns.Data = harness.data()
harness.model(ns)
local Model, data = ns.Model, ns.Data

local function Cards(fixture)
	local player, completed, log, prefs, inputs = characters.Resolve(data, fixture)
	player.maxQuestLevelOffset = 2
	local route = Model.Plan(data, player, completed, log, prefs, nil, nil, nil, inputs)
	local cards = {}
	for _, journey in ipairs(route.journeys) do
		if journey.key:match("^dungeon:") then
			cards[#cards + 1] = journey
		end
	end
	return cards
end

local function Inside(card)
	local seen
	for index, step in ipairs(card.steps) do
		if step.kind == "dungeon" then
			seen = seen or index
		elseif seen then
			return ("%s: %s (step %d) follows the dungeon step %d"):format(card.key, step.key, index, seen)
		end
	end
end

-- Twisted Evils is done inside Maraudon and the client points at the door; the pickup at Nijel's Point comes first.
local log = {}
for _, id in ipairs({ 7028, 7029, 7067 }) do
	log[#log + 1] = {
		id = id,
		title = data.quests[id].title,
		level = data.quests[id].level,
		complete = false,
		poi = { map = 1443, x = 0.287, y = 0.576 },
	}
end
local maraudon = {
	name = "maraudon_inside",
	level = 48,
	side = 1,
	raceBit = 1,
	classBit = 8,
	map = 1446,
	x = 0.517,
	y = 0.285,
	completed = { zones = { 1429, 1438, 1439, 1431, 1436, 1437, 1440, 1442, 1444 } },
	log = log,
	prefs = { dungeons = true },
	inputs = { dungeonEntrances = { [349] = { map = 1443, x = 0.287, y = 0.576 } } },
}
local found
for _, card in ipairs(Cards(maraudon)) do
	if card.key == "dungeon:349" then
		found = card
		assert(not Inside(card), Inside(card))
		assert(card.steps[#card.steps].key == "area:7028:0", "Twisted Evils closes the card")
	end
end
assert(found, "the Maraudon card is offered")

-- Every dungeon card of every fixture character keeps its inside work last.
local cards = 0
for _, fixture in ipairs(characters.list) do
	for _, card in ipairs(Cards(fixture)) do
		cards = cards + 1
		assert(not Inside(card), Inside(card))
	end
end

-- A prerequisite objective in another instance keeps its place: Menethil's Gift (Stratholme) unlocks The Lich, Ras
-- Frostwhisper, so on the Scholomance card it stays among the pickups, ahead of the pickups it has always preceded;
-- the target's own work closes the card.
local gift = {
	id = 5463,
	title = data.quests[5463].title,
	level = 60,
	complete = false,
	poi = { map = 1423, x = 0.435, y = 0.186 },
}
local scholomance = {
	name = "stratholme_prerequisite",
	level = 60,
	side = 1,
	raceBit = 1,
	classBit = 8,
	map = 1423,
	x = 0.80,
	y = 0.57,
	completed = { zones = { 1429, 1438, 1439, 1431, 1436, 1437, 1440, 1442, 1444 } },
	log = { gift },
	prefs = { dungeons = true },
	inputs = {
		dungeonEntrances = {
			[289] = { map = 1422, x = 0.69, y = 0.74 },
			[329] = { map = 1423, x = 0.435, y = 0.186 },
		},
	},
}
local card
for _, c in ipairs(Cards(scholomance)) do
	if c.key == "dungeon:289" then
		card = c
	end
end
assert(card, "the Scholomance card is offered")
local function Index(key_match)
	for index, step in ipairs(card.steps) do
		if key_match(step) then
			return index
		end
	end
end
local giftAt = Index(function(step)
	for _, id in ipairs(Model.Objectives(step)) do
		if id == 5463 then
			return true
		end
	end
end)
local lastPickup
for index, step in ipairs(card.steps) do
	if step.kind ~= "dungeon" and step.entrance == nil then
		lastPickup = index
	end
end
assert(giftAt, "Menethil's Gift is on the Scholomance card")
assert(lastPickup and giftAt < lastPickup, "Menethil's Gift stays ahead of the pickups, not after every one")
print(("dungeon_inside_last_spec: ok (%d cards)"):format(cards))
