-- Run from the repository root: luajit tests/laps_spec.lua
-- The lap route's invariants (docs/design.md §4.2) on hand-written fixed cases: Raven Hill, the worgs' ground and
-- Raene's Cleansing. The random characters run in tests/laps_seed_<n>_spec.lua; AGF_LAPS_SEED=7 runs seed 7 here
-- before the fixed cases. Shared setup and checks live in tests/laps.lua.
local laps = dofile("tests/laps.lua")
local Walk, check, data, Model = laps.Walk, laps.check, laps.data, laps.Model
local seed = laps.override
if seed then
	laps.Seed(seed)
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

laps.Finish(seed and ("laps_spec seed %d and fixed cases"):format(seed) or "laps_spec fixed cases")
