-- A Forever quest missing from QuestieDB must still use the client's map POI end to end.
local fixture = dofile("tests/fixtures/dun_morogh_live.lua")
fixture.setup = function(h)
	local quests = h.ns.Data.quests
	-- Limit the provider to the known pickups and hand-ins offered in this live route.
	local available = {}
	for _, id in ipairs({ 419, 432, 310, 320 }) do
		available[id] = quests[id]
	end
	h.ns.Data.quests = available
end
local h = dofile("tests/harness.lua").load(fixture)
local positions, dawn = {}, nil
for index, step in ipairs(h.ns.Route().steps) do
	for _, id in ipairs(step.quests) do
		positions[id] = positions[id] or index
	end
	if step.key == "turnin:99158" then
		dawn = step
	end
end
assert(dawn, "Dawn in the Mountains survives client state, zone selection and lap planning")
assert(dawn.map == 1426 and math.abs(dawn.x - 0.57727587223053) < 0.000001, "uses the native map location")
assert(positions[310] < positions[99158] and positions[320] < positions[99158], "nearer ready hand-ins come first")
assert(not positions[419], "the bounded preview keeps carried waypoints ahead of the farther Lost Pilot pickup")
assert(positions[99158] < positions[432], "hand in Dawn before the eastern trogg pickup")
for _, id in ipairs({ 412, 287, 98326, 315 }) do
	assert(positions[id], "carried client waypoint survives without database objective slots: " .. id)
end
assert(#h.errors == 0, "live-log replay raises no errors")

-- #1173: State.Log reloads quest map points when ns.Data is swapped (e.g. after sliced adoption lands), not only when
-- pointsStale is set by a later event.
do
	local adopt = dofile("tests/adopt_helper.lua")
	local save = adopt.CorpusSave()
	local run = adopt.Load({
		charDB = save,
		questie = "ready",
		player = { level = 15, map = 1454, x = 0.50, y = 0.50 },
		log = { { id = 845, title = "The Zhevra", level = 13, complete = false } },
		beforeLoad = function(loaded)
			loaded.G.C_QuestLog.GetQuestsOnMap = function(mapID)
				if mapID == 1413 then
					return { { questID = 845, x = 0.45, y = 0.55 } }
				end
				return {}
			end
		end,
	})
	local late = run.h
	assert(late.ns.QuestieBuilding(), "poi reload: adoption in progress")
	-- Reading Log while ns.Data.quests is empty clears pointsStale without querying quest 845's zone (1413).
	local before = late.ns.State.Log()
	assert(before[845] and before[845].poi == nil, "poi reload: no zone POI before catalogue lands")
	run.drain()
	local after = late.ns.State.Log()
	assert(
		after[845] and after[845].poi and after[845].poi.map == 1413 and after[845].poi.x == 0.45,
		"poi reload: swapping ns.Data reloads quest map POIs without another event"
	)
	assert(#late.errors == 0, table.concat(late.errors, "\n"))
end

print("live_quest_spec: 14 checks passed")
