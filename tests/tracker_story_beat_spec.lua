-- Run from the repository root: luajit tests/tracker_story_beat_spec.lua
-- The tracker names the chosen story's chapter above the step for pickups and inside it for accepted quests.
local harness = dofile("tests/harness.lua")
local checks = 0
local function check(value, label)
	assert(value, label)
	checks = checks + 1
end

local function Barrens(extra)
	local log = {
		{ id = 845, title = "The Zhevra", level = 13, complete = true, map = 1413, x = 0.5223, y = 0.3101 },
		{ id = 843, title = "Gann's Reclamation", level = 23, complete = false },
	}
	extra = extra or {}
	extra.charDB = extra.charDB or { journey = "zone:1413" }
	extra.completed = extra.completed or { 844 }
	extra.log = extra.log ~= nil and extra.log or log
	return harness.load(extra)
end

local function Darkshore(extra)
	extra = extra or {}
	extra.spf = extra.spf or "v1"
	extra.db = extra.db or { autoStart = false }
	extra.player = extra.player
		or { level = 16, faction = "Alliance", race = "NightElf", classID = 4, map = 1439, x = 0.51, y = 0.38 }
	extra.charDB = extra.charDB or { journey = "zone:1439" }
	return harness.load(extra)
end

-- The journey the route shows, by the same lookup the tracker uses.
local function Shown(ns)
	local route = ns.Route()
	for _, journey in ipairs(route.journeys) do
		if journey.key == route.journey then
			return journey
		end
	end
end

-- The line the tracker should draw for `story`: its chapter and the title of the quest that chapter is on.
local function Expected(ns, story)
	local id = story.members[story.chapter]
	local title = ns.Data.quests[id] and ns.Data.quests[id].title
	local chapter = story.total and ns.L.CHAPTER_OF:format(story.chapter, story.total)
		or ns.L.CHAPTER:format(story.chapter)
	return ns.L.CHAPTER_QUEST:format(chapter, title)
end

local function Beat(h)
	local block = h.tracker.liveBlocks["story-beat"]
	return block and block.used and block.header or nil
end

-- A pickup story journey: one muted chapter line, directly under the section heading and before the current step.
do
	local h = Barrens({ spf = "v1", db = { autoStart = false }, completed = {}, log = {} })
	local ns, journey = h.ns, Shown(h.ns)
	local story = journey.story
	check(story ~= nil and story.chapter == 1 and story.total == 8, "the pickup fixture starts a proven story")
	local beat = Beat(h)
	check(beat ~= nil, "the tracker shows the story's chapter")
	check(beat:find("|cff7f7f7f", 1, true) ~= nil, "the chapter line is muted")
	check(beat:find(Expected(ns, story), 1, true) ~= nil, "it names the chapter and the chapter's quest")
	check(beat:find("Samophlange", 1, true) ~= nil, "the quest's title is there")
	check(h.tracker.layoutOrder[1] == "story-beat", "it follows the section heading")
	check(h.tracker.layoutOrder[2] == h.ns.Route().steps[1].key, "the current step follows it")
	check(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- The carry journey has no story, so it shows no chapter line.
do
	local h = Barrens({ charDB = { journey = "carry" }, db = { autoStart = false } })
	local ns = h.ns
	check(ns.CurrentJourney().kind == "carry", "the carry journey is shown")
	check(ns.CurrentJourney().story == nil, "and has no story")
	check(Beat(h) == nil, "no chapter line is drawn")
	check(h.tracker.layoutOrder[1] == ns.Guidance.CurrentStep().key, "the current step is first")
	check(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- A turn-in advances the chapter from a ready log quest to its follow-up pickup in the same rebuild.
do
	local h = Barrens({ spf = "v1", db = { autoStart = false } })
	local ns = h.ns
	local journey = Shown(ns)
	local before = journey.story
	check(before ~= nil and before.chapter == 4 and before.total == 13, "the ready hand-in on step 1 leads the card")
	check(journey.chapter == "Chapter 4 of 13", "the card tells the log quest's chapter")
	check(journey.subline == journey.count, "the hand-in keeps the counts")
	local step = ns.Route().steps[1]
	check(step.chapter == "Chapter 4 of 13", "the step carries the same chapter")
	check(step.reason == ns.L.OPENS_CHAPTER_HERE, "the hand-in step keeps its own reason")
	check(Beat(h) == nil, "no separate beat for a hand-in")
	check(table.concat(h.tracker.liveBlocks[step.key].lines):find(Expected(ns, before), 1, true), "hand-in chapter")
	ns.OpenPanel()
	h.flush()
	local card = h.Find(function(frame)
		return frame.IconFrame and frame.state == "chosen"
	end)[1]
	check(card.Chapter:IsShown() and card.Chapter:GetText() == journey.chapter, "chosen card adds its chapter")
	check(select(2, card.Chapter:GetPoint()) == card.Reason, "chapter follows the reason")
	check(select(5, card.Title:GetPoint()) == 10, "title moves up for three lines")
	local turnedIn = before.members[before.chapter]
	table.remove(h.log, 1)
	h.fire("QUEST_TURNED_IN", turnedIn)
	h.flush()
	check(card.journey == Shown(ns) and card.state == "chosen", "the same frame shows the pickup")
	check(not card.Chapter:IsShown() and card.Subline:IsShown() and card.Reason:IsShown(), "back to two lines")
	check(select(5, card.Title:GetPoint()) == 4, "title returns to its normal position")
	local after = Shown(ns).story
	check(after.chapter == before.chapter + 1, "the turn-in advances the chapter")
	local beat = Beat(h)
	check(beat ~= nil, "the line is still there")
	check(beat:find(Expected(ns, after), 1, true) ~= nil, "it names the new chapter")
	check(beat:find(Expected(ns, before), 1, true) == nil, "the old chapter is gone")
	check(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- #1196: an in-progress objective step on a chain (Darkshore 2118 -> 2138 -> 2139) agrees across card, step and
-- tracker without overwriting the step's own progress reason/detail.
do
	local h = Darkshore({
		completed = { 2118, 2138 },
		log = {
			{
				id = 2139,
				title = "Tharnariun's Hope",
				level = 18,
				complete = false,
				objectives = {
					{ type = "monster", done = false, have = 0, need = 1, text = "Den Mother slain: 0/1" },
				},
			},
		},
	})
	local ns = h.ns
	local journey = Shown(ns)
	local story = journey and journey.story
	check(story ~= nil and story.chapter == 3 and story.total == 3, "in-progress step: card carries Chapter 3 of 3")
	check(journey.chapter == "Chapter 3 of 3", "in-progress step: card chapter")
	check(journey.subline == "1 in progress, 17 quests near your level", "in-progress step: counts")
	local step = ns.Route().steps[1]
	check(step.quests[1] == 2139, "in-progress step: Tharnariun's Hope is step 1")
	check(step.chapter == "Chapter 3 of 3", "in-progress step: step.chapter agrees with the card")
	check(step.reason == ns.L.QUESTS_IN_PROGRESS, "in-progress step: step keeps its progress reason")
	check(step.detail == ns.L.QUESTS_IN_PROGRESS, "in-progress step: step keeps its progress detail")
	local function CheckBlock()
		check(Beat(h) == nil and h.tracker.layoutOrder[1] == step.key, "current step comes first")
		local lines = h.tracker.liveBlocks[step.key].lines
		check(lines[1]:find("Tharnariun's Hope", 1, true), "quest is first")
		local chapter = h.G.GRAY_FONT_COLOR:WrapTextInColorCode(Expected(ns, story))
		local text = table.concat(lines, "\n")
		local at, preview = text:find(chapter, 1, true), text:find("Next:", 1, true)
		check(at and at > #lines[1] and preview and at < preview, "muted chapter between quest and preview")
	end
	CheckBlock()
	local value, label = ns.Overview.Progress(journey)
	check(math.abs(value - 2 / 3) < 0.001 and label == "2 of 3 done", "in-progress step: overview progress agrees")
	ns.OpenPanel()
	h.flush()
	local card = h.Find(function(frame)
		return frame.IconFrame and frame.state == "chosen"
	end)[1]
	check(card.Subline:GetText() == journey.subline, "chosen card keeps counts")
	check(card.Reason:GetText() == "Tharnariun's Hope and 9 more stops", "chosen card keeps hub")
	h.Hover(card)
	check(h.tooltip[2] == "normal: " .. journey.subline and h.tooltip[3] == "normal: Chapter 3 of 3", "tooltip")
	h.tracker:OnBlockHeaderClick(h.tracker.liveBlocks[step.key], "LeftButton")
	h.flush()
	check(ns.Integrations.Guiding(), "Shortest Path is guiding")
	CheckBlock()
	local squares = {}
	for _, entry in ipairs(ns.DumpLayout(h.G.AdventureGuideForeverPanel, h.Describe)) do
		if entry.atlas and entry.atlas:match("^ui%-journeys%-delve%-level%-square") then
			squares[#squares + 1] = entry.atlas
		end
	end
	check(#squares == 3, "in-progress step: panel draws all three chapter squares")
	check(squares[1] == "ui-journeys-delve-level-square", "in-progress step: chapter 1 square is done")
	check(squares[2] == "ui-journeys-delve-level-square-green", "in-progress step: chapter 2 square is most recent")
	check(squares[3] == "ui-journeys-delve-level-square-grey", "in-progress step: chapter 3 square is current")
	check(#h.errors == 0, table.concat(h.errors, "\n"))
end

-- #1196: a pickup step on the same Darkshore chain still agrees across card, step and tracker.
do
	local h = Darkshore({
		player = { level = 17, faction = "Alliance", race = "NightElf", classID = 4, map = 1439, x = 0.39, y = 0.43 },
		completed = { 2118 },
		log = {},
	})
	local ns = h.ns
	local journey = Shown(ns)
	local story = journey and journey.story
	check(story ~= nil and story.chapter == 2 and story.total == 3, "pickup step: card carries Chapter 2 of 3")
	check(journey.subline == "Chapter 2 of 3", "pickup step: card subline tells Chapter 2 of 3")
	check(journey.reason == ns.L.CONTINUES_STORY, "pickup step: card says the story continues")
	local step = ns.Route().steps[1]
	check(step.chapter == "Chapter 2 of 3", "pickup step: step.chapter agrees with the card")
	check(step.reason == ns.L.CONTINUES_STORY, "pickup step: pickup step says the story continues")
	local beat = Beat(h)
	check(beat ~= nil and beat:find(Expected(ns, story), 1, true) ~= nil, "pickup step: tracker matches")
	check(
		beat:find("Chapter 2 of 3: Cleansing of the Infected", 1, true) ~= nil,
		"pickup step: tracker names the quest"
	)
	check(#h.errors == 0, table.concat(h.errors, "\n"))
end

print("tracker_story_beat_spec: " .. checks .. " checks passed")
