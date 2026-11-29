-- Run from the repository root: luajit tests/dungeon_engaged_spec.lua
-- A dungeon quest's level is the instance's, so once the log holds a quest of an instance the level ceiling no longer
-- hides its other quests (#990): Corruption of Earth and Seed (level 51) is picked up at Nijel's Point before Maraudon
-- for a level 47 player with the default +2 ceiling, who holds Twisted Evils.
local harness = dofile("tests/harness.lua")
local characters = dofile("tests/fixtures/characters.lua")
local ns = {}
ns.Data = harness.data()
harness.model(ns)
local Model, data = ns.Model, ns.Data

local function pickups(log)
	local fixture = {
		name = "maraudon",
		level = 47,
		side = 1,
		raceBit = 1,
		classBit = 8,
		map = 1443,
		x = 0.647,
		y = 0.093,
		completed = { zones = { 1429, 1438, 1439, 1431, 1436, 1437, 1440, 1442, 1444 } },
		log = log,
		prefs = { dungeons = true, journey = "dungeon:349" },
		inputs = { dungeonEntrances = { [349] = { map = 1443, x = 0.287, y = 0.576 } } },
	}
	local player, completed, held, prefs, inputs = characters.Resolve(data, fixture)
	player.maxQuestLevelOffset = 2
	local route = Model.Plan(data, player, completed, held, prefs, nil, nil, nil, inputs)
	for _, journey in ipairs(route.journeys) do
		if journey.key == "dungeon:349" then
			local found = {}
			for _, step in ipairs(journey.steps) do
				for _, id in ipairs(step.pickups or {}) do
					found[id] = true
				end
			end
			return found
		end
	end
	error("the Maraudon card is offered")
end

assert(not pickups({})[7065], "no quest held: the ceiling still hides it")
assert(
	pickups({ { id = 7028, title = "Twisted Evils", level = 47, complete = false } })[7065],
	"held quest: pickup offered"
)
print("dungeon_engaged_spec: ok")
