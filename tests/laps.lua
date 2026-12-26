-- Shared setup and checks for tests/laps_spec.lua and tests/laps_seed_*_spec.lua.
-- The lap route's invariants (docs/design.md §4.2) on random characters over the real data: each stands at a random
-- quest giver near their level, with an older history done and a random log under a random log limit. Every card they
-- are offered, chosen, is walked in order as a player would play it: a new quest's objectives never before its pickup,
-- a hand-in only once its objectives are done, the log never past its limit, one quest of an exclusive group at most,
-- and every step on a point the data has.
local ns = {}
ns.Data = dofile("tests/harness.lua").data()
dofile("tests/harness.lua").model(ns)
local Model, data = ns.Model, ns.Data
local CHARACTERS = 150
local override = tonumber(os.getenv("AGF_LAPS_SEED"))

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

local function Seed(seed)
	math.randomseed(seed)
	for character = 1, CHARACTERS do
		Play(seed, character)
	end
end

local function Finish(name)
	for index = 1, math.min(10, #failures) do
		print("  " .. failures[index])
	end
	print(("%s: %d checks, %d failed; %d plans in %.1f s"):format(name, checks, #failures, plans, os.clock() - started))
	print(
		("%s: stability: %d same, %d walked (%d led by where they stand), %d arrived, %d taken up"):format(
			name,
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
end

-- Several sets of characters by default: one seed alone let seed-dependent failures through.
local function Random(seed)
	if override then
		print(("laps_seed_%d_spec: skipped while AGF_LAPS_SEED is set"):format(seed))
		return
	end
	Seed(seed)
	Finish(("laps_spec seed %d"):format(seed))
end

return {
	Seed = Seed,
	Random = Random,
	override = override,
	Walk = Walk,
	check = check,
	Finish = Finish,
	data = data,
	Model = Model,
}
