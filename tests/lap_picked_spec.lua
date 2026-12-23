-- #852: the committed order keeps steps past the step limit, and the pickups they hold keep their log room, so a
-- rebuild with nothing changed is the same route (docs/design.md §4.3). A level 7 Tauren in Mulgore with a 5-quest
-- log: the first rebuild adds Bloodhoof Village and pushes Camp Narache's pickup past the limit.
local ns = {}
ns.Data = dofile("tests/harness.lua").data()
dofile("tests/harness.lua").model(ns)
local Model, data = ns.Model, ns.Data

local failures = 0
local function check(ok, message)
	if not ok then
		failures = failures + 1
		print("FAIL " .. message)
	end
end

local function Keys(route, journey)
	local keys = {}
	for _, step in ipairs(route.steps) do
		keys[#keys + 1] = step.key
	end
	return (route.journey == journey and "" or tostring(route.journey) .. "|") .. table.concat(keys, " ")
end

local player = {
	side = 2,
	map = 1412,
	x = 0.4618,
	y = 0.673,
	logMax = 5,
	level = 7,
	classBit = 1,
	maxLevel = 60,
	raceBit = 2,
}
local completed = {
	[376] = true,
	[8744] = true,
	[96379] = true,
	[787] = true,
	[752] = true,
	[788] = true,
	[60860] = true,
	[747] = true,
}
local prefs = { quests = true, dungeons = false, skipped = {}, optimisedRoute = true }

local first = Model.Plan(data, player, completed, {}, prefs)
local key = first.journey
check(key == "zone:1412", "Mulgore leads: " .. tostring(key))
local again = Model.Plan(data, player, completed, {}, prefs, nil, nil, first)
local order = again.orders[key]
local beyond = false
for index = Model.MAX_STEPS + 1, #order do
	beyond = beyond or order[index] == "town:1412:818"
end
check(beyond, "the rebuild's order holds town:1412:818 past the step limit")
check(order.picked[98430], "the order keeps 98430's log room, picked up past the step limit")
local route = Keys(again, key)
for build = 3, 5 do
	local next = Model.Plan(data, player, completed, {}, prefs, nil, nil, again)
	check(Keys(next, key) == route, "build " .. build .. " keeps the route:\n  " .. route .. "\n  " .. Keys(next, key))
	again = next
end

-- Two newly opened pickups share separate objective areas with carried quests. The player has moved to another
-- town, but both new pickups fit before their areas without reversing any of the committed visits.
do
	local function Quest(hub, giverX, objectiveX)
		local giver = { map = 1, x = giverX, y = 0.5, hub = hub, name = hub }
		return {
			title = hub,
			level = 18,
			min = 10,
			side = 2,
			zone = 1,
			xp = 1000,
			start = giver,
			finish = giver,
			obj = { { 0, objectiveX * 1000, 500, 10 } },
			need = { [0] = 5 },
		}
	end
	local world = {
		quests = {
			Quest("Home", 0.2, 0.2),
			Quest("1:2", 0.8, 0.8),
			Quest("Camp", 0.5, 0.2),
			Quest("Mill", 0.35, 0.4),
			Quest("Inn", 0.6, 0.4),
		},
		maps = { { name = "Zone", continent = 0, cx = 0, cy = 0, sx = 1000, sy = 1000 } },
		zones = { { name = "Zone", min = 10, max = 25 } },
		continents = { [0] = { x = 0, y = 0 } },
		towns = { { { area = 2, x0 = 0.75, x1 = 0.85, y0 = 0.4, y1 = 0.6, cx = 0.8, cy = 0.5 } } },
	}
	world.quests[3].pre, world.quests[5].pre = { 10 }, { 10 }
	local visitor = { level = 18, maxLevel = 60, side = 2, raceBit = 2, classBit = 1, map = 1, x = 0.2, y = 0.5 }
	local log = {
		{ id = 1, title = "Carried", level = 18, objectives = { { type = "monster", have = 0, need = 5 } } },
	}
	log[4] = { id = 4, title = "Second carried quest", level = 18, objectives = log[1].objectives }
	local planned = { quests = true, skipped = {}, journey = "zone:1", optimisedRoute = true }
	local function Positions(card)
		local positions = {}
		for index, step in ipairs(card.steps) do
			positions[step.key] = index
		end
		return positions
	end
	local before = Model.Plan(world, visitor, {}, log, planned)
	local committed = Positions(before)
	check(
		committed["area:1:0"] == 1 and committed["area:4:0"] < committed["town:1:2"],
		"both carried areas precede the town in the committed route"
	)
	visitor.x = 0.8
	local after = Model.Plan(world, visitor, { [10] = true }, log, planned, nil, nil, before)
	local positions = Positions(after)
	local pickup, area, town = positions["town:Camp"], positions["area:1:0"], positions["town:1:2"]
	check(pickup and area and pickup < area, "the new pickup precedes its shared objective")
	local shared = area and after.steps[area].quests or {}
	check(shared[1] == 1 and shared[2] == 3, "the area keeps the carried and newly available work")
	local secondPickup, secondArea = positions["town:Inn"], positions["area:4:0"]
	check(secondPickup and secondArea and secondPickup < secondArea, "the second pickup precedes its shared objective")
	check(
		area and secondArea and town and area < secondArea and secondArea < town,
		"both areas keep their committed order"
	)

	-- The same pickups, on offer before and left for later by a full log: once there is room, their work waits at
	-- their towns and the committed first area stays first.
	world.quests[3].pre, world.quests[5].pre = nil, nil
	visitor.x, visitor.logMax = 0.2, 2
	before = Model.Plan(world, visitor, {}, log, planned)
	check(not Positions(before)["town:Camp"], "a full log leaves the pickup for later")
	visitor.x, visitor.logMax = 0.8, nil
	after = Model.Plan(world, visitor, {}, log, planned, nil, nil, before)
	check(before.steps[1].key == "area:4:0", "a carried area leads: " .. Keys(before, "zone:1"))
	check(after.steps[1].key == "area:4:0", "the committed first area stays first: " .. Keys(after, "zone:1"))
	check(table.concat(after.steps[1].quests, " ") == "4", "and keeps to the carried work")
end

-- A move never trades the committed step 1 for a pickup the order did not hold. With a 4-quest log full from
-- Bloodhoof Village, the walk from Winterhoof Water Well would take 98430 first and leave no room for the village's.
do
	local walker = {}
	for name, value in pairs(player) do
		walker[name] = value
	end
	walker.x, walker.y, walker.logMax, walker.classBit = 0.4752, 0.6358, 4, 256
	local done = {}
	for _, id in ipairs({ 364, 376, 747, 787, 788, 3090, 8744, 8788, 8828, 93161, 94414, 97029, 97279 }) do
		done[id] = true
	end
	local before = Model.Plan(data, walker, done, {}, prefs)
	before = Model.Plan(data, walker, done, {}, prefs, nil, nil, before)
	local area = before.steps[2]
	walker.map, walker.x, walker.y = area.map, area.x, area.y
	local after = Model.Plan(data, walker, done, {}, prefs, nil, nil, before)
	check(before.steps[1].key == "town:1412:222", "the village leads: " .. Keys(before, key))
	check(after.steps[1].key == "town:1412:222", "and still leads from " .. area.key .. ": " .. Keys(after, key))
end

-- The other way round: a pickup that fits after the committed hand-in stays on the route, though the cheapest place
-- for it is where the log is full.
do
	local function Quest(hub, giverX, objectiveX)
		local giver = { map = 1, x = giverX, y = 0.5, hub = hub, name = hub }
		return {
			title = hub,
			level = 18,
			min = 10,
			side = 2,
			zone = 1,
			xp = 1000,
			start = giver,
			finish = giver,
			obj = { { 0, objectiveX * 1000, 500, 10 } },
			need = { [0] = 5 },
		}
	end
	local world = {
		quests = { Quest("Home", 0.2, 0.8), Quest("Far", 0.5, 0.5) },
		maps = { { name = "Zone", continent = 0, cx = 0, cy = 0, sx = 1000, sy = 1000 } },
		zones = { { name = "Zone", min = 10, max = 25 } },
		continents = { [0] = { x = 0, y = 0 } },
		towns = {},
	}
	world.quests[2].pre = { 10 }
	local visitor = { level = 18, maxLevel = 60, side = 2, raceBit = 2, classBit = 1, map = 1, x = 0.2, y = 0.5 }
	visitor.logMax = 1
	local planned = { quests = true, skipped = {}, journey = "zone:1", optimisedRoute = true }
	local before = Model.Plan(world, visitor, {}, {}, planned)
	before = Model.Plan(world, visitor, {}, {}, planned, nil, nil, before)
	local after = Model.Plan(world, visitor, { [10] = true }, {}, planned, nil, nil, before)
	check(Keys(after, "zone:1"):find("town:Far", 1, true), "the new pickup is routed: " .. Keys(after, "zone:1"))
end

-- A pinned quest never gives way to the committed order: it is routed though no order of the committed stops fits it.
do
	local function Quest(hub, giverX, objectiveX)
		local giver = { map = 1, x = giverX, y = 0.5, hub = hub, name = hub }
		return {
			title = hub,
			level = 18,
			min = 10,
			side = 2,
			zone = 1,
			xp = 1000,
			start = giver,
			finish = giver,
			elite = true,
			obj = { { 0, objectiveX * 1000, 500, 10 } },
			need = { [0] = 5 },
		}
	end
	local world = {
		quests = { Quest("1:7", 0.2, 0.25), Quest("1:7", 0.2, 0.22), Quest("1:8", 0.5, 0.55) },
		maps = { { name = "Zone", continent = 0, cx = 0, cy = 0, sx = 1000, sy = 1000 } },
		zones = { { name = "Zone", min = 10, max = 25 } },
		continents = { [0] = { x = 0, y = 0 } },
		towns = {
			{
				{ area = 7, cx = 0.2, cy = 0.5, x0 = 0.15, x1 = 0.21, y0 = 0.4, y1 = 0.6 },
				{ area = 8, cx = 0.5, cy = 0.5, x0 = 0.45, x1 = 0.54, y0 = 0.4, y1 = 0.6 },
			},
		},
	}
	world.quests[3].pre = { 10 }
	local visitor = { level = 18, maxLevel = 60, side = 2, raceBit = 2, classBit = 1, map = 1, x = 0.2, y = 0.5 }
	visitor.logMax = 1
	local planned = { quests = true, skipped = {}, pinned = {}, journey = "zone:1", optimisedRoute = true }
	local before = Model.Plan(world, visitor, {}, {}, planned)
	before = Model.Plan(world, visitor, {}, {}, planned, nil, nil, before)
	visitor.logMax, visitor.x, planned.pinned[3] = 2, 0.5, true
	local after = Model.Plan(world, visitor, { [10] = true }, {}, planned, nil, nil, before)
	after = Model.Plan(world, visitor, { [10] = true }, {}, planned, nil, nil, after)
	check(Keys(after, "zone:1"):find("town:1:8", 1, true), "the pinned quest is routed: " .. Keys(after, "zone:1"))
end

if failures > 0 then
	error(failures .. " failure(s)")
end
print("lap_picked_spec: ok")
