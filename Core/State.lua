---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end

---@class AGFStateModule : AGFState
local State = {}
ns.State = State

-- The player's bit in a quest's race mask, in QuestieDB's encoding: Forever's Skyborne (races 95 and 96) are
-- bits 32 and 33, not a shift of the race's number. A race QuestieDB does not know has none.
---@return integer
local function RaceBit()
	local _, _, raceID = UnitRace("player")
	local lib = ns.LibQuestieDB
	local masks = lib and lib.Enum and lib.Enum.raceMaskById
	if masks then
		return raceID and masks[raceID] or 0
	end
	return raceID and raceID <= 8 and 2 ^ (raceID - 1) or 0
end

---@return integer
local function ClassBit()
	local _, _, classID = UnitClass("player")
	return classID and 2 ^ (classID - 1) or 0
end

---@type table<integer, integer>
local skills, caps = {}, {}
local primaries = 0

local PROFESSION = 11 -- SkillLine.CategoryID of a profession, which takes a slot; secondary skills (9) take none

-- Every learned skill line's rank and cap by SkillLine ID, and how many professions the character has, read again on
-- SKILL_LINES_CHANGED. Forever has no global GetSkillLineInfo; C_SkillInfo lists only the lines the character has,
-- so an unlearned one is absent (rank 0).
local function LoadSkills()
	skills, caps, primaries = {}, {}, 0
	for index = 1, C_SkillInfo.GetNumSkillLines() do
		local info = C_SkillInfo.GetSkillLineInfo(index)
		if info and not info.isHeader and info.skillID then
			skills[info.skillID] = info.rank
			caps[info.skillID] = info.maxRank
			primaries = primaries + (info.skillLineCategoryID == PROFESSION and 1 or 0)
		end
	end
end

-- The player's reputation with a faction on the data's scale (0 starts Neutral, 3000 Friendly, 42000 Exalted);
-- nil when the client gives none, as for the other side's factions.
---@param factionID integer
---@return integer?
function State.Reputation(factionID)
	local info = C_Reputation.GetFactionDataByID(factionID)
	return info and info.currentStanding or nil
end

-- The ranks and standings the data's gates name, as last read. SKILL_LINES_CHANGED fires on every weapon skill-up
-- and UPDATE_FACTION on every reputation kill; one that moves no gated line or faction rebuilds nothing.
---@type table<string, integer|false>
local gated = {}

---@return boolean
local function GatesMoved()
	local moved = false
	for id in pairs(ns.Data.skills or {}) do
		local rank = skills[id] or 0
		moved = moved or gated["skill" .. id] ~= rank
		gated["skill" .. id] = rank
	end
	for id in pairs(ns.Data.factions or {}) do
		local standing = State.Reputation(id) or false
		moved = moved or gated["rep" .. id] ~= standing
		gated["rep" .. id] = standing
	end
	return moved
end

-- The client's names for a skill line the character has, a faction it gives a standing for, and a standing
-- (1 Hated to 8 Exalted), for the why-not lines; nil when it has none.
---@param skillLineID integer
---@return string?
function State.SkillName(skillLineID)
	local info = C_SkillInfo.GetSkillLineInfoByID(skillLineID)
	return info and info.name or nil
end

---@param factionID integer
---@return string?
function State.FactionName(factionID)
	local info = C_Reputation.GetFactionDataByID(factionID)
	return info and info.name ~= "" and info.name or nil
end

---@param reaction integer
---@return string?
function State.StandingName(reaction)
	local label = _G["FACTION_STANDING_LABEL" .. reaction]
	return type(label) == "string" and label or nil
end

-- The battlegrounds that open at each level, as the client lists them (C_PvP.GetLevelUpBattlegrounds: Warsong Gulch at
-- 10, Arathi Basin at 20, Darkspear Islands at 30 in the probe); they never change, so each level is asked once.
---@type table<integer, LevelUpBattlegroundInfo[]>
local opensAt = {}

-- The level PLAYER_LEVEL_UP last announced: UnitLevel can still answer the old level when the deferred rebuild reads
-- it, so the larger of the two counts until UnitLevel catches up.
---@type integer?
local announced

-- The player's level: UnitLevel, or the level-up event's own level while UnitLevel lags behind it.
---@return integer
function State.Level()
	local level = UnitLevel("player")
	if announced and announced > level then
		return announced
	end
	announced = nil
	return level
end

-- Every battleground open to the player, the newest first (then by ID), each at the level it opened. Only
-- the client's level-up list says so: the probe found `canEnter` false for all three at level 19, so it gates nothing,
-- and a battleground behind a condition (Battle for Blackrock) or with no levels (Battle for Gilneas) is on no list.
-- Empty on a client without the API.
---@return AGFBattleground[]
function State.Battlegrounds()
	local pvp, open, seen = C_PvP, {}, {}
	if not (pvp and pvp.GetLevelUpBattlegrounds) then
		return open
	end
	for level = 1, State.Level() do
		opensAt[level] = opensAt[level] or pvp.GetLevelUpBattlegrounds(level) or {}
		for _, info in ipairs(opensAt[level]) do
			if not seen[info.id] then
				seen[info.id] = true
				open[#open + 1] = { id = info.id, name = info.name, level = level }
			end
		end
	end
	table.sort(open, function(a, b)
		if a.level ~= b.level then
			return a.level > b.level
		end
		return a.id < b.id
	end)
	return open
end

-- Rested XP: GetXPExhaustion is nil with none, and IsResting is true in an inn or a city. The level's XP
-- only when the client has UnitXPMax, which the Forever probes never asked about.
---@return integer rested
---@return integer? xpMax
---@return boolean resting
local function Rest()
	local xpMax = UnitXPMax and UnitXPMax("player") or nil
	return GetXPExhaustion() or 0, xpMax, IsResting() == true
end

-- The player's map and point on it; each nil where the client places them nowhere (an instance).
---@return integer? map
---@return number? x
---@return number? y
function State.Where()
	local bestMap = C_Map.GetBestMapForUnit("player")
	local position = bestMap and C_Map.GetPlayerMapPosition(bestMap, "player")
	if not position then
		return nil, nil, nil
	end
	local x, y = position:GetXY()
	return bestMap, x, y
end

-- The provider's live answers, kept across plans so a Questie update can tell whether its quest's availability
-- actually moved since the last one. A client quest event clears them: the player state behind IsDoable changed, so
-- every answer is asked again (Coalesce).
---@type table<integer, boolean>
local policyAnswers = {}
---@type table?
local policyLoader
---@type table?
local policyModule
---@type table?
local policySource

-- Turned-in quests Questie has yet to report. The client tells this addon of a turn-in before it tells Questie, so
-- for a build the next quest of a chain is not doable to Questie, and a story that stands on it has no step. Each
-- stays until Questie's own update for that quest arrives (ProviderHeard), which says its policy has caught up.
---@type table<integer, boolean>
local awaitedTurnIns = {}
local providerNotifies = false

-- Questie reports quest updates (QuestieSource registered for them), so a turn-in is awaited until it does.
function State.WatchProvider()
	providerNotifies = true
end

-- Questie reported `id`: true when a turn-in was waiting on it, which no plan has yet seen settled.
---@param id integer
---@return boolean
function State.ProviderHeard(id)
	local waited = awaitedTurnIns[id] == true
	awaitedTurnIns[id] = nil
	return waited
end

-- Whether a turn-in's policy has not caught up, so the plan may lack what Questie is about to open.
---@return boolean
function State.ProviderPending()
	return next(awaitedTurnIns) ~= nil
end

-- A plan that has the chosen journey judged nothing wrong: nothing is awaited any more.
function State.ProviderSettled()
	awaitedTurnIns = {}
end

-- QuestieDB's live policy module, or nil while Questie is not ready. Resolved once per QuestieLoader: the module
-- it hands out is stable, but a reloaded Questie is a new loader whose answers all moved.
---@return table?
local function PolicyModule()
	if QuestieLoader ~= policyLoader then
		policyLoader, policyModule = QuestieLoader, nil
	end
	if
		not policyModule
		and Questie
		and Questie.API
		and Questie.API.isReady
		and QuestieLoader
		and type(QuestieLoader.ImportModule) == "function"
	then
		local ok, result = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
		if ok and type(result) == "table" then
			policyModule = result
		end
	end
	return policyModule
end

-- Ask the provider for `id` and remember its answer.
---@param id integer
---@return boolean
local function Ask(id)
	local ok, available = false, false
	if policyModule and type(policyModule.IsDoable) == "function" then
		ok, available = pcall(policyModule.IsDoable, id)
	end
	policyAnswers[id] = ok and available == true
	return policyAnswers[id]
end

-- The provider's answer for `id`, cached. A different module drops the old answers: a reloaded Questie can change
-- every one.
---@param id integer
---@return boolean
local function Available(id)
	PolicyModule()
	if policyModule ~= policySource then
		policyAnswers, policySource = {}, policyModule
	end
	if policyAnswers[id] == nil then
		Ask(id)
	end
	return policyAnswers[id]
end

-- Whether a Questie update moved the quest's live availability since the last plan. A quest the planner never asked
-- about cannot be on the route, so an update to it buys no rebuild either.
---@param id integer
---@return boolean
function State.QuestUpdateChanged(id)
	local module = PolicyModule()
	if not module then
		return true
	end
	if module ~= policySource then
		policyAnswers, policySource = {}, module
		return true
	end
	local known = policyAnswers[id]
	return known ~= nil and known ~= Ask(id)
end

-- The events after which the bags or the bank may hold a book's item, so the set below is read again.
local OWNED_EVENTS = {
	ITEM_COUNT_CHANGED = true,
	BAG_UPDATE_DELAYED = true,
	BANKFRAME_OPENED = true,
	PLAYERBANKSLOTS_CHANGED = true,
	PLAYER_ENTERING_WORLD = true,
}

---@type table<integer, boolean>
local ownedBooks = {}
---@type AGFData?
local ownedSource
local ownedStale = true

-- The library books whose collected item the player carries, by book quest ID: in the bags or the bank. A book is
-- taken by looting its item from the world object, and its quest can stay hidden until the librarian is visited, so
-- the item is the only proof the stop is done (#767, #756). Kept until an event above says the bags or bank moved, or
-- the catalogue is replaced; a book with no item the data names is never called collected.
---@return table<integer, boolean>
function State.OwnedBooks()
	if ownedStale or ownedSource ~= ns.Data then
		local owned = {}
		for _, book in ipairs((ns.Data and ns.Data.books) or {}) do
			local items = book.items
			if items and #items > 0 then
				local held = true
				for _, item in ipairs(items) do
					if (C_Item.GetItemCount(item, true) or 0) == 0 then
						held = false
						break
					end
				end
				if held then
					owned[book.id] = true
				end
			end
		end
		ownedBooks, ownedSource, ownedStale = owned, ns.Data, false
	end
	return ownedBooks
end

local BAG_EVENTS = { ITEM_COUNT_CHANGED = true, BAG_UPDATE_DELAYED = true, PLAYER_ENTERING_WORLD = true }
---@type AGFData?
local sourceCatalogue
local sourceItems, sourceItemsStale, sourceItemsMoved = {}, true, false

-- A quest source item has to be usable from the bags. A bank copy does not open the objective.
local function ReadSourceItems()
	if not sourceItemsStale and sourceCatalogue == ns.Data then
		return
	end
	local held = {}
	for item in pairs(ns.Data and ns.Data.sourceItems or {}) do
		held[item] = (C_Item.GetItemCount(item) or 0) > 0 or nil
		sourceItemsMoved = sourceItemsMoved or held[item] ~= sourceItems[item]
	end
	sourceItems, sourceCatalogue, sourceItemsStale = held, ns.Data, false
end

-- The quests the player tracks, by ID: the client's own watch list, without what a leading journey added to it, so the
-- tracked journey card routes the player's list rather than a copy of the journey already showing (#772).
---@return table<integer, boolean>
function State.Tracked()
	local tracked = {}
	local state = ns.Prefs().guideWatch
	local added = state and state.added
	for index = 1, C_QuestLog.GetNumQuestWatches() do
		local questID = C_QuestLog.GetQuestIDForQuestWatchIndex(index)
		if questID and not (added and added[questID]) then
			tracked[questID] = true
		end
	end
	return tracked
end

-- A loading screen can relocate the player without crossing an ocean. A serial lets the next full plan
-- recognise it even if a combat refresh or a build without coordinates runs first.
local worldEntry = 0

---@return AGFPlayer
function State.Player()
	ReadSourceItems()
	local englishFaction = UnitFactionGroup("player")
	local side = englishFaction == "Horde" and 2 or 1
	local map, x, y = State.Where()

	local rested, xpMax, resting = Rest()
	return {
		questAvailable = Available,
		ownedBooks = State.OwnedBooks(),
		sourceItems = sourceItems,
		rested = rested,
		xpMax = xpMax,
		resting = resting,
		level = State.Level(),
		maxQuestLevelOffset = ns.Setting("maxQuestLevelOffset"),
		maxLevel = GetMaxPlayerLevel(),
		logMax = C_QuestLog.GetMaxNumQuestsCanAccept(),
		side = side,
		raceBit = RaceBit(),
		classBit = ClassBit(),
		map = map,
		worldEntry = worldEntry,
		x = x,
		y = y,
		skills = skills,
		caps = caps,
		primaries = primaries,
		reputation = State.Reputation,
		battlegrounds = State.Battlegrounds(),
		tracked = State.Tracked(),
		notOffered = ns.Prefs().notOffered,
		party = ns.Party.Quests(),
	}
end

-- The client's name for a map, in the player's language; nil when it has none, so the caller falls back to data.
---@param map integer
---@return string?
function State.MapName(map)
	local info = C_Map.GetMapInfo(map)
	return info and info.name ~= "" and info.name or nil
end

-- A map's name: the client's, else the bundled data's zone or map name (`data`, ns.Data by default); nil when none has
-- one.
---@param map integer
---@param data? AGFData
---@return string?
function State.ZoneName(map, data)
	data = data or ns.Data
	local known = data.zones[map] or data.maps[map]
	return State.MapName(map) or (known and known.name)
end

-- The client's name for an instance Map.ID (a dungeon card's title), in the player's language; nil when it has none.
---@param id integer
---@return string?
function State.InstanceName(id)
	local name = GetRealZoneText(id)
	return name ~= "" and name or nil
end

-- The client's title for a quest in the player's language, when it has it cached; nil otherwise, for the data's.
---@param questID integer
---@return string?
function State.QuestTitle(questID)
	local title = C_QuestLog.GetTitleForQuestID(questID)
	return title ~= "" and title or nil
end

-- The client's names for a race and a class ID, for the why-not lines; nil when it has none.
---@param raceID integer
---@return string?
function State.RaceName(raceID)
	local info = C_CreatureInfo.GetRaceInfo(raceID)
	return info and info.raceName or nil
end

---@param classID integer
---@return string?
function State.ClassName(classID)
	local info = C_CreatureInfo.GetClassInfo(classID)
	return info and info.className or nil
end

---@type table<integer, boolean>
local completed = {}
local ready = false
-- Bumped whenever the completed set grows, so a listener (Party's sharing) can tell the set itself moved, without
-- walking it.
local completedVersion = 0

-- Every completed quest ID the game currently knows about, merged into `completed`: a quest is only ever added, so
-- a turn-in the server's list has not caught up with yet is kept. Nil means the game hasn't answered yet (Ready()
-- stays false); an empty table is a legitimate answer for a fresh character. Returns whether it answered, and
-- whether that added a quest.
---@return boolean answered, boolean added
local function LoadCompleted()
	local ids = C_QuestLog.GetAllCompletedQuestIDs()
	if not ids then
		return false, false
	end
	local added = false
	for _, id in ipairs(ids) do
		if not completed[id] then
			completed[id] = true
			added = true
		end
	end
	if added then
		completedVersion = completedVersion + 1
	end
	return true, added
end

---@return table<integer, boolean>
function State.Completed()
	return completed
end

-- How many times the completed set has grown: a cheap "did it move?" for listeners that cannot walk it on every event.
---@return integer
function State.CompletedVersion()
	return completedVersion
end

---@return boolean
function State.Ready()
	return ready
end

-- The client's point for each logged quest (C_QuestLog.GetQuestsOnMap), on the player's map and the zones the data
-- files the log's quests under, the player's map first. Read again only after a quest or zone event says it may have
-- moved, never on every rebuild; empty on a client without the API.
---@type table<integer, {map: integer, x: number, y: number}>
local points = {}
local pointsStale = true

---@param log table<integer, AGFLogQuest>
local function LoadPoints(log)
	points, pointsStale = {}, false
	if not C_QuestLog.GetQuestsOnMap then
		return
	end
	local maps, seen = {}, {}
	local function Add(map)
		if map and not seen[map] then
			seen[map], maps[#maps + 1] = true, map
		end
	end
	Add(C_Map.GetBestMapForUnit("player"))
	local ids = {}
	for id in pairs(log) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local quest = ns.Data.quests[id]
		Add(quest and quest.zone)
	end
	for _, map in ipairs(maps) do
		for _, info in ipairs(C_QuestLog.GetQuestsOnMap(map) or {}) do
			if log[info.questID] and not points[info.questID] then
				points[info.questID] = { map = map, x = info.x, y = info.y }
			end
		end
	end
end

-- The client's objectives for a quest, in its order: each one's type ("monster", "object", "item", "event", ...),
-- its words, whether it is done, and its count. An item objective can report its count at 1/1 a tick before the
-- client marks it finished (#410), so a count that reaches its need is done; its words carry that count and are
-- rewritten from it, since they can lag it.
local objectiveDone = {}
---@return AGFLogObjective[]
local function Objectives(questID)
	local objectives, done = {}, {}
	local previous = objectiveDone[questID]
	for index, info in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
		local have, need = info.numFulfilled or 0, info.numRequired or 0
		local finished = info.finished == true or (need > 0 and have >= need)
		done[index] = finished
		if previous and finished and not previous[index] then
			ns.Sound.ClientEvent()
		end
		local text = info.text or ""
		if need > 0 then
			text = text:gsub("%d+%s*/%s*%d+", have .. "/" .. need, 1)
		end
		objectives[index] = {
			type = info.type,
			text = text,
			done = finished,
			have = have,
			need = need,
		}
	end
	objectiveDone[questID] = done
	return objectives
end

-- The first of a logged quest's items that run out in the bags (the catalogue's `expires`) the player carries, or nil.
---@param id integer
---@return integer?
local function Expiring(id)
	local quest = ns.Data and ns.Data.quests and ns.Data.quests[id]
	for _, item in ipairs(quest and quest.expires or {}) do
		if (C_Item.GetItemCount(item) or 0) > 0 then
			return item
		end
	end
	return nil
end

-- Live quest timers (AGF709): C_QuestLog.GetTimeAllowed(questID) answers total and elapsed seconds, or nothing when
-- the quest has no timer. The client's own tracker draws a bar only while both are present and elapsed < total,
-- anchored at GetTime() - elapsed (Blizzard_QuestObjectiveTracker.lua), so the absolute deadline is
-- GetTime() - elapsed + total. It is computed once per active timer and cached by quest ID: a later reading sees the
-- same deadline, so elapsed advancing, or its second being rounded, never reshapes or reorders the route. A timer
-- that is inactive or missing drops its cache entry; one that expires or fails leaves a tombstone, so a stale
-- reading cannot reopen it; and a quest leaving the log or PLAYER_ENTERING_WORLD starts it clean.
---@type table<integer, {total: number, deadline?: number, expired?: boolean}>
local questTimers = {}
-- The deadline the one-shot invalidation below waits for; nil when none is armed. Kept equal to the cached earliest
-- deadline, so a rebuild that still sees the same timer active never arms another.
---@type number?
local armedDeadline

-- The absolute deadline of `id`'s active timer, or nil when it has none: the cached one while the same timer runs,
-- computed from the client's total/elapsed when it first appears.
---@param id integer
---@return number?
local function TimerDeadline(id)
	local allowed = C_QuestLog.GetTimeAllowed
	if not allowed then
		return nil
	end
	local total, elapsed = allowed(id)
	if not (total and elapsed) or total <= 0 then
		questTimers[id] = nil
		return nil
	end
	local now = GetTime()
	if elapsed >= total then
		-- An inactive or exhausted reading is a tombstone: a later stale reading of the same timer must not reopen it.
		questTimers[id] = { total = total, expired = true }
		return nil
	end
	local timer = questTimers[id]
	if timer and timer.total == total then
		if timer.expired then
			return nil
		end
		if timer.deadline and timer.deadline <= now then
			-- The cached absolute deadline passed: urgency ends here even if the client has not sent a quest event and
			-- still reports the last elapsed. The tombstone outlives the stale reading; a different total or the quest
			-- leaving the log (which clears this cache) is what starts a new timer.
			timer.deadline, timer.expired = nil, true
			return nil
		end
		return timer.deadline
	end
	local deadline = now - elapsed + total
	if deadline <= now then
		questTimers[id] = { total = total, expired = true }
		return nil
	end
	questTimers[id] = { total = total, deadline = deadline }
	return deadline
end

-- One shot at the earliest cached deadline, so a timer that runs out with no quest event still drops its urgency
-- (AGF709). It arms only when that earliest deadline changed: the same active timer never re-arms as elapsed
-- advances, and no periodic poll runs. A full plan reads the shape again; a timer that is gone loses its marker.
local function ArmTimer()
	local earliest
	for _, timer in pairs(questTimers) do
		if timer.deadline and (not earliest or timer.deadline < earliest) then
			earliest = timer.deadline
		end
	end
	if earliest == armedDeadline then
		return
	end
	armedDeadline = earliest
	if not earliest then
		return
	end
	local delay = earliest - GetTime()
	C_Timer.After(delay > 0 and delay or 0, function()
		-- Once armed, this shot always asks for a full plan. An observer read (QuestWatch, pins, RXP) can tombstone the
		-- timer a moment before the shot and clear `armedDeadline`; suppressing the shot then would leave the drawn
		-- route hurried with no event to correct it. A shot replaced by a newer deadline costs at most one extra plan.
		-- `armedDeadline` stays, so the rebuild this causes arms no repeat while the same deadline set stands.
		if ns.Invalidate then
			ns.Invalidate()
		end
	end)
end

-- Keyed by quest ID, like Completed(), so the model can look either up in O(1).
---@return table<integer, AGFLogQuest>
function State.Log()
	ReadSourceItems()
	local log = {}
	for index = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(index)
		if info and not info.isHeader then
			local map, x, y = C_QuestLog.GetNextWaypoint(info.questID)
			local objectives = Objectives(info.questID)
			local failed = C_QuestLog.IsFailed and C_QuestLog.IsFailed(info.questID) == true or false
			local complete = (C_QuestLog.IsComplete(info.questID) or false) and not failed
			-- A failed quest is never ready to hand in, whatever its objectives read; it has no timer to hurry either.
			if failed then
				questTimers[info.questID] = nil
			end
			local deadline = not failed and TimerDeadline(info.questID) or nil
			-- The timer's total, read with the deadline: the tracker draws the game's own countdown bar as long as
			-- this has as many seconds, anchored on the same cached deadline the route ordered by (#1078).
			local timeAllowed = deadline and questTimers[info.questID].total or nil
			-- The client can keep IsComplete false for a tick after an item objective's count fills (#410): a quest
			-- whose every objective is done is ready to hand in, the same answer it gives a moment later.
			if not complete and not failed and #objectives > 0 then
				complete = true
				for _, objective in ipairs(objectives) do
					complete = complete and objective.done
				end
			end
			---@type AGFLogQuest
			log[info.questID] = {
				id = info.questID,
				title = info.title,
				complete = complete,
				level = info.level or 0,
				groupSize = (info.suggestedGroup or 0) > 1 and info.suggestedGroup or nil,
				map = map,
				x = x,
				y = y,
				objectives = objectives,
				failed = failed,
				deadline = deadline,
				timeAllowed = timeAllowed,
			}
		end
	end
	-- A cached timer whose quest left the log is gone; a later active reading starts a fresh deadline.
	for id in pairs(questTimers) do
		if not log[id] then
			questTimers[id] = nil
		end
	end
	ArmTimer()
	if pointsStale then
		LoadPoints(log)
	end
	for id, entry in pairs(log) do
		entry.poi = points[id]
		local quest = ns.Data and ns.Data.quests[id]
		local item = quest and quest.sourceItem
		entry.sourceItemHeld = item and sourceItems[item.id]
		entry.expiring = Expiring(id)
		entry.expiringName = entry.expiring and C_Item.GetItemNameByID(entry.expiring) or nil
	end
	return log
end

-- Whether the last stop's rest line would change (Model.RestLow, and resting ticks it): XP and rest events fire on
-- every kill and every rested tick, and only a flip rebuilds anything.
---@type integer?
local restWas

---@return boolean
local function RestMoved()
	local rested, xpMax, resting = Rest()
	local low = ns.Model.RestLow({
		level = State.Level(),
		maxLevel = GetMaxPlayerLevel(),
		rested = rested,
		xpMax = xpMax,
	})
	local now = (low and 1 or 0) + (resting and 2 or 0)
	local moved = now ~= restWas
	restWas = now
	return moved
end

---@type fun(countsOnly: boolean)[]
local listeners = {}
---@type fun()[]
local loginListeners = {}

-- Called on PLAYER_ENTERING_WORLD for a login only, never for a /reload or a loading screen.
---@param fn fun()
function State.OnInitialLogin(fn)
	loginListeners[#loginListeners + 1] = fn
end

---@param fn fun(countsOnly: boolean)
function State.OnChange(fn)
	listeners[#listeners + 1] = fn
end

---@param countsOnly boolean
local function Notify(countsOnly)
	for _, fn in ipairs(listeners) do
		fn(countsOnly)
	end
end

-- QUEST_LOG_UPDATE fires often (once per objective tick); coalesce a burst into one notification per frame instead of
-- rebuilding the route for every one of them. A burst of quest-log events only is told as countsOnly: Core's rebuild
-- then checks whether the log moved more than objective counts (Model.LogShape). Any other event makes it full.
local pendingNotify, pendingFull = false, false
---@param countsEvent? boolean the event can only move the quest log
local function Coalesce(countsEvent)
	pendingFull = pendingFull or not countsEvent
	if pendingNotify then
		return
	end
	pendingNotify = true
	-- The player's own state changed: every live policy answer is stale.
	policyAnswers = {}
	C_Timer.After(0, function()
		ReadSourceItems()
		-- A source item moves the next destination even when the client reports identical objectives.
		local countsOnly = not pendingFull and not sourceItemsMoved
		pendingNotify, pendingFull, sourceItemsMoved = false, false, false
		Notify(countsOnly)
	end)
end

-- A change was heard and its listeners hear of it on the next frame.
---@return boolean
function State.ChangePending()
	return pendingNotify
end

-- A quest change from outside the client's own events (Questie's live updates): the same coalescing the events
-- use, so an update that accompanies a quest-log event still costs one rebuild.
function State.QuestChanged()
	Coalesce()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("QUEST_LOG_UPDATE")
events:RegisterEvent("QUEST_TURNED_IN")
events:RegisterEvent("QUEST_REMOVED")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
-- A skill rank or a standing changed: skill- and reputation-gated quests may open or close (GatesMoved).
events:RegisterEvent("SKILL_LINES_CHANGED")
events:RegisterEvent("UPDATE_FACTION")
-- Rest and XP, by feature detection: the Forever probes never registered these, and the client raises
-- on an event it lacks, so one it refuses just leaves the rest line to the next rebuild.
-- QUEST_POI_UPDATE moves the client's quest points (LoadPoints). ITEM_COUNT_CHANGED and BAG_UPDATE_DELAYED are the
-- later events for a looted quest item: its count, words and complete flag can still read as they did on the
-- QUEST_LOG_UPDATE that came first (#410).
for _, event in ipairs({
	"PLAYER_UPDATE_RESTING",
	"UPDATE_EXHAUSTION",
	"PLAYER_XP_UPDATE",
	"QUEST_POI_UPDATE",
	"QUEST_WATCH_UPDATE",
	"QUEST_WATCH_LIST_CHANGED",
	"ITEM_COUNT_CHANGED",
	"BAG_UPDATE_DELAYED",
	-- The bank can hold a Library book's item (State.OwnedBooks): opening it or moving an item there moves the card.
	"BANKFRAME_OPENED",
	"PLAYERBANKSLOTS_CHANGED",
}) do
	pcall(events.RegisterEvent, events, event)
end
-- The events that never move the client's quest points; every other one may.
local KEEPS_POINTS = {
	QUEST_WATCH_LIST_CHANGED = true,
	SKILL_LINES_CHANGED = true,
	UPDATE_FACTION = true,
	PLAYER_UPDATE_RESTING = true,
	UPDATE_EXHAUSTION = true,
	PLAYER_XP_UPDATE = true,
	ITEM_COUNT_CHANGED = true,
	BAG_UPDATE_DELAYED = true,
	BANKFRAME_OPENED = true,
	PLAYERBANKSLOTS_CHANGED = true,
}
-- The completed quests are read whole at every loading screen, and again a moment after a turn-in's quest log
-- settles: the server can mark a quest done with no QUEST_TURNED_IN (a breadcrumb or a chain's other branch closing),
-- and that would otherwise wait for a /reload. Until the first answer, the read is retried each second, for a while,
-- and on every quest-log event (the client often answers only once the log has loaded): the guide is "Loading" until
-- then. An empty first answer readies the guide but is read again the same way, in case the list had not loaded.
local RESYNC_AFTER = 2
local RETRY_EVERY, RETRIES = 1, 30
local resyncDue, resyncQueued = false, false
local retries = 0

-- Reads the completed quests again; a quest it adds rebuilds the route (Coalesce), and the first answer readies it.
local function Resync()
	local answered, added = LoadCompleted()
	if answered and not ready then
		ready = true
		Coalesce()
	elseif added then
		Coalesce()
	end
	return answered
end

-- Whether the first read is still owed: no answer yet, or an empty one, which the client also gives before its
-- list has loaded (a character with no quest done is the rare case, and costs only the retries).
---@return boolean
local function Unsettled()
	return not ready or next(completed) == nil
end

local retryPending = false
local function Retry()
	if retryPending or retries >= RETRIES then
		return
	end
	retries, retryPending = retries + 1, true
	C_Timer.After(RETRY_EVERY, function()
		retryPending = false
		Resync()
		if Unsettled() then
			Retry()
		end
	end)
end

local function QueueResync()
	if resyncQueued then
		return
	end
	resyncQueued = true
	C_Timer.After(RESYNC_AFTER, function()
		resyncQueued = false
		Resync()
	end)
end

-- The first argument is PLAYER_ENTERING_WORLD's isInitialLogin, and QUEST_TURNED_IN's and QUEST_WATCH_UPDATE's questID.
-- The events that move only the quest log; whether only its counts moved is Core's rebuild's to say (LogShape).
local COUNTS_EVENTS = {
	QUEST_LOG_UPDATE = true,
	QUEST_WATCH_UPDATE = true,
	ITEM_COUNT_CHANGED = true,
	BAG_UPDATE_DELAYED = true,
	BANKFRAME_OPENED = true,
	PLAYERBANKSLOTS_CHANGED = true,
}

local function OnEvent(_, event, arg, isReloadingUI)
	if BAG_EVENTS[event] then
		sourceItemsStale = true
	end
	if OWNED_EVENTS[event] then
		ownedStale = true
	end
	if event == "PLAYER_LEVEL_UP" then
		announced = tonumber(arg) or announced
	elseif event == "PLAYER_ENTERING_WORLD" then
		if not arg and not isReloadingUI then
			worldEntry = worldEntry + 1
		end
		-- A loading screen settles the client's level: a stale announcement never outlives it.
		announced = nil
		-- A timer's cached deadline is rebuilt from the client's elapsed after the screen; a shot still queued for
		-- the old set is superseded by the fresh arming.
		questTimers, armedDeadline = {}, nil
	end
	if (event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN") and type(arg) == "number" then
		ns.QuestieOptions.ForgetRequest(arg)
		local routes = ns.Prefs().questRoutes
		for key, ids in pairs(routes) do
			ids[arg] = nil
			if not next(ids) then
				routes[key] = nil
			end
		end
	end
	if event == "QUEST_TURNED_IN" then
		ns.Sound.ClientEvent()
	elseif event == "QUEST_WATCH_UPDATE" and arg and C_QuestLog.IsComplete(arg) then
		ns.Sound.ClientEvent()
	end
	pointsStale = pointsStale or not KEEPS_POINTS[event]
	if not ready and event == "QUEST_LOG_UPDATE" then
		Resync()
	elseif resyncDue and event == "QUEST_LOG_UPDATE" then
		resyncDue = false
		QueueResync()
	end
	if event == "PLAYER_ENTERING_WORLD" then
		ready = LoadCompleted() or ready
		if Unsettled() then
			retries = 0
			Retry()
		end
		LoadSkills()
		GatesMoved()
		RestMoved()
		if arg == true then
			for _, fn in ipairs(loginListeners) do
				fn()
			end
		end
	elseif event == "SKILL_LINES_CHANGED" or event == "UPDATE_FACTION" then
		if event == "SKILL_LINES_CHANGED" then
			LoadSkills()
		end
		if not GatesMoved() then
			return
		end
	elseif event == "PLAYER_UPDATE_RESTING" or event == "UPDATE_EXHAUSTION" or event == "PLAYER_XP_UPDATE" then
		if not RestMoved() then
			return
		end
	elseif event == "QUEST_TURNED_IN" and arg then
		completed[arg] = true
		resyncDue = true
		awaitedTurnIns[arg] = providerNotifies or nil
		ns.TurnedIn(arg)
	end
	Coalesce(COUNTS_EVENTS[event])
end
events:SetScript("OnEvent", function(self, event, arg, isReloadingUI)
	ns.core.SafeCall("state event", OnEvent, self, event, arg, isReloadingUI)
end)
