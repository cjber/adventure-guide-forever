---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end
local Model = ns.Model
local State = ns.Planner.State
local NONE = {}
local NO_LOG = {} -- a log holding nothing: what a town offers whether or not the player has taken it
local CLOSE = ns.Planner.Travel.CLOSE
local Cost = ns.Planner.Travel.Cost
local Describe = ns.Planner.Steps.Describe
local Distance = ns.Planner.Travel.Distance
local Docks = ns.Planner.Travel.Docks
local Enter = ns.Planner.Steps.Enter
local Gap = ns.Planner.Travel.Gap
local Gather = ns.Planner.Steps.Gather
local HandInOnly = ns.Planner.Routing.HandInOnly
local Hub = ns.Planner.Steps.Hub
local Ident = ns.Planner.Routing.Ident
local Idents = ns.Planner.Routing.Idents
local Index = ns.Planner.Eligibility.Index
local Inside = ns.Planner.Steps.Inside
local Locate = ns.Planner.Steps.Locate
local MissingSourceItem = ns.Planner.Steps.MissingSourceItem
local Opens = ns.Planner.Steps.Opens
local Optional = ns.Planner.Steps.Optional
local NearAction = ns.Planner.Routing.NearAction
local PartyCost = ns.Model.PartyCost
local Planned = ns.Planner.Steps.Planned
local Position = ns.Planner.Travel.Position
local QuestLevel = ns.Planner.Steps.QuestLevel
local Stabilise = ns.Planner.Routing.Stabilise
local StopTier = ns.Model.StopTier
local Tell = ns.Planner.Steps.Tell
local TownPoint = ns.Planner.Steps.TownPoint
local Trim = ns.Planner.Steps.Trim
local UNKNOWN = ns.Planner.Travel.UNKNOWN
local ValidPlace = ns.Model.ValidPlace
local Visit = ns.Planner.Steps.Visit
local Yards = ns.Planner.Travel.Yards

--[[ Laps (docs/design.md §4.2): the route of card 1 and of the chosen card as a player running a guide goes: pick up
     in town, clear the objective areas out one side of it, come back and hand in. Every other card keeps Build's route,
     so a rebuild stays inside its frame budget. ]]

-- The log quest that makes `step` urgent, or nil (AGF709): a live quest timer (`entry.deadline`) outranks a bag item
-- that runs out (`entry.expiring`). A complete one it hands in, else an unfinished one whose objectives it works. The
-- soonest deadline wins; ties keep the earlier reading, so the choice never depends on pairs() order.
---@param log table<integer, AGFLogQuest>
---@param step AGFStep
---@return AGFLogQuest?
local function Urgent(log, step)
	if next(log) == nil then
		return nil
	end
	local best
	local function Weigh(entry)
		if entry.deadline then
			if
				not (best and best.deadline)
				or entry.deadline < best.deadline
				or (entry.deadline == best.deadline and entry.id < best.id)
			then
				best = entry
			end
		elseif entry.expiring and not (best and best.deadline) then
			best = best or entry
		end
	end
	for _, id in ipairs(Model.Handins(step)) do
		local entry = log[id]
		if entry and entry.complete then
			Weigh(entry)
		end
	end
	for _, objective in ipairs(step.objectives or NONE) do
		local entry = log[objective.id]
		if entry and not entry.complete then
			Weigh(entry)
		end
	end
	return best
end

---@generic T: table
---@param fields T
---@return T
local function Copy(fields)
	local copy = {}
	for key, value in pairs(fields) do
		copy[key] = value
	end
	return copy
end

---@param standsIn AGFStep
---@return AGFStep
local function LeadingArea(standsIn)
	local planned = standsIn.planned
	if not planned then
		return standsIn
	end
	local lead = Copy(standsIn)
	lead.objectives, lead.quests = {}, {}
	for _, objective in ipairs(standsIn.objectives or NONE) do
		lead.objectives[#lead.objectives + 1] = not planned[objective.id] and objective or nil
	end
	for _, id in ipairs(standsIn.quests) do
		lead.quests[#lead.quests + 1] = not planned[id] and id or nil
	end
	lead.planned = nil
	Tell(lead)
	return lead
end

local RUN = 7 -- yards a second at a run
local LAP_YARDS = 15 * 60 * RUN -- a lap's travel and work: about a quarter of an hour out of town and back
local WORK_YARDS = 4 * RUN -- one count of an objective (a kill, an item): about four seconds' work
local TALK_YARDS = 10 * RUN -- a quest's pickup and its hand-in
-- A conservative work estimate, not measured kill times: above-level objectives take longer and need more recovery.
local function WorkFactor(level, player)
	local above = math.max(0, level - player.level)
	return 1 + above * above * 0.5
end

local KEEP = 0.5 -- a new quest worth less than this share of its town's mean XP per yard waits for a later lap

-- The XP `quest` gives at `level`: CMaNGOS Quest::XPValue, whole up to 5 levels above the quest, then 0.8, 0.6, 0.4 and
-- 0.2 of it, and 0.1 from 10 levels on. Nil where the data has none (a scaling quest's).
---@param quest AGFQuest
function Model.QuestXP(quest, level)
	if not quest.xp or quest.level < 1 then
		return nil
	end
	local over = level - quest.level
	return quest.xp * (over <= 5 and 1 or over >= 10 and 0.1 or 1 - (over - 5) * 0.2)
end

-- Whether a lap may take up a new quest for the player (docs/design.md §4.2): not one a script completes or a
-- timer ends, and each of its objectives in an area the data has. A quest with none (a talk or delivery quest) needs
-- only its pickup and hand-in.
---@param quest AGFQuest
local function Pickable(quest)
	local flags = quest.flags
	if quest.objectivesUnknown or (flags and (flags.event or flags.timed)) then
		return false
	end
	for slot in pairs(quest.need or NONE) do
		local placed = false
		for _, area in ipairs(quest.obj or NONE) do
			placed = placed or area[1] == slot
		end
		if not placed then
			return false
		end
	end
	return true
end

local function Skip(key)
	if State.skippedSeen then
		State.skippedSeen[key] = true
	end
end

---@param lap AGFLapState
---@param place table
---@return AGFPosition?
local function LapPosition(lap, place)
	local position = lap.where[place]
	if position == nil then
		position = Position(lap.data, place, lap.docks) or false
		lap.where[place] = position
	end
	return position or nil
end

---@param lap AGFLapState
local function PickLapQuests(lap)
	local data, player, log, towns, areas, plan, planned, leadID, pinned, skipped, origin, completed, showOutgrown =
		lap.data,
		lap.player,
		lap.log,
		lap.towns,
		lap.areas,
		lap.plan,
		lap.planned,
		lap.leadID,
		lap.pinned,
		lap.skipped,
		lap.origin,
		lap.completed,
		lap.showOutgrown
	local at = lap.at
	-- The new quests each town hands out, and their objective nodes.
	local picks, ids, nodes, offered = lap.picks, lap.ids, lap.nodes, lap.offered
	for _, town in ipairs(towns) do
		local pickups = {}
		for _, id in ipairs(town.pickups) do
			-- One the player added (shift-click) goes whatever its kind, as the lead does.
			if id == leadID or pinned[id] or Pickable(data.quests[id]) then
				pickups[#pickups + 1], picks[id], ids[#ids + 1] = id, town, id
				-- An outdoor elite is picked up, optional and with the group badge, but its work waits for a group.
				nodes[id] = data.quests[id].elite and {} or Planned(data.quests[id], id, player)
			end
		end
		Trim(town, town.handins, pickups)
	end
	table.sort(ids)

	-- The quests each town offers this lap, taken or not (docs/design.md §4.2): every outdoor quest its givers hand out
	-- that the zone choices would offer with an empty log (Model.Shortlisted, then Model.Choosable), plus the route's own
	-- pickups. Both this set and its mean below are computed without the log, so taking a quest never moves the cut-off.
	-- The one exception is a quest's opener: a quest it opens stays on offer while the log carries it.
	---@type AGFIndex
	local hubIndex = Index(data)
	local pool, pooled = {}, {}
	for _, town in ipairs(towns) do
		local offers = {}
		pool[town] = offers
		for _, id in ipairs(town.hub and hubIndex.hubs[town.hub] or NONE) do
			local quest = data.quests[id]
			-- The lead and a pinned quest are offered whether or not a lap could plan them, as the pick loop above takes
			-- them up; every other offer is one a lap plans too.
			local extra = id == leadID or pinned[id] or false
			local opener = quest.availableStartingWith
			local held = opener and log[opener] and { [opener] = log[opener] } or NO_LOG
			if
				not (quest.dungeon or quest.raid)
				and (extra or (Model.Shortlisted(quest, player, showOutgrown) and Pickable(quest)))
				and Model.Choosable(data, player, completed, held, id, pinned, showOutgrown, hubIndex.groups)
			then
				offers[#offers + 1], pooled[id] = id, true
			end
		end
	end
	lap.pooled = pooled
	-- The route's own pickups are offers too, whatever set them apart (a lead or a pinned quest the guide would not
	-- otherwise offer): they count in their town's mean from this build on.
	for _, id in ipairs(ids) do
		if not pooled[id] then
			local offers = pool[picks[id]]
			pooled[id], offers[#offers + 1] = true, id
		end
	end
	-- For a pickup's own ratio, carried pooled quests' planned nodes stand in for their log areas; other log areas
	-- still credit the pickup for work near what the player carries. The town mean uses no log areas.
	local aside = {} -- log areas of carried pooled quests: their planned nodes stand in for them
	for _, area in ipairs(areas) do
		for _, objective in ipairs(area.objectives or NONE) do
			if pooled[objective.id] and log[objective.id] then
				aside[area] = true
				break
			end
		end
	end
	-- Every pooled quest is valued by the work its planned nodes hold, whether the log carries it or not: one node list
	-- per quest, independent of the log and bags. Reuse the scheduled nodes so the joins know whose nodes they are.
	-- An outdoor elite's pickup schedules none, but its work still counts toward the town's mean.
	---@type table<integer, AGFNode[]>
	local valueNodes = {}
	---@param id integer
	---@return AGFNode[]
	local function NodesOf(id)
		local list = valueNodes[id]
		if not list then
			local quest = data.quests[id]
			local scheduled = not quest.elite and nodes[id] or nil
			if scheduled and not quest.sourceItem then
				list = scheduled
			else
				list = Planned(quest, id, player, "value")
				local node = scheduled and scheduled[1]
				-- A source-item quest has one work slot. Its full list starts with the source, then the use place.
				if node then
					list[node.slot < 0 and 1 or 2] = node
				end
			end
			valueNodes[id] = list
		end
		return list
	end
	local ratio, sums, counts, all, owner = lap.ratio, {}, {}, {}, {}
	for _, town in ipairs(towns) do
		for _, id in ipairs(pool[town]) do
			for _, node in ipairs(NodesOf(id)) do
				all[#all + 1], owner[node] = node, id
			end
		end
	end
	---@param town AGFStep
	---@param id integer
	---@param withLog boolean
	---@return number?
	local function Worth(town, id, withLog)
		local quest = data.quests[id]
		local worth = Model.QuestXP(quest, player.level)
		if not worth then
			return nil
		end
		local yards = TALK_YARDS
		for _, node in ipairs(NodesOf(id)) do
			local p = at(node)
			local nearest = Gap(at(town) or origin, 0, p, node.r)
			if withLog then
				for _, area in ipairs(areas) do
					if not aside[area] then
						nearest = math.min(nearest, Gap(at(area), area.r, p, node.r))
					end
				end
			end
			-- Nothing is nearer than touching, so the search stops there.
			for _, near in ipairs(all) do
				if nearest == 0 then
					break
				end
				nearest = owner[near] ~= id and math.min(nearest, Gap(at(near), near.r, p, node.r)) or nearest
			end
			yards = yards
				+ 2 * nearest
				+ math.max(1, node.objectives[1].need or 0) * WORK_YARDS * WorkFactor(quest.level, player)
		end
		return worth / yards
	end
	for _, town in ipairs(towns) do
		for _, id in ipairs(pool[town]) do
			local value = Worth(town, id, false)
			if value then
				if picks[id] then
					ratio[id] = Worth(town, id, true)
				end
				sums[town], counts[town] = (sums[town] or 0) + value, (counts[town] or 0) + 1
			end
		end
	end
	local function Touches(a, b)
		if a.map ~= b.map then
			return false
		end
		local here, there = at(a), at(b)
		if here and there and here.known and there.known and here.continent == there.continent then
			return Inside(Yards(here, there), a, b)
		end
		return Distance(a, b) <= CLOSE
	end
	-- A new quest's node joins an area only when every quest the route picks up there is its own town's, so an area is
	-- never worked between two towns' pickups, where the order check would drop one town's work from it.
	local function Joins(a, b, area)
		-- Optional pickup work must not add a prerequisite to an accepted urgent objective (AGF709).
		if Urgent(log, area) then
			return false
		end
		for id in pairs(area.planned or NONE) do
			if picks[id] ~= picks[owner[b]] then
				return false
			end
		end
		return Touches(a, b)
	end
	local fresh = {}
	for _, town in ipairs(towns) do
		local pickups = {}
		for _, id in ipairs(town.pickups) do
			-- The planned mode drops a pickup worth less than KEEP of its town's mean XP per yard; nearest keeps it.
			if
				not planned
				or id == leadID
				or pinned[id]
				or not ratio[id]
				or ratio[id] >= KEEP * sums[town] / counts[town]
			then
				pickups[#pickups + 1] = id
				local quest = data.quests[id]
				local optional = Optional(quest, QuestLevel(data, log, player, id), player)
				for _, node in ipairs(nodes[id]) do
					Gather(data, areas, plan.anchors, fresh, node, id, quest.title, "area", optional, Joins, true)
				end
			else
				picks[id] = nil
			end
		end
		Trim(town, town.handins, pickups)
		offered[town.key] = pickups
	end
	for index = #areas, 1, -1 do
		if skipped[areas[index].key] then
			Skip(areas[index].key)
			table.remove(areas, index)
		end
	end
end

---@param lap AGFLapState
local function NameLapAreas(lap)
	local areas, rank = lap.areas, lap.rank
	-- An area keeps the key the committed order knows it by when a quest taken up since, or the lap's pickup, joins
	-- it and would key it anew: the key of its objective the order places first.
	local named = {}
	for _, area in ipairs(areas) do
		named[area.key] = true
	end
	for _, area in ipairs(areas) do
		Tell(area)
		local best = rank[area.key] and area.key or nil
		for _, objective in ipairs(best and NONE or area.objectives) do
			local key = ("area:%d:%d"):format(objective.id, objective.slot)
			if rank[key] and not named[key] and (not best or rank[key] < rank[best]) then
				best = key
			end
		end
		if best and best ~= area.key then
			named[area.key], named[best], area.key = nil, true, best
		end
		-- The order works only the quests it carries or picks up, past the step limit too: a quest the log's limit
		-- left unpicked waits for no committed visit back, or the hand-ins it shares a town with would never come.
		local place = rank[area.key]
		for _, objective in ipairs(place and area.objectives or NONE) do
			local id = objective.id
			if lap.taken[id] or lap.log[id] then
				lap.ranked[id] = math.min(lap.ranked[id] or place, place)
			end
		end
	end
end

---@param lap AGFLapState
local function Anchor(lap, key, place)
	local anchors, list, at = lap.anchors, lap.list, lap.at
	local anchor = anchors[key]
	if not anchor then
		anchor = { key = key, place = place, pos = at(place), stops = {}, hands = {} }
		anchors[key], list[#list + 1] = anchor, anchor
	end
	return anchor
end

-- A stop no quest's town takes goes to the nearest town within half a lap, else to the laps around the player.
---@param lap AGFLapState
local function Closest(lap, step)
	local list, at = lap.list, lap.at
	local best, bestCost
	for _, anchor in ipairs(list) do
		local cost = anchor.key ~= "" and anchor.pos and Cost(anchor.pos, at(step)) or UNKNOWN
		if cost <= LAP_YARDS / 2 and (not best or cost < bestCost) then
			best, bestCost = anchor, cost
		end
	end
	return best or Anchor(lap, "", lap.player)
end

---@param lap AGFLapState
local function BuildLapAnchors(lap)
	local data, towns, areas, picks, ids, skipped, others, anchors, list =
		lap.data, lap.towns, lap.areas, lap.picks, lap.ids, lap.skipped, lap.others, lap.anchors, lap.list
	local at = lap.at
	for _, town in ipairs(towns) do
		if #town.quests > 0 then
			Anchor(lap, town.key, town).open = town
		end
	end
	local pending, carried, homes = lap.pending, {}, {}
	for _, area in ipairs(areas) do
		for _, objective in ipairs(area.objectives) do
			local id = objective.id
			pending[id] = (pending[id] or 0) + 1
			if not picks[id] and homes[id] == nil then
				carried[#carried + 1], homes[id] = id, false
				local finish = data.quests[id] and data.quests[id].finish
				local key = ValidPlace(finish) and "town:" .. Hub(finish --[[@as AGFPlace]])
				if
					key
					and not skipped[key]
					and Cost(at(area), at(finish --[[@as AGFPlace]])) <= LAP_YARDS / 2
				then
					---@cast finish AGFPlace
					homes[id] = Anchor(lap, key, finish)
				end
			end
		end
	end
	table.sort(carried)
	for _, id in ipairs(carried) do
		-- A carried quest is handed in only once the route can place and work every objective it needs: one whose data
		-- misses an objective is left to the log, where the full build makes it a ready hand-in once it is done.
		local quest, slots = data.quests[id], 0
		for _ in pairs((quest and quest.need) or NONE) do
			slots = slots + 1
		end
		if pending[id] == slots and not MissingSourceItem(quest, lap.player) then
			table.insert(homes[id] and homes[id].hands or {}, id)
		end
	end
	for _, id in ipairs(ids) do
		local town, finish = picks[id], data.quests[id].finish
		homes[id] = town and anchors[town.key] or false
		-- A lap hands in only what it does: not an outdoor elite, whose work waits for a group, nor a lead or pinned
		-- quest whose work the data places nowhere. A quest the route cannot finish stays with the log; finishing it
		-- makes it a ready hand-in on the next full build.
		local quest = data.quests[id]
		local handin = not quest.elite and not MissingSourceItem(quest, lap.player) and Pickable(quest)
		if
			town
			and handin
			and ValidPlace(finish)
			and "town:" .. Hub(finish --[[@as AGFPlace]]) == town.key
		then
			table.insert(anchors[town.key].hands, id)
		end
	end
	-- A town with only hand-ins ready, which no lap comes back to, is a stop on the way like a turn-in.
	for index = #list, 1, -1 do
		local anchor = list[index]
		if #list > 1 and anchor.open and #anchor.open.pickups == 0 and #anchor.hands == 0 then
			others[#others + 1], anchors[anchor.key] = anchor.open, nil
			table.remove(list, index)
		end
	end
	-- An area goes with the town most of its objectives go back to, the first of them on a tie.
	for _, area in ipairs(areas) do
		local anchor, votes = nil, {}
		for _, objective in ipairs(area.objectives) do
			local home = homes[objective.id]
			if home then
				votes[home] = (votes[home] or 0) + 1
				anchor = (not anchor or votes[home] > votes[anchor]) and home or anchor
			end
		end
		anchor = anchor or Closest(lap, area)
		anchor.stops[#anchor.stops + 1] = area
	end
	local trained = false
	for _, step in ipairs(others) do
		-- A trainer only in a town a lap visits anyway (its hub), and once.
		local anchor
		if step.kind == "trainer" and not step.chosenTrainer then
			anchor = not trained and step.hub and anchors["town:" .. step.hub] or nil
			trained = trained or anchor ~= nil
		else
			anchor = Closest(lap, step)
		end
		table.insert(anchor and anchor.stops or {}, step)
	end
end

-- All of a town's hand-ins ready to hand in at once, none handed in yet. When the committed order comes back to the
-- town before it picks up a new quest there or works it, or never does (the last build's check gave its pickup to the
-- log's limit), that quest holds none of them back: waiting on it would lose the visit back the order keeps, and a
-- rebuild with nothing changed would not be the same route.
---@param lap AGFLapState
---@param walk AGFLapWalk
---@param anchor AGFAnchor
local function Handable(lap, walk, anchor)
	local done, handed, reached = walk.done, walk.handed, walk.reached
	local pending, log, ranked = lap.pending, lap.log, lap.ranked
	local back, any = lap.rank[anchor.key .. "<<"], false
	local before = back and (lap.rank[anchor.key] or math.huge) < back
	for _, id in ipairs(anchor.hands) do
		if not back or log[id] or (before and ((pending[id] or 0) == 0 or (ranked[id] or math.huge) < back)) then
			if
				(done[id] or 0) ~= (pending[id] or 0)
				or handed[id]
				or not (log[id] or reached[anchor] or anchor.open == nil)
			then
				return false
			end
			any = true
		end
	end
	return any
end

-- The committed order holds every stop it has, in order (docs/design.md §4.3), so a rebuild or a move never
-- shuffles the route; a pinned quest (and the story's chapter) first among the rest; then the nearest action,
-- with a stop in the town the route is already in preferred while it is within half a lap on its map.
-- The planned mode ranks the committed order, a pinned quest and the story's chapter above plain distance, and
-- finishes a town the route is already in (the look-ahead). The nearest mode ranks a stop for now before a stop above
-- the player's level, then by distance; the tier decides only between stops on one map, so a stop across the sea keeps
-- the place distance gives it. In both, a stop for a quest the party shares counts as nearer (Model.PartyCost).
---@param lap AGFLapState
---@param walk AGFLapWalk
---@param choice AGFLapChoice
---@param step AGFStep|AGFAnchor
---@param anchor AGFAnchor
---@param cost number
---@param kind "open"|"stop"|"close"
local function Consider(lap, walk, choice, step, anchor, cost, kind)
	local planned, pinned, leadID, rank, at = lap.planned, lap.pinned, lap.leadID, lap.rank, lap.at
	local lastAnchor = walk.lastAnchor
	local pick, pickRank, pickMap, pickTier, pickValue, pickKey =
		choice.step, choice.rank, choice.map, choice.tier, choice.value, choice.key
	-- The party's quests count as nearer (docs/design.md §4.5): a visit back hands in the anchor's quests.
	cost = PartyCost(lap.player.party, kind == "close" and anchor.hands or step.quests, cost)
	local pref = 0
	if planned then
		local pin, lead = false, false
		for _, id in ipairs(step.quests or NONE) do
			pin = pin or pinned[id] or false
			lead = lead or id == leadID
		end
		-- A visit back is the order's "<<" step, which hands in only, whatever the town's own visit holds.
		local held = rank[kind == "close" and anchor.key .. "<<" or Ident(step)]
		local place = anchor.place
		local same = anchor == lastAnchor
			and anchor.pos ~= nil
			and step.map == place.map
			and Cost(anchor.pos, at(step)) <= LAP_YARDS / 2
		pref = held and held - 6000000 or (pin and -5000000 or (lead and -4000000 or (same and -3000000 or 0)))
	end
	-- Explicitly requested log stops enter the bounded lap before incidental
	-- quest suggestions. A visit back must still wait for its work to be done.
	if
		kind ~= "close" and (step --[[@as AGFStep]]).chosenQuest
	then
		pref = -math.huge
	end
	-- A visit back is a ready hand-in, and a stop keeps its own quests' tier (Model.StopTier).
	local map = kind == "close" and anchor.place.map or step.map
	local tier = 0
	if not planned and kind ~= "close" then
		tier = StopTier(lap.data, lap.log, lap.player, step --[[@as AGFStep]])
	end
	local sameMap = map ~= nil and map == pickMap
	if
		not pick
		or pref < pickRank
		or (
			pref == pickRank
			and (
				(sameMap and tier < pickTier)
				or (
					(not sameMap or tier == pickTier)
					and (cost < pickValue - 1e-6 or (cost <= pickValue + 1e-6 and step.key < pickKey))
				)
			)
		)
	then
		choice.step, choice.anchor, choice.kind, choice.rank, choice.map, choice.tier, choice.value, choice.key =
			step, anchor, kind, pref, map, tier, cost, step.key
	end
end

---@param lap AGFLapState
local function WalkLap(lap)
	local data, log, origin, planned, list, groups = lap.data, lap.log, lap.origin, lap.planned, lap.list, lap.groups
	local at = lap.at
	-- The route is the player's nearest action at every step (docs/design.md §4.1): from where they are, the nearest
	-- town pickup (its open), the nearest area of a quest the town handed out or the player carries, or the nearest
	-- ready hand-in. A stop in the town the route is already in comes before the route leaves it, and a stop already
	-- placed is never revisited. A quest's objectives follow its pickup and its hand-in all of them (Holds and Verify
	-- check the route in order).
	local route, from = {}, origin
	local walk = { done = {}, handed = {}, reached = {} }
	local done, handed, reached = walk.done, walk.handed, walk.reached
	local placed, closed, schooled = {}, {}, false
	-- The planned mode puts the town the player stands in first, whatever leads: its trainer, hand-ins and pickups are
	-- a word away. The nearest mode lets the greedy loop take the nearest stop, which is that town when they stand in it.
	if planned then
		for _, anchor in ipairs(list) do
			for index = #anchor.stops, 1, -1 do
				local stop = anchor.stops[index]
				local town = (stop.kind == "town" or stop.kind == "trainer") and stop.hub
				if town and town == lap.hub then
					placed[stop], walk.lastAnchor = true, anchor
					route[#route + 1] = table.remove(anchor.stops, index)
				end
			end
			local open = not reached[anchor] and anchor.open or nil
			if open and open.hub and open.hub == lap.hub then
				reached[anchor], walk.lastAnchor = true, anchor
				route[#route + 1] = open
			end
		end
		from = route[#route] and at(route[#route]) or from
	end
	-- A stop with a quest the town's own pickup opens waits for that town's pickup. The visit can be anchored
	-- elsewhere: a carried quest's objectives and a new quest's can merge into one visit, and the visit then sits in
	-- the carried quest's town, not the pickup's.
	local function Opened(stop)
		for id in pairs(stop.planned or NONE) do
			local town = lap.picks[id]
			local anchor = town and lap.anchors[town.key]
			if not (anchor and reached[anchor]) then
				return false
			end
		end
		return true
	end
	-- Leave room for merged visits and log-capacity filtering without planning every eligible stop.
	while #route < Model.MAX_STEPS * 3 do
		local choice = {}
		for _, anchor in ipairs(list) do
			if not reached[anchor] and anchor.open then
				Consider(lap, walk, choice, anchor.open, anchor, Cost(from, at(anchor.open)), "open")
			end
			for _, stop in ipairs(anchor.stops) do
				-- A stop with a quest the town's own pickup opens is not a place the route can go yet.
				if not placed[stop] and Opened(stop) then
					if stop.chosenTrainer or stop.kind ~= "trainer" or not schooled then
						Consider(lap, walk, choice, stop, anchor, Gap(from, 0, at(stop), stop.r or 0), "stop")
					end
				end
			end
			if not closed[anchor] and Handable(lap, walk, anchor) then
				local cost = anchor.pos and Cost(from, anchor.pos) or UNKNOWN
				Consider(lap, walk, choice, anchor.open or anchor, anchor, cost, "close")
			end
		end
		local pick, pickAnchor, pickKind = choice.step, choice.anchor, choice.kind
		if not pick then
			break
		end
		if pickKind == "close" then
			local closes, close = {}, nil
			for _, id in ipairs(pickAnchor.hands) do
				if not handed[id] then
					close = Visit(closes, {}, data.quests[id].finish, "handins", id)
					close.returns = close.returns or {}
					close.returns[id] = true
					if not log[id] then
						close.planned = close.planned or {}
						close.planned[id] = true
					end
					handed[id] = true
				end
			end
			closed[pickAnchor] = true
			if close then
				route[#route + 1], from, walk.lastAnchor = close, at(close) or from, pickAnchor
			end
		elseif pickKind == "open" then
			reached[pickAnchor] = true
			route[#route + 1], from, walk.lastAnchor = pick, at(pick) or from, pickAnchor
		else
			placed[pick] = true
			schooled = schooled or pick.kind == "trainer"
			for _, objective in ipairs(pick.objectives or NONE) do
				done[objective.id] = (done[objective.id] or 0) + 1
			end
			route[#route + 1], from, walk.lastAnchor = pick, at(pick) or from, pickAnchor
		end
	end
	for _, step in ipairs(groups) do
		route[#route + 1] = step
	end
	lap.route = route
end

---@param lap AGFLapState
---@param steps AGFStep[]
---@return AGFStep[], table<integer, boolean> picked
local function Verify(lap, steps)
	local log, pending, cap, count, picked, ratio, leadID =
		lap.log, lap.pending, lap.cap, lap.count, lap.picked, lap.ratio, lap.leadID
	local have, did, handed, checked, left, owed = {}, {}, {}, {}, count, 0
	for _, step in ipairs(steps) do
		for _, id in ipairs(step.kind == "town" and step.pickups or NONE) do
			owed = owed + (picked[id] and 1 or 0)
		end
	end
	for _, step in ipairs(steps) do
		if step.kind == "town" then
			---@cast step AGFTownStep
			local handins, pickups = {}, {}
			for _, id in ipairs(step.handins) do
				local entry, back = log[id], step.returns and step.returns[id]
				if
					(entry and entry.complete and not back)
					or (back and (entry or have[id]) and (did[id] or 0) >= (pending[id] or 0))
				then
					handins[#handins + 1], handed[id], left = id, true, left - 1
				end
			end
			local order = {}
			for _, id in ipairs(step.pickups) do
				order[#order + 1] = id
			end
			table.sort(order, function(a, b)
				if (a == leadID) ~= (b == leadID) then
					return a == leadID
				elseif (ratio[a] or math.huge) ~= (ratio[b] or math.huge) then
					return (ratio[a] or math.huge) > (ratio[b] or math.huge)
				end
				return a < b
			end)
			for _, id in ipairs(order) do
				owed = owed - (picked[id] and 1 or 0)
				if
					left + (picked[id] and 0 or owed) < cap
					and not have[id]
					and not Model.PickupClosed(lap.data.quests[id], handed)
				then
					pickups[#pickups + 1], have[id], left = id, true, left + 1
				end
			end
			table.sort(pickups)
			Trim(step, handins, pickups)
		elseif step.kind == "turnin" then
			for _, id in ipairs(Model.Handins(step)) do
				handed[id], left = true, left - 1
			end
		elseif step.objectives then
			local objectives, quests, slotted = {}, {}, {}
			for _, objective in ipairs(step.objectives) do
				slotted[objective.id] = true
			end
			-- A client waypoint can place a carried quest without database objective slots.
			for _, id in ipairs(step.quests) do
				quests[#quests + 1] = not slotted[id] and log[id] and not log[id].complete and id or nil
			end
			for _, objective in ipairs(step.objectives) do
				local id = objective.id
				-- A planned quest can be worked only after its pickup survived log-capacity checks.
				if (log[id] and not log[id].complete) or have[id] then
					objectives[#objectives + 1], did[id] = objective, (did[id] or 0) + 1
					quests[#quests + 1] = quests[#quests] ~= id and id or nil
				end
			end
			step.objectives, step.quests = objectives, quests
		end
		if #step.quests > 0 or step.kind == "trainer" then
			checked[#checked + 1] = step
		end
	end
	return checked, have
end

---@param lap AGFLapState
---@param route AGFStep[]
---@param into? table<AGFStep, AGFStep> record merges and skips when committing this route
---@return AGFStep[], table<integer, boolean> picked
local function ResolveVisits(lap, route, into)
	-- A later hand-in must not move ahead of its own pickup or a pickup it closes.
	for index = #route, 2, -1 do
		local a, b = route[index - 1], route[index]
		if a.kind == "town" and b.kind == "town" and a.key == b.key then
			---@cast a AGFTownStep
			---@cast b AGFTownStep
			local apart = false
			for _, id in ipairs(b.handins) do
				apart = apart or a.spots[id] ~= nil
				for _, pickup in ipairs(a.pickups) do
					local quest = lap.data.quests[pickup]
					apart = apart or quest.availableUntilCompleted == id or quest.parentQuest == id
				end
			end
			if not apart then
				local lists = { handins = {}, pickups = {} }
				for name, merged in pairs(lists) do
					for _, step in ipairs({ a, b }) do
						for _, id in ipairs(step[name]) do
							merged[#merged + 1], a.spots[id] = id, a.spots[id] or step.spots[id]
						end
					end
				end
				for _, name in ipairs({ "planned", "returns" }) do
					for id in pairs(b[name] or NONE) do
						a[name] = a[name] or {}
						a[name][id] = true
					end
				end
				Trim(a, lists.handins, lists.pickups)
				if into then
					into[b] = a
				end
				table.remove(route, index)
			end
		end
	end
	local visits = {}
	for index = 1, #route do
		local step = route[index]
		if step.kind == "town" then
			visits[step.key] = (visits[step.key] or 0) + 1
			step.key = visits[step.key] > 1 and ("%s:%d"):format(step.key, visits[step.key]) or step.key
		end
	end
	for index = #route, 1, -1 do
		if lap.skipped[route[index].key] then
			if into then
				Skip(route[index].key)
			end
			table.remove(route, index)
		end
	end
	-- A ready hand-in joining a town can close a pickup here or later on the same route.
	if lap.join then
		lap.join(route)
	end
	return Verify(lap, route)
end

-- Preview the same numbered, skipped and joined visits the player would receive. Each surviving
-- copy points back to the visit to move in the untrimmed route.
---@param lap AGFLapState
---@param steps AGFStep[]
---@param source table<AGFStep, AGFStep>
---@return AGFStep[], table<integer, boolean> picked
local function Resolved(lap, steps, source)
	local route = {}
	for index, original in ipairs(steps) do
		local step = Copy(original)
		source[step] = original
		if step.kind == "town" then
			---@cast step AGFTownStep
			for _, name in ipairs({ "spots", "planned", "returns" }) do
				if step[name] then
					step[name] = Copy(step[name])
				end
			end
			if lap.join then
				step.handins, step.quests = Copy(step.handins), Copy(step.quests)
			end
		end
		route[index] = step
	end
	return ResolveVisits(lap, route)
end

-- A committed return can already precede work for an optional pickup. A move must not
-- introduce an early hand-in or move an objective ahead of its own pickup.
---@param log table<integer, AGFLogQuest>
---@param steps AGFStep[]
---@return table<integer|AGFAreaObjective, boolean> early hand-ins by quest ID and early objectives by slot record
local function Premature(log, steps)
	local picked, returns, early = {}, {}, {}
	for _, step in ipairs(steps) do
		for _, id in ipairs(Model.Handins(step)) do
			if not (log[id] or picked[id]) then
				early[id] = true
			end
			if step.returns and step.returns[id] then
				returns[id] = true
			end
		end
		for _, id in ipairs(step.pickups or NONE) do
			picked[id] = true
		end
		for _, objective in ipairs(step.objectives or NONE) do
			local id = objective.id
			if not (log[id] or picked[id]) then
				early[objective] = true
			end
			if returns[id] then
				early[id] = true
			end
		end
	end
	return early
end

---@generic K
---@param kept table<K, boolean>
---@param required table<K, boolean>
---@return boolean
local function Includes(kept, required)
	for action in pairs(required) do
		if not kept[action] then
			return false
		end
	end
	return true
end

---@param lap AGFLapState
---@param steps AGFStep[]
---@param original AGFStep[] the complete route this reorder would replace
---@param preview fun(steps: AGFStep[]): AGFStep[], table<integer, boolean>
---@param only? table<integer, boolean> the pickups that must survive, else all of them
---@return boolean
local function Holds(lap, steps, original, preview, only)
	for index, step in ipairs(steps) do
		if step ~= original[index] then
			local early = Premature(lap.log, steps)
			if next(early) and not Includes(Premature(lap.log, original), early) then
				return false
			end
			if next(lap.picks) then
				local _, kept = preview(steps)
				local _, required = preview(original)
				for id in pairs(required) do
					if not kept[id] and (not only or only[id]) then
						return false
					end
				end
				return true
			end
			break
		end
	end
	return true
end

-- Promote the chosen visit only when its order preserves the work the route already supports.
---@param valid fun(steps: AGFStep[], original: AGFStep[]): boolean
---@param route AGFStep[]
---@param step AGFStep
---@param lead? AGFStep the actionable part of a merged area
---@return AGFStep[]
local function Front(valid, route, step, lead)
	if (lead or step) == route[1] then
		return route
	end
	local moved = { lead or step }
	for _, other in ipairs(route) do
		moved[#moved + 1] = other ~= step and other or nil
	end
	return valid(moved, route) and moved or route
end

-- Move `steps`' urgent leads to the front: timed leads take the soonest exact deadline, then quest ID, then their
-- route order; bag-item leads follow. One lead `valid` refuses never cancels the others: the whole set is tried first,
-- then each lead alone, farthest deadline first, so the soonest still ends at the head when it can. The order checks
-- themselves stay the caller's (Holds for a lap, Order.Valid for a cheap refresh).
---@param steps AGFStep[]
---@param log table<integer, AGFLogQuest>
---@param valid fun(steps: AGFStep[], original: AGFStep[]): boolean
---@return AGFStep[]
local function LeadUrgent(steps, log, valid)
	local leads = {}
	for index, step in ipairs(steps) do
		local entry = Urgent(log, step)
		if entry then
			leads[#leads + 1] = {
				step = step,
				index = index,
				deadline = entry.deadline,
				id = entry.id,
			}
		end
	end
	if #leads == 0 then
		return steps
	end
	table.sort(leads, function(a, b)
		if (a.deadline ~= nil) ~= (b.deadline ~= nil) then
			return a.deadline ~= nil
		end
		if a.deadline ~= nil then
			if a.deadline ~= b.deadline then
				return a.deadline < b.deadline
			end
			if a.id ~= b.id then
				return a.id < b.id
			end
		end
		return a.index < b.index
	end)
	local moved, leading = {}, {}
	for _, lead in ipairs(leads) do
		leading[lead.step] = true
		moved[#moved + 1] = lead.step
	end
	for _, step in ipairs(steps) do
		if not leading[step] then
			moved[#moved + 1] = step
		end
	end
	if valid(moved, steps) then
		return moved
	end
	local current = steps
	for index = #leads, 1, -1 do
		local step = leads[index].step
		local candidate = { step }
		for _, other in ipairs(current) do
			if other ~= step then
				candidate[#candidate + 1] = other
			end
		end
		if valid(candidate, current) then
			current = candidate
		end
	end
	return current
end

-- A moved character, or a quest taken up, can bring the objectives of pickups already on offer into the committed first
-- area. Keep its carried work first while those pickups wait at their towns, as for an area the tracker holds. A pickup
-- that has only just opened shares the area instead.
local function CarriedHead(lap, step)
	if lap.rank[step.key] ~= 1 or not step.planned then
		return false
	end
	for id in pairs(step.planned) do
		if not lap.onOffer[id] then
			return false
		end
	end
	for _, id in ipairs(step.quests) do
		if lap.log[id] then
			return true
		end
	end
	return false
end

---@param lap AGFLapState
local function CommitLap(lap)
	local data, log, player, planned, route, offered, rank, origin, card =
		lap.data, lap.log, lap.player, lap.planned, lap.route, lap.offered, lap.rank, lap.origin, lap.card
	local at = lap.at
	-- A visit collects the town's eligible offers in one pass. Their work may belong to a later lap;
	-- Verify still enforces the client's live log capacity, and a limited session requires that work to fit.
	local visited = {}
	local heldStep = lap.held and Model.MatchHeld(lap.held, route) or nil
	for index, step in ipairs(route) do
		if step.pickups and #step.pickups > 0 and offered[step.key] and not visited[step.key] then
			step.pickups = offered[step.key]
			visited[step.key] = true
		elseif step.kind == "area" and (step == heldStep or CarriedHead(lap, step)) then
			-- A held area stays actionable on rebuild. Planned work there waits until its pickup is in the log.
			route[index] = LeadingArea(step)
		end
	end
	local order, ordered = nil, lap.ordered
	local previews, picked, source = {}, {}, {}
	---@param steps AGFStep[]
	---@return AGFStep[], table<integer, boolean> picked
	local function Preview(steps)
		if not previews[steps] then
			previews[steps], picked[steps] = Resolved(lap, steps, source)
		end
		return previews[steps], picked[steps]
	end
	local function valid(steps, original)
		return Holds(lap, steps, original, Preview)
	end
	if planned then
		-- What a committed order never costs: the pickups it held, and those the player or the lead asked for.
		local only = { [lap.leadID or 0] = true }
		for _, set in ipairs({ lap.picked, lap.pinned, lap.chosen or NONE }) do
			for id in pairs(set) do
				only[id] = true
			end
		end
		local function keeps(steps, original)
			return Holds(lap, steps, original, Preview, only)
		end
		route = Stabilise(lap.data, route, rank, valid, keeps, at, origin)
	end
	if lap.held then
		-- The held stop leads before the visits merge, so a ready hand-in stays its own visit ahead of a later one.
		-- Only its own card: another card's committed order never takes it.
		local own = not State.heldCard or State.heldCard == card
		local head = own and Model.MatchHeld(lap.held, route)
		if head then
			route = Front(valid, route, head)
		end
	else
		local visits = Preview(route)
		local here = Model.Here(data, player, visits, State.heldHere, State.camps)
		if here and (here > 1 or not planned) then
			-- A leading area can only keep work for quests the player already carries.
			local area = source[visits[here]]
			route = Front(valid, route, area, LeadingArea(area))
		end
		-- Only a giver whose action survived can lead. In planned order this applies to the carry
		-- card, after any area the player stands in.
		visits = Preview(route)
		if not planned or (card == "carry" and visits[1] and visits[1].kind ~= "area") then
			local near = NearAction(origin, log, visits, at)
			if near then
				route = Front(valid, route, source[near])
			end
		end
	end
	-- Stabilising a zone can return an explicit stop to the end of a full
	-- suggestion window. Each promotion gets the existing dependency checks.
	if lap.chosen then
		local before = route
		for index = #before, Model.MAX_STEPS + 1, -1 do
			local stop = before[index]
			if stop.chosenQuest then
				route = Front(valid, route, stop)
			end
		end
	end
	-- An expiring quest can lead even a held step.
	route = LeadUrgent(route, log, valid)
	if planned then
		-- The order is committed before the visits merge, so the next build, which splits them again, keeps to it.
		order = State.committedOrders and card and Idents(route) --[[@as AGFOrder?]]
		-- What each ordered step holds now, to tell after the merge and the last check which of them are still there.
		for index, step in ipairs(order and route or NONE) do
			ordered[index] = { step = step, pickups = step.pickups, handins = step.handins }
		end
	end
	lap.route, lap.order = route, order
end

-- Shared by merged visits and a producer with no candidates: retain the same order cleanup.
local function FinishLapOrder(route, skipped, order, card, ordered, into, offers)
	-- A step the check dropped (its pickups gave way to the log's limit) leaves the order with it, so the next build
	-- ranks only steps this one holds and a rebuild with nothing changed is the same route. A step past the step limit
	-- stays in the order.
	local held, picked = {}, {}
	for _, step in ipairs(route) do
		held[step] = {}
		for _, id in ipairs(step.kind == "town" and step.pickups or NONE) do
			held[step][id], picked[id] = true, true
		end
		for _, id in ipairs(step.kind == "town" and step.handins or NONE) do
			held[step][-id] = true
		end
	end
	for index = #route, Model.MAX_STEPS + 1, -1 do
		route[index] = nil
	end
	-- Temporary skips must not overwrite the order that Show again restores.
	if order and not next(skipped) then
		local kept = {}
		for index, ident in ipairs(order) do
			local was = ordered[index]
			local step = was.step
			while into[step] do
				step = into[step]
			end
			local now = held[step]
			local there = now ~= nil and step.kind ~= "town"
			for _, id in ipairs(now and was.pickups or NONE) do
				there = there or now[id] ~= nil
			end
			for _, id in ipairs(now and was.handins or NONE) do
				there = there or now[-id] ~= nil
			end
			kept[#kept + 1] = there and ident or nil
		end
		order = kept
		order.taken = {}
		for _, ids in pairs(held) do
			for id in pairs(ids) do
				order.taken[id] = id > 0 or nil
			end
		end
		-- The pickups the order holds, past the step limit too, keep their log room on the next build (Verify).
		order.picked = picked
		order.offers = next(offers) and offers or nil
		State.committedOrders[card] = order
	end
end

---@param lap AGFLapState
local function DescribeLap(lap)
	local data, player, completed, log, route, mapName, origin, docks =
		lap.data, lap.player, lap.completed, lap.log, lap.route, lap.mapName, lap.origin, lap.docks
	local from = origin
	for _, step in ipairs(route) do
		if step.kind == "town" then
			Describe(data, log, player, step)
			Opens(data, player, completed, log, step)
			TownPoint(data, step, from)
		elseif step.objectives then
			Tell(step)
			Enter(data, step, not step.here and from or nil)
		elseif step.kind == "trainer" then
			Describe(data, log, player, step)
		end
		local position = Position(data, step, docks)
		if HandInOnly(step) and position and position.known and position.continent ~= origin.continent then
			local name = (mapName and mapName(step.map)) or data.maps[step.map].name
			if name then
				step.reason = ns.L.HAND_IN_WHEN:format(name)
				step.detail = step.reason
			end
		end
		local urgent = Urgent(log, step)
		if urgent then
			step.hurryKept = { reason = step.reason, detail = step.detail }
			step.hurry = true
			if urgent.deadline then
				step.reason = ns.L.BEFORE_TIMER_RUNS_OUT
			else
				step.reason = urgent.expiringName and ns.L.BEFORE_IT_RUNS_OUT:format(urgent.expiringName)
					or ns.L.BEFORE_ITEM_RUNS_OUT
			end
			step.detail = step.reason
		end
		Locate(data, step, mapName)
		from = position or from
	end
end

-- The lap route (docs/design.md §4.2), or nil when the player's place is unknown, where Build's route stands. The
-- card's towns hand out their quests and take the finished ones; each new quest is done in areas of the data's (merged
-- with the log's), and one whose XP per yard falls below KEEP of its town's mean waits; that mean is taken over every
-- quest the town offers this lap, taken or not, using only its town and other pooled quests' planned nodes. The cut-off
-- never reads the log; each pickup's own ratio also credits log areas except those of carried pooled quests. The route
-- is the player's nearest action at every step (docs/design.md §4.1): the nearest town pickup (its open), the nearest
-- area of a quest the town handed out or the player carries, or the nearest ready hand-in. The town the player stands
-- in, a pinned quest and the story's chapter lead where they must, and a stop in the town the route is already in, on
-- its map and within a lap of it, is finished before the route leaves it, so a town's work is not split by a nearer
-- rival while an objective across the zone or the sea is no reason to stay; a stop already placed is never revisited.
-- The preview is cut after ordering and merging visits, so its horizon stays stable across rebuilds. The route is
-- checked in order: a quest's objectives never before its pickup, its hand-in never before all of them, and the log
-- never past the client's limit. The card's committed order (`card`, its journey key) keeps the route steady
-- (Stabilise). The town or open area the player stands in leads (Model.Here). A second visit to a town is keyed
-- "town:<hub>:2".
---@param data AGFData
---@param player AGFPlayer
---@param completed table<integer, boolean>
---@param log table<integer, AGFLogQuest>
---@param candidates AGFStep[]
---@param plan AGFPlanAreas
---@param prefs AGFPrefs
---@param mapName AGFMapName?
---@param leadID integer?
---@param join (fun(selected: AGFStep[]))?
---@param card string
---@return AGFStep[]?
local function Laps(data, player, completed, log, candidates, plan, prefs, mapName, leadID, join, card)
	local docks = Docks(data, player.side)
	local origin = Position(data, player, docks)
	if not (origin and origin.known) then
		return nil
	end
	-- `planned` keeps the whole heuristic order (chapter lead, town look-ahead, committed order); the default
	-- nearest mode takes the nearest actionable stop at every step.
	local planned = prefs.optimisedRoute == true
	local rank = {}
	for index, ident in ipairs(State.committedOrders and State.committedOrders[card] or NONE) do
		rank[ident] = index
	end
	local skipped, where, pinned = prefs.skipped, {}, prefs.pinned or {}
	local towns, kept, others, groups = {}, {}, {}, {}
	for _, step in ipairs(candidates) do
		if skipped[step.key] then
			Skip(step.key)
		elseif step.kind == "town" then
			towns[#towns + 1] = step
		elseif step.kind == "area" then
			kept[step] = true
		elseif step.kind == "dungeon" then
			groups[#groups + 1] = step
		else
			others[#others + 1] = step
		end
	end
	local areas = {}
	for _, area in ipairs(plan.areas) do
		areas[#areas + 1] = kept[area] and area or nil
	end
	-- The step the tracker holds (State.held), while this build still has it (docs/design.md §4.2): only then does a
	-- re-plan keep its head and leave the stops after it to the route, instead of letting where the player stands or a
	-- step beside them lead. Shown.Build moves it to the head once the visits have merged and the keys have settled.
	local matched = State.held and Model.MatchHeld(State.held, candidates, true) or nil
	local held = matched and not skipped[matched.key] and State.held or nil

	local count = 0
	for _ in pairs(log) do
		count = count + 1
	end
	---@type AGFLapState
	local lap
	lap = {
		at = function(place)
			return LapPosition(lap, place)
		end,
		data = data,
		player = player,
		completed = completed,
		log = log,
		plan = plan,
		mapName = mapName,
		leadID = leadID,
		join = join,
		card = card,
		held = held,
		docks = docks,
		hub = Model.Hub(data, player),
		origin = origin,
		planned = planned,
		showOutgrown = prefs.showOutgrown,
		rank = rank,
		ranked = {},
		skipped = skipped,
		pinned = pinned,
		chosen = prefs.questRoutes and prefs.questRoutes[card],
		where = where,
		towns = towns,
		others = others,
		groups = groups,
		areas = areas,
		picks = {},
		ids = {},
		nodes = {},
		offered = {},
		ratio = {},
		anchors = {},
		list = {},
		pending = {},
		cap = player.logMax or math.huge,
		count = count,
		picked = State.committedOrders and State.committedOrders[card] and State.committedOrders[card].picked or {},
		taken = State.committedOrders and State.committedOrders[card] and State.committedOrders[card].taken or {},
		onOffer = State.onOffer or {},
		route = {},
		ordered = {},
	}
	PickLapQuests(lap)
	NameLapAreas(lap)
	BuildLapAnchors(lap)
	WalkLap(lap)
	CommitLap(lap)
	local into = {}
	lap.route = ResolveVisits(lap, lap.route, into)
	FinishLapOrder(lap.route, lap.skipped, lap.order, lap.card, lap.ordered, into, lap.pooled)
	ns.Planner.Routing.MarkHead(data, player, lap.route[1], State.heldHere, prefs.camps)
	DescribeLap(lap)
	return lap.route
end

-- Turn-ins have no other producer once LogSteps leaves no candidates. Keep the lap's position
-- precondition and commit through its own finalizer, without constructing or walking a lap.
local function Empty(data, player, prefs, card)
	local origin = Position(data, player, Docks(data, player.side))
	if not (origin and origin.known) then
		return nil
	end
	local route = {}
	local order = prefs.optimisedRoute == true and State.committedOrders and card and Idents(route)
	FinishLapOrder(route, prefs.skipped, order, card, {}, {}, {})
	return route
end

ns.Planner.Laps = {
	Laps = Laps,
	Empty = Empty,
	LeadUrgent = LeadUrgent,
	Pickable = Pickable,
	Urgent = Urgent,
}
