-- Run from the repository root: luajit tests/route_order_spec.lua
-- The route order setting (docs/design.md §4.1): the default nearest order takes the nearest actionable stop at every
-- step, recomputed from the player, so a far story pickup never jumps ahead of nearer work. The opt-in planned
-- (beta) order still fronts the story's chapter. A quest's pickup precedes its own objectives, and its hand-in
-- follows them, in both orders.
local ns = {}
dofile("tests/harness.lua").model(ns)
local Model = ns.Model
local checks = 0

local function equal(actual, expected, label)
	checks = checks + 1
	assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

-- A quest whose objective sits beside `x` on map 1, started and finished in `hub`'s town.
local function quest(x, hub)
	return {
		title = "Quest",
		level = 18,
		min = 10,
		side = 2,
		zone = 1,
		xp = 1000,
		start = { map = 1, x = x, y = 0.5, name = "Giver", hub = hub },
		finish = { map = 1, x = x, y = 0.5, name = "Giver", hub = hub },
		obj = { { 0, x * 1000, 500, 10 } },
		need = { [0] = 5 },
	}
end

local data = {
	quests = {},
	zones = { [1] = { name = "Zone", min = 10, max = 25 } },
	maps = { [1] = { name = "Zone", continent = 0, cx = 0, cy = 0, sx = 1000, sy = 1000 } },
	continents = { [0] = { x = 0, y = 0 } },
	hubs = { [5] = { name = "Far Town" }, [6] = { name = "Near Town" } },
}
-- The story: a proven chain 1 > 2, its pickup in a far town, its work beside that town.
data.quests[1] = quest(0.9, 5)
data.quests[2] = quest(0.92, 5)
data.quests[1].next, data.quests[2].pre = 2, { 1 }
-- Work already in the log, its objective beside the player: the nearer thing to do.
data.quests[10] = quest(0.52, 6)

local player = { level = 18, maxLevel = 60, side = 2, raceBit = 2, classBit = 64, map = 1, x = 0.5, y = 0.5 }
local log = {
	[10] = {
		id = 10,
		title = "In progress",
		level = 18,
		complete = false,
		objectives = { { type = "monster", done = false, have = 0, need = 5 } },
	},
}

local function route(planned)
	local prefs = { quests = true, dungeons = false, skipped = {}, journey = "zone:1", optimisedRoute = planned }
	return Model.Plan(data, player, {}, log, prefs)
end

-- The 1-based place of `key` in the chosen card's steps, or nil when it is not drawn.
local function nth(steps, key)
	for index, step in ipairs(steps) do
		if step.key == key then
			return index
		end
	end
	return nil
end

local nearest = route(false)
local planned = route(true)
equal(nearest.journey, "zone:1", "nearest: the chosen card")
equal(planned.journey, "zone:1", "planned: the chosen card")

-- The player moves toward a giver while still within the held area's margin.
-- With the log full, dropping the pickup makes the area the first visit again.
do
	local offer, work = quest(0.72, 6), quest(0.74, 5)
	local world = {
		quests = { [1] = offer, [10] = work },
		maps = data.maps,
		zones = data.zones,
		hubs = data.hubs,
		continents = data.continents,
	}
	local walker =
		{ level = 18, maxLevel = 60, side = 2, raceBit = 2, classBit = 64, map = 1, x = 0.74, y = 0.5, logMax = 1 }
	local prefs = { quests = true, skipped = {}, journey = "zone:1" }
	local before = Model.Plan(world, walker, {}, log, prefs)
	walker.x = 0.69
	local rebuilt = Model.Plan(
		world,
		walker,
		{},
		log,
		prefs,
		nil,
		nil,
		before,
		{ held = { key = before.steps[1].key, work = {} } }
	)
	equal(rebuilt.steps[1].key, "area:10:0", "full log: the held area leads after the pickup drops")
	equal(rebuilt.steps[1].here, true, "full log: the player stands in the final head")
	equal(rebuilt.here, rebuilt.steps[1].key, "full log: the next build keeps the area's margin")
end

-- Finishing quest 5 already closes the later offer of quest 1. Bringing carried work
-- or an unrelated urgent hand-in to the front still allows the same pickups.
do
	local world = {
		quests = { [1] = quest(0.92, 6), [5] = quest(0.55, 5), [20] = quest(0.52, 7) },
		maps = data.maps,
		zones = data.zones,
		hubs = { [5] = data.hubs[5], [6] = data.hubs[6], [7] = { name = "Return Town" } },
		continents = data.continents,
	}
	world.quests[1].availableUntilCompleted = 5
	local walker = { level = 18, maxLevel = 60, side = 2, map = 1, x = 0.52, y = 0.5, logMax = 2 }
	local carried = { [20] = { id = 20, level = 18, objectives = log[10].objectives } }
	local prefs = { quests = true, skipped = {}, journey = "zone:1", optimisedRoute = true }
	local work = Model.Plan(world, walker, {}, carried, prefs)
	equal(work.steps[1].key, "area:20:0", "unrelated cutoff: the carried objective underfoot leads")
	equal(work.steps[1].here, true, "unrelated cutoff: the player stands in the leading area")

	world.quests[21] = quest(0.95, 7)
	carried[21] = { id = 21, level = 18, complete = true, objectives = {}, expiring = true }
	walker.logMax = 3
	local urgent = Model.Plan(world, walker, {}, carried, prefs)
	equal(urgent.steps[1].key, "turnin:21", "unrelated cutoff: the urgent hand-in leads")
end

-- The town has two givers, but the one beside the player loses its pickup to the
-- log cap. The remaining giver is far away and cannot take priority over local work.
do
	local world = {
		quests = { [1] = quest(0.68, 5), [4] = quest(0.78, 5), [20] = quest(0.79, 5) },
		maps = data.maps,
		zones = data.zones,
		hubs = data.hubs,
		continents = data.continents,
	}
	world.quests[1].obj, world.quests[1].need = nil, nil
	local walker = { level = 18, maxLevel = 60, side = 2, map = 1, x = 0.78, y = 0.5, logMax = 2 }
	local carried = { [20] = { id = 20, level = 18, objectives = log[10].objectives } }
	local plan = Model.Plan(world, walker, {}, carried, { quests = true, skipped = {}, journey = "zone:1" })
	equal(plan.steps[1].key, "area:20:0", "one slot: a trimmed nearby pickup cannot front a distant giver")
	equal(plan.steps[1].here, true, "one slot: the carried work beside the player leads")
	local visit = plan.steps[nth(plan.steps, "town:5")]
	equal(table.concat(visit.pickups, ","), "1", "one slot: the town offers only the distant pickup")
end

local function area10(card)
	for _, step in ipairs(card.steps) do
		if step.key:find("^area:10:", 1) then
			return step.key
		end
	end
end

-- The nearer in-progress objective leads the nearest order; the far chapter pickup does not jump ahead of it.
local inProgress, farTown = area10(nearest), "town:5"
equal(inProgress ~= nil, true, "nearest: the in-progress objective is on the route")
equal(nth(nearest.steps, inProgress) < nth(nearest.steps, farTown), true, "nearest: nearer work before the far pickup")
-- The planned order still fronts the chapter's pickup.
equal(nth(planned.steps, farTown) < nth(planned.steps, inProgress), true, "planned: the chapter pickup leads")

-- In both orders a quest's pickup precedes its own objective, and its hand-in follows.
for _, case in ipairs({ { "nearest", nearest }, { "planned", planned } }) do
	local name, drawn = case[1], case[2]
	local pickup, objective, handin =
		nth(drawn.steps, farTown), nth(drawn.steps, "area:1:0"), nth(drawn.steps, "town:5:2")
	equal(pickup ~= nil and objective ~= nil, true, name .. ": the chapter's pickup and objective are drawn")
	equal(pickup < objective, true, name .. ": the pickup precedes its objective")
	equal(handin ~= nil and handin > objective, true, name .. ": the hand-in follows the objective")
end

-- The chapter frames the card in both orders, even when the nearest order places the pickup past the shown steps.
equal(nearest.journeys[1].subline, "Chapter 1 of 2", "nearest: the card still tells its chapter")
equal(planned.journeys[1].subline, "Chapter 1 of 2", "planned: the card tells its chapter")

-- Picking up a quest before its cutoff is legal, including when the closing quest is ready in the log.
-- A matching client waypoint makes the closer a town hand-in, and otherwise it is a standalone turn-in.
data.quests[1].availableUntilCompleted = 10
data.quests[10].finish.hub = "1:0"
log[10].complete = true
equal(nth(route(true).steps, farTown), 1, "planned: pick up the chapter before the closing hand-in")
log[10].expiring = true
equal(nth(route(true).steps, farTown), 1, "planned: moving an urgent hand-in must preserve the earlier pickup")
log[10].expiring = nil
local laterPickups, previewPickups = {}, {}
for _, waypoint in ipairs({ false, true }) do
	if waypoint then
		log[10].map, log[10].x, log[10].y = 1, 0.52, 0.5
	end
	local steps = route(false).steps
	local closer = waypoint and "town:1:0" or "turnin:10"
	equal(steps[1].key, closer, "nearest: the closing hand-in comes first")
	if nth(steps, farTown) then
		laterPickups[#laterPickups + 1] = closer
	end
	local ready = waypoint and { [10] = data.quests[10].finish } or {}
	local preview = ns.Planner.Journeys.Carry(data, player, {}, log, ready, { quests = true, skipped = {} }, nil, { 1 })
	equal(preview.steps[1].key, closer, "carry preview: the closing hand-in comes first")
	if nth(preview.steps, farTown) then
		previewPickups[#previewPickups + 1] = closer
	end
end
equal(table.concat(laterPickups, ", "), "", "no chapter pickup after a closing hand-in")
equal(table.concat(previewPickups, ", "), "", "carry preview drops the added pickup after a closing hand-in")

-- One slot and two pickups in one town. Fronting the urgent hand-in trades quest 1
-- for quest 2, keeping the count but losing the chance to do quest 1.
do
	local world = {
		quests = { [1] = quest(0.50, 5), [2] = quest(0.50, 5), [10] = quest(0.90, 6) },
		maps = data.maps,
		zones = data.zones,
		hubs = data.hubs,
		continents = data.continents,
	}
	world.quests[1].availableUntilCompleted = 10
	local walker = { level = 18, maxLevel = 60, side = 2, map = 1, x = 0.50, y = 0.5, logMax = 2 }
	local carried = { [10] = { id = 10, level = 18, complete = true, objectives = {}, expiring = true } }
	local prefs = { quests = true, skipped = {}, journey = "zone:1", optimisedRoute = true }
	local steps = Model.Plan(world, walker, {}, carried, prefs).steps
	equal(steps[1].key, "town:5", "one slot: the pickup precedes its closing urgent hand-in")
	equal(steps[1].pickups[1], 1, "one slot: the original pickup survives")
end

-- A calling card joins unrelated ready hand-ins to towns it visits for class pickups.
local callingData = {
	maps = data.maps,
	zones = data.zones,
	hubs = data.hubs,
	continents = data.continents,
	quests = { [1] = quest(0.52, "1:0"), [10] = data.quests[10] },
}
callingData.quests[1].classes, callingData.quests[1].availableUntilCompleted = player.classBit, 10
local calling = Model.Plan(callingData, player, {}, log, { quests = true, skipped = {}, journey = "calling" })
equal(calling.journey, "calling", "calling: chosen class quest route")
equal(calling.steps[1].handins[1], 10, "calling: joins the unrelated hand-in to the class quest town")
equal(#calling.steps[1].pickups, 0, "calling: the joined hand-in closes the pickup in that visit")
equal(#calling.steps, 1, "calling: no objective or hand-in for the closed pickup")

-- A joined hand-in closes the first class pickup. The available slot goes to the second in either view.
local pair = {
	maps = data.maps,
	zones = data.zones,
	hubs = data.hubs,
	continents = data.continents,
	quests = { [1] = callingData.quests[1], [2] = quest(0.52, "1:0"), [10] = callingData.quests[10] },
}
pair.quests[2].classes = player.classBit
player.logMax = 2
for _, selected in ipairs({ "carry", "calling" }) do
	local result = Model.Plan(pair, player, {}, log, { quests = true, skipped = {}, journey = selected })
	local offers
	for _, card in ipairs(result.journeys) do
		if card.key == "calling" then
			offers = table.concat(card.steps[1].pickups, ",")
		end
	end
	equal(offers, "2", selected .. ": the calling visit keeps the legal class pickup")
end
player.logMax = nil

-- After the carried objective, the town first offers quest 1 and then takes quest 10.
-- Combining those visits moves the hand-in ahead of the pickup it closes.
local function townRoute(quests, carried, skipped)
	local towns =
		{ maps = data.maps, zones = data.zones, hubs = data.hubs, continents = data.continents, quests = quests }
	return Model.Plan(towns, player, {}, carried, { quests = true, skipped = skipped or {}, journey = "zone:1" })
end
local pickup, closer = quest(0.52, 6), quest(0.52, 6)
pickup.availableUntilCompleted, pickup.finish = 10, quest(0.89, 5).finish
pickup.obj, pickup.need = nil, nil
closer.obj[1][2] = 500
local split = townRoute({ [1] = pickup, [10] = closer }, {
	[10] = { id = 10, level = 18, objectives = { { type = "monster", have = 0, need = 5 } } },
})
equal(split.steps[2].pickups[1], 1, "same town: pickup survives before its closing return")
equal(split.steps[3].handins[1], 10, "same town: the closing return stays separate")

-- A skipped second visit never hands in quest 10, leaving the pickup in the next town open.
local far, near = quest(0.9, 5), quest(0.51, 6)
far.availableUntilCompleted, far.obj, far.need = 10, nil, nil
near.obj, near.need = nil, nil
local offers = { [1] = far, [10] = near }
equal(nth(townRoute(offers, {}).steps, "town:5"), nil, "taking the return closes the later pickup")
local skipped = townRoute(offers, {}, { ["town:6:2"] = true })
equal(skipped.steps[2] and skipped.steps[2].pickups[1], 1, "skipping the return leaves the later pickup open")

-- Walking beside the pickup town cannot move its visit before the hand-in that frees its slot.
do
	local towns = {
		maps = data.maps,
		hubs = data.hubs,
		continents = data.continents,
		quests = { [1] = quest(0.50, 6), [10] = quest(0.51, 5) },
	}
	for _, q in pairs(towns.quests) do
		q.obj, q.need = nil, nil
	end
	local walker = { level = 18, maxLevel = 60, side = 2, map = 1, x = 0.51, y = 0.5, logMax = 1 }
	local carried = { [10] = { id = 10, level = 18, complete = true, objectives = {} } }
	local prefs = { quests = true, skipped = {}, optimisedRoute = true }
	local state = ns.Planner.State
	local previous = state.committedOrders
	state.committedOrders = {}
	local function walk()
		local stops, candidates = {}, {}
		ns.Planner.Steps.Visit(stops, candidates, towns.quests[10].finish, "handins", 10)
		ns.Planner.Steps.Visit(stops, candidates, towns.quests[1].start, "pickups", 1)
		return ns.Planner.Laps.Laps(
			towns,
			walker,
			{},
			carried,
			candidates,
			{ areas = {}, anchors = {} },
			prefs,
			nil,
			nil,
			nil,
			"carry"
		)
	end
	for _, x in ipairs({ 0.51, 0.50 }) do
		walker.x = x
		local steps = walk()
		equal(steps[1].handins[1], 10, "full log: hand in the carried quest first")
		equal(steps[2] and steps[2].pickups[1], 1, "full log: retain pickup after walking beside its giver")
		equal(steps[3].handins[1], 1, "full log: return with the new quest")
	end
	state.committedOrders = previous
end

-- Replacement Phial (3375) stops being available when Restoring the Necklace (2361) is handed in.
-- Another dungeon quest keeps the entrance on the card while the remaining pickup count changes.
local dungeonData = {
	maps = data.maps,
	zones = data.zones,
	hubs = data.hubs,
	continents = data.continents,
	instances = { [70] = { name = "Uldaman" } },
	quests = { [3375] = quest(0.52, 6), [20] = quest(0.52, 6) },
}
local phial, held = dungeonData.quests[3375], dungeonData.quests[20]
phial.dungeon, phial.availableUntilCompleted, phial.repeatable = 70, 2361, true
held.dungeon, held.obj, held.need = 70, nil, nil
local dungeonLog = { [20] = { id = 20, title = "Held dungeon quest", level = 18, objectives = {} } }
local function dungeonCard(done)
	local plan = Model.Plan(
		dungeonData,
		player,
		done,
		dungeonLog,
		{ quests = true, dungeons = true, skipped = {}, journey = "dungeon:70" },
		nil,
		nil,
		nil,
		{ dungeonEntrances = { [70] = { map = 1, x = 0.6, y = 0.5 } } }
	)
	for _, card in ipairs(plan.journeys) do
		if card.key == "dungeon:70" then
			return card
		end
	end
end
local before, after = dungeonCard({}), dungeonCard({ [2361] = true })
equal(before.steps[#before.steps].reason, "1 dungeon quest is still to pick up", "dungeon: phial is still available")
equal(after.steps[#after.steps].reason, ns.L.QUESTS_IN_PROGRESS, "dungeon: no pickup left after the phial closes")
equal(after.count, ns.L.DUNGEON_QUESTS_ONE, "dungeon: the total excludes the closed phial")
dungeonLog[3375] = { id = 3375, title = "Replacement Phial", level = 18, objectives = {} }
equal(dungeonCard({ [2361] = true }).count, ns.L.DUNGEON_QUESTS:format(2), "dungeon: a phial already in the log counts")

-- The setting wiring: absent is the default nearest order; the opt-in flag is the planned (beta) order.
do
	local plain = dofile("tests/harness.lua").load({})
	equal(plain.ns.Setting("optimisedRoute"), false, "setting: default off")
	equal(plain.ns.Prefs().optimisedRoute, false, "setting: the planner reads nearest")
	local opted = dofile("tests/harness.lua").load({ planned = true })
	equal(opted.ns.Setting("optimisedRoute"), true, "setting: opt-in on")
	equal(opted.ns.Prefs().optimisedRoute, true, "setting: the planner reads planned")
end

print(("route_order_spec: %d checks passed"):format(checks))
