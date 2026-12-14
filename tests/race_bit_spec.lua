-- Run from the repository root: luajit tests/race_bit_spec.lua
-- Forever's Skyborne are races 95 (Alliance) and 96 (Horde). QuestieDB gives them bits 32 and 33 of a quest's race
-- mask, past the client's 32-bit integers: a shift of the race's number wraps to 2 ^ 31, which the client's %d
-- refuses. The guide plans for a Skyborne as for any race, and a side's quests are theirs too.
local harness = dofile("tests/harness.lua")

local checks = 0
local function check(value, label)
	checks = checks + 1
	assert(value, label)
end

local function equal(actual, expected, label)
	checks = checks + 1
	assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

-- Questie says which quests a character may take up; here, all of them.
local function Policy(loaded)
	loaded.G.Questie = { API = {
		isReady = true,
		RegisterOnReady = function(fn)
			fn()
		end,
	} }
	loaded.G.QuestieLoader = {
		ImportModule = function()
			return {
				IsDoable = function()
					return true
				end,
			}
		end,
	}
end

local h = harness.load({
	questiedb = harness.questieMirror(harness.data()),
	setup = Policy,
	player = { level = 16, faction = "Horde", raceID = 96, classID = 3, map = 1454, x = 0.37, y = 0.29 },
})
h.flush()
equal(#h.errors, 0, "the catalogue builds\n" .. table.concat(h.errors, "\n"))
local player, HasBit = h.ns.State.Player(), h.ns.Model.HasBit
equal(player.raceBit, 2 ^ 33, "a Horde Skyborne's bit is QuestieDB's, 2 ^ 33")
check(HasBit(2 ^ 33, player.raceBit), "a quest for the Horde Skyborne alone is the player's")
check(not HasBit(2 ^ 32, player.raceBit), "a quest for the Alliance Skyborne is not")
check(not HasBit(2, player.raceBit), "a quest for orcs alone is not")
local route = h.ns.Route()
check(route and #route.steps > 0, "a route with steps is planned")
-- A quest whose mask is the whole Horde's carries no race rule: its side says who takes it, with or without the
-- Skyborne's bit.
local horde, orcs = 0, 0
for _, quest in pairs(h.ns.Data.quests) do
	if quest.side == 2 then
		horde = horde + (quest.races == nil and 1 or 0)
		orcs = orcs + (quest.races == 2 and 1 or 0)
	end
	local mask = quest.races
	check(
		mask ~= 77 and mask ~= 77 + 2 ^ 32 and mask ~= 178 and mask ~= 178 + 2 ^ 33 and mask ~= 255,
		"a side's mask is no race rule"
	)
end
check(horde > 0, "the Horde's quests are open to every Horde race")
check(orcs > 0, "a quest for orcs alone keeps its race rule")

--[[ The Skyborne alone ]]

-- The catalogue is built by the addon's own QuestieSource from harness.questieMirror, so a mask reaches Races() as
-- QuestieDB states it: these three quests limit themselves to the Skyborne of one side or both, and keep that rule.
local data, Model = h.ns.Data, h.ns.Model
local BOTH, ALLIANCE, HORDE = 2 ^ 32 + 2 ^ 33, 2 ^ 32, 2 ^ 33
equal(data.quests[94003] and data.quests[94003].races, BOTH, "94003 is the Skyborne's alone, both sides")
equal(data.quests[94947] and data.quests[94947].races, ALLIANCE, "94947 is the Alliance Skyborne's alone")
equal(data.quests[95350] and data.quests[95350].races, HORDE, "95350 is the Horde Skyborne's alone")

-- A warrior of either Skyborne takes 94003 at level 10; no old race does.
local function Warrior(raceBit, side, level)
	return {
		level = level or 10,
		maxLevel = 60,
		side = side,
		raceBit = raceBit,
		classBit = 1,
		map = 1,
		x = 0.5,
		y = 0.5,
		questAvailable = function()
			return true
		end,
	}
end
local sky = data.quests[94003]
check(sky and sky.side == 3 and sky.min == 10 and sky.classes == 1, "94003 is a level 10 warrior quest of both sides")
local human = Warrior(1, 1)
equal(Model.Eligible(data, human, {}, {}, 94003), false, "a Human warrior is refused")
equal(Model.Eligible(data, Warrior(ALLIANCE, 1), {}, {}, 94003), true, "an Alliance Skyborne warrior takes it")
equal(Model.Eligible(data, Warrior(HORDE, 2), {}, {}, 94003), true, "a Horde Skyborne warrior takes it")
equal(Model.Eligible(data, Warrior(ALLIANCE, 1, 9), {}, {}, 94003), false, "and neither before level 10")

-- The why line names the Skyborne once, in the client's words when it has them, the English fallback otherwise.
local function RaceLine(who, names)
	for _, line in ipairs(Model.Why(data, who, {}, {}, 94003, names)) do
		if line.text:find("Skyborne", 1, true) or line.text:find("Skyspawn", 1, true) then
			return line
		end
	end
end
local refused = RaceLine(human)
check(refused ~= nil, "the refusal names the race")
equal(refused and refused.met, false, "as unmet for a Human")
equal(refused and refused.text, "Races: Skyborne", "once, in English")
local named = function(id)
	return (id == 95 or id == 96) and "Skyspawn" or nil
end
local client = RaceLine(human, { race = named })
check(client ~= nil, "the client's name is used when it has one")
equal(client and client.text, "Races: Skyspawn", "once, in the client's words")

--[[ A side's mask ]]

-- A mask that names every old race of each side it reaches is that side's quest, whether or not it names the
-- Skyborne; any mask that leaves one of those old races out keeps its rule, the Skyborne's bits included. Built
-- through the same QuestieSource, so these are the real Races() answers.
do
	local masks = {
		[900001] = 77,
		[900002] = 77 + 2 ^ 32,
		[900003] = 178,
		[900004] = 178 + 2 ^ 33,
		[900005] = 255,
		[900006] = 255 + 2 ^ 32 + 2 ^ 33,
	}
	local sides = { quests = {}, npcs = {}, objects = {}, items = {}, zones = { area = {}, instances = {} } }
	for id, mask in pairs(masks) do
		sides.quests[id] = {
			name = "Side " .. id,
			questLevel = 20,
			requiredLevel = 1,
			requiredRaces = mask,
			zoneOrSort = 0,
		}
	end
	local built = harness.load({ questiedb = sides, setup = Policy })
	built.flush()
	equal(#built.errors, 0, "the side masks build\n" .. table.concat(built.errors, "\n"))
	for id, mask in pairs(masks) do
		local quest = built.ns.Data.quests[id]
		check(quest ~= nil, "mask " .. mask .. " is catalogued")
		equal(quest and quest.races, nil, "mask " .. mask .. " is no race rule")
	end
end

-- One side's whole set of old races with only the other side's Skyborne is not a side's quest: the mask is kept as
-- a race rule, so it never widens to every race of either side.
do
	local cases = {
		{ id = 900007, mask = 77 + 2 ^ 33, human = true, orc = false, skyborne = 2 ^ 33 },
		{ id = 900008, mask = 178 + 2 ^ 32, human = false, orc = true, skyborne = 2 ^ 32 },
	}
	local mixed = { quests = {}, npcs = {}, objects = {}, items = {}, zones = { area = {}, instances = {} } }
	for _, case in ipairs(cases) do
		mixed.quests[case.id] = {
			name = "Mixed " .. case.id,
			questLevel = 20,
			requiredLevel = 1,
			requiredRaces = case.mask,
			zoneOrSort = 0,
		}
	end
	local built = harness.load({ questiedb = mixed, setup = Policy })
	built.flush()
	equal(#built.errors, 0, "the mixed masks build\n" .. table.concat(built.errors, "\n"))
	for _, case in ipairs(cases) do
		local quest = built.ns.Data.quests[case.id]
		equal(quest and quest.races, case.mask, "mask " .. case.mask .. " is kept")
		equal(quest and quest.side, 3, "mask " .. case.mask .. " names both sides")
		equal(HasBit(quest and quest.races, 1), case.human, "mask " .. case.mask .. ": a Human only where named")
		equal(HasBit(quest and quest.races, 2), case.orc, "mask " .. case.mask .. ": an Orc only where named")
		equal(HasBit(quest and quest.races, case.skyborne), true, "mask " .. case.mask .. ": its Skyborne is named")
	end
end

print(("race_bit_spec: %d checks passed"):format(checks))
