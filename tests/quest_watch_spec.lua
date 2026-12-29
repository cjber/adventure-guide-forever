-- Run from the repository root: luajit tests/quest_watch_spec.lua
-- One watch owner for a leading RestedXP guide and an Adventure Guide journey (#682): the journey's quests are
-- tracked, and the player's own are never untracked (#865).
local harness = dofile("tests/harness.lua")
local checks = 0
local function equal(actual, expected, label)
	checks = checks + 1
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)), 2)
	end
end
local function check(value, label)
	checks = checks + 1
	if not value then
		error(label, 2)
	end
end

local function Load(options)
	options = options or {}
	local log = {
		{ id = 845, title = "The Zhevra", level = 13, complete = true, map = 1413, x = 0.5223, y = 0.3101 },
		{ id = 843, title = "Gann's Reclamation", level = 23, complete = false },
		{ id = 850, title = "Kolkar Leaders", level = 15, complete = false },
		{ id = 855, title = "Centaur Bracers", level = 15, complete = false },
	}
	local db = {}
	for key, value in pairs(options.db or {}) do
		db[key] = value
	end
	db.autoStart = false
	return harness.load({
		planned = true,
		spf = "v1",
		db = db,
		charDB = options.charDB or {},
		completed = { 844 },
		log = log,
	})
end

local function Watched(h, questID)
	for _, each in ipairs(h.watched) do
		if each == questID then
			return true
		end
	end
	return false
end

-- The client's or Questie's own watch: the quest is added, then QUEST_WATCH_LIST_CHANGED says so.
local function ClientWatch(h, questID)
	h.G.C_QuestLog.AddQuestWatch(questID)
	h.fire("QUEST_WATCH_LIST_CHANGED", questID, true)
end

-- #865: a journey leads. Its quests in the log are tracked, and every quest the player tracked stays tracked.
local h = Load()
h.watched = { 850, 855, 843 }
h.ns.Choose("zone:1413", false)
h.flush()
equal(h.ns.QuestWatch.Source(), "journey", "the chosen journey leads")
equal(h.ns.Route().chosen, true, "the route is chosen")
equal(Watched(h, 845), true, "the journey's hand-in is tracked")
for _, questID in ipairs({ 850, 855, 843 }) do
	equal(Watched(h, questID), true, "the player's tracked quest " .. questID .. " stays tracked")
end
local state = h.ns.Prefs().guideWatch
check(state ~= nil and state.added[845], "the journey's own watch is kept on the character")
equal(#state.saved, 0, "no player list is kept: nothing of theirs is taken away")
equal(h.ns.State.Tracked()[845], nil, "the journey's watch is not counted as the player's")
equal(h.ns.State.Tracked()[850], true, "the player's own are")

-- The tracker header keeps the journey's whole title on one line, at the header's own width.
local journey = h.ns.CurrentJourney()
local title = journey.title
journey.title = string.rep("A very long journey title ", 10)
h.fire("CVAR_UPDATE", "questPOI")
local heading = h.tracker.Header.Text
equal(heading:GetText(), journey.title, "the full journey title is the header's text")
equal(heading.wordWrap, false, "the title stays on one line")
equal(heading.maxLines, 1, "...")
journey.title = title
local menu = h.OpenTrackerMenu(h.tracker)
for _, entry in ipairs(menu.entries) do
	check(entry.text ~= "Show all quests", "the header menu has no Show all quests: nothing is hidden")
end

-- The player untracks one of their own quests and tracks the journey's by hand: both stay as they left them.
for index = #h.watched, 1, -1 do
	if h.watched[index] == 855 then
		table.remove(h.watched, index)
	end
end
h.fire("QUEST_WATCH_LIST_CHANGED", 855, false)
h.flush()
equal(Watched(h, 855), false, "a quest the player untracks by hand stays untracked")

-- Accepting a quest is the player's own act (#1029). The client tracks it, or Questie a moment later; either way a
-- quest the journey does not name stays tracked.
h.fire("QUEST_ACCEPTED", 851)
ClientWatch(h, 851)
equal(Watched(h, 851), true, "a quest the client tracked on accept stays tracked")
h.ns.Invalidate()
h.flush()
equal(Watched(h, 851), true, "and after the rebuild")
-- Progress before Questie's delayed watch: the watch is still the accept's, not the client's progress watch.
h.fire("QUEST_ACCEPTED", 852)
h.fire("QUEST_WATCH_UPDATE", 852)
ClientWatch(h, 852)
equal(Watched(h, 852), true, "a quest with progress before Questie's watch stays tracked")
h.flush()
equal(Watched(h, 852), true, "and after the next settle")
-- The same in a fight longer than the auto window.
h.SetCombat(true)
h.fire("QUEST_ACCEPTED", 853)
h.fire("QUEST_WATCH_UPDATE", 853)
ClientWatch(h, 853)
h.time = h.time + 30
h.SetCombat(false)
h.flush()
equal(Watched(h, 853), true, "a quest accepted in a long fight stays tracked after it")
h.time = h.time + 30
h.ns.Invalidate()
h.flush()
for _, questID in ipairs({ 851, 852, 853 }) do
	equal(Watched(h, questID), true, "accepted quest " .. questID .. " stays once the auto window has passed")
end
-- Progress on a quest the player untracked: the client's watch then is the client's, and goes in the same event,
-- before the quest tracker's next frame draws it (#860).
h.fire("QUEST_WATCH_UPDATE", 855)
ClientWatch(h, 855)
equal(Watched(h, 855), false, "a quest the client tracked on progress is untracked at once")
h.flush()
-- Progress in a fight longer than the auto window: the client's watch on a quest the player untracked is still the
-- client's after it.
h.SetCombat(true)
h.fire("QUEST_WATCH_UPDATE", 855)
ClientWatch(h, 855)
h.time = h.time + 30
h.SetCombat(false)
h.flush()
equal(Watched(h, 855), false, "a quest the player untracked stays untracked after the client tracks it in a long fight")

-- The setting off takes back only what the journey tracked.
h.ns.SetSetting("journeyWatch", false)
h.flush()
equal(Watched(h, 850), true, "the player's own tracked quests stay")
equal(Watched(h, 843), true, "all of them")
equal(Watched(h, 845), false, "what the journey tracked goes")
for _, questID in ipairs({ 851, 852, 853 }) do
	equal(Watched(h, questID), true, "accepted quest " .. questID .. " stays when the setting turns off")
end
equal(h.ns.Prefs().guideWatch, nil, "nothing is kept once the journey stops leading")
check(#h.errors == 0, table.concat(h.errors, "\n"))

-- A journey that names no quest in the log (a Books story, #865): every watch survives, through a switch back to a
-- zone and the journey ending.
h = Load()
h.watched = { 850, 855, 843, 845 }
h.ns.Choose("zone:1413", false)
h.flush()
h.ns.Choose("calling", false)
h.flush()
for _, questID in ipairs({ 850, 855, 843, 845 }) do
	equal(Watched(h, questID), true, "another journey leaves the player's quest " .. questID .. " tracked")
end
h.ns.Stop()
h.flush()
for _, questID in ipairs({ 850, 855, 843, 845 }) do
	equal(Watched(h, questID), true, "ending the journey leaves " .. questID .. " tracked")
end
check(#h.errors == 0, table.concat(h.errors, "\n"))

-- A character saved by an earlier version, whose journey had untracked the player's quests: they come back.
h = Load({
	charDB = {
		journey = "zone:1413",
		guideWatch = { saved = { 850, 855, 999 }, added = {}, named = {}, hidden = { [850] = true, [855] = true } },
	},
})
h.ns.QuestWatch.Sync()
h.flush()
equal(Watched(h, 850), true, "an untracked player quest is tracked again on upgrade")
equal(Watched(h, 855), true, "every one of them")
equal(Watched(h, 999), false, "a quest no longer in the log is not")
equal(#h.ns.Prefs().guideWatch.saved, 0, "the old list is emptied once given back")
equal(next(h.ns.Prefs().guideWatch.hidden), nil, "and so is what it hid")
check(#h.errors == 0, table.concat(h.errors, "\n"))

-- Rolled back to v1.11.0: its reader takes the state this version saves without an error, and with nothing saved it
-- untracks none of the player's quests.
h = Load()
h.watched = { 850, 855, 843 }
h.ns.Choose("zone:1413", false)
h.flush()
local saved = h.ns.Prefs().guideWatch
check(type(saved.saved) == "table" and type(saved.hidden) == "table", "the state keeps the fields v1.11.0 reads")
local v111 = assert(loadfile("tests/fixtures/QuestWatch_v1.11.0.lua"))
setfenv(v111, h.G)
v111("AdventureGuideForever", h.ns)
h.ns.QuestWatch.Sync()
h.flush()
check(#h.errors == 0, table.concat(h.errors, "\n"))
for _, questID in ipairs({ 850, 855, 843 }) do
	equal(Watched(h, questID), true, "v1.11.0 leaves the player's tracked quest " .. questID .. " tracked")
end
equal(h.ns.QuestWatch.Hidden and h.ns.QuestWatch.Hidden() or 0, 0, "and counts none hidden")

-- "Stop tracking other quests" carried over: a saved true turns the new setting on, a saved false leaves its default.
local migrated = Load({ db = { untrackOthers = true } })
equal(migrated.ns.Setting("journeyWatch"), true, "a saved untrackOthers true carries over")
equal(migrated.ns.Setting("untrackOthers"), nil, "and the old key is gone")
local legacyOff = Load({ db = { untrackOthers = false } })
equal(legacyOff.ns.Setting("journeyWatch"), true, "a saved untrackOthers false leaves the new default on")
equal(legacyOff.ns.Setting("untrackOthers"), nil, "and the old key is gone there too")
local chosenOff = Load({ db = { journeyWatch = false } })
equal(chosenOff.ns.Setting("journeyWatch"), false, "a saved new setting keeps its value")

-- #1173: PLAYER_REGEN_ENABLED on the last adoption frame runs Watch.Sync after publication (QuestieBuilding is false)
-- but before the first route commits (RouteSettled is false). Waiting for a committed route keeps guideWatch intact
-- so a quest the player had untracked stays untracked.
do
	local adopt = dofile("tests/adopt_helper.lua")
	local save = adopt.CorpusSave()
	local run = adopt.Load({
		charDB = save,
		prefs = {
			journey = "zone:1413",
			guideWatch = { added = {}, named = { [845] = true }, saved = {}, hidden = {} },
		},
		questie = "ready",
		db = { autoStart = false, journeyWatch = true },
		player = { level = 15, map = 1413, x = 0.52, y = 0.30 },
		log = {
			{ id = 845, title = "The Zhevra", level = 13, complete = false },
			{ id = 850, title = "Kolkar Leaders", level = 11, complete = false },
		},
		beforeLoad = function(loaded)
			loaded.combat = true
			loaded.watched = { 850 }
		end,
	})
	local late = run.h
	while run.stepOne() do
		if late.ns.QuestieStatus.state == "questie" then
			break
		end
	end
	equal(late.ns.QuestieBuilding(), false, "last adoption frame: catalogue published")
	equal(late.ns.RouteSettled(), false, "last adoption frame: first route not committed yet")
	late.SetCombat(false)
	-- First tick runs StepRebuild's first slice (still unsettled) and PLAYER_REGEN_ENABLED's queued Watch.Sync.
	late.tick()
	check(late.ns.Prefs().guideWatch ~= nil, "unsettled Watch.Sync kept guideWatch")
	late.flush()
	equal(Watched(late, 845), false, "untracked quest stays untracked once the first route commits")
	equal(Watched(late, 850), true, "player's watched quest stays watched")
	check(#late.errors == 0, table.concat(late.errors, "\n"))
end

print(("quest_watch_spec: %d checks passed"):format(checks))
