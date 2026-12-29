-- Run from the repository root: luajit tests/rebuild_slice_spec.lua
-- Core.StepRebuild uses budgeted planner yield points across frames so a heavy
-- rebuild never spends its whole cost in one frame (WFA-13). The route is committed atomically: a partial build is
-- never visible, and an invalidation that lands while a build is under way earns exactly one follow-up build.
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

print("rebuild_slice_spec: the build is sliced, committed atomically, and reentrant invalidations settle")
