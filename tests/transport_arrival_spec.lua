-- Run from the repository root: luajit tests/transport_arrival_spec.lua
-- Travel to another continent (docs/design.md §4.2, #1013): the held step and the committed order last until the player
-- reaches another continent, not until the held step is on one, and the first build after the arrival orders the route
-- from where they landed. A dwarf hunter with two Darkshore hand-ins, Onu in the south and Gyromast's Revenge in the
-- north, and Operation Recombobulation in Dun Morogh, in both route modes.
local harness = dofile("tests/harness.lua")

local checks = 0
local function equal(actual, expected, label)
	checks = checks + 1
	assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local ONU, GYROMAST, GNOMES = "turnin:948", "turnin:2078", "area:412:4"
local function Darkshore()
	return {
		{ id = 948, title = "Onu", level = 17, complete = true },
		{ id = 2078, title = "Gyromast's Revenge", level = 20, complete = true },
	}
end
local function Recombobulation()
	return { id = 412, title = "Operation Recombobulation", level = 10, complete = false }
end

local function Load(optimised, log, saved, map, x, y)
	local h = harness.load({
		spf = "v1",
		db = { autoStart = false, optimisedRoute = optimised },
		charDB = saved or { journey = "carry" },
		player = {
			level = 19,
			faction = "Alliance",
			raceID = 3,
			classID = 3,
			map = map or 1426,
			x = x or 0.248,
			y = y or 0.428,
		},
		log = log,
	})
	h.flush()
	return h
end

local function Rebuild(h)
	h.ns.Invalidate()
	h.flush()
	return h.ns.Route().steps[1].key
end

local function Move(h, map, x, y)
	h.MovePlayer(map, x, y)
	return Rebuild(h)
end

for _, optimised in ipairs({ false, true }) do
	local mode = optimised and "optimised" or "nearest"

	-- Waiting for the boat at Menethil Harbor with Onu held: a quest accepted on this side does not postpone it.
	do
		local h = Load(optimised, Darkshore())
		equal(h.ns.Route().steps[1].key, ONU, mode .. " dock: Onu leads from Dun Morogh")
		Move(h, 1437, 0.10, 0.60)
		h.log[#h.log + 1] = Recombobulation()
		equal(Rebuild(h), ONU, mode .. " dock: a new quest on this continent leaves the stop sailed for at step 1")
		equal(Move(h, 1439, 0.325, 0.44), ONU, mode .. " dock: and it leads off the boat")
		equal(#h.errors, 0, mode .. " dock: no errors\n" .. table.concat(h.errors, "\n"))
	end

	-- A Dun Morogh area leads, then the player sails to Auberdine: the nearest Darkshore stop comes first.
	do
		local log = Darkshore()
		log[#log + 1] = Recombobulation()
		local h = Load(optimised, log)
		equal(h.ns.Route().steps[1].key, GNOMES, mode .. " sail: the Dun Morogh area leads")
		equal(Move(h, 1439, 0.325, 0.44), ONU, mode .. " sail: off the boat the nearest Darkshore stop leads")
		equal(Rebuild(h), ONU, mode .. " sail: a second rebuild keeps it")
		equal(#h.errors, 0, mode .. " sail: no errors\n" .. table.concat(h.errors, "\n"))
	end

	-- Onu is held from Dun Morogh, but the player arrives beside Gyromast's Revenge. A loading screen that places them
	-- nowhere on the way keeps the route, and does not hide the arrival from the build after it.
	do
		local h = Load(optimised, Darkshore())
		equal(h.ns.Route().steps[1].key, ONU, mode .. " arrive: Onu leads from Dun Morogh")
		equal(Move(h, nil, nil, nil), ONU, mode .. " arrive: an unknown place keeps the head")
		equal(Move(h, 1439, 0.5666, 0.15), GYROMAST, mode .. " arrive: the stop beside the arrival leads")
		-- The step held from the arrival on holds again: walking south does not swap it.
		equal(Move(h, 1439, 0.4355, 0.74), GYROMAST, mode .. " arrive: a walk on the same continent keeps it")
		equal(#h.errors, 0, mode .. " arrive: no errors\n" .. table.concat(h.errors, "\n"))
	end

	-- Reload after landing, before a full build has seen the new continent.
	do
		local saved = { journey = "carry" }
		local h = Load(optimised, Darkshore(), saved)
		equal(h.ns.Route().steps[1].key, ONU, mode .. " reload: Onu leads from Dun Morogh")
		equal(saved.heldStep and saved.heldStep.key, ONU, mode .. " reload: Onu was saved as the held step")
		h.MovePlayer(1439, 0.5666, 0.15)
		local again = Load(optimised, Darkshore(), saved, 1439, 0.5666, 0.15)
		equal(again.ns.Route().steps[1].key, GYROMAST, mode .. " reload: the stop beside the arrival leads")
		equal(#again.errors, 0, mode .. " reload: no errors\n" .. table.concat(again.errors, "\n"))
		local sameShore = Load(optimised, Darkshore(), saved, 1439, 0.4355, 0.74)
		equal(sameShore.ns.Route().steps[1].key, GYROMAST, mode .. " reload: the same continent keeps the held step")
	end

	-- The combat refresh holds the step until a full build can plan from the landing.
	do
		local h = Load(optimised, Darkshore())
		local before = h.ns.Route()
		equal(before.steps[1].key, ONU, mode .. " combat: Onu leads from Dun Morogh")
		h.SetCombat(true)
		equal(Move(h, 1439, 0.5666, 0.15), ONU, mode .. " combat: the refresh keeps Onu")
		equal(h.ns.Route() ~= before, true, mode .. " combat: the refresh committed a route")
		h.SetCombat(false)
		h.flush()
		equal(h.ns.Route().steps[1].key, GYROMAST, mode .. " combat: the stop beside the arrival leads after combat")
		equal(#h.errors, 0, mode .. " combat: no errors\n" .. table.concat(h.errors, "\n"))
	end
end

print(("transport_arrival_spec: %d checks passed"):format(checks))
