-- Run from the repository root: luajit tests/held_rename_spec.lua
-- Keeping the held stop when a rebuild renames it (docs/design.md §4.2, §4.3, #1184): a finished quest is a town visit
-- ("town:<hub>") when the client gives its waypoint and a lone turn-in ("turnin:<id>") when it does not. When that
-- flips while the player stands nearer another stop, the hold matches on shared work in the same role and keeps the
-- stop at step 1 across zone lines, combat with Shortest Path guiding, and /reload.
local harness = dofile("tests/harness.lua")

local checks = 0
local function equal(actual, expected, label)
	checks = checks + 1
	assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local ZHEVRA_X, ZHEVRA_Y = 0.5223, 0.3101
local CROSSROADS_X, CROSSROADS_Y = 0.515, 0.31
local BAEL_X, BAEL_Y = 0.46, 0.77
local FERALAS_X, FERALAS_Y = 0.756, 0.44

local function Zhevra(withWaypoint)
	local entry = { id = 845, title = "The Zhevra", level = 13, complete = true }
	if withWaypoint then
		entry.map, entry.x, entry.y = 1413, ZHEVRA_X, ZHEVRA_Y
	end
	return entry
end

local function Gann()
	return { id = 843, title = "Gann's Reclamation", level = 23, complete = true }
end

local function Weapons()
	return { id = 893, title = "Weapons of Choice", level = 24, complete = true }
end

local function Ogres()
	return { id = 2975, title = "The Ogres of Feralas", level = 43, complete = true }
end

local function Writ()
	return { id = 94226, title = "Craftsman's Writ: Green Iron Gauntlets", level = 60, complete = true }
end

local function SetWaypoint(entry, on)
	if on then
		entry.map, entry.x, entry.y = 1413, ZHEVRA_X, ZHEVRA_Y
	else
		entry.map, entry.x, entry.y = nil, nil, nil
	end
end

local function LoadCase(opts)
	local h = harness.load({
		spf = opts.spf,
		db = {
			autoStart = false,
			optimisedRoute = opts.optimised == true,
			maxQuestLevelOffset = opts.offset or 2,
		},
		charDB = opts.charDB or { journey = opts.journey },
		player = {
			level = opts.level or 45,
			faction = "Horde",
			raceID = 2,
			classID = 3,
			map = opts.map or 1413,
			x = opts.x or CROSSROADS_X,
			y = opts.y or CROSSROADS_Y,
		},
		log = opts.log,
		setup = opts.watched and function(host)
			host.watched = opts.watched
		end or nil,
	})
	h.flush()
	return h
end

-- 1. Matrix: tracked, turnins and carry; town->turnin and turnin->town; optimisedRoute on and off.
for _, journey in ipairs({ "tracked", "turnins", "carry" }) do
	for _, optimised in ipairs({ false, true }) do
		for _, dir in ipairs({ "town>turnin", "turnin>town" }) do
			local tag = ("%s opt=%s %s"):format(journey, tostring(optimised), dir)
			local startTown = dir == "town>turnin"
			local beforeKey = startTown and "town:1413:380" or "turnin:845"
			local afterKey = startTown and "turnin:845" or "town:1413:380"

			local h = LoadCase({
				journey = journey,
				optimised = optimised,
				log = { Zhevra(startTown), Gann() },
				watched = { 845, 843 },
			})
			equal(h.ns.Route().steps[1].key, beforeKey, tag .. ": head starts at Crossroads")

			-- Walk nearer Bael Modan without renaming: existing hold keeps Crossroads first.
			h.MovePlayer(1413, BAEL_X, BAEL_Y)
			h.fire("ZONE_CHANGED_NEW_AREA")
			h.flush()
			equal(h.ns.Route().steps[1].key, beforeKey, tag .. ": walking near Bael Modan keeps head")

			-- Now the client waypoint flips, renaming the held stop while standing near Bael Modan.
			SetWaypoint(h.log[1], not startTown)
			h.ns.Invalidate()
			h.flush()
			equal(h.ns.Route().steps[1].key, afterKey, tag .. ": renamed stop stays at step 1")
			equal(#h.errors, 0, tag .. ": no errors\n" .. table.concat(h.errors, "\n"))

			-- Control: without the hold at Bael Modan, Gann's Reclamation leads instead.
			local control = LoadCase({
				journey = journey,
				optimised = optimised,
				map = 1413,
				x = BAEL_X,
				y = BAEL_Y,
				log = { Zhevra(not startTown), Gann() },
				watched = { 845, 843 },
			})
			equal(control.ns.Route().steps[1].key, "turnin:843", tag .. ": control picks Bael Modan")
		end
	end
end

-- 2. Rename arriving on a zone line walk (ZONE_CHANGED_NEW_AREA with the new map, same continent).
do
	local h = LoadCase({
		journey = "tracked",
		optimised = false,
		level = 50,
		log = { Zhevra(true), Ogres() },
		watched = { 845, 2975 },
	})
	equal(h.ns.Route().steps[1].key, "town:1413:380", "zone line: Crossroads leads in the Barrens")

	h.MovePlayer(1444, FERALAS_X, FERALAS_Y)
	SetWaypoint(h.log[1], false)
	h.fire("ZONE_CHANGED_NEW_AREA")
	h.flush()
	equal(h.ns.Route().steps[1].key, "turnin:845", "zone line: renamed stop holds across zone line")
	equal(#h.errors, 0, "zone line: no errors\n" .. table.concat(h.errors, "\n"))

	local control = LoadCase({
		journey = "tracked",
		optimised = false,
		level = 50,
		map = 1444,
		x = FERALAS_X,
		y = FERALAS_Y,
		log = { Zhevra(false), Ogres() },
		watched = { 845, 2975 },
	})
	equal(control.ns.Route().steps[1].key, "turnin:2975", "zone line: control picks Camp Mojache in Feralas")
end

-- 3. Rename during combat with Shortest Path guiding, then combat ending.
for _, dir in ipairs({ "town>turnin", "turnin>town" }) do
	local tag = "combat " .. dir
	local startTown = dir == "town>turnin"
	local beforeKey = startTown and "town:1413:380" or "turnin:845"
	local afterKey = startTown and "turnin:845" or "town:1413:380"

	local h = LoadCase({
		spf = "subscribe",
		journey = "turnins",
		optimised = false,
		log = { Zhevra(startTown), Gann() },
	})
	equal(h.ns.StartRoute(), true, tag .. ": starts Shortest Path guidance")
	h.flush()
	equal(h.spfRoute ~= nil, true, tag .. ": Shortest Path holds our route")
	equal(h.ns.Guidance.CurrentStep().key, beforeKey, tag .. ": guiding Crossroads")

	h.MovePlayer(1413, BAEL_X, BAEL_Y)
	h.fire("ZONE_CHANGED_NEW_AREA")
	h.flush()
	equal(h.ns.Route().steps[1].key, beforeKey, tag .. ": walk keeps Crossroads before combat")

	-- Enter combat and flip the waypoint: Shortest Path refuses re-send during combat.
	local sentBeforeCombat = h.spf.NavigateRoute
	h.SetCombat(true)
	SetWaypoint(h.log[1], not startTown)
	h.fire("QUEST_LOG_UPDATE")
	h.flush()
	equal(h.ns.Route().steps[1].key, afterKey, tag .. ": combat refresh keeps renamed stop at step 1")
	local mid = h.ns.Guidance.CurrentStep()
	equal(mid ~= nil and mid.key, afterKey, tag .. ": CurrentStep resolves renamed stop while SPF waits")

	-- Combat ends: the full rebuild still holds the renamed stop and updates Shortest Path.
	h.SetCombat(false)
	h.flush()
	equal(h.ns.Route().steps[1].key, afterKey, tag .. ": post-combat full build keeps renamed stop")
	local after = h.ns.Guidance.CurrentStep()
	equal(after ~= nil and after.key, afterKey, tag .. ": CurrentStep matches after combat")
	equal(h.spf.NavigateRoute > sentBeforeCombat, true, tag .. ": Shortest Path receives updated route after combat")
	equal(#h.errors, 0, tag .. ": no errors\n" .. table.concat(h.errors, "\n"))
end

-- 3b. Navigating a town checklist giver (no `kind`) with Shortest Path guiding must not match the town step.
do
	local h = LoadCase({
		spf = "subscribe",
		journey = "turnins",
		optimised = false,
		log = { Zhevra(true), Gann() },
	})
	local town = h.ns.Route().steps[1]
	equal(town.key, "town:1413:380", "checklist giver: town step leads")
	local row = town.checklist and town.checklist[1]
	equal(row ~= nil, true, "checklist giver: town has a checklist giver")
	local giver = {
		key = row.key,
		title = row.name,
		map = row.place.map,
		x = row.place.x,
		y = row.place.y,
		quests = row.handins,
		handins = row.handins,
		pickups = row.pickups,
	}
	equal(h.ns.Guidance.Navigate(giver), true, "checklist giver: Navigate hands giver to Shortest Path")
	equal(h.ns.Guidance.CurrentStep(), nil, "checklist giver: CurrentStep is nil for a giver with no kind")
	equal(#h.errors, 0, "checklist giver: no errors\n" .. table.concat(h.errors, "\n"))
end

-- 4. Rename across a /reload, an old string heldStep, and malformed heldStep saves.
for _, dir in ipairs({ "town>turnin", "turnin>town" }) do
	local tag = "reload " .. dir
	local startTown = dir == "town>turnin"
	local beforeKey = startTown and "town:1413:380" or "turnin:845"
	local afterKey = startTown and "turnin:845" or "town:1413:380"

	local saved = { journey = "turnins" }
	local h = LoadCase({
		charDB = saved,
		log = { Zhevra(startTown), Gann() },
	})
	equal(h.ns.Route().steps[1].key, beforeKey, tag .. ": initial head at Crossroads")
	equal(type(saved.heldStep), "table", tag .. ": saved hold is a table")
	equal(saved.heldStep.key, beforeKey, tag .. ": saved hold records key")

	-- Reload at Bael Modan with the waypoint flipped so the first build renames the stop.
	local again = LoadCase({
		charDB = saved,
		map = 1413,
		x = BAEL_X,
		y = BAEL_Y,
		log = { Zhevra(not startTown), Gann() },
	})
	equal(again.ns.Route().steps[1].key, afterKey, tag .. ": first build after /reload holds renamed stop")
	equal(#again.errors, 0, tag .. ": no errors\n" .. table.concat(again.errors, "\n"))

	local control = LoadCase({
		journey = "turnins",
		map = 1413,
		x = BAEL_X,
		y = BAEL_Y,
		log = { Zhevra(not startTown), Gann() },
	})
	equal(control.ns.Route().steps[1].key, "turnin:843", tag .. ": control picks Bael Modan")
end

-- Old plain-string heldStep migrates cleanly and still holds on key match.
do
	local saved = { journey = "turnins", heldStep = "turnin:845" }
	local h = LoadCase({
		charDB = saved,
		map = 1413,
		x = BAEL_X,
		y = BAEL_Y,
		log = { Zhevra(false), Gann() },
	})
	equal(h.ns.Route().steps[1].key, "turnin:845", "old string save: holds matching key")
	equal(type(saved.heldStep), "table", "old string save: normalised to table")
	equal(saved.heldStep.key, "turnin:845", "old string save: keeps key")
	equal(#h.errors, 0, "old string save: no errors\n" .. table.concat(h.errors, "\n"))
end

-- Malformed heldStep saves are dropped without error.
for index, bad in ipairs({
	123,
	"",
	{},
	{ key = 42, work = {} },
	{ key = "turnin:845" },
	{ key = "turnin:845", work = "not-a-table" },
	{ key = "turnin:845", work = { 123 } },
	{ key = "turnin:845", work = {}, card = 1 },
}) do
	local saved = { journey = "turnins", heldStep = bad }
	local h = LoadCase({
		charDB = saved,
		map = 1413,
		x = BAEL_X,
		y = BAEL_Y,
		log = { Zhevra(false), Gann() },
	})
	equal(h.ns.Route().steps[1].key, "turnin:843", "malformed save " .. index .. ": falls back to nearest")
	equal(#h.errors, 0, "malformed save " .. index .. ": no errors\n" .. table.concat(h.errors, "\n"))
end

-- 5. Player's own order on turnins (and carry) keeps the renamed stop's place.
for _, journey in ipairs({ "turnins", "carry" }) do
	local h = LoadCase({
		journey = journey,
		map = 1413,
		x = BAEL_X,
		y = BAEL_Y,
		log = { Zhevra(true), Gann(), Weapons() },
	})
	local before = h.ns.Route()
	equal(before.steps[1].key, "turnin:843", journey .. " custom order: Bael Modan leads")
	local crossroadsAt
	for index, step in ipairs(before.steps) do
		if step.key == "town:1413:380" then
			crossroadsAt = index
			break
		end
	end
	equal(crossroadsAt ~= nil and crossroadsAt > 2, true, journey .. " custom order: Crossroads starts past second")
	local naturalSecond = before.steps[2].key

	-- Move Crossroads to second (while Bael Modan stays held at 1, so only custom order places Crossroads).
	equal(h.ns.Order.Move(crossroadsAt, 2), true, journey .. " custom order: moves Crossroads to second")
	h.flush()
	local moved = h.ns.Route()
	equal(moved.steps[1].key, "turnin:843", journey .. " custom order: Bael Modan stays first")
	equal(moved.steps[2].key, "town:1413:380", journey .. " custom order: Crossroads is now second")
	equal(moved.steps[3].key, naturalSecond, journey .. " custom order: natural second shifts to third")

	-- Rename Crossroads from town to turn-in: custom order keeps it second.
	SetWaypoint(h.log[1], false)
	h.ns.Invalidate()
	h.flush()
	local renamed = h.ns.Route()
	equal(renamed.steps[1].key, "turnin:843", journey .. " custom order: Bael Modan stays first after rename")
	equal(renamed.steps[2].key, "turnin:845", journey .. " custom order: renamed Crossroads stays second")
	equal(renamed.steps[3].key, naturalSecond, journey .. " custom order: natural second stays third")

	-- Rename back from turn-in to town: custom order still keeps it second.
	SetWaypoint(h.log[1], true)
	h.ns.Invalidate()
	h.flush()
	local back = h.ns.Route()
	equal(back.steps[2].key, "town:1413:380", journey .. " custom order: renamed back stays second")

	-- Control: resetting custom order puts the natural second stop back ahead of Crossroads.
	h.ns.Order.Reset()
	h.flush()
	equal(h.ns.Route().steps[2].key, naturalSecond, journey .. " custom order: control restores natural second")
	equal(#h.errors, 0, journey .. " custom order: no errors\n" .. table.concat(h.errors, "\n"))
end

-- 6. Controls: continent change + rename, loading screen + rename, finished hand-in, skipped stop, role isolation.

-- 6a. Continent change releases the hold even when the stop is also renamed.
do
	local h = LoadCase({
		journey = "turnins",
		level = 60,
		log = { Zhevra(true), Writ() },
	})
	equal(h.ns.Route().steps[1].key, "town:1413:380", "continent: Crossroads leads in Kalimdor")
	h.MovePlayer(1434, 0.278, 0.771) -- Booty Bay, Eastern Kingdoms
	SetWaypoint(h.log[1], false)
	h.fire("ZONE_CHANGED_NEW_AREA")
	h.flush()
	equal(h.ns.Route().steps[1].key, "turnin:94226", "continent: Booty Bay leads after crossing + rename")
	equal(#h.errors, 0, "continent: no errors\n" .. table.concat(h.errors, "\n"))
end

-- 6b. Loading screen onto another map releases the hold even when the stop is also renamed.
do
	local h = LoadCase({
		journey = "tracked",
		level = 50,
		log = { Zhevra(true), Ogres() },
		watched = { 845, 2975 },
	})
	equal(h.ns.Route().steps[1].key, "town:1413:380", "loading screen: Crossroads leads in Barrens")
	h.MovePlayer(1444, FERALAS_X, FERALAS_Y)
	SetWaypoint(h.log[1], false)
	h.fire("PLAYER_ENTERING_WORLD", false, false)
	h.flush()
	equal(h.ns.Route().steps[1].key, "turnin:2975", "loading screen: Camp Mojache leads after loading + rename")
	equal(#h.errors, 0, "loading screen: no errors\n" .. table.concat(h.errors, "\n"))
end

-- 6c. A held hand-in that was handed in is released.
do
	local h = LoadCase({
		journey = "turnins",
		log = { Zhevra(true), Gann() },
	})
	equal(h.ns.Route().steps[1].key, "town:1413:380", "handed in: Crossroads leads")
	h.MovePlayer(1413, BAEL_X, BAEL_Y)
	h.fire("ZONE_CHANGED_NEW_AREA")
	h.flush()
	equal(h.ns.Route().steps[1].key, "town:1413:380", "handed in: still held at Bael Modan")

	table.remove(h.log, 1)
	h.fire("QUEST_TURNED_IN", 845)
	h.fire("QUEST_LOG_UPDATE")
	h.flush()
	equal(h.ns.Route().steps[1].key, "turnin:843", "handed in: Bael Modan leads once Zhevra is turned in")
	equal(#h.errors, 0, "handed in: no errors\n" .. table.concat(h.errors, "\n"))
end

-- 6d. A skipped stop is released, including when its key would also rename on the rebuild.
do
	local h = LoadCase({
		journey = "turnins",
		log = { Zhevra(true), Gann() },
	})
	h.MovePlayer(1413, BAEL_X, BAEL_Y)
	h.fire("ZONE_CHANGED_NEW_AREA")
	h.flush()
	local head = h.ns.Route().steps[1]
	equal(head.key, "town:1413:380", "skip: Crossroads held at Bael Modan")

	SetWaypoint(h.log[1], false)
	h.ns.Skip(head.key, head.title)
	equal(h.ns.Prefs().heldStep, nil, "skip: saved hold clears immediately")
	h.flush()
	equal(h.ns.Route().steps[1].key, "turnin:843", "skip: Bael Modan leads after skipping renamed head")
	equal(#h.errors, 0, "skip: no errors\n" .. table.concat(h.errors, "\n"))
end

-- 6e. Matcher role isolation, most-shared-work winner, same-key tie-break, and prefix fallback.
do
	local h = LoadCase({ journey = "turnins", log = { Zhevra(true), Gann() } })
	local Model = h.ns.Model
	local heldHandin = { key = "turnin:845", work = { "handin:845" } }
	local pickupOnly = { kind = "town", key = "town:1413:380", quests = { 845 }, pickups = { 845 }, handins = {} }
	local areaOnly = {
		kind = "area",
		key = "area:845:4",
		quests = { 845 },
		objectives = { { id = 845, slot = 4 } },
	}
	equal((Model.MatchHeld(heldHandin, { pickupOnly, areaOnly })), nil, "role: hand-in never matches pickup or area")

	local heldArea = { key = "area:845:4", work = { "objective:845:4" } }
	local turninOnly = { kind = "turnin", key = "turnin:845", quests = { 845 } }
	local otherSlot = {
		kind = "area",
		key = "area:845:0",
		quests = { 845 },
		objectives = { { id = 845, slot = 0 } },
	}
	equal((Model.MatchHeld(heldArea, { turninOnly, otherSlot })), nil, "role: objective requires same quest and slot")

	local heldMulti = { key = "town:1413:380", work = { "handin:845", "handin:871", "handin:872" } }
	local oneShared = { kind = "turnin", key = "turnin:845", quests = { 845 } }
	local twoShared = {
		kind = "town",
		key = "town:1413:380:2",
		quests = { 871, 872 },
		handins = { 871, 872 },
		pickups = {},
	}
	local best, bestAt = Model.MatchHeld(heldMulti, { oneShared, twoShared })
	equal(best, twoShared, "score: most shared work wins")
	equal(bestAt, 2, "score: returns matching index")

	local tieA = { kind = "turnin", key = "turnin:845", quests = { 845 } }
	local tieB = { kind = "town", key = "town:1413:380", quests = { 871 }, handins = { 871 }, pickups = {} }
	local tied, tiedAt = Model.MatchHeld(heldMulti, { tieA, tieB })
	equal(tied, tieB, "tie: same key breaks shared-work tie")
	equal(tiedAt, 2, "tie: returns matching index")

	local baseTown = { kind = "town", key = "town:1413:380", quests = { 868 }, pickups = { 868 }, handins = {} }
	local numbered = { key = "town:1413:380:2", work = {} }
	equal((Model.MatchHeld(numbered, { baseTown })), nil, "fallback: a second visit is not the first once numbered")
	local pref, prefAt = Model.MatchHeld(numbered, { baseTown }, true)
	equal(pref, baseTown, "fallback: numbered-visit prefix matches")
	equal(prefAt, 1, "fallback: returns matching index")
end

-- 7. An arrival lets go of the stop sent before it: the landing's head is saved and held, renamed or not.
for _, how in ipairs({ "crossing", "loading screen" }) do
	for _, rename in ipairs({ false, true }) do
		local tag = ("arrival %s rename=%s"):format(how, tostring(rename))
		local crossing = how == "crossing"
		local journey = crossing and "turnins" or "tracked"
		local level = crossing and 60 or 50
		local map = crossing and 1434 or 1444
		local x, y = crossing and 0.278 or FERALAS_X, crossing and 0.771 or FERALAS_Y
		local landing = crossing and "turnin:94226" or "turnin:2975"
		local other = crossing and Writ or Ogres
		local saved = { journey = journey }
		local h = LoadCase({
			spf = "subscribe",
			charDB = saved,
			level = level,
			log = { Zhevra(true), other() },
			watched = { 845, 2975 },
		})
		equal(h.ns.StartRoute(), true, tag .. ": starts guidance")
		h.flush()
		equal(h.ns.Guidance.CurrentStep().key, "town:1413:380", tag .. ": guiding Crossroads")

		h.MovePlayer(map, x, y)
		SetWaypoint(h.log[1], not rename)
		if crossing then
			h.fire("ZONE_CHANGED_NEW_AREA")
		else
			h.fire("PLAYER_ENTERING_WORLD", false, false)
		end
		h.flush()
		equal(h.ns.Route().steps[1].key, landing, tag .. ": the landing's stop leads")
		equal(saved.heldStep and saved.heldStep.key, landing, tag .. ": the landing's stop is saved")
		equal(h.ns.Guidance.CurrentStep().key, landing, tag .. ": the tracker shows it")

		local again = LoadCase({
			charDB = saved,
			level = level,
			map = map,
			x = x,
			y = y,
			log = { Zhevra(not rename), other() },
			watched = { 845, 2975 },
		})
		equal(again.ns.Route().steps[1].key, landing, tag .. ": /reload keeps the landing's stop")

		-- A Go after landing is followed, and a repaint of the landing's route does not let it go.
		local chosen = h.ns.Route().steps[2]
		equal(h.ns.Guidance.Navigate(chosen), true, tag .. ": Go on the second stop")
		h.flush()
		equal(h.ns.Guidance.CurrentStep().key, chosen.key, tag .. ": the tracker follows Go")
		h.ns.Invalidate()
		h.flush()
		equal(h.ns.Guidance.CurrentStep().key, chosen.key, tag .. ": a repaint keeps Go")
		equal(#h.errors, 0, tag .. ": no errors\n" .. table.concat(h.errors, "\n"))
	end
end

-- 7b. The same while the re-send has to wait (on a taxi): the next build still holds the landing's stop.
for _, rename in ipairs({ false, true }) do
	local tag = "arrival waiting rename=" .. tostring(rename)
	local h = LoadCase({
		spf = "subscribe",
		journey = "tracked",
		level = 50,
		log = { Zhevra(true), Ogres() },
		watched = { 845, 2975 },
	})
	equal(h.ns.StartRoute(), true, tag .. ": starts guidance")
	h.flush()
	h.MovePlayer(1444, FERALAS_X, FERALAS_Y)
	SetWaypoint(h.log[1], not rename)
	h.onTaxi = true
	h.fire("PLAYER_ENTERING_WORLD", false, false)
	h.flush()
	equal(h.ns.Guidance.CurrentStep().key, "turnin:2975", tag .. ": the tracker shows the landing's stop")
	h.ns.Invalidate()
	h.flush()
	equal(h.ns.Route().steps[1].key, "turnin:2975", tag .. ": the next build holds it")
end

-- 8. A skipped stop that is also renamed is neither shown nor saved while Shortest Path still holds it.
for _, combat in ipairs({ true, false }) do
	local tag = combat and "skip in combat" or "skip then /reload"
	local saved = { journey = "turnins" }
	local h = LoadCase({ spf = "subscribe", charDB = saved, log = { Zhevra(true), Gann() } })
	equal(h.ns.StartRoute(), true, tag .. ": starts guidance")
	h.flush()
	h.MovePlayer(1413, BAEL_X, BAEL_Y)
	h.fire("ZONE_CHANGED_NEW_AREA")
	h.flush()
	local head = h.ns.Route().steps[1]
	equal(head.key, "town:1413:380", tag .. ": Crossroads held at Bael Modan")
	if combat then
		h.SetCombat(true)
	end
	SetWaypoint(h.log[1], false)
	h.ns.Skip(head.key, head.title)
	h.flush()
	local mid = h.ns.Guidance.CurrentStep()
	equal((mid and mid.key) ~= "turnin:845", true, tag .. ": the renamed skipped stop is not shown")
	equal((saved.heldStep and saved.heldStep.key) ~= "turnin:845", true, tag .. ": nor saved")
	if combat then
		h.SetCombat(false)
		h.flush()
		equal(h.ns.Route().steps[1].key, "turnin:843", tag .. ": Bael Modan leads after combat")
	else
		local again = LoadCase({ charDB = saved, x = BAEL_X, y = BAEL_Y, log = { Zhevra(false), Gann() } })
		equal(again.ns.Route().steps[1].key, "turnin:843", tag .. ": Bael Modan leads after /reload")
	end
	equal(#h.errors, 0, tag .. ": no errors\n" .. table.concat(h.errors, "\n"))
end

-- 9. A finished second visit saved with the character does not hold that town's first visit.
do
	local function Barrens(charDB)
		local h = harness.load({
			db = { autoStart = false, optimisedRoute = false, maxQuestLevelOffset = 10 },
			charDB = charDB,
			completed = { 845 },
			player = { level = 23, faction = "Horde", raceID = 2, classID = 3, map = 1413, x = BAEL_X, y = BAEL_Y },
			log = { Gann() },
		})
		h.flush()
		return h
	end
	local control = Barrens({ journey = "zone:1413" })
	local town = control.ns.Route().steps[2]
	equal(control.ns.Route().steps[1].key, "turnin:843", "second visit: control picks Bael Modan")
	equal(town.kind, "town", "second visit: a town follows")
	local again = Barrens({ journey = "zone:1413", heldStep = { key = town.key .. ":2", work = { "handin:845" } } })
	equal(again.ns.Route().steps[1].key, "turnin:843", "second visit: finished, it holds nothing")
	equal(#again.errors, 0, "second visit: no errors\n" .. table.concat(again.errors, "\n"))
end

-- 10. A held lone hand-in stays its own first visit when the same town has a later visit with unfinished work.
local function Supplies()
	return { id = 869, title = "Raptor Thieves", level = 13, complete = false }
end

-- The hand-ins of step 1, as "845" or "845,869".
local function HeadHandins(h)
	return table.concat(h.ns.Model.Handins(h.ns.Route().steps[1]), ",")
end

for _, journey in ipairs({ "tracked", "carry" }) do
	for _, optimised in ipairs({ false, true }) do
		for _, start in ipairs({ "town", "turnin" }) do
			local tag = ("later visit %s opt=%s from %s"):format(journey, tostring(optimised), start)
			local h = LoadCase({
				journey = journey,
				optimised = optimised,
				offset = 3,
				x = ZHEVRA_X,
				y = ZHEVRA_Y,
				log = { Zhevra(start == "town"), Supplies() },
				watched = { 845, 869 },
			})
			equal(HeadHandins(h), "845", tag .. ": the hand-in leads")
			local area
			for _, step in ipairs(h.ns.Route().steps) do
				area = area or (step.kind == "area" and step) or nil
			end
			h.MovePlayer(area.map, area.x, area.y)
			h.ns.Invalidate()
			h.flush()
			equal(HeadHandins(h), "845", tag .. ": walking to the area keeps it first")
			SetWaypoint(h.log[1], start ~= "town")
			h.ns.Invalidate()
			h.flush()
			local after = start == "town" and "turnin:845" or "town:1413:380"
			equal(h.ns.Route().steps[1].key, after, tag .. ": the renamed stop leads")
			equal(HeadHandins(h), "845", tag .. ": it takes no unfinished hand-in")
			equal(#h.errors, 0, tag .. ": no errors\n" .. table.concat(h.errors, "\n"))
		end
	end
end

-- 11. A held pickup town the combat refresh leaves out is held again by the full build after combat.
for _, journey in ipairs({ "carry", "tracked" }) do
	for _, after in ipairs({ "combat", "/reload", "skip", "accepted", "changed", "stopped" }) do
		local tag = "combat omits " .. journey .. ", then " .. after
		local quests = harness.fixtureQuests()
		local log = { { id = 844, title = quests[844].title, level = quests[844].level, complete = false } }
		local saved = { journey = journey }
		local h = LoadCase({ charDB = saved, level = 18, offset = 3, log = log })
		local town = h.ns.Route().steps[1]
		equal(town.kind, "town", tag .. ": a town leads")
		equal(#h.ns.Model.Handins(town), 0, tag .. ": it only offers pickups")
		local area
		for _, step in ipairs(h.ns.Route().steps) do
			area = area or (step.kind == "area" and step) or nil
		end
		h.MovePlayer(area.map, area.x, area.y)
		h.ns.Invalidate()
		h.flush()
		equal(h.ns.Route().steps[1].key, town.key, tag .. ": the town is held at the area")

		h.SetCombat(true)
		h.fire("QUEST_LOG_UPDATE")
		h.flush()
		equal(h.ns.Route().steps[1].key, area.key, tag .. ": the combat refresh leaves it out")
		h.fire("QUEST_LOG_UPDATE")
		h.flush()
		if after == "/reload" then
			local again = LoadCase({ charDB = saved, level = 18, offset = 3, log = log, x = area.x, y = area.y })
			equal(again.ns.Route().steps[1].key, town.key, tag .. ": held again")
		else
			if after == "skip" then
				h.ns.Skip(town.key, town.title)
			elseif after == "accepted" then
				-- 867 opens at the same town once these are taken, so it is taken too: nothing is left there.
				local taken = { 867 }
				for _, id in ipairs(h.ns.Model.Pickups(town)) do
					taken[#taken + 1] = id
				end
				for _, id in ipairs(taken) do
					h.log[#h.log + 1] =
						{ id = id, title = quests[id].title, level = quests[id].level, complete = false }
					h.fire("QUEST_ACCEPTED", id)
				end
				h.fire("QUEST_LOG_UPDATE")
			elseif after == "changed" then
				h.ns.Choose(journey == "carry" and "tracked" or "carry")
			elseif after == "stopped" then
				h.ns.Stop()
			end
			h.flush()
			h.SetCombat(false)
			h.flush()
			local head = h.ns.Route().steps[1].key
			if after == "combat" then
				equal(head, town.key, tag .. ": held again")
			else
				equal(head ~= town.key, true, tag .. ": released")
			end
		end
		equal(#h.errors, 0, tag .. ": no errors\n" .. table.concat(h.errors, "\n"))
	end
end

-- 12. An arrival that leaves the sent route standing sends nothing, and the tracker follows Shortest Path on.
do
	local h = LoadCase({ spf = "subscribe", journey = "turnins", log = { Zhevra(true), Gann() } })
	equal(h.ns.StartRoute(), true, "standing route: starts guidance")
	h.flush()
	local sent = h.spf.NavigateRoute
	h.MovePlayer(1411, 0.45, 0.2)
	h.fire("PLAYER_ENTERING_WORLD", false, false)
	h.flush()
	equal(h.ns.Route().steps[1].key, "town:1413:380", "standing route: the held stop still leads")
	equal(h.spf.NavigateRoute, sent, "standing route: nothing is sent again")
	h.spfAdvance()
	h.flush()
	equal(h.ns.Guidance.CurrentStep().key, "turnin:843", "standing route: the tracker advances with Shortest Path")
	equal(#h.errors, 0, "standing route: no errors\n" .. table.concat(h.errors, "\n"))
end

-- 13. A one-off Show on Map or Go is followed by nothing, so a loading screen does not let go of it.
for _, how in ipairs({ "ShowOnMap", "Navigate" }) do
	local tag = "one-off " .. how
	local h = LoadCase({ spf = "subscribe", journey = "turnins", log = { Zhevra(true), Gann(), Weapons() } })
	local picked = h.ns.Route().steps[3]
	equal(picked.key, "turnin:843", tag .. ": picks the third stop")
	h.ns.Guidance[how](picked)
	h.flush()
	equal(h.ns.Guidance.CurrentStep().key, picked.key, tag .. ": the tracker shows the pick")
	h.MovePlayer(1411, 0.45, 0.2)
	h.fire("PLAYER_ENTERING_WORLD", false, false)
	h.flush()
	equal(h.ns.Guidance.CurrentStep().key, picked.key, tag .. ": through a loading screen")
	h.ns.Invalidate()
	h.flush()
	equal(h.ns.Guidance.CurrentStep().key, picked.key, tag .. ": through a rebuild")
	h.MovePlayer(1413, BAEL_X, 0.6)
	h.fire("ZONE_CHANGED_NEW_AREA")
	h.flush()
	equal(h.ns.Guidance.CurrentStep().key, picked.key, tag .. ": through a walk")
	equal(#h.errors, 0, tag .. ": no errors\n" .. table.concat(h.errors, "\n"))
end

-- 14. A different journey holds no step of the old one (docs/design.md §4.2).
for _, case in ipairs({ "carry", "carry optimised", "default", "default optimised" }) do
	local tag = "journey change from " .. case
	local optimised = case:find("optimised") ~= nil
	local function Load(journey)
		return LoadCase({ journey = journey, optimised = optimised, level = 18, offset = 3, log = { Gann() } })
	end
	local function Keys(h)
		local keys = {}
		for index, step in ipairs(h.ns.Route().steps) do
			keys[index] = step.key
		end
		return table.concat(keys, " ")
	end
	local h = Load(case:find("carry") and "carry" or nil)
	equal(h.ns.Route().steps[1].key, "turnin:843", tag .. ": carry holds the hand-in")
	h.ns.Choose("zone:1413")
	h.flush()
	local fresh = Load("zone:1413")
	equal(Keys(h), Keys(fresh), tag .. ": the story's own order")
	equal(h.ns.Prefs().heldStep.key, fresh.ns.Prefs().heldStep.key, tag .. ": the story's own hold")
	equal(#h.errors, 0, tag .. ": no errors\n" .. table.concat(h.errors, "\n"))
end

-- 14c. Nor when it is chosen while a sliced build of the old journey is still running.
do
	local h = LoadCase({ journey = "carry", level = 18, offset = 3, log = { Gann() } })
	equal(h.ns.Route().steps[1].key, "turnin:843", "mid-build change: carry holds the hand-in")
	h.frameTime = 1
	h.ns.Invalidate()
	h.tick()
	h.ns.Choose("zone:1413")
	h.flush()
	equal(h.ns.Route().steps[1].key, "town:1413:380", "mid-build change: the story's own head")
	equal(#h.errors, 0, "mid-build change: no errors\n" .. table.concat(h.errors, "\n"))
end

-- 14b. Choosing the default card already shown is no change of journey: its step stays held.
do
	local h = LoadCase({ log = { Zhevra(true), Gann() } })
	local journey = h.ns.Route().journey
	local head = h.ns.Route().steps[1].key
	equal(head, "town:1413:380", "default card: Crossroads leads")
	h.MovePlayer(1413, BAEL_X, BAEL_Y)
	h.fire("ZONE_CHANGED_NEW_AREA")
	h.flush()
	h.ns.Choose(journey)
	h.flush()
	equal(h.ns.Route().steps[1].key, head, "default card: choosing it keeps the hold")
end

-- 15. A saved hold remembers its card: after a /reload with no journey chosen, only that card's order takes it.
do
	local saved = {}
	local function Load(charDB)
		return LoadCase({ charDB = charDB, optimised = true, level = 18, offset = 3, log = { Gann() } })
	end
	Load(saved)
	local h = Load(saved)
	equal(h.ns.Route().journey, "carry", "card reload: the default card shows")
	equal(h.ns.Route().steps[1].key, "turnin:843", "card reload: it keeps its stop")
	equal(saved.heldStep.card, "carry", "card reload: the card is saved")
	h.ns.Choose("zone:1413")
	h.flush()
	equal(h.ns.Route().steps[1].key, "town:1413:380", "card reload: the zone leads with its own stop")
	equal(#h.errors, 0, "card reload: no errors\n" .. table.concat(h.errors, "\n"))
end

-- 15b. The default card still keeps its ready hand-in ahead of the later visit after a /reload.
do
	local saved = {}
	local function Load(withWaypoint, x, y)
		return LoadCase({
			charDB = saved,
			offset = 3,
			x = x,
			y = y,
			log = { Zhevra(withWaypoint), Supplies() },
		})
	end
	local first = Load(false, ZHEVRA_X, ZHEVRA_Y)
	equal(HeadHandins(first), "845", "card reload visit: the hand-in leads")
	local area
	for _, step in ipairs(first.ns.Route().steps) do
		area = area or (step.kind == "area" and step) or nil
	end
	local again = Load(true, area.x, area.y)
	equal(HeadHandins(again), "845", "card reload visit: still its own visit")
	equal(#again.errors, 0, "card reload visit: no errors\n" .. table.concat(again.errors, "\n"))
end

-- 16. Show again puts a skipped held stop back at step 1, on the journey it was held on.
for _, optimised in ipairs({ false, true }) do
	local tag = "show again opt=" .. tostring(optimised)
	local function Load()
		local h = LoadCase({ journey = "turnins", optimised = optimised, log = { Zhevra(true), Gann(), Weapons() } })
		h.MovePlayer(1413, BAEL_X, BAEL_Y)
		h.fire("ZONE_CHANGED_NEW_AREA")
		h.flush()
		return h
	end
	local function Skip(h, step)
		h.ns.Skip(step.key, step.title)
		h.flush()
	end
	local function Head(h)
		return h.ns.Route().steps[1].key
	end

	local h = Load()
	local head = h.ns.Route().steps[1]
	equal(head.key, "town:1413:380", tag .. ": Crossroads held at Bael Modan")
	Skip(h, head)
	equal(Head(h) ~= head.key, true, tag .. ": another stop leads")
	h.ns.Unskip(head.key)
	h.flush()
	equal(Head(h), head.key, tag .. ": the held stop is back at step 1")

	local later = h.ns.Route().steps[2]
	Skip(h, later)
	h.ns.Unskip(later.key)
	h.flush()
	equal(Head(h), head.key, tag .. ": a later stop's Show again keeps the head")

	Skip(h, head)
	h.ns.Choose("carry")
	h.flush()
	local carried = Head(h)
	equal(carried ~= head.key, true, tag .. ": carry leads with another stop")
	h.ns.Unskip(head.key)
	h.flush()
	equal(Head(h), carried, tag .. ": another journey's Show again leads nothing")
	equal(#h.errors, 0, tag .. ": no errors\n" .. table.concat(h.errors, "\n"))
end

print(("held_rename_spec: %d checks passed"):format(checks))
