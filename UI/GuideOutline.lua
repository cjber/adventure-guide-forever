---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end
local Widgets = ns.Widgets

-- Per quest table, the IDs of quests in each zone or picked up there, ascending. Published quest tables are not
-- changed in place; a new catalogue is a new table.
---@type table<table<integer, AGFQuest>, table<integer, integer[]>>
local byZone = setmetatable({}, { __mode = "k" })

---@param quests table<integer, AGFQuest>
---@param zone integer
---@return integer[]
local function ZoneQuests(quests, zone)
	local zones = byZone[quests]
	if not zones then
		zones = {}
		for id, quest in pairs(quests) do
			local pickup = quest.start and quest.start.map
			for _, map in pairs({ quest.zone or false, pickup ~= quest.zone and pickup or false }) do
				if map then
					zones[map] = zones[map] or {}
					table.insert(zones[map], id)
				end
			end
		end
		for _, ids in pairs(zones) do
			table.sort(ids)
		end
		byZone[quests] = zones
	end
	return zones[zone] or {}
end

-- A quest outline: only the planner supplies actionable steps.
-- Questie prerequisites order the outline; no future quest is sent to navigation or tracking.
---@param data AGFData
---@param player AGFPlayer
---@param completed table<integer, boolean>
---@param journey AGFJourney
---@param steps AGFStep[]
---@param log table<integer, AGFLogQuest>
---@return integer[]
function Widgets.GuideOutline(data, player, completed, journey, steps, log)
	if journey.instance then
		local active, future, seen = {}, {}, {}
		for _, step in ipairs(steps) do
			for _, id in ipairs(step.quests) do
				active[id] = true
			end
		end
		local ids = {}
		for id, quest in pairs(data.quests) do
			if
				quest.dungeon == journey.instance
				and not quest.raid
				and ns.Dungeons.ForCharacter(quest, player)
				and ns.Model.Remaining(quest, id, completed, log)
			then
				ids[#ids + 1] = id
			end
		end
		table.sort(ids)
		for _, id in ipairs(ids) do
			for _, before in ipairs(ns.Dungeons.Chain(data, id, function() end)) do
				local quest = data.quests[before]
				if
					quest
					and not seen[before]
					and not active[before]
					and ns.Model.Remaining(quest, before, completed, log)
					and ns.Dungeons.ForCharacter(quest, player)
				then
					future[#future + 1], seen[before] = before, true
				end
			end
		end
		return future
	end
	local zone = journey.zone
	if not zone then
		return {}
	end
	local active = {}
	---@type table<integer, AGFQuest>
	local candidates = {}
	---@type integer[]
	local ids = {}
	for _, step in ipairs(steps) do
		for _, id in ipairs(step.quests) do
			active[id] = true
		end
	end
	local Matches = ns.Model.HasBit
	for _, id in ipairs(ZoneQuests(data.quests, zone)) do
		local quest = data.quests[id]
		if
			(quest.side == 3 or quest.side == player.side)
			and Matches(quest.races, player.raceBit)
			and Matches(quest.classes, player.classBit)
			and not quest.repeatable
			and not quest.dungeon
			and ns.Model.Remaining(quest, id, completed, log)
			and not active[id]
		then
			candidates[id] = quest
			ids[#ids + 1] = id
		end
	end
	-- Follow-ups to this lap first, then useful levels, then the rest of the zone.
	local follows, following = {}, {}
	local function FollowsRoute(id)
		if active[id] then
			return true
		end
		if follows[id] ~= nil then
			return follows[id]
		end
		if following[id] or not candidates[id] then
			return false
		end
		following[id] = true
		local quest = candidates[id]
		local result = false
		for _, requirements in ipairs({ quest.pre or {}, quest.preAny or {} }) do
			for _, before in ipairs(requirements) do
				if before > 0 and FollowsRoute(before) then
					result = true
				end
			end
		end
		following[id], follows[id] = nil, result
		return result
	end
	local function Rank(id)
		if FollowsRoute(id) then
			return 0
		end
		local level = candidates[id].level
		if level < 0 or (level >= player.level - 5 and level <= player.level) then
			return 1
		end
		return level > player.level and 2 or 3
	end
	local ranks = {}
	for _, id in ipairs(ids) do
		ranks[id] = Rank(id)
	end
	table.sort(ids, function(a, b)
		if ranks[a] ~= ranks[b] then
			return ranks[a] < ranks[b]
		end
		local left, right = candidates[a], candidates[b]
		local al, bl = left.level, right.level
		return al < bl or (al == bl and a < b)
	end)
	local ordered, visited = {}, {}
	local function Visit(id)
		if visited[id] or not candidates[id] then
			return
		end
		visited[id] = true
		local quest = candidates[id]
		for _, requirements in ipairs({ quest.pre or {}, quest.preAny or {} }) do
			for _, before in ipairs(requirements) do
				if before > 0 then
					Visit(before)
				end
			end
		end
		ordered[#ordered + 1] = id
	end
	for _, id in ipairs(ids) do
		Visit(id)
	end
	return ordered
end

-- How a future row is labelled: a quest filed under the journey's instance with no giver the data can place is
-- picked up inside the dungeon, so the guide never sends the player outside to look for it.
---@param data AGFData
---@param journey AGFJourney
---@param id integer
---@return string
function Widgets.OutlineDetail(data, journey, id)
	local quest = data.quests[id]
	if journey.instance and quest and quest.dungeon == journey.instance and not ns.Model.ValidPlace(quest.start) then
		return ns.L.GUIDE_OUTLINE_INSIDE
	end
	return ns.L.GUIDE_OUTLINE
end

---@class AGFGuideRow : AGFWindowRow, AGFStepHoverRow
---@field step? AGFStep
---@field index? integer
---@field questID? integer
