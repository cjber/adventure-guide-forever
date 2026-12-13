-- Run from the repository root: luajit tests/regression_spec.lua
-- One test per defect that crossed features: town offers, guidance, the tracker, PvP progress, skips, custom order,
-- saved preferences and sounds.
local harness = dofile("tests/harness.lua")
local characters = dofile("tests/fixtures/characters.lua")
local checks, failures = 0, {}
local function eq(actual, expected, label)
	checks = checks + 1
	assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function test(name, run)
	local ok, err = pcall(run)
	if not ok then
		failures[#failures + 1] = name .. ": " .. err
	end
end
-- These ordering checks pin the planned (beta) ordering; the default nearest order has its own spec.
local function fixture(ns, name)
	for _, value in ipairs(characters.list) do
		if value.name == name then
			local player, completed, log, prefs = characters.Resolve(ns.Data, value)
			prefs.optimisedRoute = true
			return player, completed, log, prefs
		end
	end
	error("Missing fixture: " .. name)
end

test("rejected town offers", function()
	local ns = harness.load({}).ns
	local player, completed, log, prefs = fixture(ns, "human18_redridge")
	local route = ns.Model.Plan(ns.Data, player, completed, log, prefs)
	local town = route.steps[1]
	eq(town.key, "town:1433:69", "Lakeshire visit")
	for _, id in ipairs(town.pickups) do
		eq(id == 92 or id == 116, false, "filtered work stays out of the town offers")
	end
	-- 118, 129, 3741 and 120: Show of Force (98407) waits for Encroaching Gnolls (244).
	eq(#town.pickups, 4, "only filtered offers remain in Lakeshire")
	player, completed, log, prefs = fixture(ns, "ne23_darkshore")
	route = ns.Model.Plan(ns.Data, player, completed, log, prefs)
	for _, step in ipairs(route.steps) do
		if step.key == "town:1440:415" then
			eq(table.concat(step.pickups, ","), "1070,991,1056", "scripted escort 976 stays rejected")
		end
	end
end)

test("independent guidance survives a route update", function()
	for _, spf in ipairs({ false, "ended" }) do
		local h = harness.load({
			spf = spf or nil,
			charDB = {
				journey = "zone:1413",
			},
			entrances = { [36] = { map = 1436, x = 0.42, y = 0.71 } },
		})
		eq(h.ns.Dungeons.GoEntrance(36), true, "entrance guidance starts")
		h.fire("QUEST_LOG_UPDATE")
		h.flush()
		eq(h.ns.Guidance.Owns(), true, "unrelated destination remains owned")
		eq(#h.errors, 0, "no event errors")
	end
end)

test("guidance resolves the live step", function()
	local h = harness.load({ spf = "ended" })
	local ns = h.ns
	local function town(count)
		local pickups = count == 2 and { 1, 2 } or { 2 }
		return {
			key = "town:test",
			kind = "town",
			quests = pickups,
			pickups = pickups,
			handins = {},
			title = "Pick up " .. count,
			reason = "Town",
			detail = "",
			map = 1413,
			x = 0.53,
			y = 0.3,
		}
	end
	local live = town(2)
	ns.Model.Plan = function()
		local steps = { live }
		return {
			chosen = true,
			journey = "test",
			steps = steps,
			journeys = {
				{ key = "test", kind = "story", title = "Town", subline = "", map = 1413, steps = steps },
			},
		}
	end
	ns.Choose("test", true)
	h.flush()
	local sent = ns.Guidance.CurrentStep()
	eq(sent, live, "initial snapshot")
	live = town(1)
	-- A change that plans in full (a quest-log event that moves only counts repaints them instead: count_repaint_spec).
	h.fire("ZONE_CHANGED_NEW_AREA")
	h.flush()
	eq(ns.Guidance.CurrentStep(), live, "SPF index resolves to the live route object")
	eq(
		h.tracker.liveBlocks[live.key].header,
		h.ns.Overview.VerbMarkup(live, 14) .. live.title,
		"tracker uses the refreshed title"
	)
	eq(#h.errors, 0, "no refresh errors")
end)

test("town tracker does not duplicate detailed giver rows", function()
	local h = harness.load({ spf = "ended" })
	local step = {
		key = "town:details",
		kind = "town",
		quests = { 1, 2 },
		title = "Visit Town",
		reason = "Town",
		detail = "Town",
		givers = { "Mira", "Nora" },
		checklist = { { text = "Mira: Pick up 1" }, { text = "Nora: Pick up 1" } },
		spots = {},
		place = "Town",
		zone = "Zone",
	}
	h.ns.Integrations.Guiding = function()
		return false
	end
	h.ns.Guidance.CurrentStep = function()
		return step
	end
	h.ns.Integrations.Travel = function() end
	h.ns.Route = function()
		return { steps = { step } }
	end
	h.tracker:MarkDirty()
	h.flush()
	local block = h.tracker.liveBlocks[step.key]
	eq(#block.order, 2, "only detailed giver rows remain")
	eq(block.lines[1], "Mira: Pick up 1", "first giver action remains")
	eq(block.lines[2], "Nora: Pick up 1", "second giver action remains")
	step.checklist = nil
	h.tracker:MarkDirty()
	h.flush()
	eq(block.lines[1], table.concat(step.givers, h.ns.L.LIST_SEPARATOR), "summary remains without a checklist")
	step.checklist = { { text = "Mira: Pick up 1" } }
	step.reason = "Continues the story"
	h.tracker:MarkDirty()
	h.flush()
	eq(block.lines[1], step.reason, "meaningful story reason remains beside the checklist")
end)

test("skipped giver can be shown again", function()
	local h = harness.load({
		charDB = { journey = "zone:1413" },
		completed = { 844 },
		log = { { id = 845, title = "The Zhevra", level = 13, complete = true, map = 1413, x = 0.5223, y = 0.3101 } },
	})
	local ns = h.ns
	local town = ns.Route().steps[1]
	local giver = town.checklist[1]
	eq(ns.Order.SkipGiver(town.key, giver.key), true, "giver skipped")
	h.flush()
	eq(#ns.Skipped(), 1, "skip is visible in Show again")
	ns.Unskip(ns.Skipped()[1].key)
	h.flush()
	eq(ns.Prefs().skipped[ns.Model.GiverSkip(town, giver.key)], nil, "Show again clears giver skip")
	eq(next(ns.Order.SkippedQuests()), nil, "Show again restores pickup eligibility")
	eq(#ns.Skipped(), 0, "skip menu cleared")
	town = ns.Route().steps[1]
	local checkedHandin = false
	for _, row in ipairs(town.checklist) do
		if #row.handins > 0 then
			checkedHandin = true
			eq(ns.Order.SkipGiver(town.key, row.key), true, "hand-in giver skipped")
			h.flush()
			eq(#ns.Skipped(), 1, "hand-in skip is also visible")
			ns.Unskip(ns.Skipped()[1].key)
			h.flush()
			local restored = false
			for _, step in ipairs(ns.Route().steps) do
				for _, id in ipairs(ns.Model.Handins(step)) do
					restored = restored or id == row.handins[1]
				end
			end
			eq(restored, true, "Show again restores the hand-in")
			break
		end
	end
	eq(checkedHandin, true, "fixture has a hand-in giver")
end)

test("rebuilds preserve absent custom positions", function()
	local ns = harness.load({}).ns
	local keys = { "b", "a", "c" }
	local function apply(names)
		local steps = {}
		for _, key in ipairs(names) do
			steps[#steps + 1] = { key = key, kind = "trainer", quests = {} }
		end
		local result = {}
		for _, step in ipairs(ns.Order.Merge(ns.Data, steps, keys)) do
			result[#result + 1] = step.key
		end
		return table.concat(result, ",")
	end
	eq(apply({ "a", "c", "new1", "new2" }), "a,c,new1,new2", "absent step omitted")
	eq(apply({ "a", "b", "c", "new2", "new1" }), "b,a,c,new2,new1", "returning priority and fresh suggested order")
	eq(table.concat(keys, ","), "b,a,c", "rebuild does not write preferences")
end)

test("legacy time limits cannot truncate a journey", function()
	local baseline = harness.load({ charDB = { journey = "zone:1413" } })
	for _, commit in ipairs({
		{ journey = "zone:1413", minutes = 15, keys = {} },
		{ journey = "zone:1413", minutes = 15, keys = {}, members = "bad" },
		false,
	}) do
		local h = harness.load({ charDB = { journey = "zone:1413", sessionMinutes = 15, sessionCommit = commit } })
		eq(h.ns.Prefs().sessionMinutes, nil, "retired time preference removed")
		eq(h.ns.Prefs().sessionCommit, nil, "retired route cap removed")
		eq(#h.ns.Route().steps, #baseline.ns.Route().steps, "whole journey survives old saved limits")
		for index, step in ipairs(h.ns.Route().steps) do
			eq(step.key, baseline.ns.Route().steps[index].key, "saved limits do not change the route")
		end
		eq(#h.errors, 0, "legacy settings load without errors")
	end
end)

-- Deep equality on plain saved-variable values: same keys, same types, same leaves.
local function same(actual, expected, label)
	checks = checks + 1
	local function walk(a, e, path)
		if type(e) ~= "table" then
			assert(a == e, label .. path .. ": expected " .. tostring(e) .. ", got " .. tostring(a))
			return
		end
		assert(type(a) == "table", label .. path .. ": expected a table, got " .. tostring(a))
		for key, value in pairs(e) do
			walk(a[key], value, path .. "." .. tostring(key))
		end
		for key in pairs(a) do
			assert(e[key] ~= nil, label .. path .. ": unexpected key " .. tostring(key))
		end
	end
	walk(actual, expected, "")
end

test("a malformed character save is cleaned field by field on load", function()
	local saved = harness.load({
		charDB = {
			recommendationFocus = 1,
			zone = 1413,
			journey = "story:1413",
			guided = 5,
			focus = "f",
			left = "r",
			waypoint = { map = 1, x = "a", y = 2 },
			completedStories = {
				s = { title = "S", quest = 1 },
				t = { title = "T" },
				[4] = { title = "x", quest = 1 },
			},
			activity = {
				questTurnIns = -1,
				lastEventUnix = "x",
				quests = {
					[5] = 3,
					[6] = 0,
					x = { count = 2 },
					[7] = { count = 2.7, eventUnix = "no" },
					[8] = { count = 1, eventUnix = 99 },
					[9] = 2.5,
				},
			},
			notInterested = {
				a = "Title",
				b = { title = "T", chosen = false },
				c = { title = "C", chosen = true },
				d = {},
				[3] = "x",
			},
			pinned = { [1] = true, [2] = false, x = true },
			notOffered = { [1] = 5, [2] = "y", z = 3 },
			asides = { k = "text", [1] = "n", m = 2 },
			customOrders = { k = { "a", "a", 3, "b" }, [2] = { "z" }, j = "bad" },
		},
	})
	eq(#saved.errors, 0, "malformed save loads without errors")
	local db = saved.G.AdventureGuideForeverCharDB
	for _, retired in ipairs({ "recommendationFocus", "zone", "guided", "focus", "left", "waypoint" }) do
		eq(db[retired], nil, retired .. " dropped")
	end
	eq(db.journey, "zone:1413", "story journey renamed to its zone")
	same(db.completedStories, { s = { title = "S", quest = 1 } }, "completedStories")
	same(db.activity, {
		questTurnIns = 0,
		quests = { [5] = { count = 3 }, [7] = { count = 2 }, [8] = { count = 1, eventUnix = 99 }, [9] = { count = 2 } },
	}, "activity")
	same(
		db.notInterested,
		{ a = { title = "Title" }, b = { title = "T" }, c = { title = "C", chosen = true } },
		"notInterested"
	)
	same(db.pinned, { [1] = true }, "pinned")
	same(db.notOffered, { [1] = 5 }, "notOffered")
	same(db.asides, { k = "text" }, "asides")
	same(db.customOrders, { k = { "a", "b" } }, "customOrders")

	for _, row in ipairs({
		{ charDB = { journey = "nextzone:1413" }, journey = "zone:1413" },
		{ charDB = { journey = 3 }, journey = nil },
		{ charDB = { journey = "dungeon:7" }, journey = "dungeon:7", planned = { [7] = true } },
		{ charDB = { journey = "dungeon:7", plannedDungeons = {} }, journey = "dungeon:7", planned = {} },
	}) do
		local h = harness.load({ charDB = row.charDB })
		local label = "journey " .. tostring(row.charDB.journey)
		eq(h.G.AdventureGuideForeverCharDB.journey, row.journey, label)
		if row.planned then
			same(h.G.AdventureGuideForeverCharDB.plannedDungeons, row.planned, label .. " plannedDungeons")
		end
	end
end)

test("story-end sound follows the documented fanfare", function()
	local h = harness.load({})
	local ns = h.ns
	local last
	for id in pairs(ns.Data.quests) do
		local story = ns.Model.Story(ns.Data, id)
		if story and story.total == story.chapter then
			last = math.min(last or id, id)
		end
	end
	h.fire("QUEST_TURNED_IN", assert(last))
	h.flush()
	eq(#h.sounds, 1, "story end plays over the stock turn-in sound")
	eq(h.sounds[1], h.G.SOUNDKIT.UI_SCENARIO_STAGE_END, "documented stage-end sound")
	h.fire("QUEST_TURNED_IN", last)
	h.flush()
	eq(#h.sounds, 1, "duplicate turn-in does not replay")
	ns.Sound.Complete("ordinary step")
	eq(#h.sounds, 1, "ordinary step sounds remain suppressed")
end)

test("shared quest and faction helpers", function()
	local ns = harness.load({}).ns
	eq(ns.Model.HasBit(1, 0), false, "unknown faction cannot match a restricted NPC")
	eq(ns.Model.HasBit(0, 0), true, "neutral NPC needs no faction")
	local turnin = { kind = "turnin", quests = { 1 } }
	eq(ns.Model.Handins(turnin), turnin.quests, "standalone turn-in uses its quests")
	local town = { kind = "town", quests = { 1, 2 }, handins = { 1 } }
	eq(ns.Model.Handins(town), town.handins, "town pickups are not hand-ins")
	eq(#ns.Model.Handins({ kind = "area", quests = { 1 } }), 0, "objective work is not a hand-in")
end)

test("town counts omit zeros", function()
	local ns = harness.load({}).ns
	local town = { kind = "town", place = "Town", quests = { 1, 2 }, pickups = { 1, 2 }, handins = {} }
	ns.Model.StepTitle({ quests = {} }, {}, town)
	eq(town.title, "Visit Town: Pick up 2", "pickup-only title")
	town.pickups, town.handins = {}, { 1, 2 }
	ns.Model.StepTitle({ quests = {} }, {}, town)
	eq(town.title, "Visit Town: Turn in 2", "hand-in-only title")
end)

assert(#failures == 0, table.concat(failures, "\n"))
print(("regression_spec: %d checks passed"):format(checks))
