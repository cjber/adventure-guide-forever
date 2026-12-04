-- Run from the repository root: luajit tests/held_route_order_spec.lua
-- Walking into another objective area while a hand-in is held must preserve the order after that hand-in (#1015).
local harness = dofile("tests/harness.lua")

local function equal(actual, expected, label)
	assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local h = harness.load({
	db = { autoStart = false, optimisedRoute = true },
	charDB = { journey = "carry" },
	player = { level = 15, faction = "Alliance", raceID = 1, classID = 1, map = 1436, x = 0.5633, y = 0.4752 },
	log = {
		{ id = 109, title = "Report to Gryan Stoutmantle", level = 10, complete = true },
		{ id = 92744, title = "Murloc Gills", level = 12, complete = false },
	},
})
local before = h.ns.Route()
equal(before.steps[1].key, "turnin:109", "westfall: Gryan's hand-in leads at Sentinel Hill")
equal(before.steps[2].key, "town:1436:108", "westfall: the Sentinel Hill pickup follows the hand-in")

h.MovePlayer(1436, 0.344, 0.208) -- The Longshore, in the Murloc Gills area.
h.fire("ZONE_CHANGED_NEW_AREA")
h.flush()
local after = h.ns.Route()
equal(#h.errors, 0, "westfall: no errors\n" .. table.concat(h.errors, "\n"))
equal(after ~= before, true, "westfall: entering the Longshore rebuilds the route")
equal(after.steps[1].key, "turnin:109", "westfall: Gryan's hand-in remains first")
equal(after.steps[2].key, "town:1436:108", "westfall: Sentinel Hill pickups still follow the held hand-in")

print("held_route_order_spec: passed")
