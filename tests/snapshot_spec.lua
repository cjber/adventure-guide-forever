-- Run from the repository root: luajit tests/snapshot_spec.lua
-- ns.Snapshot() is the read of the client the cached route was planned from: the views that draw the route share it
-- and walk no quest log of their own, a change to the log brings a new one with the next build, and it is a fresh
-- read while no build stands behind the route.
local harness = dofile("tests/harness.lua")

local function Load(options)
	options.charDB = { journey = "zone:1413" }
	options.completed = { 844 }
	options.log = {
		{ id = 845, title = "The Zhevra", level = 13, complete = true },
		{ id = 843, title = "Gann's Reclamation", level = 23, complete = false },
	}
	local h = harness.load(options)
	h.flush()
	local quests = h.G.C_QuestLog
	local walks, count = 0, quests.GetNumQuestLogEntries
	quests.GetNumQuestLogEntries = function()
		walks = walks + 1
		return count()
	end
	return h, function()
		local seen = walks
		walks = 0
		return seen
	end
end

-- One snapshot per build, held beside the route.
do
	local h, Walks = Load({})
	local ns = h.ns
	local world = ns.Snapshot()
	assert(Walks() == 0, "the snapshot of a built route is no new walk of the quest log")
	assert(ns.Snapshot() == world, "and is the same one until the route is rebuilt")
	assert(world.log[845].title == "The Zhevra" and world.log[843] ~= nil, "it holds the log the build read")
	assert(world.completed[844] == true, "the completed quests")
	assert(world.player.level == h.G.UnitLevel("player"), "and the player")

	-- The views that draw the route read it: the tracker's quest lines walk no log, however many rows there are.
	local step = { key = "k", kind = "area", title = "Complete objectives", quests = { 845, 843 }, reason = "r" }
	ns.Guidance.CurrentStep = function()
		return step
	end
	h.tracker:LayoutContents()
	local block = h.tracker.liveBlocks[step.key]
	assert(block.lines[1]:find("[13] The Zhevra", 1, true), "the tracker names the quest from the snapshot")
	assert(block.lines[2]:find("[23] Gann's Reclamation", 1, true), "and the next")
	assert(Walks() == 0, "without walking the quest log per line")
	ns.Order.CanMove(ns.Data, 1, 2)
	assert(Walks() == 0, "nor does a drag's check")

	-- A change to the log invalidates the route, and the next build brings the next snapshot, read once.
	table.remove(h.log, 2)
	h.fire("QUEST_LOG_UPDATE")
	h.flush()
	local after = ns.Snapshot()
	assert(after ~= world, "a rebuild replaces the snapshot")
	assert(after.log[843] == nil and after.log[845] ~= nil, "with the log as it is now")
	assert(Walks() == 1, "one walk of the quest log for the rebuild and all its listeners, got more")
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- The map's quest-giver pins read the settled route's snapshot: refreshing the map walks no quest log, and a
-- turn-in still reaches them through the rebuild it brings.
do
	local h, Walks = Load({ db = { showMapPins = true, showQuestGivers = true } })
	h.G.C_Map.OpenWorldMap()
	h.flush()
	h.map:SetMapID(1413)
	h.flush()
	local pins = h.ns.Pins
	Walks()
	for _ = 1, 5 do
		pins.Refresh()
	end
	assert(Walks() == 0, "map refreshes over a settled route walk no quest log")
	assert(#(h.Pins("AdventureGuideForeverGiverPinTemplate") or {}) > 0, "and still draw the givers")
	h.ns.Invalidate()
	pins.Refresh()
	assert(Walks() == 0, "a refresh while a rebuild is due draws from the last build's snapshot")
	h.flush()
	assert(Walks() == 1, "the rebuild walks the log once, and the pins it redraws walk none")
	local function Offered()
		local ids = {}
		for _, pin in ipairs(h.Pins("AdventureGuideForeverGiverPinTemplate")) do
			for _, quest in ipairs(pin.giver.quests) do
				ids[#ids + 1] = quest
			end
		end
		return ids
	end
	local offered = Offered()
	local accepted = assert(offered[1], "a giver offers a quest")
	h.log[#h.log + 1] = { id = accepted, title = "Accepted", level = 13, complete = false }
	h.fire("QUEST_LOG_UPDATE")
	h.flush()
	for _, id in ipairs(Offered()) do
		assert(id ~= accepted, "a quest accepted with the map open leaves its giver's pin at the rebuild")
	end
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- Opening the map on the guide: the client sends QUEST_LOG_UPDATE with the open, and the one walk it costs is the
-- rebuild's. The guide's list and the giver pins each read the log again per redraw before, up to five walks of a
-- full log in the frames the map opens in.
do
	local h, Walks = Load({ db = { showMapPins = true, showQuestGivers = true } })
	h.ns.OpenPanel()
	h.flush()
	assert(h.ns.PanelShown(), "the guide opens on the map")
	assert(Walks() == 0, "a first open over a settled route walks no quest log")
	h.G.HideUIPanel(h.map)
	h.flush()
	assert(not h.ns.PanelShown(), "the guide closes with the map")
	Walks()
	h.fire("QUEST_LOG_UPDATE")
	h.ns.OpenPanel()
	h.flush()
	assert(h.ns.PanelShown(), "and opens again")
	local walks = Walks()
	assert(walks == 1, "an open with a quest log update walks the log once, for the rebuild, got " .. walks)
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- No build behind the route: every call is a fresh read, as the views took before.
do
	local h, Walks = Load({ completedPending = true })
	local ns = h.ns
	assert(#ns.Route().steps == 0, "no route before the completed quests load")
	local world = ns.Snapshot()
	assert(world.log[845] ~= nil, "the log is read live")
	assert(ns.Snapshot() ~= world, "afresh each time")
	assert(Walks() == 2, "one walk per call")
	assert(#h.errors == 0, table.concat(h.errors, "\n"))
end

print("snapshot_spec: one snapshot per build, shared by the route's views; live while there is no build")
