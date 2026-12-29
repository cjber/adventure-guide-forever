-- Run from the repository root: luajit tests/rebuild_slice_spec.lua
-- Core.StepRebuild uses budgeted planner yield points across frames so a heavy
-- rebuild never spends its whole cost in one frame (WFA-13). The route is committed atomically: a partial build is
-- never visible, an invalidation that lands while a build is under way earns exactly one follow-up build, and a stale
-- commit never ends, cancels or replaces the chosen journey (#1175).
local harness = dofile("tests/harness.lua")

-- A level-60 character with many zones of work: enough card routes that the build is sliced.
local function Load()
	local h = harness.load({
		player = { level = 60, faction = "Horde", raceID = 2, classID = 1, map = 1423, x = 0.81, y = 0.58 },
		charDB = { journey = "zone:1413" },
	})
	h.flush()
	h.clockStep = 1
	return h
end

-- The build is sliced: one frame starts it without finishing it, and the route is unchanged until the commit frame.
do
	local h = Load()
	local previous = h.ns.Route()
	h.ns.Invalidate()
	assert(h.ns.Settling(), "the build is scheduled")
	assert(h.tick() >= 1, "the first slice ran")
	assert(h.ns.Route() == previous, "a partial build is not visible: the route is unchanged mid-flight")
	h.flush()
	assert(not h.ns.Settling(), "nothing else is due")
	assert(h.ns.Route() ~= previous, "the commit replaced the route")
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- An invalidation mid-build is coalesced into exactly one follow-up build, not one per frame.
do
	local h = Load()
	local plan, builds = h.ns.Model.Plan, 0
	h.ns.Model.Plan = function(...)
		builds = builds + 1
		return plan(...) -- multi-value: the wrapper is transparent
	end
	h.ns.Invalidate()
	assert(h.tick() >= 1, "the first slice ran")
	h.ns.Invalidate()
	h.flush()
	assert(builds == 2, "a mid-build invalidation earns exactly one more build, got " .. builds)
	h.ns.Model.Plan = plan
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- A listener that invalidates the route from its own notification still settles: the follow-up build is queued, not
-- run reentrantly inside the notify, and it is queued exactly once (a second chain would resume the same coroutine,
-- giving a spurious extra notification and double-slice frames).
do
	local h = Load()
	local plan, builds, notifies = h.ns.Model.Plan, 0, 0
	h.ns.Model.Plan = function(...)
		builds = builds + 1
		return plan(...) -- multi-value: the wrapper is transparent
	end
	local fired = false
	h.ns.OnRouteChange(function()
		notifies = notifies + 1
		if not fired then
			fired = true
			h.ns.Invalidate()
		end
	end)
	h.ns.Invalidate()
	h.flush()
	h.ns.Model.Plan = plan
	assert(fired, "the listener ran")
	assert(not h.ns.Settling(), "a reentrant invalidation still settles")
	assert(builds == 2, "the reentrant invalidation earns exactly one more build, got " .. builds)
	assert(notifies == 2, "exactly one notification per committed build, got " .. notifies)
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- Helper for #1175: holds Core.lua's C_Timer.After callbacks so a spec can step StepRebuild slice by slice while
-- QuestieSource and other timers run normally.
local function LoadHeldCore(options)
	local coreTimers, readyFn = {}, nil
	local loadOpts = {}
	for key, value in pairs(options) do
		loadOpts[key] = value
	end
	local questie = loadOpts.questie
	local isDoable = loadOpts.isDoable
	loadOpts.questie = nil
	loadOpts.isDoable = nil
	loadOpts.setup = function(loaded)
		if questie then
			local ready = questie == "ready"
			loaded.G.Questie = {
				API = {
					isReady = ready,
					RegisterOnReady = function(fn)
						if ready then
							fn()
						else
							readyFn = fn
						end
					end,
				},
			}
			loaded.G.QuestieLoader = {
				ImportModule = function()
					return {
						IsDoable = isDoable or function()
							return true
						end,
					}
				end,
			}
		end
		local after = loaded.G.C_Timer.After
		loaded.G.C_Timer.After = function(delay, fn)
			if delay >= 60 then
				return
			end
			if debug.getinfo(fn, "S").source:find("Core/Core.lua", 1, true) then
				coreTimers[#coreTimers + 1] = fn
				return
			end
			return after(delay, fn)
		end
	end
	local h = harness.load(loadOpts)
	local function stepCore()
		local fn = table.remove(coreTimers, 1)
		assert(fn, "expected a queued Core timer")
		h.call(fn)
	end
	local function drainCore()
		local steps = 0
		while #coreTimers > 0 do
			steps = steps + 1
			assert(steps < 200, "Core timers did not settle")
			h.call(table.remove(coreTimers, 1))
		end
		h.flush()
		while #coreTimers > 0 do
			steps = steps + 1
			assert(steps < 200, "Core timers did not settle after flush")
			h.call(table.remove(coreTimers, 1))
		end
		h.flush()
	end
	return h,
		coreTimers,
		stepCore,
		drainCore,
		function()
			h.G.Questie.API.isReady = true
			if readyFn then
				readyFn()
			end
		end
end

-- A saved catalogue, so a login adopts it at once and only the route's plan is stepped. Each load gets its own.
local corpusData = harness.data()
local function SavedDB()
	local built = harness.load({ questiedb = harness.questieMirror(corpusData), version = "0.8.0" })
	return built.G.AdventureGuideForeverCharDB
end
local DUROTAR_LOG = {
	{ id = 900002, title = "Durotar task", level = 18, complete = true, map = 1411, x = 0.5, y = 0.5 },
}

-- #1175: Questie becoming ready between slices of a login plan leaves the first build stale. The stale route is still
-- shown, but neither Ended nor Restore acts on it: "zone:1413" stays chosen, autoStart does not start another card on
-- the stale commit, and the follow-up build selects and starts "zone:1413".
do
	local charDB = SavedDB()
	charDB.journey = "zone:1413"
	local h, coreTimers, stepCore, drainCore, questieReady = LoadHeldCore({
		version = "0.8.0",
		questiedb = harness.questieMirror(corpusData),
		questie = "delayed",
		spf = "v1",
		db = { autoStart = true },
		charDB = charDB,
		player = { level = 18, faction = "Horde", raceID = 2, classID = 7, map = 1413, x = 0.52, y = 0.30 },
		log = DUROTAR_LOG,
	})
	assert(h.ns.QuestieStatus.state == "questie", "saved catalogue adopted before planning")
	-- Slice 1 plans with Questie.API.isReady == false (only "carry" is offered; "zone:1413" is absent) and yields.
	stepCore()
	assert(#coreTimers > 0, "StepRebuild yielded after slice 1")
	-- Questie becomes ready mid-plan, invalidating the in-flight build before slice 2 commits it.
	questieReady()
	-- Slice 2 commits the stale route and queues the follow-up build (RefreshTravel may also queue on coreTimers).
	stepCore()
	assert(h.ns.Route().chosen == false, "the stale route is still shown while the follow-up build runs")
	assert(
		h.ns.Route().journeys[1] and h.ns.Route().journeys[1].key == "carry",
		"the stale route is still committed with its provisional cards"
	)
	assert(
		h.ns.Prefs().journey == "zone:1413",
		"stale commit must keep prefs.journey, got " .. tostring(h.ns.Prefs().journey)
	)
	assert(
		(h.spf.NavigateRoute or 0) == 0,
		"stale commit must not auto-start another journey, got " .. tostring(h.spf.NavigateRoute)
	)
	assert(h.ns.Prefs().guided == nil, "stale commit must not record another guided journey")
	assert(h.ns.RouteStale(), "the committed route reports itself as stale")
	-- Drain the follow-up build: "zone:1413" is chosen and started by Restore/autoStart.
	drainCore()
	assert(not h.ns.RouteStale(), "the follow-up build clears RouteStale")
	assert(h.ns.Prefs().journey == "zone:1413", "zone:1413 stays chosen after the follow-up build")
	assert(h.ns.Route().chosen == true, "the follow-up route marks zone:1413 chosen")
	assert(h.ns.Route().journey == "zone:1413", "the follow-up route leads with zone:1413")
	assert(h.ns.Prefs().guided == "zone:1413", "Restore starts the saved journey once the fresh build commits")
	assert(
		h.spf.NavigateRoute == 1,
		"Shortest Path is handed only the saved journey, got " .. tostring(h.spf.NavigateRoute)
	)
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- #1175: when AGF already owns guidance for the chosen journey, a stale commit lacking that journey neither cancels
-- guidance nor starts another journey; the follow-up build keeps the journey and its guidance intact.
do
	local doable = true
	local charDB = SavedDB()
	charDB.journey = "zone:1413"
	local h, coreTimers, stepCore, drainCore = LoadHeldCore({
		version = "0.8.0",
		questiedb = harness.questieMirror(corpusData),
		questie = "ready",
		isDoable = function()
			return doable
		end,
		spf = "v1",
		db = { autoStart = true },
		charDB = charDB,
		player = { level = 18, faction = "Horde", raceID = 2, classID = 7, map = 1413, x = 0.52, y = 0.30 },
		log = DUROTAR_LOG,
	})
	drainCore()
	assert(h.ns.Route().chosen and h.ns.Route().journey == "zone:1413", "initial build selects zone:1413")
	assert(h.ns.Guidance.Owns(), "AGF owns guidance for zone:1413")
	assert(h.ns.Prefs().guided == "zone:1413", "zone:1413 is guided")
	local navBefore, cancelBefore = h.spf.NavigateRoute or 0, h.spf.Cancel or 0
	-- Start a sliced full build while Questie reports no Barrens pickups doable, then restore and invalidate.
	doable = false
	h.fire("QUEST_LOG_UPDATE")
	h.ns.Invalidate()
	h.flush()
	stepCore()
	assert(#coreTimers > 0, "StepRebuild yielded after slice 1")
	doable = true
	h.fire("QUEST_LOG_UPDATE")
	h.ns.Invalidate()
	h.flush()
	-- Slice 2 commits the stale route (chosen == false, lacking zone:1413).
	stepCore()
	assert(h.ns.Route().chosen == false, "the stale route lacks the chosen journey")
	assert(h.ns.RouteStale(), "the committed route is marked stale")
	assert(h.ns.Prefs().journey == "zone:1413", "stale commit keeps the chosen journey")
	assert(h.ns.Guidance.Owns(), "stale commit does not cancel guidance AGF owns")
	assert(h.ns.Prefs().guided == "zone:1413", "stale commit keeps prefs.guided")
	assert((h.spf.Cancel or 0) == cancelBefore, "Shortest Path Cancel was not called on the stale commit")
	assert((h.spf.NavigateRoute or 0) == navBefore, "no other journey was started on the stale commit")
	-- Drain the follow-up build: zone:1413 returns and guidance stayed uninterrupted.
	drainCore()
	assert(not h.ns.RouteStale(), "fresh follow-up build is not stale")
	assert(h.ns.Route().chosen and h.ns.Route().journey == "zone:1413", "zone:1413 returns chosen")
	assert(h.ns.Guidance.Owns(), "AGF still owns guidance")
	assert((h.spf.Cancel or 0) == cancelBefore, "guidance was never cancelled")
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- #1175: a journey that really ended still ends on the following build, with its completion shown once, whether the
-- turn-in happened mid-plan (stale commit still has chosen == true) or before the stale plan (chosen == false). A fight
-- that starts while the following build runs puts the ending off until it is over, never loses it (#1176).
for _, mode in ipairs({ "mid-plan", "before-plan", "fight" }) do
	local h, coreTimers, stepCore, drainCore = LoadHeldCore({
		spf = "v1",
		db = { maxQuestLevelOffset = 10, autoStart = false },
		completed = { 844 },
		logMax = 40,
		log = {
			{ id = 845, title = "The Zhevra", level = 13, complete = true, map = 1413, x = 0.5223, y = 0.3101 },
			{ id = 843, title = "Gann's Reclamation", level = 23, complete = false },
		},
	})
	drainCore()
	h.ns.Choose("turnins", true)
	drainCore()
	assert(h.ns.Route().chosen and h.ns.Route().journey == "turnins", mode .. ": turnins chosen")
	assert(h.ns.Guidance.Owns(), mode .. ": turnins guided")

	local function TurnIn845()
		for index, entry in ipairs(h.log) do
			if entry.id == 845 then
				table.remove(h.log, index)
				break
			end
		end
		h.fire("QUEST_TURNED_IN", 845, 0, 0)
	end

	if mode == "mid-plan" then
		h.ns.Invalidate()
		stepCore()
		assert(#coreTimers > 0, mode .. ": StepRebuild yielded after slice 1")
		TurnIn845()
	else
		TurnIn845()
		h.flush()
		stepCore()
		assert(#coreTimers > 0, mode .. ": StepRebuild yielded after slice 1")
		h.ns.Invalidate()
	end
	-- Slice 2 commits the stale build: the turnedIn latch must survive and nothing ends yet.
	stepCore()
	assert(h.ns.Prefs().journey == "turnins", mode .. ": stale commit does not end the journey early")
	assert(h.ns.Guidance.Owns(), mode .. ": stale commit keeps guidance until the fresh build")
	assert(#h.fanfares == 0, mode .. ": completion is not shown on the stale commit")
	if mode == "fight" then
		-- The stale commit's travel frame comes first, then the follow-up's first slice.
		stepCore()
		stepCore()
		assert(#coreTimers > 0, mode .. ": the follow-up yielded after slice 1")
		h.SetCombat(true)
		drainCore()
		assert(h.ns.Prefs().journey == "turnins" and #h.fanfares == 0, mode .. ": nothing ends while it lasts")
		h.SetCombat(false)
	end
	-- Follow-up build commits the fresh route: the journey ends and shows its completion once.
	drainCore()
	assert(not h.ns.RouteStale(), mode .. ": follow-up build is not stale")
	assert(h.ns.Prefs().journey == nil, mode .. ": journey ends on the following build")
	assert(not h.ns.Guidance.Owns(), mode .. ": ended journey stops its guidance")
	assert(h.tracker.layoutOrder[1] == "journey-complete", mode .. ": completion shows in the tracker")
	assert(#h.fanfares == 1 and h.fanfares[1] == "journey-complete", mode .. ": completion fanfare glows once")
	assert(#h.errors == 0, mode .. ": " .. table.concat(h.errors, "\n"))
end

-- With no completed-quest data the empty route is current, not stale: the focus AGF saved before the /reload goes.
do
	local h = harness.load({
		completedPending = true,
		initialLogin = false,
		charDB = { journey = "carry", focus = 843 },
		log = { { id = 843, title = "Gann's Reclamation", level = 23, complete = false } },
		setup = function(loaded)
			loaded.superTrackedQuest = 843
		end,
	})
	assert(not h.ns.State.Ready() and not h.ns.RouteStale(), "the empty route is current")
	assert(h.ns.Prefs().focus == nil and h.superTrackedQuest == 0, "the saved focus is cleared")
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- #1176: a plan can start out of combat and commit in combat, where Guidance skips Restore, Ended and StopUnchosen.
local function LoadGuided()
	local coreTimers = {}
	local h = harness.load({
		spf = "v1",
		db = { autoStart = false },
		charDB = { journey = "zone:1413", guided = "zone:1413" },
		player = { level = 18, faction = "Horde", raceID = 2, classID = 7, map = 1413, x = 0.52, y = 0.30 },
		setup = function(loaded)
			local after = loaded.G.C_Timer.After
			loaded.G.C_Timer.After = function(delay, fn)
				if debug.getinfo(fn, "S").source:find("Core/Core.lua", 1, true) then
					coreTimers[#coreTimers + 1] = fn
					return
				end
				return after(delay, fn)
			end
		end,
	})
	local function drainCore()
		local steps = 0
		while #coreTimers > 0 do
			steps = steps + 1
			assert(steps < 200, "Core timer queue did not settle")
			h.call(table.remove(coreTimers, 1))
		end
		h.flush()
	end
	return h, coreTimers, drainCore
end

-- Combat starts after the first slice and ends after the commit: guidance is restored once after combat.
do
	local h, coreTimers, drainCore = LoadGuided()
	local first = table.remove(coreTimers, 1)
	assert(first, "StepRebuild queued")
	h.call(first)
	assert(#coreTimers > 0, "StepRebuild yielded after the first slice")
	h.SetCombat(true)
	drainCore()
	assert(h.spf.NavigateRoute == 0, "guidance does not restore in combat, got " .. h.spf.NavigateRoute)
	local plansDuring = h.modelCalls.Plan or 0
	h.SetCombat(false)
	drainCore()
	assert(h.spf.NavigateRoute == 1, "guidance is restored once after combat, got " .. h.spf.NavigateRoute)
	assert(
		(h.modelCalls.Plan or 0) == plansDuring + 1,
		"one post-combat build restores guidance, got " .. ((h.modelCalls.Plan or 0) - plansDuring)
	)
	assert(h.ns.Prefs().guided == "zone:1413", "guided journey kept")
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- No extra build when combat never happened during a build, even if a fight happens later with no commits.
do
	local h, _, drainCore = LoadGuided()
	local plansBefore = h.modelCalls.Plan or 0
	drainCore()
	assert(h.spf.NavigateRoute == 1, "guidance restores on the out-of-combat commit, got " .. h.spf.NavigateRoute)
	assert(
		(h.modelCalls.Plan or 0) == plansBefore + 1,
		"no extra build when combat never happened, got " .. ((h.modelCalls.Plan or 0) - plansBefore)
	)
	local plansSettled = h.modelCalls.Plan or 0
	h.SetCombat(true)
	h.SetCombat(false)
	drainCore()
	assert(
		(h.modelCalls.Plan or 0) == plansSettled,
		"a later fight with no commits causes no extra build, got " .. ((h.modelCalls.Plan or 0) - plansSettled)
	)
	assert(h.spf.NavigateRoute == 1, "guidance stays restored once, got " .. h.spf.NavigateRoute)
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

print("rebuild_slice_spec: the build is sliced, committed atomically, and stale commits wait before ending journeys")
