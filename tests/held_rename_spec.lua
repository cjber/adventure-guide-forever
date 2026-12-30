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
	local pref, prefAt = Model.MatchHeld({ key = "town:1413:380:2", work = {} }, { baseTown })
	equal(pref, baseTown, "fallback: numbered-visit prefix matches")
	equal(prefAt, 1, "fallback: returns matching index")
end

print(("held_rename_spec: %d checks passed"):format(checks))
