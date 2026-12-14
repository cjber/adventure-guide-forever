-- Run from the repository root: luajit tests/isle_spec.lua
-- Zephras Isle (map 2521, continent 2991): WoW: Forever's own 3-12 zone, which the client gives no world-map position
-- (#1094). Its quests are destinations, its two transports are the only ways there, and the planner charges a crossing
-- from anywhere rather than pretending the isle is next door.
local harness = dofile("tests/harness.lua")

local checks = 0
local function equal(actual, expected, label)
	checks = checks + 1
	assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local function check(value, label)
	checks = checks + 1
	assert(value, label)
end

local function noErrors(h, label)
	equal(#h.errors, 0, label .. ": errors\n" .. table.concat(h.errors, "\n"))
end

local function Yards(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

--[[ The data ]]

local h = harness.load()
local data, Travel = h.ns.Data, h.ns.Planner.Travel

do
	local zone = data.zones[2521]
	equal(zone and zone.name, "Zephras Isle", "the zone is published")
	equal(zone and zone.min .. "-" .. zone.max, "3-12", "with its level range")
	local map = data.maps[2521]
	check(map ~= nil, "its map has a world rectangle, so its places have a map")
	equal(map and map.continent, 2991, "on the isle's own continent")
	equal(data.continents[2991], nil, "which the world map does not place: nothing invents one")
	equal(data.territory[2521], 0, "contested, from the client")
	check(#(data.zoneArt[2521] or {}) > 0, "and its own art")
	-- The two transports the client files only as flight paths, with the sides shortest-path-forever ships.
	local crossings = {}
	for _, crossing in ipairs(data.crossings) do
		crossings[crossing.path or crossing.transport] = crossing
	end
	local skyship = crossings[11398]
	equal(skyship and skyship.side, 1, "the Alliance skyship")
	equal(skyship and skyship.a.continent .. ">" .. skyship.b.continent, "0>2991", "from the Eastern Kingdoms")
	equal(skyship and skyship.a.x .. "," .. skyship.a.y, "544.8,424.2", "at Dalaran")
	local zeppelin = crossings[11457]
	equal(zeppelin and zeppelin.side, 2, "the Horde zeppelin")
	equal(zeppelin and zeppelin.a.continent .. ">" .. zeppelin.b.continent, "1>2991", "from Kalimdor")
	equal(zeppelin and zeppelin.a.x .. "," .. zeppelin.a.y, "-802,366.5", "at Thunder Bluff")
end

--[[ The catalogue ]]

-- The production adapter keeps a place only on a map the bundled data names (QuestieSource.Map), so the isle's quests
-- reach the guide only once map 2521 is generated.
do
	local built = harness.load({ questiedb = harness.questieMirror(harness.data()) })
	built.flush()
	local quests, placed = 0, 0
	for _, quest in pairs(built.ns.Data.quests) do
		if quest.zone == 2521 then
			quests = quests + 1
			placed = placed + (quest.start and 1 or 0)
		end
	end
	check(quests > 100, ("the isle's quests are in the catalogue: %d"):format(quests))
	check(placed > 100, ("and know where they start: %d"):format(placed))
	local first = built.ns.Data.quests[92460]
	equal(first and first.start.map, 2521, "Ailee Farheart's pickup is on the isle")
	equal(first and first.start.name, "Ailee Farheart", "and names its giver")
	equal(
		first and (first.start.x > 0 and first.start.x < 1 and first.start.y > 0 and first.start.y < 1),
		true,
		"on its map"
	)
	noErrors(built, "catalogue")
end

--[[ Travel ]]

local CROSSING, UNKNOWN = Travel.CROSSING, Travel.UNKNOWN
local Docks, Position, Cost = Travel.Docks, Travel.Position, Travel.Cost

-- A map the data names but gives no world rectangle is unplaced, as it was before the isle got a frame of its own.
do
	local bare = { maps = { [1] = { name = "Nowhere" } }, continents = { [0] = { x = 0, y = 0 } } }
	local x, y, continent, known, island = Travel.Point(bare, { map = 1, x = 0.6, y = 0.5 })
	equal(x, 0.6, "a map with no world rectangle keeps its coordinates")
	equal(y, 0.5, "and both of them")
	equal(continent, "map 1", "it stays on its own map")
	equal(known, false, "unplaced")
	equal(island, false, "and no island frame")
	equal(Position(bare, { map = 1, x = 0.6, y = 0.5 }).known, false, "so its position is unplaced too")
end

-- A map the client gives a world rectangle but no continent has no continent to frame it on: unplaced, as before a
-- continent of its own could frame it, and a player among such maps plans without making a continent of nil.
do
	local bare = {
		build = "test",
		source = "fixture",
		maps = {
			[900001] = { name = "First", cx = 0, cy = 0, sx = 1, sy = 1 },
			[900002] = { name = "Second", cx = 0, cy = 0, sx = 2, sy = 2 },
		},
		continents = { [0] = { x = 0, y = 0 } },
		zones = { [900001] = { name = "First", min = 1, max = 10 } },
		quests = {
			[1] = {
				title = "First",
				level = 5,
				min = 1,
				side = 3,
				zone = 900001,
				start = { map = 900001, x = 0.5, y = 0.5, name = "Giver" },
			},
		},
	}
	local wanderer = { level = 10, maxLevel = 60, side = 1, raceBit = 0, classBit = 0 }
	local ok, route = pcall(h.ns.Model.Plan, bare, wanderer, {}, {}, { quests = true, dungeons = false, skipped = {} })
	check(ok, "a player without a position plans past a continentless map: " .. tostring(route))

	local x, y, continent, known, island = Travel.Point(bare, { map = 900002, x = 0.5, y = 0.5 })
	equal(x, 0.5, "a map with no continent keeps its coordinates")
	equal(y, 0.5, "and both of them")
	equal(continent, "map 900002", "it stays on its own map")
	equal(known, false, "unplaced")
	equal(island, false, "and no island frame")
	local first, second = { map = 900001, x = 0.5, y = 0.5 }, { map = 900002, x = 0.5, y = 0.5 }
	equal(h.ns.Model.Yards(bare, first, second), nil, "two continentless maps are no yard apart")
	equal(Cost(Position(bare, first), Position(bare, second)), UNKNOWN, "and no cost apart either")
end

-- Ailee Farheart in Thendal Grove, where the isle's first pickups stand.
local ISLE = { map = 2521, x = 0.4282, y = 0.2335 }
local ELWYNN = { map = 1429, x = 0.5, y = 0.5 }
local BARRENS = { map = 1413, x = 0.5, y = 0.5 }
local DUSTWALLOW = { map = 1445, x = 0.5, y = 0.5 }
local TIRISFAL = { map = 1420, x = 0.5, y = 0.5 }

local function Direct(side, from, to)
	for _, dock in ipairs(Docks(data, side)) do
		if dock.from == from and dock.to == to then
			return dock
		end
	end
end

-- A low-level Alliance character in the Eastern Kingdoms and a Horde one in Kalimdor: the crossing, the walk to the
-- dock it leaves from, and the walk from the one it lands at. Nothing of the isle's frame is compared with the world
-- map's: only the two walks are.
do
	local there = assert(Position(data, ISLE))
	check(there.known and there.island, "the isle is framed in its own world coordinates")

	for _, case in ipairs({
		{ 1, ELWYNN, 0, "an Alliance character in Elwynn Forest" },
		{ 2, BARRENS, 1, "a Horde character in the Barrens" },
	}) do
		local side, place, continent, label = case[1], case[2], case[3], case[4]
		local docks = Docks(data, side)
		local here = assert(Position(data, place, docks))
		check(here.known and not here.island, label .. ": stands on the world map")
		local dock = Direct(side, continent, 2991)
		check(dock ~= nil, label .. ": has a transport from their continent")
		if dock then
			equal(
				Cost(here, there),
				CROSSING + (Yards(here, dock.leave) + Yards(dock.land, there)),
				label .. ": the crossing, then the walks"
			)
		end
		-- The same in reverse, from the isle back to where they came from.
		local on = assert(Position(data, ISLE, docks))
		equal(Cost(on, Position(data, place)), Cost(here, there), label .. ": and back costs the same")
	end
end

-- A side with no transport from the player's continent changes at a continent it has docks to both ways: two crossings
-- and the walks before, between and after them, all in each continent's own frame. That is dearer than the same side's
-- one-crossing trip from the continent it does dock from, and the trip back runs the same route in reverse.
do
	local there = assert(Position(data, ISLE))
	-- The cheapest two-crossing trip from `from` to `to`, changing at `middle`, as the spec's own maths.
	local function TwoLeg(side, middle, from, to, start, finish)
		local best
		for _, first in ipairs(Docks(data, side)) do
			if first.from == from and first.to == middle then
				local walked = Yards(start, first.leave)
				for _, second in ipairs(Docks(data, side)) do
					if second.from == middle and second.to == to then
						local route = walked + Yards(first.land, second.leave) + Yards(second.land, finish)
						best = (not best or route < best) and route or best
					end
				end
			end
		end
		return best and 2 * CROSSING + best
	end

	local allianceDocks = Docks(data, 1)
	local dustwallow = assert(Position(data, DUSTWALLOW, allianceDocks))
	local elwynn = assert(Position(data, ELWYNN, allianceDocks))
	local fromIsleAlliance = assert(Position(data, ISLE, allianceDocks))
	check(Direct(1, 1, 2991) == nil, "the Alliance has no transport from Kalimdor")
	local thereAlliance =
		assert(TwoLeg(1, 0, 1, 2991, dustwallow, there), "the Alliance trip changes in the Eastern Kingdoms")
	equal(Cost(dustwallow, there), thereAlliance, "an Alliance character in Kalimdor: two crossings and the walks")
	local backAlliance =
		assert(TwoLeg(1, 0, 2991, 1, fromIsleAlliance, dustwallow), "and the trip back changes there too")
	equal(Cost(fromIsleAlliance, dustwallow), backAlliance, "an Alliance character in Kalimdor: and back the same way")
	local dockedAlliance = Cost(elwynn, there)
	check(thereAlliance > dockedAlliance, "an Alliance character in Kalimdor: dearer than from Elwynn Forest")
	check(backAlliance > dockedAlliance, "an Alliance character in Kalimdor: and the trip back too")

	local hordeDocks = Docks(data, 2)
	local tirisfal = assert(Position(data, TIRISFAL, hordeDocks))
	local barrens = assert(Position(data, BARRENS, hordeDocks))
	local fromIsleHorde = assert(Position(data, ISLE, hordeDocks))
	check(Direct(2, 0, 2991) == nil, "the Horde has no transport from the Eastern Kingdoms")
	local thereHorde = assert(TwoLeg(2, 1, 0, 2991, tirisfal, there), "the Horde trip changes in Kalimdor")
	equal(Cost(tirisfal, there), thereHorde, "a Horde character in the Eastern Kingdoms: two crossings and the walks")
	local backHorde = assert(TwoLeg(2, 1, 2991, 0, fromIsleHorde, tirisfal), "and the trip back changes there too")
	equal(Cost(fromIsleHorde, tirisfal), backHorde, "a Horde character in the Eastern Kingdoms: and back the same way")
	local dockedHorde = Cost(barrens, there)
	check(thereHorde > dockedHorde, "a Horde character in the Eastern Kingdoms: dearer than from the Barrens")
	check(backHorde > dockedHorde, "a Horde character in the Eastern Kingdoms: and the trip back too")
end

-- An island continent with no route from the player's side is unreachable, not a crossing away, and the isle with no
-- docks on the starting position has no route either.
do
	local far = {
		maps = { [900003] = { name = "Far", continent = 9003, cx = 0, cy = 0, sx = 1, sy = 1 } },
		continents = { [0] = { x = 0, y = 0 }, [1] = { x = 10000, y = 0 } },
	}
	local allianceDocks = Docks(data, 1)
	local alone = assert(Position(far, { map = 900003, x = 0.5, y = 0.5 }, allianceDocks))
	check(alone.known and alone.island, "a framed island with no dock has its own frame")
	equal(
		Cost(Position(data, ELWYNN, allianceDocks), alone),
		UNKNOWN,
		"an unreachable island costs UNKNOWN from Elwynn Forest"
	)
	equal(Cost(Position(data, DUSTWALLOW, allianceDocks), alone), UNKNOWN, "and from Dustwallow Marsh")
	equal(Cost(Position(data, ISLE), Position(data, ELWYNN)), UNKNOWN, "the isle with no docks costs UNKNOWN too")
end

-- Standing on the isle: its own steps are yards, and a mainland zone is charged the crossing.
do
	local docks = Docks(data, 2)
	local here = assert(Position(data, ISLE, docks))
	local near = assert(Position(data, { map = 2521, x = 0.4725, y = 0.2198 }))
	check(Cost(here, near) < 1000, "two places on the isle are a short walk")
	equal(Cost(here, near), Yards(here, near), "measured in yards")
	local mainland = assert(Position(data, BARRENS))
	local dock = assert(Direct(2, 2991, 1))
	equal(
		Cost(here, mainland),
		CROSSING + (Yards(here, dock.leave) + Yards(dock.land, mainland)),
		"the mainland is across the sea"
	)
end

-- The Eastern Kingdoms and Kalimdor are untouched: their cost is still the crossing plus the walks through this side's
-- own docks between them, and the isle's extra crossings never stand in for one.
do
	local docks = Docks(data, 1)
	local here = assert(Position(data, ELWYNN, docks))
	local there = assert(Position(data, BARRENS))
	local best
	for _, dock in ipairs(docks) do
		if dock.from == 0 and dock.to == 1 then
			local via = Yards(here, dock.leave) + Yards(dock.land, there)
			best = (not best or via < best) and via or best
		end
	end
	equal(best ~= nil, true, "the Alliance has a crossing between the continents")
	equal(Cost(here, there), CROSSING + best, "the Eastern Kingdoms to Kalimdor crossing is unchanged")
	check(Cost(here, there) < Cost(here, assert(Position(data, ISLE))), "and the isle is the farther of the two")
end

noErrors(h, "travel")

--[[ Outgrown ]]

-- The reporter: a level 38 orc warrior in the Barrens, with the isle's 3-12 work far below them. Their setting decides
-- whether that work is listed (the isle's one scaling quest reaches the list either way, as it does in every zone).
local function Isle(showOutgrown)
	local loaded = harness.load({
		db = { autoStart = false, showOutgrown = showOutgrown },
		player = { level = 38, faction = "Horde", raceID = 2, classID = 1, map = 1413, x = 0.52, y = 0.30 },
		completed = {},
		log = {},
	})
	loaded.flush()
	local ids = {}
	for _, journey in ipairs(loaded.ns.Route().journeys) do
		if journey.key == "zone:2521" then
			for _, step in ipairs(journey.steps) do
				for _, id in ipairs(step.quests) do
					ids[id] = true
				end
			end
		end
	end
	return loaded, ids
end

do
	-- Coming of Age: level 1, both sides, no restriction, so outgrown for a level 38 character.
	local off, outgrown = Isle(false)
	equal(outgrown[92460], nil, "with the option off, the isle's 3-12 work is not listed")
	equal(outgrown[93161], true, "while its scaling quest, which is never outgrown, still is")
	local on, listed = Isle(true)
	equal(listed[92460], true, "with it on, it is")
	check(listed[92464] == true and listed[93161] == true, "and the rest of the zone's quests with it")
	noErrors(off, "outgrown off")
	noErrors(on, "outgrown on")
end

print(("isle_spec: %d checks passed"):format(checks))
