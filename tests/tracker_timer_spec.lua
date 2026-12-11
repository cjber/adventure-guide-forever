-- Run from the repository root: luajit tests/tracker_timer_spec.lua
--[[ A live quest timer in the guide's tracker row (#1078): the current step's block draws the game tracker's own
     countdown bar (AddTimerBar) for its running timers, anchored on the cached deadline so a re-layout keeps it still.
     A block that names each quest draws each quest's own bar, under that quest's lines; any other draws one bar for
     the soonest deadline, under the first line it lays out, since a second bar would anchor on the first bar. An
     ordinary, expired or failed timer draws none. ]]
local harness = dofile("tests/harness.lua")

local checks = 0
local function equal(actual, expected, label)
	checks = checks + 1
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)), 2)
	end
end

local NEAR = { id = 3902, title = "Scavenging Deathknell", level = 3, complete = false }
local TIMED_A = { id = 367, title = "A New Plague", level = 6, complete = false }
local TIMED_B = { id = 258, title = "A Hunter's Challenge", level = 17, complete = false }
local TIMED_C = { id = 375, title = "The Chill of Death", level = 8, complete = false }
local SHARED = { id = 385, title = "Crocolisk Hunting", level = 15, complete = false }

local function Copy(source)
	local copy = {}
	for key, value in pairs(source) do
		copy[key] = value
	end
	return copy
end

local function With(source, fields)
	local copy = Copy(source)
	for key, value in pairs(fields) do
		copy[key] = value
	end
	return copy
end

local function Objective()
	return { { type = "item", text = "Scavenged Goods: 0/6", done = false, have = 0, need = 6 } }
end

local BOARS = { { type = "monster", text = "Elder Mountain Boar slain: 0/6", done = false, have = 0, need = 6 } }
local CROCOLISKS = { { type = "monster", text = "Crocolisk slain: 0/6", done = false, have = 0, need = 6 } }

-- A timer entry as the client keeps it: total and elapsed seconds. State.Log turns it into one absolute deadline.
local function Timer(quest, total, elapsed)
	quest.timer = { total = total, elapsed = elapsed }
	return quest
end

local function Load(log)
	local h = harness.load({
		charDB = { journey = "carry" },
		completed = { 376 },
		player = { level = 18, raceID = 2, classID = 7, map = 1420, x = 0.3161, y = 0.656 },
		log = log,
	})
	h.flush()
	return h
end

-- #709's real Loch Modan stop: the timed quest's objective and an ordinary quest's area merge into one step.
local function LoadLochModan()
	local h = harness.load({
		db = { autoStart = false },
		charDB = { journey = "zone:1432" },
		completed = { 257 },
		player = { level = 17, faction = "Alliance", raceID = 4, classID = 4, map = 1432, x = 0.834, y = 0.630 },
		log = {
			With(SHARED, { objectives = CROCOLISKS }),
			Timer(With(TIMED_B, { objectives = BOARS }), 900, 30),
		},
	})
	h.flush()
	return h
end

local function Head(h)
	return h.ns.Route().steps[1]
end

-- Lays the step out as the tracker does, and returns its block and the bars it drew this layout.
local function Bars(h, key)
	h.tracker:MarkDirty()
	local block = assert(h.tracker.liveBlocks[key], "the tracker lays the step out: " .. key)
	return block, block.timers or {}
end

-- Lays a step of its own out as the current one, as the tracker does when the route reaches it.
local function BarStep(h, step)
	h.ns.Guidance.CurrentStep = function()
		return step
	end
	return Bars(h, step.key)
end

-- (a) An area step, which names each quest, draws one bar under the timed quest's own line and objective, before
-- the ordinary quest's line: its duration is the timer's total and it starts where the cached deadline counts from.
do
	local h = LoadLochModan()
	local step = Head(h)
	equal(step.key, "area:258:0", "area: the timed objective's step leads")
	local entry = h.ns.State.Log()[258]
	equal(entry.timeAllowed, 900, "area: the log entry carries the timer's total")
	local block, bars = Bars(h, step.key)
	equal(#bars, 1, "area: exactly one timer bar")
	equal(bars[1].duration, 900, "area: its duration is the timer's total")
	equal(
		bars[1].startTime,
		entry.deadline - entry.timeAllowed,
		"area: it starts at the cached deadline minus the total"
	)
	equal(bars[1].parent, 2, "area: it hangs under the timed quest's own line and objective")
	equal(block.lines[3]:find(SHARED.title, 1, true) ~= nil, true, "area: the ordinary quest's line follows it")
	equal(#h.errors, 0, "area: no errors\n" .. table.concat(h.errors, "\n"))
end

-- (a) A single quest's turn-in step draws no quest lines, so its bar sits under the first line the block lays out.
do
	local h = Load({
		{ id = 3902, title = NEAR.title, level = 3, complete = true, map = 1420, x = 0.3161, y = 0.656 },
		{ id = 367, title = TIMED_A.title, level = 6, complete = true, map = 1420, x = 0.4, y = 0.43 },
	})
	Timer(h.log[2], 600, 0)
	h.fire("QUEST_LOG_UPDATE")
	h.flush()
	local step = Head(h)
	equal(step.key, "turnin:367", "turn-in: the timed hand-in leads")
	local entry = h.ns.State.Log()[367]
	local _, bars = Bars(h, step.key)
	equal(#bars, 1, "turn-in: exactly one timer bar")
	equal(bars[1].duration, 600, "turn-in: its duration is the timer's total")
	equal(
		bars[1].startTime,
		entry.deadline - entry.timeAllowed,
		"turn-in: it starts at the cached deadline minus the total"
	)
	equal(bars[1].parent, 1, "turn-in: it hangs under the block's first line")
	equal(#h.errors, 0, "turn-in: no errors\n" .. table.concat(h.errors, "\n"))
end

-- (a) A step with no quest lines and two running timers draws one bar only, the soonest deadline's, under a real line:
-- a second bar would anchor on the first bar, whose line has no block behind it.
do
	local h = Load({ Timer(Copy(TIMED_A), 900, 60), Timer(Copy(TIMED_C), 600, 20) })
	local log = h.ns.State.Log()
	equal(log[367].deadline > log[375].deadline, true, "two timers: the second deadline is sooner")
	local step = {
		key = "town:1420",
		kind = "town",
		title = "Deathknell",
		quests = { 367, 375 },
		handins = {},
		pickups = {},
		detail = "Two quests in progress",
		zone = "Tirisfal Glades",
		reason = "quests in progress",
	}
	local block, bars = BarStep(h, step)
	equal(#bars, 1, "two timers: one bar only")
	equal(bars[1].duration, 600, "two timers: the soonest deadline's total")
	equal(bars[1].startTime, log[375].deadline - 600, "two timers: the soonest deadline anchors it")
	equal(bars[1].parent, 1, "two timers: it hangs under a real line")
	equal(type(block.lines[bars[1].parent]), "string", "two timers: that line is laid out, not a timer marker")
	equal(#h.errors, 0, "two timers: no errors\n" .. table.concat(h.errors, "\n"))
end

-- (b) A second layout reuses the same anchor: elapsed advancing with the clock leaves the cached deadline, and so the
-- bar's start, where it was.
do
	local h = LoadLochModan()
	local step = Head(h)
	local _, first = Bars(h, step.key)
	local startTime, duration = first[1].startTime, first[1].duration
	h.time = h.time + 5
	h.log[2].timer.elapsed = 35
	h.fire("QUEST_LOG_UPDATE")
	h.flush()
	equal(Head(h).key, step.key, "re-layout: the timer still leads")
	local _, again = Bars(h, step.key)
	equal(#again, 1, "re-layout: one bar, not one more each layout")
	equal(again[1].duration, duration, "re-layout: the duration is unchanged")
	equal(again[1].startTime, startTime, "re-layout: the same cached deadline anchors it")
	equal(#h.errors, 0, "re-layout: no errors\n" .. table.concat(h.errors, "\n"))
end

-- (c) An ordinary quest's step draws no timer bar.
do
	local h = Load({ With(NEAR, { objectives = Objective() }) })
	local step = Head(h)
	local block, bars = Bars(h, step.key)
	equal(type(block.lines[1]), "string", "ordinary: the step lays its lines out")
	equal(#bars, 0, "ordinary: no timer bar")
	equal(#h.errors, 0, "ordinary: no errors\n" .. table.concat(h.errors, "\n"))
end

-- (d) An expired timer is not urgent and draws no bar, even on the quest's own step.
do
	local h = Load({
		Timer({ id = 367, title = TIMED_A.title, level = 6, complete = false, objectives = Objective() }, 600, 600),
	})
	local step = Head(h)
	equal(step.key, "area:367:4", "expired: the quest's own step still lays out")
	local log = h.ns.State.Log()
	equal(log[367].deadline, nil, "expired: no deadline")
	equal(log[367].timeAllowed, nil, "expired: no duration either")
	local _, bars = Bars(h, step.key)
	equal(#bars, 0, "expired: no timer bar")
	equal(#h.errors, 0, "expired: no errors\n" .. table.concat(h.errors, "\n"))
end

-- (d) A snapshot holding a deadline the clock has already passed draws no bar: the game's tracker draws none then.
do
	local h = Load({ With(NEAR, { objectives = Objective() }), Timer(Copy(TIMED_A), 600, 0) })
	local step = Head(h)
	local entry = h.ns.Snapshot().log[367]
	equal(entry.deadline ~= nil, true, "stale: the snapshot still holds the deadline")
	h.time = entry.deadline + 1
	local _, bars = Bars(h, step.key)
	equal(#bars, 0, "stale: a deadline the clock has passed draws no bar")
	equal(#h.errors, 0, "stale: no errors\n" .. table.concat(h.errors, "\n"))
end

-- (d) A failed quest's timer draws no bar either.
do
	local h = Load({
		Timer({ id = 367, title = TIMED_A.title, level = 6, complete = false, objectives = Objective() }, 600, 0),
	})
	h.log[1].failed = true
	h.fire("QUEST_LOG_UPDATE")
	h.flush()
	local log = h.ns.State.Log()
	equal(log[367].failed, true, "failed: flagged")
	equal(log[367].deadline, nil, "failed: no deadline")
	equal(log[367].timeAllowed, nil, "failed: no duration")
	local step = {
		key = "area:367:4",
		kind = "area",
		title = TIMED_A.title,
		quests = { 367 },
		objectives = {},
		place = "Tirisfal Glades",
		zone = "Tirisfal Glades",
		reason = "quests in progress",
	}
	local _, bars = BarStep(h, step)
	equal(#bars, 0, "failed: no timer bar")
	equal(#h.errors, 0, "failed: no errors\n" .. table.concat(h.errors, "\n"))
end

-- (e) The guiding layout shows it too: no quest line there for one quest, so the bar goes under the reason line.
do
	local h = Load({ With(NEAR, { objectives = Objective() }), Timer(Copy(TIMED_A), 600, 30) })
	local step = Head(h)
	h.ns.Integrations.Guiding = function()
		return true
	end
	local entry = h.ns.State.Log()[367]
	local _, bars = Bars(h, step.key)
	equal(#bars, 1, "guiding: exactly one timer bar")
	equal(bars[1].duration, 600, "guiding: its duration is the timer's total")
	equal(
		bars[1].startTime,
		entry.deadline - entry.timeAllowed,
		"guiding: it starts at the cached deadline minus the total"
	)
	equal(bars[1].parent, 1, "guiding: it hangs under the block's first line")
	equal(#h.errors, 0, "guiding: no errors\n" .. table.concat(h.errors, "\n"))
end

print(("tracker_timer_spec: %d checks passed"):format(checks))
