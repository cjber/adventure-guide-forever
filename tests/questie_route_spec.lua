-- Exercise Questie's tracker-menu builder through the same hook its quest title menu calls.
local harness = dofile("tests/harness.lua")
local tracker = {
	minMaxQuestOption = function(entries)
		entries[#entries + 1] = { text = "Collapse Quest" }
	end,
}
local log = {
	{ id = 845, title = "The Zhevra", level = 13, complete = true, map = 1413, x = 0.5223, y = 0.3101 },
	{ id = 843, title = "Gann's Reclamation", level = 23, complete = false },
	{ id = 850, title = "Kolkar Leaders", level = 15, complete = false },
}
local h = harness.load({
	planned = true,
	db = { autoStart = false, maxQuestLevelOffset = 10 },
	completed = { 844 },
	log = log,
	setup = function(client)
		client.G.QuestieLoader = {
			ImportModule = function(_, name)
				return name == "TrackerMenu" and tracker or nil
			end,
		}
	end,
})
local ns = h.ns
local function Menu(id)
	local entries = {}
	tracker.minMaxQuestOption(entries, { Id = id })
	assert(entries[1].text == "Collapse Quest", "Questie's own action stays first")
	return entries
end
local function Click(id, text)
	local entries = Menu(id)
	assert(#entries == 2 and entries[2].text == text, "one route action per held quest")
	entries[2].func()
	h.flush()
end
local function OnRoute(id)
	for _, step in ipairs(assert(ns.CurrentJourney(), "active journey").steps) do
		for _, member in ipairs(ns.LogQuests(step)) do
			if member == id then
				return true
			end
		end
	end
	return false
end

assert(#Menu(999999) == 1, "no route action for an absent quest")
-- A plan started before the click must not finish by discarding the player's new selection.
h.MovePlayer(1445, 0.518, 0.53)
h.fire("ZONE_CHANGED_NEW_AREA")
h.clockStep = 1
h.tick()
h.tick()
assert(not ns.RouteSettled(), "planner is still building the previous zone")
Menu(843)[2].func()
ns.Stop()
h.flush()
assert(ns.Prefs().journey == nil and ns.Prefs().autoStartBlocked, "Stop cancels a pending first selection")

h.fire("ZONE_CHANGED_NEW_AREA")
h.tick()
h.tick()
Click(843, ns.L.QUESTIE_ROUTE_SELECTED)
assert(ns.Route().journey == "selected", "the first click starts the manual journey")
assert(OnRoute(843) and not OnRoute(845) and not OnRoute(850), "only chosen objectives")
Click(845, ns.L.QUESTIE_ADD_TO_ROUTE)
assert(OnRoute(843) and OnRoute(845) and not OnRoute(850), "another click adds a turn-in")
Click(845, ns.L.QUESTIE_REMOVE_SELECTION)
assert(OnRoute(843) and not OnRoute(845), "undoing a choice keeps the other quest")

-- An unknown, unplaced quest cannot take over guidance from a working route.
table.insert(log, { id = 987654, title = "Unknown quest", level = 18, complete = false })
h.fire("QUEST_LOG_UPDATE")
h.flush()
local dismissed = { title = "Unknown quest" }
ns.Prefs().notInterested["quest:987654"] = dismissed
Click(987654, ns.L.QUESTIE_ADD_TO_ROUTE)
assert(ns.Prefs().notInterested["quest:987654"] == dismissed, "failed selection preserves a dismissal")
assert(ns.CurrentJourney().key == "selected" and OnRoute(843), "unplaced selection preserves guidance")
assert(not ns.Prefs().questRoutes.selected[987654], "failed selection leaves no stored quest")

local stale = Menu(850)[2]
ns.Choose("zone:1413", true)
h.flush()
stale.func()
assert(not ns.Prefs().questRoutes.selected[850], "an old menu cannot edit another journey")
Click(850, ns.L.QUESTIE_ADD_TO_ROUTE)
assert(ns.Route().journey == "zone:1413" and OnRoute(850), "compatible journey stays active")
-- A native hand-in on another map is outside this zone until explicitly added.
log[1].map = 1445
h.fire("QUEST_LOG_UPDATE")
h.flush()
assert(not OnRoute(845), "the zone normally leaves this hand-in out")
Click(845, ns.L.QUESTIE_ADD_TO_ROUTE)
assert(ns.Route().journey == "zone:1413" and OnRoute(845), "foreign hand-in joins the existing zone route")
Click(845, ns.L.QUESTIE_REMOVE_SELECTION)
assert(not OnRoute(845), "removing the selection restores the zone policy")
local abandoned = Menu(850)[2]
table.remove(log, 3)
h.fire("QUEST_REMOVED", 850)
abandoned.func()
h.flush()
assert(not (ns.Prefs().questRoutes["zone:1413"] or {})[850], "abandoned quest cannot return from a stale menu")
assert(#h.errors == 0, table.concat(h.errors, "\n"))
print("Questie tracker quest selection passed")
