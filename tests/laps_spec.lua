-- Run from the repository root: luajit tests/laps_spec.lua
-- The lap route's invariants (docs/design.md §4.2) on random characters over the real data: each stands at a random
-- quest giver near their level, with an older history done and a random log under a random log limit. Every card they
-- are offered, chosen, is walked in order as a player would play it: a new quest's objectives never before its pickup,
-- a hand-in only once its objectives are done, the log never past its limit, one quest of an exclusive group at most,
-- and every step on a point the data has, for several seeds of characters; AGF_LAPS_SEED runs one seed alone.
local ns = {}
ns.Data = dofile("tests/harness.lua").data()
dofile("tests/harness.lua").model(ns)
local Model, data = ns.Model, ns.Data
-- Several sets of characters by default: one seed alone let seed-dependent failures through.
local SEEDS, CHARACTERS = { tonumber(os.getenv("AGF_LAPS_SEED")) }, 150
if #SEEDS == 0 then
	SEEDS = { 4, 2, 3, 5, 6, 9, 12, 99 }
end

-- A step's point is a place the data has, or where the player enters an area the data has (tests/harness.lua).
local Placed, Key = dofile("tests/harness.lua").placement(data, Model)

local givers, groups, directed = {}, {}, {}
for id, quest in pairs(data.quests) do
	if quest.start and quest.start.hub and quest.side ~= 3 and not quest.dungeon and not quest.raid then
		givers[#givers + 1] = id
	end
	if quest.group then
		groups[quest.group] = groups[quest.group] or {}
		table.insert(groups[quest.group], id)
		if quest.closedBy then
			directed[quest.group] = true
		end
	end
end
table.sort(givers)

local checks, failures = 0, {}
local function check(ok, text)
	checks = checks + 1
	if not ok then
		failures[#failures + 1] = text
	end
end

-- A random character at a random giver of one side: level about the quest's, the quests five or more levels below
-- mostly done, and a log of quests they could take, some finished, within a random limit.
local function Character()
	local at = data.quests[givers[math.random(#givers)]]
	local side = at.side
	local level = math.max(1, math.min(60, at.level + math.random(-2, 1)))
	local player = {
		level = level,
		maxLevel = 60,
		side = side,
		raceBit = side == 1 and 1 or 2,
		classBit = 2 ^ (math.random(1, 9) - 1),
		map = at.start.map,
		x = at.start.x,
		y = at.start.y,
		logMax = math.random(4, 25),
	}
	local completed, log = {}, {}
	local ids = {}
	for id in pairs(data.quests) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local quest = data.quests[id]
		if quest.level <= level - 5 and math.random() < 0.8 and Model.Eligible(data, player, completed, log, id) then
			completed[id] = true
		end
	end
	local size = math.random(0, player.logMax)
	local held = 0
	for _, id in ipairs(ids) do
		local quest = data.quests[id]
		if
			held < size
			and quest.zone == player.map
			and math.random() < 0.3
			and not Model.IsGray(quest.level, level)
			and Model.Eligible(data, player, completed, log, id)
		then
			local done = math.random() < 0.4
			local entry = { id = id, title = quest.title, level = quest.level, complete = done }
			if done and quest.finish then
				entry.map, entry.x, entry.y = quest.finish.map, quest.finish.x, quest.finish.y
			end
			log[id], held = entry, held + 1
		end
	end
	return player, completed, log, held
end

-- Walks `steps` in order as the player would.
local function Walk(where, steps, player, completed, log, held)
	local picked, worked, handed, count = {}, {}, {}, held
	local later = {}
	for index, step in ipairs(steps) do
		for _, objective in ipairs(step.objectives or {}) do
			later[objective.id] = index
		end
	end
	for index, step in ipairs(steps) do
		local label = ("%s, step %d %s"):format(where, index, step.key)
		check(Placed(step), label .. ": a point the data has")
		for _, id in ipairs(step.kind == "town" and step.handins or {}) do
			local entry = log[id]
			check(entry or picked[id], label .. ": hands in " .. id .. ", carried or picked up")
			check((later[id] or 0) < index, label .. ": hands in " .. id .. " after all its objectives")
			if not (entry and entry.complete) then
				local slots = 0
				for _ in pairs(data.quests[id].need or {}) do
					slots = slots + 1
				end
				check((worked[id] or 0) == slots, label .. ": " .. id .. " done before")
			end
			check(not handed[id], label .. ": hands in " .. id .. " once")
			handed[id], count = true, count - 1
		end
		for _, id in ipairs(step.kind == "turnin" and step.quests or {}) do
			check(log[id] and log[id].complete, label .. ": a turn-in of a finished quest")
			handed[id], count = true, count - 1
		end
		for _, id in ipairs(step.pickups or {}) do
			check(not log[id] and not picked[id], label .. ": picks " .. id .. " up once")
			local quest = data.quests[id]
			if quest.availableUntilCompleted then
				check(
					not (completed[quest.availableUntilCompleted] or handed[quest.availableUntilCompleted]),
					label .. ": picks up " .. id .. " before its closing hand-in"
				)
			end
			for _, other in ipairs(groups[quest.group] or {}) do
				if not directed[quest.group] then
					check(
						other == id or not (completed[other] or log[other] or picked[other]),
						label .. ": " .. id .. " is the only one of its group"
					)
				else
					for _, closer in ipairs(quest.closedBy or {}) do
						check(
							closer ~= other or not (completed[other] or log[other] or picked[other]),
							label .. ": " .. id .. " is not picked after its closer " .. other
						)
					end
				end
			end
			picked[id], count = true, count + 1
			check(count <= player.logMax, ("%s: the log at %d of %d"):format(label, count, player.logMax))
		end
		if step.kind == "area" or step.kind == "dungeon" then
			for _, objective in ipairs(step.objectives or {}) do
				local id = objective.id
				check(log[id] or picked[id], label .. ": " .. id .. "'s objective after its pickup")
				worked[id] = (worked[id] or 0) + 1
			end
		end
	end
end

-- The card's keys in order.
local function Keys(route, key)
	local keys = {}
	for _, journey in ipairs(route.journeys) do
		for _, step in ipairs(journey.key == key and journey.steps or {}) do
			keys[#keys + 1] = step.key
		end
	end
	return table.concat(keys, " ")
end

-- Whether the player stands where step 1 is, which leads whatever the committed order (docs/design.md §4.2): a town
-- with a pickup or ready hand-in within 60 yd, else an open area's ring.
local function Standing(player, route, log)
	local head = route.steps[1]
	if head and head.kind ~= "area" and not head.returns then
		-- A giver can be beside the player across a town overlay boundary. The town is beside them when a giver with a
		-- pickup or a ready hand-in is: its point is the giver the arrow keeps (Model.TownArrow), which can be another.
		local distance
		local function Near(place)
			local yards = place and Model.Yards(data, player, place)
			if yards and (not distance or yards < distance) then
				distance = yards
			end
		end
		for _, id in ipairs(head.pickups or {}) do
			Near(head.spots and head.spots[id] or head)
		end
		for _, id in ipairs(Model.Handins(head)) do
			if log[id] and log[id].complete then
				Near(head.spots and head.spots[id] or head)
			end
		end
		if distance and distance <= 60 then
			return true
		end
	end
	return head ~= nil and Model.Here(data, player, route.steps) == 1
end

-- Stability (docs/design.md §4.2) on the chosen card: a rebuild with nothing changed gives the same route; one
-- after the player walked to a later step, or took up a quest the route does not hold, keeps step 1 unless the player
-- stands where another leads; and each such route still walks in order. A later step on another continent is an
-- arrival instead: the committed order has no say there.
local stable = { same = 0, walked = 0, added = 0, fronted = 0, arrived = 0 }
local function Stability(where, player, completed, log, held, prefs)
	local first = Model.Plan(data, player, completed, log, prefs)
	local key = first.journey
	if not (key and first.steps[2]) then
		return
	end
	-- The first build commits an order; a rebuild keeps its step 1 and may only settle what the order left out (a
	-- visit back past the step limit), and from then on every rebuild with nothing changed is the same route.
	local again = Model.Plan(data, player, completed, log, prefs, nil, nil, first)
	local head = first.steps[1].key
	check(again.steps[1] and again.steps[1].key == head, where .. ": the first rebuild keeps step 1")
	local third = Model.Plan(data, player, completed, log, prefs, nil, nil, again)
	check(Keys(third, key) == Keys(again, key), where .. ": a rebuild with nothing changed keeps the route")
	stable.same = stable.same + (Keys(again, key) == Keys(first, key) and 1 or 0)
	-- Walked to a later step's point.
	local to = first.steps[math.random(2, #first.steps)]
	local moved = { map = to.map, x = to.x, y = to.y }
	for name, value in pairs(player) do
		moved[name] = moved[name] or value
	end
	local walked = Model.Plan(data, moved, completed, log, prefs, nil, nil, again)
	if walked.journey == key and walked.steps[1] then
		if data.maps[to.map].continent ~= data.maps[player.map].continent then
			check(walked.arrived, where .. ": walked to " .. to.key .. " across the sea, arrived")
			stable.arrived = stable.arrived + 1
		else
			local fronted = Standing(moved, walked, log)
			check(walked.steps[1].key == head or fronted, where .. ": walked to " .. to.key .. ", step 1 holds")
			stable.walked, stable.fronted = stable.walked + 1, stable.fronted + (fronted and 1 or 0)
		end
		Walk(where .. " walked", walked.steps, moved, completed, log, held)
	end
	-- A quest of the zone the route holds nowhere, taken up while the log has room for it and every pickup on the
	-- route, so the log's limit changes nothing.
	-- Nor the quest a breadcrumb on the route leads to, which takes the breadcrumb off it.
	local on, picks = {}, 0
	for _, journey in ipairs(first.journeys) do
		for _, step in ipairs(journey.steps) do
			for _, id in ipairs(step.quests) do
				on[id] = true
				on[data.quests[id].breadcrumb or id] = true
			end
		end
	end
	for _, step in ipairs(again.steps) do
		picks = picks + #(step.pickups or {})
	end
	local extra
	for id, quest in pairs(data.quests) do
		if
			not on[id]
			and not log[id]
			and quest.zone == player.map
			and quest.obj
			and (not extra or id < extra)
			and Model.Eligible(data, player, completed, log, id)
		then
			extra = id
		end
	end
	if extra and held + picks < (player.logMax or math.huge) then
		log[extra] =
			{ id = extra, title = data.quests[extra].title, level = data.quests[extra].level, complete = false }
		local added = Model.Plan(data, player, completed, log, prefs, nil, nil, again)
		if added.journey == key and added.steps[1] then
			check(
				added.steps[1].key == head or Standing(player, added, log),
				where .. ": took up " .. extra .. ", step 1 holds"
			)
			stable.added = stable.added + 1
			Walk(where .. " took up " .. extra, added.steps, player, completed, log, held + 1)
		end
		log[extra] = nil
	end
end

local plans, started = 0, os.clock()
local function Play(seed, character)
	local player, completed, log, held = Character()
	local prefs = { quests = true, dungeons = false, skipped = {}, optimisedRoute = true }
	local route = Model.Plan(data, player, completed, log, prefs)
	plans = plans + 1
	local where = ("seed %d, character %d (level %d at %s)"):format(
		seed,
		character,
		player.level,
		Key(player.map, player.x, player.y)
	)
	if route.journeys[1] then
		Walk(where .. " card 1", route.journeys[1].steps, player, completed, log, held)
	end
	for _, journey in ipairs(route.journeys) do
		prefs.journey = journey.key
		local chosen = Model.Plan(data, player, completed, log, prefs)
		plans = plans + 1
		for _, card in ipairs(chosen.journeys) do
			if card.key == journey.key then
				Walk(where .. " " .. card.key, card.steps, player, completed, log, held)
			end
		end
	end
	prefs.journey = nil
	Stability(where, player, completed, log, held, prefs)
	plans = plans + 4
end
for _, seed in ipairs(SEEDS) do
	math.randomseed(seed)
	for character = 1, CHARACTERS do
		Play(seed, character)
	end
end

-- A short lap still shows the next town's pickups: a human at Raven Hill, Duskwood, with Wolves at Our Heels (226)
-- under way, Jitters' Growling Gut (5) finished and 28 quests from Westfall and Redridge carried, gets Watcher Dodds's
-- Eight-Legged Menaces (245) after the lap back to Lars, and the log's 30 of 40 leave it room.
do
	local carried = {}
	for id, quest in pairs(data.quests) do
		if
			(quest.side == 1 or quest.side == 3)
			and (quest.zone == 1433 or quest.zone == 1436)
			and quest.level >= 14
			and quest.level <= 22
			and quest.start
			and not quest.elite
		then
			carried[#carried + 1] = id
		end
	end
	table.sort(carried)
	for _, level in ipairs({ 19, 20 }) do
		local player = {
			level = level,
			maxLevel = 60,
			side = 1,
			raceBit = 1,
			classBit = 1,
			map = 1431,
			x = 0.162,
			y = 0.365,
			logMax = 40,
		}
		local log, completed = {}, {}
		for index = 1, 28 do
			local id = carried[index]
			log[id] = { id = id, title = data.quests[id].title, level = data.quests[id].level, complete = false }
		end
		log[226] = { id = 226, title = data.quests[226].title, level = data.quests[226].level, complete = false }
		log[5] = { id = 5, title = data.quests[5].title, level = data.quests[5].level, complete = true }
		local done = { [1426] = true, [1429] = true, [1432] = true, [1433] = true, [1436] = true }
		for id, quest in pairs(data.quests) do
			if (quest.side == 1 or quest.side == 3) and done[quest.zone] and not log[id] then
				completed[id] = true
			end
		end
		local prefs = { quests = true, dungeons = false, skipped = {}, journey = "zone:1431", optimisedRoute = true }
		local where = ("Raven Hill at level %d"):format(level)
		local steps
		for _, journey in ipairs(Model.Plan(data, player, completed, log, prefs).journeys) do
			steps = journey.key == prefs.journey and journey.steps or steps
		end
		check(steps ~= nil, where .. ": the Duskwood card")
		local handed, picked = nil, nil
		for index, step in ipairs(steps or {}) do
			for _, id in ipairs(step.handins or {}) do
				handed = id == 226 and index or handed
			end
			for _, id in ipairs(step.pickups or {}) do
				picked = id == 245 and index or picked
			end
		end
		check(handed ~= nil, where .. ": the lap under way hands in Wolves at Our Heels")
		check(picked ~= nil and picked > (handed or 0), where .. ": Eight-Legged Menaces after it")
		Walk(where, steps or {}, player, completed, log, 30)
	end
end

-- Standing in the worgs' ground north of Raven Hill with Wolves at Our Heels (226) under way and Jitters' Growling Gut
-- (5) ready at Chef Grual in Darkshire, the lap goes on from the area to Lars, west, who takes the wolves: not east to
-- Darkshire and back across the zone first (cjber's route, 2026-09-25). Darkshire's hand-in waits for a lap that
-- passes it.
do
	local player = {
		level = 19,
		maxLevel = 60,
		side = 1,
		raceBit = 4,
		classBit = 64,
		map = 1431,
		x = 0.305,
		y = 0.256,
		logMax = 20,
	}
	local log, completed = {}, {}
	for _, id in ipairs({ 226, 991, 1008, 1054, 971, 1275 }) do
		log[id] = { id = id, title = data.quests[id].title, level = data.quests[id].level, complete = false }
	end
	log[5] = { id = 5, title = data.quests[5].title, level = data.quests[5].level, complete = true }
	log[5].map, log[5].x, log[5].y = 1431, 0.7375, 0.4348
	local done = { [1426] = true, [1429] = true, [1432] = true, [1433] = true, [1436] = true, [1439] = true }
	for id, quest in pairs(data.quests) do
		if (quest.side == 1 or quest.side == 3) and done[quest.zone] and not log[id] then
			completed[id] = true
		end
	end
	local prefs = { quests = true, dungeons = false, skipped = {}, journey = "zone:1431", optimisedRoute = true }
	local steps
	for _, journey in ipairs(Model.Plan(data, player, completed, log, prefs).journeys) do
		steps = journey.key == prefs.journey and journey.steps or steps
	end
	local where = "in the worgs' ground"
	check(steps ~= nil and steps[1].key == "area:226:0" and steps[1].here == true, where .. ": the area leads")
	local lars, darkshire
	for index, step in ipairs(steps or {}) do
		lars = lars or (step.key == "town:1431:1097" and index or nil)
		darkshire = darkshire or (step.key == "town:1431:42" and index or nil)
	end
	check(lars == 3, where .. ": Lars takes the wolves next")
	check(not darkshire or (lars and darkshire > lars), where .. ": Darkshire only after Lars")
end

-- A carried quest is handed in only once the route can place and work every objective it needs. Raene's Cleansing
-- (1046) has two need slots and the data places only the first, so Astranaar's return visit advertised two hand-ins
-- while only the picked-up quest could ever be ready. The full build leaves 1046 to the log, where finishing it makes
-- it a ready hand-in (docs/design.md §4.2).
do
	local characters = dofile("tests/fixtures/characters.lua")
	local player, completed, log, prefs = characters.Resolve(data, characters.list[1])
	player.map, player.x, player.y = 1440, 1.0, 1.0
	prefs.journey = "zone:1440"
	log[1046] = { id = 1046, title = data.quests[1046].title, level = data.quests[1046].level, complete = false }
	local steps
	for _, journey in ipairs(Model.Plan(data, player, completed, log, prefs).journeys) do
		steps = journey.key == prefs.journey and journey.steps or steps
	end
	local where = "Raene's Cleansing, half placed"
	local slots, placed = 0, {}
	for _ in pairs(data.quests[1046].need) do
		slots = slots + 1
	end
	for _, step in ipairs(steps or {}) do
		for _, objective in ipairs(step.objectives or {}) do
			placed[objective.id] = (placed[objective.id] or 0) + 1
		end
	end
	check((placed[1046] or 0) < slots, where .. ": the data places fewer objectives than it needs")
	local handed = nil
	for _, step in ipairs(steps or {}) do
		for _, id in ipairs(step.handins or {}) do
			handed = id == 1046 and step or handed
		end
	end
	check(handed == nil, where .. ": never handed in while the client has it under way")
end

for index = 1, math.min(10, #failures) do
	print("  " .. failures[index])
end
print(("laps_spec: %d checks, %d failed; %d plans in %.1f s"):format(checks, #failures, plans, os.clock() - started))
print(
	("laps_spec: stability: %d same, %d walked (%d led by where they stand), %d arrived, %d taken up"):format(
		stable.same,
		stable.walked,
		stable.fronted,
		stable.arrived,
		stable.added
	)
)
if #failures > 0 then
	os.exit(1)
end
