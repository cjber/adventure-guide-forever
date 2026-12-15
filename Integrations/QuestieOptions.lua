---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end

-- Two of Questie's own options the guide sets for the player, each through Questie's own option or function, never by
-- moving or hiding a frame of Questie's:
--
-- * Objective type (#363). On its first run Questie asks which objective marks to show, and its "Questie" and
--   "pfQuest" answers turn the game's quest areas off (QuestieOptionsUtils.ExecuteTheme sets the questPOI CVar to 0),
--   so the map loses the blue areas the guide's steps are drawn round. While that question is still unanswered, the
--   guide answers it with Questie's own "Blizzard" theme, once, and marks it answered, so a new player keeps the
--   game's quest areas. An answer the player already gave is never changed: the tracker's hint offers the areas back.
-- * Questie's tracker (#366). Once the player ticks the guide's setting, Questie's own tracker is off
--   (Questie.db.profile.trackerEnabled) while the guide's tracker shows, so the quests are not listed twice. Questie's
--   own choice is kept and put back when the setting or the guide's tracker is turned off, and before the game saves
--   at logout, so Questie's saved settings never carry the guide's change. The player turning Questie's tracker on in
--   Questie wins: the guide's setting turns off and never forces it off again (#858).
---@class AGFQuestieOptions
local QuestieOptions = {}
ns.QuestieOptions = QuestieOptions

---@class AGFQuestieSavedProfile
---@field trackerEnabled? boolean

---@class AGFQuestieSaved
---@field profile? AGFQuestieSavedProfile
---@field global? {tutorialObjectiveTypeChosen?: boolean}

---@return AGFQuestieSaved?
local function DB()
	local questie = rawget(_G, "Questie")
	local db = type(questie) == "table" and questie.db
	return type(db) == "table" and db or nil
end

-- One of Questie's modules by name, or nil when Questie has no loader.
---@param name string
---@return table?
local function Module(name)
	local loader = rawget(_G, "QuestieLoader")
	if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then
		return nil
	end
	local ok, module = pcall(loader.ImportModule, loader, name)
	return ok and type(module) == "table" and module or nil
end

-- Questie builds the tracker quest menu in a fresh table. Its expand/collapse builder
-- is called once per quest, even when Questie has no matching objective locations.
local menuHooked = false

-- A click submits the IDs to the planner before changing guidance. Its settled
-- route is authoritative about the level ceiling, skips, locations and filters.
---@type {from: string?, key: string, ids: table<integer, boolean>}?
local request

-- Only a zone card can add an out-of-zone log quest to its membership. Carry
-- already holds the entire log; My tracked quests belongs to the native watches.
---@param prefs AGFPrefs
---@return string
local function RouteKey(prefs)
	local key = prefs.journey
	return (key and prefs.quests and key:match("^zone:%d+$") and key) or "selected"
end

---@param route AGFRoute
function QuestieOptions.RouteBuilt(route)
	local asked = request
	if not asked then
		return
	end
	request = nil
	local prefs = ns.Prefs()
	if prefs.journey ~= asked.from or RouteKey(prefs) ~= asked.key then
		return
	end
	local placed = {}
	for _, card in ipairs(route.journeys) do
		if card.key == asked.key then
			for _, step in ipairs(card.steps) do
				for _, id in ipairs(ns.LogQuests(step)) do
					placed[id] = true
				end
			end
			break
		end
	end
	local start, missing = false, false
	local selected = prefs.questRoutes[asked.key]
	for id, fresh in pairs(asked.ids) do
		if selected and selected[id] and C_QuestLog.IsOnQuest(id) then
			if placed[id] then
				start = true
			else
				missing = true
				if fresh then
					selected[id] = nil
				end
			end
		end
	end
	if selected and not next(selected) then
		prefs.questRoutes[asked.key] = nil
	end
	if missing then
		ns.Print(ns.L.QUESTIE_NO_ROUTE)
	end
	if start then
		-- Resume on the rebuild with this choice. Re-sending also updates the
		-- remaining stops when the active route keeps its current head.
		ns.Choose(asked.key, true)
	elseif missing then
		ns.Invalidate()
	end
end

---@param entries {text: string, func: fun()}[]
---@param quest {Id: integer}
local function AddRouteEntry(entries, quest)
	local id = quest.Id
	if type(id) ~= "number" or not C_QuestLog.IsOnQuest(id) then
		return
	end
	local prefs = ns.Prefs()
	local active, key = prefs.journey, RouteKey(prefs)
	-- The open menu names its destination. A change of quest, journey or zone
	-- filter before the click must not redirect either action to another route.
	local function Current()
		return C_QuestLog.IsOnQuest(id) and prefs.journey == active and RouteKey(prefs) == key
	end
	local selected = prefs.questRoutes[key] and prefs.questRoutes[key][id]
	if not selected or active ~= key then
		entries[#entries + 1] = {
			text = active == key and ns.L.QUESTIE_ADD_TO_ROUTE or ns.L.QUESTIE_ROUTE_SELECTED,
			func = function()
				if not Current() then
					return
				end
				local ids = prefs.questRoutes[key] or {}
				if not request or request.from ~= active or request.key ~= key then
					request = { from = active, key = key, ids = {} }
				end
				if request.ids[id] == nil then
					request.ids[id] = not ids[id]
				end
				ids[id] = true
				prefs.questRoutes[key] = ids
				prefs.notInterested["quest:" .. id] = nil
				prefs.notInterested[key] = nil
				ns.Invalidate()
			end,
		}
	end
	if selected then
		entries[#entries + 1] = {
			text = ns.L.QUESTIE_REMOVE_SELECTION,
			func = function()
				if not Current() then
					return
				end
				local ids = prefs.questRoutes[key]
				if not ids or not ids[id] then
					return
				end
				ids[id] = nil
				if not next(ids) then
					prefs.questRoutes[key] = nil
				end
				if request and request.key == key then
					request.ids[id] = nil
					if not next(request.ids) then
						request = nil
					end
				end
				ns.Invalidate()
			end,
		}
	end
end

local function HookRouteEntry()
	if menuHooked then
		return
	end
	local menu = Module("TrackerMenu")
	if menu and type(menu.minMaxQuestOption) == "function" then
		hooksecurefunc(menu, "minMaxQuestOption", AddRouteEntry) -- taint-ok: Questie owns this tracker menu builder.
		menuHooked = true
	end
end

local events = CreateFrame("Frame")
-- The Blizzard theme waits for Questie to be ready, and for combat to end.
local themePending = false
-- Questie's own trackerEnabled from before the guide turned its tracker off; nil while the guide leaves it alone.
---@type boolean?
local held

-- A Questie without RegisterOnReady is asked once a second, at most this many times.
local READY_TRIES = 60
local tries = 0

local function ApplyTheme()
	if not themePending then
		return
	end
	local api = rawget(_G, "Questie").API
	if not (type(api) == "table" and api.isReady) then
		if tries < READY_TRIES then
			tries = tries + 1
			C_Timer.After(1, ApplyTheme)
		end
		return
	end
	if InCombatLockdown() then
		events:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	local utils = Module("QuestieOptionsUtils")
	if utils and type(utils.ExecuteTheme) == "function" then
		themePending = false
		ns.core.SafeCall("Questie objective type", utils.ExecuteTheme, nil, "blizzard")
	end
end

-- Answers Questie's first-run objective type question with its Blizzard theme, when it is still unanswered.
-- Marking it answered happens at once, before Questie's login stage would ask; the theme itself waits until Questie
-- is ready.
local function DefaultTheme()
	local db = DB()
	local global = db and db.global
	if type(global) ~= "table" or global.tutorialObjectiveTypeChosen or GetCVar("questPOI") == nil then
		return
	end
	global.tutorialObjectiveTypeChosen = true
	themePending = true
	local api = rawget(_G, "Questie").API
	if type(api) == "table" and type(api.RegisterOnReady) == "function" and not api.isReady then
		api.RegisterOnReady(ApplyTheme)
	else
		ApplyTheme()
	end
end

-- Questie redraws its tracker from its own option; one that never started this session needs a /reload to show.
---@param showing boolean
local function UpdateTracker(showing)
	local tracker = Module("QuestieTracker")
	if not (tracker and tracker.started and type(tracker.Update) == "function") then
		if showing then
			ns.Print(ns.L.QUESTIE_TRACKER_RELOAD)
		end
		return
	end
	if InCombatLockdown() then
		events:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	ns.core.SafeCall("Questie tracker", tracker.Update, tracker)
end

-- Whether the player turned Questie's tracker on in Questie while the guide held it off. Their choice wins: the hold
-- ends and the guide's setting turns off.
---@param profile AGFQuestieSavedProfile
---@return boolean
local function PlayerTurnedOn(profile)
	if held == nil or profile.trackerEnabled ~= true then
		return false
	end
	held = nil
	ns.SetSetting("hideQuestieTracker", false)
	-- An open settings page shows the checkbox turning off too.
	Settings.NotifyUpdate("AdventureGuideForever_hideQuestieTracker")
	return true
end

-- Questie's tracker off while the guide's shows and the setting asks for it; Questie's own choice back otherwise.
---@param quiet? boolean at login, before Questie has built anything, nothing needs redrawing
function QuestieOptions.ApplyTracker(quiet)
	local db = DB()
	local profile = db and db.profile
	if type(profile) ~= "table" or PlayerTurnedOn(profile) then
		return
	end
	local off = ns.Setting("hideQuestieTracker") == true and ns.Setting("showTracker") == true
	if off and held == nil then
		held = profile.trackerEnabled ~= false
		if held then
			profile.trackerEnabled = false
			if not quiet then
				UpdateTracker(false)
			end
		end
	elseif not off and held ~= nil then
		local was = held
		profile.trackerEnabled, held = was, nil
		if was and not quiet then
			UpdateTracker(true)
		end
	end
end

-- Whether Questie is loaded, so its setting has something to act on.
---@return boolean
function QuestieOptions.Available()
	return DB() ~= nil
end

-- Run once the guide's settings are loaded (Core.lua), before Questie's login stages build its tracker or ask its
-- question; PLAYER_LOGIN tries again for a Questie whose settings were not ready yet.
function QuestieOptions.Load()
	HookRouteEntry()
	DefaultTheme()
	QuestieOptions.ApplyTracker(true)
	events:RegisterEvent("PLAYER_LOGIN")
	events:RegisterEvent("PLAYER_LOGOUT")
end

events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_LOGIN" then
		self:UnregisterEvent("PLAYER_LOGIN")
		HookRouteEntry()
		DefaultTheme()
		QuestieOptions.ApplyTracker(true)
	elseif event == "PLAYER_REGEN_ENABLED" then
		self:UnregisterEvent("PLAYER_REGEN_ENABLED")
		ApplyTheme()
		local tracker = Module("QuestieTracker")
		if tracker and tracker.started and type(tracker.Update) == "function" then
			ns.core.SafeCall("Questie tracker", tracker.Update, tracker)
		end
	elseif event == "PLAYER_LOGOUT" then
		-- Questie saves its settings after this: its own choice goes back first.
		local db = DB()
		if held ~= nil and db and type(db.profile) == "table" and not PlayerTurnedOn(db.profile) then
			db.profile.trackerEnabled = held
		end
	end
end)
