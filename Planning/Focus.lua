---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end

-- Following the quest the player is working on (docs/design.md §4.2): the chosen route's step 1 selects its quest in
-- the log, the stock way (C_SuperTrack.SetSuperTrackedQuestID), so the map and minimap draw the game's own blue
-- objective area (#920). Selecting is enough, with no quest watch: the world map pin draws the super-tracked quest
-- whether or not it is watched (Blizzard_SharedMapDataProviders/QuestBlobDataProvider.lua QuestBlobPinMixin:Refresh,
-- TryDrawQuest on 1.60.1), so the quest tracker is left alone. Only when the step changes, and never over a quest the
-- player selected: a selection that is neither none nor the one AGF made is theirs. A quest the player untracks is
-- unselected by the client (Blizzard_QuestSuperTracking.lua OnQuestWatchChanged), which reads as the player's
-- choice and is not selected again for that step. The step moving on, finishing its objectives, turning the setting
-- off or entering information mode (which follows nothing) clears AGF's selection while it is still AGF's, back to
-- none, the only selection AGF ever replaces.
-- Selecting the quest must not take native navigation from whoever is using it: a super-tracked user waypoint is
-- super-tracked again afterwards, whether AGF, Shortest Path or the player placed it, so the marker keeps leading and
-- the quest only highlights its objective area.
-- The call is not protected (Blizzard_APIDocumentationGenerated/SuperTrackManagerDocumentation.lua on 1.60.1), so it
-- runs in combat too.
---@class AGFFocusModule : AGFFocus
local Focus = {}
ns.Focus = Focus

-- The next selection, from the area step 1 is (`here`), the quest the client has selected
-- (`current`, nil or 0 for none) and the setting. `state` keeps the area last seen and the quest AGF selected, which
-- this updates. Returns the quest ID to select, 0 to clear, or nil to leave the selection alone.
---@param state AGFFocusState
---@param here? {key: string, quests: integer[]}
---@param current? integer
---@param enabled boolean
---@return integer?
function Focus.Next(state, here, current, enabled)
	current = current ~= 0 and current or nil
	if state.quest and current ~= state.quest then
		-- The player selected another quest, or none: theirs from now on.
		state.quest = nil
	end
	here = enabled and here or nil
	local key = here and here.key
	local entered = key ~= state.area
	state.area = key
	local keep = false
	for _, id in ipairs(here and here.quests or {}) do
		keep = keep or id == state.quest
	end
	if keep then
		return nil
	elseif here and entered and (not current or current == state.quest) then
		state.quest = here.quests[1]
		return state.quest ~= current and state.quest or nil
	elseif state.quest then
		-- Out of the area, its quest's objectives done there, or the setting off: AGF's selection goes.
		state.quest = nil
		return 0
	end
	return nil
end

-- The chosen route's step 1 and its quests with objectives open there.
-- Only quests the log actually carries count: a merged area can also hold a pickup the route has yet to make, and
-- selecting one of those would point the map at a quest the player does not have.
---@param route AGFRoute
---@return {key: string, quests: integer[]}?
local function Current(route)
	local first = route.chosen and route.steps[1]
	if not (first and first.objectives) then
		return nil
	end
	local log = ns.Snapshot().log
	local quests, seen = {}, {}
	for _, objective in ipairs(first.objectives) do
		local entry = log[objective.id]
		if entry and not entry.complete and not seen[objective.id] then
			quests[#quests + 1], seen[objective.id] = objective.id, true
		end
	end
	return #quests > 0 and { key = first.key, quests = quests } or nil
end

-- The step 1 key at the last look; the quest AGF selected is kept per character (AGFPrefs.focus), so a /reload
-- still knows it as AGF's.
---@type string?
local area

-- Run by Guidance on each route change, before it hands the route on, so a selection cleared on walking out is gone
-- by then.
function Focus.Sync()
	local route = ns.Route()
	-- Do not drop a saved focus while the catalogue builds; a chosen RestedXP guide route still syncs.
	if ns.QuestieBuilding() and not route.chosen then
		return
	end
	local prefs = ns.Prefs()
	local state = { area = area, quest = prefs.focus }
	local set = Focus.Next(
		state,
		Current(route),
		C_SuperTrack.GetSuperTrackedQuestID(),
		ns.Setting("followQuest") and not ns.Setting("informationOnly")
	)
	area, prefs.focus = state.area, state.quest
	if set then
		-- Whoever placed the super-tracked waypoint (AGF, Shortest Path or the player), the quest focus must not
		-- take the marker: restore the waypoint's tracking after selecting the quest for its objective area.
		local navigating = C_SuperTrack.IsSuperTrackingUserWaypoint()
		C_SuperTrack.SetSuperTrackedQuestID(set)
		if navigating then
			C_SuperTrack.SetSuperTrackedUserWaypoint(true)
		end
	end
end
