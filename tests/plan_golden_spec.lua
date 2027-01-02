-- Run from the repository root: luajit tests/plan_golden_spec.lua
-- Golden routes: each fixed character's journey cards and their steps, written as text in
-- tests/golden/<fixture>.txt, so every model change shows as a reviewable diff. AGF_UPDATE_GOLDEN=1 rewrites them.
local ns = {}
ns.Data = dofile("tests/harness.lua").data()
dofile("tests/harness.lua").model(ns)
local characters = dofile("tests/fixtures/characters.lua")
local Model, data, checks = ns.Model, ns.Data, 0
local update = os.getenv("AGF_UPDATE_GOLDEN") == "1"

local function equal(actual, expected, label)
	checks = checks + 1
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)), 2)
	end
end

local function Place(map, x, y)
	return ("%d %.4f,%.4f"):format(map, x, y)
end

local function Render(fixture, route)
	local lines = {
		("# %s: level %d, side %d, at %s"):format(
			fixture.name,
			fixture.level,
			fixture.side,
			Place(fixture.map, fixture.x, fixture.y)
		),
	}
	-- Every card, the chosen one marked, each followed by its steps in route order.
	for _, journey in ipairs(route.journeys) do
		lines[#lines + 1] = ("card%s | %s | %s | %s | %s | map %d"):format(
			journey.key == route.journey and " (chosen)" or "",
			journey.key,
			journey.title,
			journey.subline,
			journey.reason or "-",
			journey.map
		)
		-- The log-full note: the quests it says could go.
		if journey.drop then
			lines[#lines + 1] = "  drop | " .. table.concat(journey.drop, " ")
		end
		-- An area adds its ring and objectives (quest/slot).
		for index, step in ipairs(journey.steps) do
			local extra = {}
			for _, objective in ipairs(step.objectives or {}) do
				extra[#extra + 1] = objective.id .. "/" .. objective.slot
			end
			lines[#lines + 1] = ("  step %d | %s | %s | %s | %s%s%s"):format(
				index,
				step.key,
				step.title,
				Place(step.map, step.x, step.y),
				step.reason,
				step.objectives and (" | %d yd"):format(step.r + 0.5) or "",
				#extra > 0 and " | " .. table.concat(extra, " ") or ""
			)
		end
	end
	return table.concat(lines, "\n") .. "\n"
end

local function ValidPlace(step)
	return step.map > 0 and step.x >= 0 and step.x <= 1 and step.y >= 0 and step.y <= 1
end

for _, fixture in ipairs(characters.list) do
	local player, completed, log, prefs, inputs = characters.Resolve(data, fixture)
	local route = Model.Plan(data, player, completed, log, prefs, nil, nil, nil, inputs)

	-- F2: no journey is offered twice, and each has at least one step the player can take now. The standing rules hold
	-- on every card: nothing ineligible is suggested, and no step points where the data has no place.
	local unique = {}
	for _, card in ipairs(route.journeys) do
		equal(unique[card.key], nil, fixture.name .. ": no duplicate journey")
		unique[card.key] = true
	end
	-- The saved choice while its card is built, the first card otherwise.
	local first = route.journeys[1] and route.journeys[1].key
	for _, journey in ipairs(route.journeys) do
		if journey.kind == "carry" then
			first = journey.key
		end
	end
	equal(route.journey, prefs.journey or first, fixture.name .. ": the chosen card, else the first")
	for _, journey in ipairs(route.journeys) do
		local label = fixture.name .. ": " .. journey.key
		equal(#journey.steps >= 1 and #journey.steps <= Model.MAX_STEPS, true, label .. ": 1 to 9 steps")
		equal(journey.map, journey.steps[1].map, label .. ": the card turns the map to its first step")
		for _, step in ipairs(journey.steps) do
			equal(ValidPlace(step), true, label .. ": " .. step.key .. " has a place")
			for _, id in ipairs(step.quests) do
				local takeable = log[id] ~= nil or Model.Eligible(data, player, completed, log, id)
				equal(takeable, true, label .. ": " .. step.key .. " quest " .. id .. " is eligible or in the log")
			end
		end
		-- The next-zone rule: a zone the player hasn't outgrown, with at least one quest they can take now or have in
		-- the log (#820).
		if journey.kind == "nextzone" then
			local map, quests = journey.zone, 0
			for id, quest in pairs(data.quests) do
				if
					(quest.zone or (quest.start and quest.start.map)) == map
					and (
						log[id] ~= nil
						or Model.Eligible(data, player, completed, log, id)
							and not Model.IsGray(quest.level, player.level)
					)
				then
					quests = quests + 1
				end
			end
			equal(quests >= 1, true, label .. ": useful quests available now")
		end
	end

	-- F0: every step on this map comes first, then the rest of this continent's, then another continent's. The
	-- Ashenvale turn-in goes with Ashenvale's story, which is card 1 now the zones rank by distance too.
	if fixture.name == "ne21_crosszone" then
		local phase, continent = 1, data.maps[fixture.map].continent
		for _, step in ipairs(route.steps) do
			local at = (step.map == fixture.map and 1) or (data.maps[step.map].continent == continent and 2) or 3
			equal(at >= phase, true, "ne21_crosszone: " .. step.key .. " keeps to Darkshore, Kalimdor, then away")
			phase = at
		end
		equal(phase, 3, "ne21_crosszone: the Stormwind turn-in is on the route, last")
		equal(route.journeys[1].key, "zone:1440", "ne21_crosszone: Ashenvale's story, beside Darkshore")
	end

	-- The user's report: a level-21 Alliance character in Ironforge still has Darkshore, a zone they have just
	-- outgrown, offered as somewhere to head to. Its deep green quests put it behind the zones whose content sits near
	-- the player's level, so it is a later card rather than dropped.
	if fixture.name == "human21_ironforge" then
		local at = {}
		for index, journey in ipairs(route.journeys) do
			at[journey.key] = index
		end
		equal(at["zone:1439"] ~= nil, true, "human21_ironforge: Darkshore is offered")
		equal(route.journeys[at["zone:1439"]].kind, "nextzone", "human21_ironforge: as a zone to head to")
	end

	-- Redridge, next door with 8 quests, is offered before Ashenvale, a boat away with 3: overseas costs the crossing.
	if fixture.name == "human18_westfall" then
		local at = {}
		for index, journey in ipairs(route.journeys) do
			at[journey.key] = index
		end
		equal(at["zone:1433"] < at["zone:1440"], true, "human18_westfall: Redridge before Ashenvale")
	end

	-- The reported case (design §2.10): standing in Redridge, where the level fits two levels on, the story is
	-- Redridge's whether or not it was chosen, never Darkshore's.
	if fixture.name == "human18_redridge" then
		prefs.journey = nil
		local unchosen = Model.Plan(data, player, completed, log, prefs).journeys[1]
		prefs.journey = fixture.prefs.journey
		equal(unchosen.title, "Redridge Mountains story", "human18_redridge: the story of the zone you stand in")
		equal(route.journeys[1].title, "Redridge Mountains story", "human18_redridge: chosen, the same card")
	end

	-- The user's report: with Redridge's quests taken on (the live client gives no waypoint for one under way), the
	-- story is Redridge's and leads, its quests under way are steps at the data's objective areas, and the two log
	-- cards count every carried quest between them, placed or not. Never Carry and a Darkshore story alone.
	-- An accepted chain quest on step 2 (Assessing the Threat, 244 -> 246) gives the card its chapter while `count`
	-- still holds the zone's quest counts.
	if fixture.name == "human19_redridge_full" then
		local story, areas = route.journeys[1], 0
		equal(story.key, "zone:1433", "human19_redridge_full: Redridge is card 1")
		local carriedHere = false
		for _, journey in ipairs(route.journeys) do
			for _, step in ipairs(journey.kind == "carry" and journey.steps or {}) do
				carriedHere = carriedHere or step.map == 1433
			end
		end
		equal(carriedHere, true, "human19_redridge_full: accepted quests include Redridge")
		equal(story.subline, "Chapter 2 of 2", "human19_redridge_full: the accepted chain sets the card chapter")
		equal(
			story.count,
			"1 ready to hand in, 7 in progress, 1 of them on later laps, 2 quests near your level",
			"human19_redridge_full: the zone story keeps its quest counts"
		)
		for _, step in ipairs(story.steps) do
			if step.kind == "area" or step.kind == "dungeon" then
				areas = areas + 1
				equal(step.map, 1433, "human19_redridge_full: " .. step.key .. " is on Redridge")
				local placed = false
				for _, id in ipairs(step.quests) do
					for _, area in ipairs(data.quests[id].obj or {}) do
						placed = placed
							or (
								(area[5] or data.quests[id].zone) == step.map
								and area[2] / 1000 == step.x
								and area[3] / 1000 == step.y
							)
					end
				end
				equal(placed, true, "human19_redridge_full: " .. step.key .. " is at a data objective area")
			end
		end
		equal(areas >= 4, true, "human19_redridge_full: the quests under way are area steps")
		-- "Why is Duskwood not suggested at all?": it has just come into range (18-30) next door, so it is a zone to
		-- head to, as is the Wetlands; Westfall and Darkshore, at the top of theirs, are not.
		local offered = {}
		for _, journey in ipairs(route.journeys) do
			offered[journey.key] = journey.kind
		end
		equal(offered["zone:1431"], "nextzone", "human19_redridge_full: head to Duskwood")
		equal(offered["zone:1437"], "nextzone", "human19_redridge_full: head to the Wetlands")
		equal(offered["zone:1436"], "nextzone", "human19_redridge_full: Westfall remains useful")
		local counted = 0
		for _, journey in ipairs(route.journeys) do
			equal(
				journey.key ~= "zone:1439" or journey.kind == "nextzone",
				true,
				"human19_redridge_full: Darkshore is an alternative"
			)
			local lines = journey.subline .. "|" .. (journey.reason or "")
			for _, pattern in ipairs({ "(%d+) ready to hand in", "(%d+) in progress", "(%d+) to hand in across" }) do
				if journey.kind == "carry" then
					counted = counted + tonumber(lines:match(pattern) or 0)
				end
			end
		end
		-- A quest under way past the level ceiling is no card's (#846): the route never sends the player to it.
		local within = 0
		for _, entry in ipairs(fixture.log) do
			within = within + ((entry.complete or not Model.AboveCeiling(entry.level, player)) and 1 or 0)
		end
		equal(within < #fixture.log, true, "human19_redridge_full: the log carries quests past the ceiling")
		equal(counted, within, "human19_redridge_full: every carried quest within the ceiling counted once")
	end

	-- F12: a route crosses an ocean at most once, and a turn-in over there waits until the route is there.
	local function Changes(steps)
		local changes = 0
		for index = 2, #steps do
			local before, after = data.maps[steps[index - 1].map], data.maps[steps[index].map]
			changes = changes + (before.continent ~= after.continent and 1 or 0)
		end
		return changes
	end
	for _, journey in ipairs(route.journeys) do
		equal(
			Changes(journey.steps) <= 1,
			true,
			fixture.name .. ": " .. journey.key .. ": at most one continent change"
		)
	end
	local changes = Changes(route.steps)
	if fixture.name == "ne21_crosszone" then
		local last = route.steps[#route.steps]
		equal(changes, 1, "ne21_crosszone: exactly one continent change")
		equal(last.key, "turnin:168", "ne21_crosszone: the Stormwind turn-in is last")
		-- F15: 168 is a Deadmines quest, flagged and not elite, so a dungeon quest you carry shows with dungeons off.
		local deadmines = data.quests[168]
		equal(deadmines.dungeon == 36 and not deadmines.elite, true, "ne21_crosszone: 168 is flagged, not elite")
		equal(prefs.dungeons, false, "ne21_crosszone: with dungeons off")
		equal(last.reason, "Hand in when you're in Stormwind City", "ne21_crosszone: the far turn-in says where")
		-- The in-game audit: the far turn-in is finished but not ready here, and the card says each fact once.
		local carry = route.journeys[2]
		equal(carry.key, "carry", "ne21_crosszone: carry follows the story")
		-- Onu and Cave Mushrooms: The Tower of Althalaxx is the Ashenvale story's.
		equal(carry.subline, "3 ready to hand in", "ne21_crosszone: ready counts this continent only")
		equal(carry.reason, "1 to hand in across the sea", "ne21_crosszone: the far one apart")
		-- #820: Darkshore has no new pickup, only its two log quests to hand in, and still gets its zone card with them.
		local darkshore
		for _, journey in ipairs(route.journeys) do
			darkshore = journey.key == "zone:1439" and journey or darkshore
		end
		equal(darkshore and darkshore.kind, "nextzone", "ne21_crosszone: a zone with only log quests is offered")
		equal(
			darkshore and #darkshore.steps == 2 and darkshore.steps[1].key .. " " .. darkshore.steps[2].key,
			"turnin:947 turnin:948",
			"ne21_crosszone: and holds them"
		)
		equal(
			Model.Plan(data, player, completed, log, prefs, function()
				return "Hurlevent"
			end).steps[#route.steps].reason,
			"Hand in when you're in Hurlevent",
			"ne21_crosszone: the client's map name wins"
		)
	end

	local text = Render(fixture, route)
	local path = "tests/golden/" .. fixture.name .. ".txt"
	if update then
		local handle = assert(io.open(path, "w"))
		handle:write(text)
		handle:close()
	end
	local handle = assert(io.open(path), path .. " missing: run with AGF_UPDATE_GOLDEN=1")
	local stored = handle:read("*a")
	handle:close()
	equal(text, stored, fixture.name .. ": golden route (AGF_UPDATE_GOLDEN=1 rewrites it)")
	-- Deterministic: a second build of the same state gives the same text.
	local again = Model.Plan(data, player, completed, log, prefs, nil, nil, nil, inputs)
	equal(Render(fixture, again), text, fixture.name .. ": rebuild")
	-- The in-combat rebuild: a quest looted mid-fight brings a carry card the last build lacked, in the story's wake as
	-- the full build orders them, and a chosen last card keeps its slot (design §2.10).
	local saved = prefs.journey
	local fight = {}
	for id, entry in pairs(log) do
		fight[id] = entry
	end
	fight[168] = { id = 168, title = "Collecting Memories", level = 18, complete = true }
	-- The last card a full build still keeps once the looted quest is in the log. human19_redridge_full's last card, the
	-- far zone Stranglethorn Vale, is no longer built when chosen with that quest carried; its earlier cards are.
	local last
	for index = #route.journeys, 1, -1 do
		prefs.journey = route.journeys[index].key
		local kept = Model.Plan(data, player, completed, fight, prefs, nil, nil, nil, inputs)
		if kept.journey == prefs.journey and kept.chosen then
			last = route.journeys[index]
			break
		end
	end
	prefs.journey = last and last.key
	local refreshed = Model.Refresh(data, player, completed, fight, prefs, route)
	local full = Model.Plan(data, player, completed, fight, prefs, nil, nil, nil, inputs)

	local story = refreshed.journeys[1].kind == "story"
	equal(refreshed.journeys[story and 2 or 1].key, "carry", fixture.name .. ": the new carry card after the story")
	equal(refreshed.journey, prefs.journey, fixture.name .. ": the chosen last card keeps its slot in combat")
	equal(full.journey == prefs.journey and full.chosen, last ~= nil, fixture.name .. ": and in the full build")
	prefs.journey = saved
end

print(("plan_golden_spec: %d checks passed; %d fixtures"):format(checks, #characters.list))
