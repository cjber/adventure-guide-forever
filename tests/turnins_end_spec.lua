-- #1012: a chosen Turn-ins card that runs out of hand-ins never hands the player to the quest-log card's unfinished
-- work. The route stays empty while combat's cheap rebuild lacks the card; the full build ends the choice the way Stop
-- does, so the tracker and autoStart draw no unfinished step until another card is chosen.
local harness = dofile("tests/harness.lua")
local checks = 0
local function equal(actual, expected, label)
	checks = checks + 1
	assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function Card(h, kind)
	for _, card in ipairs(h.ns.Route().journeys) do
		if card.kind == kind then
			return card
		end
	end
end
local function Holds(steps, id)
	for _, step in ipairs(steps or {}) do
		for _, quest in ipairs(step.quests or {}) do
			if quest == id then
				return true
			end
		end
	end
	return false
end
local function Remove(h, id)
	for index, entry in ipairs(h.log) do
		if entry.id == id then
			table.remove(h.log, index)
			return
		end
	end
	error("the log holds no quest " .. id)
end
local function Load()
	return harness.load({
		db = { maxQuestLevelOffset = 10, autoStart = false },
		completed = { 844 },
		logMax = 40,
		log = {
			{ id = 845, title = "The Zhevra", level = 13, complete = true, map = 1413, x = 0.5223, y = 0.3101 },
			{ id = 843, title = "Gann's Reclamation", level = 23, complete = false },
			{
				id = 900002,
				title = "Live hand-in",
				level = 18,
				complete = true,
				poi = { map = 1413, x = 0.6, y = 0.4 },
			},
		},
	})
end

local h = Load()
h.flush()
h.ns.Choose("turnins", false)
h.flush()
local chosen = h.ns.Route()
equal(chosen.journey, "turnins", "the Turn-ins card leads")
equal(chosen.chosen, true, "and it is the player's choice")
equal(Holds(chosen.steps, 845), true, "its route holds the placed completed quest")
equal(Holds(chosen.steps, 900002), true, "and the live completed hand-in")
equal(Holds(chosen.steps, 843), false, "never the unfinished quest")

-- In combat only the cheap rebuild runs: the card can vanish there before the full build settles the choice.
h.combat = true
Remove(h, 845)
Remove(h, 900002)
h.fire("QUEST_TURNED_IN", 845, 0, 0)
h.fire("QUEST_TURNED_IN", 900002, 0, 0)
h.flush()
equal(Card(h, "turnins"), nil, "no hand-in left: the card is gone")
local combat = h.ns.Route()
equal(combat.journey, nil, "the chosen card missing in combat leaves no journey")
equal(combat.chosen, false, "and reads as none chosen")
equal(#combat.steps, 0, "with no step to draw or guide")
equal(Holds(combat.steps, 843), false, "so no unfinished step is borrowed")
equal(#h.tracker.layoutOrder, 0, "and the tracker shows no step")

-- Combat ends: the full build ends the card the way Stop does, then its own rebuild offers the default again.
h.combat = false
h.fire("PLAYER_REGEN_ENABLED")
h.flush()
local offered = h.ns.Route()
equal(h.ns.Prefs().journey, nil, "the ended choice is cleared")
equal(h.ns.Prefs().autoStartBlocked, true, "and the Stop it ended like is kept")
equal(offered.chosen, false, "the default is not a choice")
equal(offered.journey, "carry", "the rebuild offers the default card")
equal(Holds(offered.steps, 843), true, "whose route holds the unfinished quest")
equal(h.tracker.layoutOrder[1], "journey-complete", "the tracker says the journey is complete")
equal(#h.tracker.layoutOrder, 1, "and shows no step")
equal(#h.fanfares, 1, "and glows once")
equal(h.fanfares[1], "journey-complete", "with the complete header")
h.ns.Invalidate()
h.flush()
equal(#h.tracker.layoutOrder, 0, "the next route change takes the header away")

-- Choosing a card again clears the Stop and guides it.
h.ns.Choose("carry", false)
h.flush()
equal(h.ns.Prefs().autoStartBlocked, nil, "choosing a card clears the Stop")
equal(h.ns.Route().chosen, true, "and the chosen card is the route")
equal(h.ns.Route().journey, "carry", "the chosen card leads")
equal(#h.tracker.layoutOrder > 0, true, "the tracker draws it again")
equal(#h.errors, 0, "no harness errors: " .. table.concat(h.errors, "\n"))
print(("turnins_end_spec: %d checks passed"):format(checks))
