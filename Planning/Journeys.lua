---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end
local Model = ns.Model
local State = ns.Planner.State
local NONE = {}
local Build = ns.Planner.Routing.Build
local Choices = ns.Planner.Zones.Choices
local Count = ns.Planner.Steps.Count
local Describe = ns.Planner.Steps.Describe
local Dropped = ns.Planner.Eligibility.Dropped
local Eligible = ns.Planner.Eligibility.Eligible
local Far = ns.Planner.Zones.Far
local GreyRisk = ns.Planner.Steps.GreyRisk
local Hard = ns.Model.Hard
local Hub = ns.Planner.Steps.Hub
local InZone = ns.Planner.Zones.InZone
local Index = ns.Planner.Eligibility.Index
local Laps = ns.Planner.Laps.Laps
local Locate = ns.Planner.Steps.Locate
local LogSteps = ns.Planner.Steps.LogSteps
local Nodes = ns.Planner.Steps.Nodes
local Opens = ns.Planner.Steps.Opens
local OutdoorElite = ns.Planner.Zones.OutdoorElite
local Oversea = ns.Planner.Travel.Oversea
local Pickable = ns.Planner.Laps.Pickable
local PickupSteps = ns.Planner.Steps.PickupSteps
local Planned = ns.Planner.Steps.Planned
local QuestLevel = ns.Planner.Steps.QuestLevel
local ReadDropped = ns.Planner.Eligibility.ReadDropped
local Ready = ns.Planner.Steps.Ready
local Rest = ns.Planner.Services.Rest
local TrainerSteps = ns.Planner.Services.TrainerSteps
local Trim = ns.Planner.Steps.Trim
local ValidPlace = ns.Model.ValidPlace
local Visit = ns.Planner.Steps.Visit

-- The journey cards (docs/design.md §2.2), each holding only steps the player can take now.
local FITS = 3 -- the zones "that fit": the first this many of a ranking, where the zone the player stands in is theirs
local function ZoneName(data, map, mapName)
	return (mapName and mapName(map)) or data.zones[map].name
end

-- Whether the story card of `zone` holds log quest `id` (LogSteps): it is done next on the zone's map, or, with no
-- place known, the data files it under the zone. Every other log quest is carry's.
---@param zone? integer
---@param place? {map: integer}
local function OnZone(data, zone, id, place)
	if place then
		return place.map == zone
	end
	local quest = data.quests[id]
	return zone ~= nil and quest ~= nil and quest.zone == zone
end

-- A card's count of the log quests it holds (LogSteps' `held`), placed or not, less those whose step is skipped: the
-- finished ones, those of them handed in across an ocean from the player, and those under way.
---@param held table<integer, AGFStep|false>
---@return integer finished, integer away, integer underway
local function Tally(data, player, log, held, prefs)
	local finished, away, underway = 0, 0, 0
	for id, step in pairs(held) do
		if not (step and prefs.skipped[step.key]) then
			if not log[id].complete then
				underway = underway + 1
			elseif step and Oversea(data, player, step) then
				away = away + 1
			else
				finished = finished + 1
			end
		end
	end
	return finished, away, underway
end

-- The log nearly full (docs/design.md §2.18): with LOG_ROOM slots or fewer left, the quests under way the player
-- could drop to make room, by ID: one they ruled out, one gone grey, one nothing places, and one done across an ocean
-- from them. Never a finished one, nor one the data lacks. Advice only: the guide abandons nothing. Nil otherwise.
local LOG_ROOM = 2
---@return integer[]?
local function Droppable(data, player, log)
	local count, ids = 0, {}
	for _ in pairs(log) do
		count = count + 1
	end
	if not player.logMax or player.logMax - count > LOG_ROOM then
		return nil
	end
	for id, entry in pairs(log) do
		if data.quests[id] and not entry.complete then
			local place = Nodes(data, entry, player.level)[1]
			if
				Dropped(id)
				or Model.IsGray(QuestLevel(data, log, player, id), player.level)
				or not place
				or Oversea(data, player, place)
			then
				ids[#ids + 1] = id
			end
		end
	end
	table.sort(ids)
	return #ids > 0 and ids or nil
end

-- The carry card's cleanup line (docs/design.md §2.18): the finished quests Tally counts as ready, the unfinished
-- quests gone grey, and the quests the player can't finish from here -- finished ones Tally leaves out, and unfinished
-- ones unplaced, across an ocean, or ruled out with "Not this quest". Each quest counts once: ruled out and unplaced
-- come before grey, so a grey one the player also ruled out is only "elsewhere". A finished one whose stop is skipped
-- is only put off, so it is in no group.
-- IDs are sorted for a stable tooltip. Nil when the log has nothing to report.
---@return AGFCleanup?
---@param held table<integer, AGFStep|false>
local function Cleanup(data, player, log, held, prefs)
	local ready, grey, elsewhere = {}, {}, {}
	for id, entry in pairs(log) do
		if entry.complete then
			local step = held[id]
			if not (step and prefs.skipped[step.key]) then
				local away = step == nil or step and Oversea(data, player, step)
				local group = away and elsewhere or ready
				group[#group + 1] = id
			end
		else
			local quest = data.quests[id]
			local place = quest and Nodes(data, entry, player.level)[1] or nil
			if Dropped(id) or not place or Oversea(data, player, place) then
				elsewhere[#elsewhere + 1] = id
			elseif Model.IsGray(QuestLevel(data, log, player, id), player.level) then
				grey[#grey + 1] = id
			end
		end
	end
	if #ready + #grey + #elsewhere == 0 then
		return nil
	end
	table.sort(ready)
	table.sort(grey)
	table.sort(elsewhere)
	return {
		ready = #ready,
		grey = #grey,
		elsewhere = #elsewhere,
		readyIDs = ready,
		greyIDs = grey,
		elsewhereIDs = elsewhere,
	}
end

-- Hand-ins free slots and close later pickups. Record only the pickups the route cannot take.
---@param data AGFData
---@param player AGFPlayer
---@param log table<integer, AGFLogQuest>
---@param steps AGFStep[]
---@return table<integer, boolean>?
local function OmittedPickups(data, player, log, steps)
	local left, cap, handed, omitted = 0, player.logMax or math.huge, {}, nil
	for _ in pairs(log) do
		left = left + 1
	end
	for _, step in ipairs(steps) do
		for _, id in ipairs(Model.Handins(step)) do
			handed[id], left = true, left - 1
		end
		for _, id in ipairs(step.pickups or NONE) do
			if left < cap and not Model.PickupClosed(data.quests[id], handed) then
				left = left + 1
			else
				omitted = omitted or {}
				omitted[id] = true
			end
		end
	end
	return omitted
end

-- Accept a proposed order only if each pickup it omits was also unavailable in the original route.
---@param data AGFData
---@param player AGFPlayer
---@param completed table<integer, boolean>
---@param log table<integer, AGFLogQuest>
---@param steps AGFStep[]
---@param original? AGFStep[]
---@return AGFStep[]
local function Within(data, player, completed, log, steps, original)
	local previousHead = (original or steps)[1]
	local omitted = OmittedPickups(data, player, log, steps)
	if omitted and original then
		local previous = OmittedPickups(data, player, log, original)
		for id in pairs(omitted) do
			if not (previous and previous[id]) then
				steps, omitted = original, previous
				break
			end
		end
	end
	local kept = {}
	for _, step in ipairs(steps) do
		if omitted and step.kind == "town" then
			---@cast step AGFTownStep
			local pickups = {}
			for _, id in ipairs(step.pickups) do
				if not omitted[id] then
					pickups[#pickups + 1] = id
				end
			end
			if #pickups < #step.pickups then
				Trim(step, step.handins, pickups)
				Describe(data, log, player, step)
				Opens(data, player, completed, log, step)
			end
		end
		kept[#kept + 1] = #step.quests > 0 and step or (step.kind == "trainer" and step) or nil
	end
	if previousHead and previousHead ~= kept[1] then
		previousHead.here = nil
		ns.Planner.Routing.MarkHead(data, player, kept[1], State.heldHere, State.camps)
	end
	return kept
end

-- The quests the player added (shift-click, `prefs.pinned`) that no zone card holds: open now, not ruled out, not
-- orange or red, and not an instance's or a raid's, which only the dungeon card offers. By ID.
---@param elsewhere fun(quest: AGFQuest): boolean
---@return integer[]
local function Added(data, player, completed, log, prefs, elsewhere)
	local ids, groups = {}, Index(data).groups
	for id in pairs(prefs.quests and prefs.pinned or NONE) do
		local quest = data.quests[id]
		if
			quest
			and not (quest.dungeon or quest.raid)
			and not Hard(quest, player)
			and not Dropped(id)
			and elsewhere(quest)
			and Eligible(data, player, completed, log, id, groups)
		then
			ids[#ids + 1] = id
		end
	end
	table.sort(ids)
	return ids
end

-- A few quests to pick up on the way (docs/design.md §2.2): while the client's log has room, the carry card offers
-- givers whose start, missing source item, objectives and hand-in stand within CARRY_YARDS of a stop the
-- log's route already makes. The smallest detour comes first, and no more than the free slots, a card's worth of new
-- actions less the steps the log's route already takes, or CARRY_PICKUPS, so a 40-quest log gains a few quests on its
-- way rather than a second journey's worth. The route keeps the pickups it chose while they stay open, so walking or
-- taking one quest up does not shuffle its head with a new giver (docs/design.md §4.3). Only the log's route is the
-- way: a card with no stop to go on, or with no client cap to read, offers none.
local CARRY_PICKUPS, CARRY_YARDS = 3, 1200

-- The slots the client's log has free; none when it gave no cap (a headless build) or the log is full.
---@return integer room
local function Room(player, log)
	local count = 0
	for _ in pairs(log) do
		count = count + 1
	end
	if not player.logMax then
		return 0
	end
	return math.max(0, player.logMax - count)
end

-- The card's actions the log already takes: one per distinct step its quests hold. A quest nothing places (a grey
-- delivery, say) holds none, so it never costs the card room for a pickup, nor changes a town's pickups by its
-- presence.
---@param held table<integer, AGFStep|false>
---@return integer
local function Actions(held)
	local steps, count = {}, 0
	for _, step in pairs(held) do
		if step and not steps[step] then
			steps[step], count = true, count + 1
		end
	end
	return count
end

-- How far `points` stand from the nearest of `anchors`, on one continent: the sum ranks the quest (a farther point
-- makes the whole detour longer), and the farthest one rejects it past CARRY_YARDS. Nil when a point is another map's
-- or continent's, or one is too far.
---@param anchors {map: integer, x: number, y: number, r?: number}[]
---@param points {map: integer, x: number, y: number, r?: number}[]
---@return number?
local function Detour(data, anchors, points)
	local total = 0
	for _, point in ipairs(points) do
		local best
		for _, anchor in ipairs(anchors) do
			local yards = Model.Yards(data, anchor, point)
			if yards then
				best = math.min(best or math.huge, math.max(0, yards - (anchor.r or 0) - (point.r or 0)))
				if best == 0 then
					break
				end
			end
		end
		if not best or best > CARRY_YARDS then
			return nil
		end
		total = total + best
	end
	return total
end

-- The eligible quests worth taking up on the carry route's way (Detour), best first: no instance's or raid's, none the
-- player added, and only quests a lap can plan (Pickable, every objective placed), so a suggestion never adds a town
-- for work the route then drops. `saved` is the set the route chose before: it keeps it while each quest is still open
-- and the log still has room, so a rebuild does not trade one giver for another. Level fit and ID break the detour tie.
---@param eligible? integer[]
---@param saved? integer[]
---@return integer[]
local function OnTheWay(data, player, log, held, eligible, candidates, added, prefs, saved)
	-- In combat's cheap rebuild there is neither an eligibility pass nor a committed order to keep.
	if not (eligible or saved) then
		return NONE
	end
	local room = Room(player, log)
	local limit = math.min(room, CARRY_PICKUPS, Model.MAX_STEPS - Actions(held))
	local taken = {}
	for _, id in ipairs(added) do
		taken[id] = true
	end
	local open
	if eligible then
		open = {}
		for _, id in ipairs(eligible) do
			open[id] = true
		end
	end
	local anchors = {}
	for _, step in ipairs(candidates) do
		if step.kind ~= "trainer" and not prefs.skipped[step.key] and ValidPlace(step) then
			anchors[#anchors + 1] = step
		end
	end
	-- With no stop of its own the card has no way to offer.
	if #anchors == 0 then
		return NONE
	end
	if saved then
		local kept = {}
		-- The log's own steps never push a pickup the route already made off it: a quest taken up since must not
		-- trade a chosen giver for another or change step 1 (docs/design.md §4.3). The card's room is checked in
		-- route order (Within), so a quest newly taken up drops the last stop's pickup, never the first one's.
		local keep = CARRY_PICKUPS
		for _, id in ipairs(saved) do
			local quest = data.quests[id]
			if
				#kept < keep
				and quest
				and not taken[id]
				and not log[id]
				and Pickable(quest)
				and (not open or open[id])
			then
				kept[#kept + 1] = id
			end
		end
		if #kept > 0 then
			return kept
		end
	end
	if limit <= 0 then
		return NONE
	end
	if not eligible then
		return NONE
	end
	local ranked = {}
	for _, id in ipairs(eligible) do
		local quest = data.quests[id]
		if quest and not (quest.dungeon or quest.raid) and not taken[id] and Pickable(quest) then
			local points, placed = { quest.start }, {}
			for _, node in ipairs(Planned(quest, id, player, "detour")) do
				points[#points + 1], placed[node.slot] = node, true
			end
			local complete = true
			for slot in pairs(quest.need or NONE) do
				complete = complete and placed[slot] == true
			end
			if complete and ValidPlace(quest.finish) then
				points[#points + 1] = quest.finish
			end
			local detour = complete and Detour(data, anchors, points)
			if detour then
				ranked[#ranked + 1] = {
					id = id,
					detour = detour,
					level = Model.LevelPreference(QuestLevel(data, log, player, id), player.level),
				}
			end
		end
	end
	table.sort(ranked, function(a, b)
		if a.detour ~= b.detour then
			return a.detour < b.detour
		elseif a.level ~= b.level then
			return a.level < b.level
		end
		return a.id < b.id
	end)
	local ids = {}
	for index = 1, math.min(limit, #ranked) do
		ids[index] = ranked[index].id
	end
	return ids
end

-- "Clean up my log": every accepted quest's turn-ins and objectives, plus quests
-- the player added that no zone card holds (`added`), and a few worth taking up on the way (OnTheWay). The subline
-- counts every quest the card holds, including those outside the route and those nothing places.
---@param ready table<integer, AGFPlace>
---@param added integer[]
---@param eligible? integer[]
local function Carry(data, player, completed, log, ready, prefs, mapName, added, eligible)
	local candidates, stops = TrainerSteps(data, player, prefs, "carry"), {}
	local plan = { areas = {}, anchors = {} }
	local held = LogSteps(data, player, log, ready, function(id)
		return not Dropped(id)
	end, stops, candidates, plan)
	PickupSteps(data, added, function()
		return true
	end, candidates, stops)
	local committed = State.committedOrders and State.committedOrders["carry"]
	local onWay = OnTheWay(data, player, log, held, eligible, candidates, added, prefs, committed and committed.pickups)
	PickupSteps(data, onWay, function()
		return true
	end, candidates, stops)
	local steps = State.committedOrders
			and Laps(data, player, completed, log, candidates, plan, prefs, mapName, nil, nil, "carry")
		or Build(data, player, completed, log, candidates, prefs, mapName)
	steps = (#added > 0 or #onWay > 0) and Within(data, player, completed, log, steps) or steps
	-- Keep this build's pickups with the card's committed order, so the next build keeps the same givers.
	committed = State.committedOrders and State.committedOrders["carry"]
	if committed then
		committed.pickups = #onWay > 0 and onWay or nil
	end
	if #steps == 0 then
		return nil
	end
	-- A finished quest whose hand-in is across an ocean is not ready yet: the reason line counts those, so no fact
	-- is told twice on the card.
	local L = ns.L
	local finished, away, underway = Tally(data, player, log, held, prefs)
	local parts = {}
	parts[#parts + 1] = finished > 0 and L.CARRY_READY:format(finished) or nil
	parts[#parts + 1] = underway > 0 and L.CARRY_IN_PROGRESS:format(underway) or nil
	parts[#parts + 1] = #added > 0 and L.CARRY_ADDED:format(#added) or nil
	local farther = away > 0 and L.CARRY_AWAY:format(away) or nil
	return {
		kind = "carry",
		key = "carry",
		title = L.JOURNEY_CARRY,
		subline = #parts > 0 and table.concat(parts, L.LIST_SEPARATOR) or farther,
		reason = #parts > 0 and farther or nil,
		map = steps[1].map,
		steps = steps,
		ready = finished,
		underway = underway,
		cleanup = Cleanup(data, player, log, held, prefs),
	}
end

-- A player-selected subset of the log, including ready hand-ins. Native watches and
-- explicit Questie selections stay separate. Only the tracked card offers trainer stops.
---@param ready table<integer, AGFPlace>
---@param key "tracked"|"selected"
---@return AGFJourney?
local function LogSubset(data, player, completed, log, ready, prefs, mapName, key)
	local native = key == "tracked"
	local ids = player.tracked
	if not native then
		ids = prefs.questRoutes and prefs.questRoutes.selected
	end
	if not ids or not next(ids) then
		return nil
	end
	local candidates, stops = native and ns.Planner.Services.ChosenTrainers(data, player, prefs) or {}, {}
	local plan = { areas = {}, anchors = {} }
	local function Holds(id)
		return ids[id] == true and not Dropped(id)
	end
	local held = LogSteps(data, player, log, ready, Holds, stops, candidates, plan, Holds)
	local steps = State.committedOrders
			and Laps(data, player, completed, log, candidates, plan, prefs, mapName, nil, nil, key)
		or Build(data, player, completed, log, candidates, prefs, mapName)
	if #steps == 0 then
		return nil
	end
	local finished, away, underway = Tally(data, player, log, held, prefs)
	local quests = finished + away + underway
	if quests == 0 then
		return nil
	end
	local L = ns.L
	local subline = Count(
		native and L.TRACKED_QUESTS_ONE or L.SELECTED_QUESTS_ONE,
		native and L.TRACKED_QUESTS or L.SELECTED_QUESTS,
		quests
	)
	return {
		kind = key,
		section = "continue",
		key = key,
		title = native and L.JOURNEY_TRACKED or L.JOURNEY_SELECTED,
		subline = subline,
		count = subline,
		reason = native and L.TRACKED_REASON or nil,
		map = steps[1].map,
		steps = steps,
		ready = finished + away,
		underway = underway,
	}
end

-- Only completed, placed log quests: no objective work, pickups or trainer destinations.
---@param ready table<integer, AGFPlace>
---@return AGFJourney?
local function Turnins(data, player, completed, log, ready, prefs, mapName)
	if prefs.notInterested and prefs.notInterested.turnins then
		return nil
	end
	local candidates, stops = {}, {}
	local plan = { areas = {}, anchors = {} }
	local function Complete(id)
		return log[id].complete == true and not Dropped(id)
	end
	local held = LogSteps(data, player, log, ready, function(id, place)
		return Complete(id) and place ~= nil
	end, stops, candidates, plan, Complete)
	if #candidates == 0 then
		if State.committedOrders then
			ns.Planner.Laps.Empty(data, player, prefs, "turnins")
		end
		return nil
	end
	local steps = State.committedOrders
			and Laps(data, player, completed, log, candidates, plan, prefs, mapName, nil, nil, "turnins")
		or Build(data, player, completed, log, candidates, prefs, mapName)
	if #steps == 0 then
		return nil
	end
	local finished, away = Tally(data, player, log, held, prefs)
	return {
		kind = "turnins",
		section = "continue",
		key = "turnins",
		title = ns.L.JOURNEY_TURNINS,
		subline = ns.L.CARRY_READY:format(finished + away),
		reason = ns.L.TURNINS_REASON,
		map = steps[1].map,
		steps = steps,
		ready = finished + away,
		underway = 0,
	}
end

-- The finished quests in `ready` join the chosen towns they are handed in at, hand-ins first; none adds a town.
---@param ready table<integer, AGFPlace>
---@return (fun(selected: AGFStep[]))?
local function HandIns(ready)
	if not next(ready) then
		return nil
	end
	local ids = {}
	for id in pairs(ready) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	return function(selected)
		---@type table<string, AGFTownStep>
		local towns = {}
		for _, step in ipairs(selected) do
			if step.kind == "town" then
				---@cast step AGFTownStep
				towns[step.key] = step
			end
		end
		for _, id in ipairs(ids) do
			local town = towns["town:" .. Hub(ready[id])]
			if town and not town.spots[id] then
				Visit(towns, selected, ready[id], "handins", id)
			end
		end
	end
end

-- The eligible quests `belongs` keeps as one journey (kind, key and title are the caller's), and how many it holds.
-- The step that offers `leadID` is always among them; the hand-ins in `ready` join the towns it holds. A story card
-- (`zone`) also holds the log quests done next on its zone (OnZone), its towns' hand-ins with their pickups, and its
-- subline counts them first.
---@param ready table<integer, AGFPlace>
---@param belongs fun(quest: AGFQuest): boolean
---@param key string the journey's key: its trainer stop joins it while it is chosen
---@param zone? integer
---@param laps? boolean the card is card 1 or the chosen one: its route is laps (Laps), Build's otherwise
---@param holdsQuest? fun(id: integer): boolean log quests held by an individual chain
local function Pickups(
	data,
	player,
	completed,
	log,
	ready,
	eligible,
	belongs,
	key,
	prefs,
	mapName,
	leadID,
	zone,
	laps,
	holdsQuest
)
	local candidates, stops, quests, lead, held = {}, {}, 0, nil, nil
	local plan = { areas = {}, anchors = {} }
	for _, id in ipairs(eligible) do
		quests = quests + (belongs(data.quests[id]) and 1 or 0)
	end
	-- With Quests off the story holds no log quest, so it never stays for the log alone: carry holds them.
	if (zone or holdsQuest) and prefs.quests then
		local admit = holdsQuest and function(id)
			return not Dropped(id) and holdsQuest(id)
		end or nil
		local selected = prefs.questRoutes and prefs.questRoutes[key]
		held = LogSteps(data, player, log, ready, admit or function(id, place)
			return not Dropped(id) and ((selected and selected[id]) or OnZone(data, zone, id, place))
		end, stops, candidates, plan, admit)
		lead = holdsQuest and leadID and held[leadID] or nil
	end
	PickupSteps(data, eligible, belongs, candidates, stops)
	for _, step in ipairs(TrainerSteps(data, player, prefs, key)) do
		candidates[#candidates + 1] = step
	end
	local selected = prefs.questRoutes and prefs.questRoutes[key]
	for _, step in ipairs(candidates) do
		for _, id in ipairs(step.quests) do
			lead = id == leadID and step or lead
			if selected and selected[id] then
				step.chosenQuest = true
			end
		end
	end
	local steps = laps
			and Laps(
				data,
				player,
				completed,
				log,
				candidates,
				plan,
				prefs,
				mapName,
				lead and leadID,
				HandIns(ready),
				key
			)
		or Within(
			data,
			player,
			completed,
			log,
			Build(data, player, completed, log, candidates, prefs, mapName, lead, HandIns(ready))
		)
	if #steps == 0 then
		return nil, quests
	end
	-- The chapter frames the card, not the order (docs/design.md §2.3): `lead` is the candidate step that offers the
	-- chapter's quest. A skipped chapter leaves the card to the zone's count; under the nearest order a far chapter
	-- pickup may fall past the shown steps, so the card still tells its chapter even when the step is not drawn.
	local kept = lead ~= nil and not prefs.skipped[lead.key]
	local L, parts, holds, handIn, underway = ns.L, {}, nil, nil, nil
	if held then
		-- The card counts every log quest it holds on its zone, those its laps take later too; carry holds the rest.
		local finished, away
		finished, away, underway = Tally(data, player, log, held, prefs)
		handIn = finished + away
		parts[#parts + 1] = handIn > 0 and L.CARRY_READY:format(handIn) or nil
		parts[#parts + 1] = underway > 0 and L.CARRY_IN_PROGRESS:format(underway) or nil
		local drawn, later = {}, 0
		for _, step in ipairs(steps) do
			for _, id in ipairs(step.handins or (step.kind ~= "trainer" and step.quests) or NONE) do
				drawn[id] = true
			end
		end
		holds = {}
		for id, step in pairs(held) do
			holds[id] = true
			later = later + ((drawn[id] or (step and prefs.skipped[step.key])) and 0 or 1)
		end
		parts[#parts + 1] = later > 0 and #parts > 0 and L.LATER_LAPS:format(later) or nil
	end
	parts[#parts + 1] = (quests > 0 or #parts == 0) and Count(L.QUESTS_NEAR_ONE, L.QUESTS_NEAR, quests) or nil
	local subline = table.concat(parts, L.LIST_SEPARATOR)
	return {
		map = steps[1].map,
		steps = steps,
		subline = subline,
		count = subline,
		holds = holds,
		ready = handIn,
		underway = underway,
	},
		quests,
		kept and lead or nil
end

-- The instance a chain leads into: the first quest from its chapter on filed under an instance the data names. Nil
-- when none is: the data never says a chain is an attunement, only that it goes inside.
---@param chain AGFStory
---@return integer?
local function Into(data, chain)
	for index = chain.chapter, #chain.members do
		local quest = data.quests[chain.members[index]]
		local instance = not quest.raid and quest.dungeon
		if instance and data.instances and data.instances[instance] and not data.instances[instance].raid then
			return instance
		end
	end
end

-- Offer actionable dungeons, retaining a chosen instance after the toggle changes.
---@param open boolean
---@return integer[] instances, table<integer,integer> counts, table<integer,integer> opened
---@return table<integer,integer> accepted
local function AllDungeons(data, eligible, log, prefs, open, chosen)
	if not (data.instances and (open or chosen)) then
		return {}, {}, {}, {}
	end
	local counts, openedMap, accepted, dismissed = {}, {}, {}, prefs.notInterested or {}
	local ids = {}
	for _, id in ipairs(eligible) do
		ids[id] = true
	end
	for id in pairs(log) do
		if not Dropped(id) then
			ids[id] = true
		end
	end
	for id in pairs(ids) do
		local quest = data.quests[id]
		if quest and not quest.raid then
			-- A direct quest stands for its own instance; every other quest stands for the instances its prerequisite
			-- chain leads into (Model.Leads), so a branching chain such as Destruction in Deadmines counts. A story
			-- whose `next` links go inside counts too, as it always has.
			local found = {}
			if quest.dungeon then
				found[quest.dungeon] = true
			else
				for instance in pairs(Model.Leads(data, id)) do
					found[instance] = true
				end
				local story = Model.Story(data, id)
				local instance = story and Into(data, story)
				if instance then
					found[instance] = true
				end
			end
			for instance in pairs(found) do
				if
					data.instances[instance]
					and not data.instances[instance].raid
					and (open or instance == chosen)
					and not dismissed["dungeon:" .. instance]
				then
					counts[instance] = (counts[instance] or 0) + 1
					accepted[instance] = (accepted[instance] or 0) + (log[id] and 1 or 0)
					if not openedMap[instance] or quest.min > openedMap[instance] then
						openedMap[instance] = quest.min
					end
				end
			end
		end
	end
	local instances = {}
	for instance in pairs(counts) do
		instances[#instances + 1] = instance
	end
	table.sort(instances, function(a, b)
		if counts[a] ~= counts[b] then
			return counts[a] > counts[b]
		end
		return a < b
	end)
	return instances, counts, openedMap, accepted
end

-- Rank dungeon choices independently of newly unlocked class quests and battleground brackets.
local function SortDungeons(data, player, journeys, accepted, counts)
	local travel = ns.Planner.Travel
	local origin = travel.Position(data, player, travel.Docks(data, player.side))
	local slots, ranked = {}, {}
	for index, journey in ipairs(journeys) do
		if journey.kind == "dungeon" then
			local instance = data.instances[journey.instance]
			local level = player.level
			local fit = math.huge
			if instance.low and instance.high then
				fit = level < instance.low and 2 * (instance.low - level)
					or level > instance.high and level - instance.high
					or 0
			end
			slots[#slots + 1] = index
			ranked[#ranked + 1] = {
				journey = journey,
				fit = fit,
				accepted = accepted[journey.instance] or 0,
				travel = travel.Cost(origin, travel.Position(data, journey.steps[1])),
				quests = counts[journey.instance] or 0,
			}
		end
	end
	table.sort(ranked, function(a, b)
		if a.fit ~= b.fit then
			return a.fit < b.fit
		end
		if a.accepted ~= b.accepted then
			return a.accepted > b.accepted
		end
		if a.travel ~= b.travel then
			return a.travel < b.travel
		end
		if a.quests ~= b.quests then
			return a.quests > b.quests
		end
		return a.journey.instance < b.journey.instance
	end)
	for index, slot in ipairs(slots) do
		journeys[slot] = ranked[index].journey
	end
end

-- The quests a dungeon card holds: its instance's, never a raid's.
---@return fun(quest: AGFQuest): boolean
local function InDungeon(instance)
	return function(quest)
		return quest.dungeon == instance and not quest.raid
	end
end

-- The dungeon card for `best`: its steps the givers of its quests. Named by the client, in the player's language, and
-- by the data otherwise; an instance the data doesn't name gets no card. Its count is every quest filed under the
-- instance that it lists, and its reason counts the log's quests filed under the instance, which end inside it:
-- "2 of your quests end inside Wailing Caverns".
---@param data AGFData
---@param player AGFPlayer
---@param completed table<integer, boolean>
---@param log table<integer, AGFLogQuest>
---@param eligible integer[]
---@param prefs AGFPrefs
---@param mapName AGFMapName?
---@param instanceName (fun(id: integer): string?)?
---@param best integer
---@param entrances? table<integer, AGFPoint>
local function DungeonJourney(data, player, completed, log, eligible, prefs, mapName, instanceName, best, entrances)
	local candidates, stops, belongs, preparation, summaries, chainOf = {}, {}, InDungeon(best), {}, {}, {}
	local chains = Model.Chains(data, best)
	-- Every prerequisite chain that reaches one of the instance's quests, through every branch: the card offers the
	-- reachable next step of each, so following it ends with all of the dungeon's quests in the log.
	for _, chain in ipairs(chains) do
		local titleID
		for _, id in ipairs(chain.direct) do
			if Model.Remaining(data.quests[id], id, completed, log) then
				titleID = id
				break
			end
		end
		if titleID then
			local done, total = 0, 0
			for _, id in ipairs(chain.members) do
				local quest = data.quests[id]
				if quest and not quest.raid and (completed[id] or Model.Remaining(quest, id, completed, log)) then
					preparation[id] = true
					total = total + 1
					if completed[id] or log[id] then
						done = done + 1
					end
				end
			end
			-- A quest with no prerequisite is a single quest, not a chain.
			if total > 1 then
				local title = data.quests[titleID].title
				title = title ~= "" and title or data.instances[best].name
				local summary = {
					title = title,
					done = done,
					total = total,
					label = ns.L.CHAIN_PROGRESS:format(title, done, total),
				}
				summaries[#summaries + 1] = summary
				for _, id in ipairs(chain.members) do
					if preparation[id] then
						chainOf[id] = summary
					end
				end
			end
		end
	end
	-- The quests that open another of the instance's quests (#574): every prerequisite on the way back from one of the
	-- dungeon's own quests the player does not have yet. A quest already held or done opens nothing still to come, and
	-- a dungeon quest is not its own prerequisite, so its own pickup is not part of the chain behind it.
	local leads = {}
	local function Lead(id, seen)
		local quest = data.quests[id]
		if not quest or seen[id] then
			return
		end
		seen[id] = true
		for _, list in ipairs({ quest.pre or NONE, quest.preAny or NONE }) do
			for _, pre in ipairs(list) do
				if data.quests[pre] then
					leads[pre] = true
					Lead(pre, seen)
				end
			end
		end
	end
	for _, chain in ipairs(chains) do
		for _, id in ipairs(chain.direct) do
			if not log[id] and not Dropped(id) and Model.Remaining(data.quests[id], id, completed, log) then
				Lead(id, {})
			end
		end
	end
	-- A story whose `next` links lead inside joins too: a breadcrumb such as Speak with Shoni has no `pre` link to
	-- walk back from, and is still the step before the dungeon's quest.
	local function Prepare(id)
		local quest = data.quests[id]
		local story = quest and not quest.dungeon and Model.Story(data, id)
		if story and Into(data, story) == best then
			preparation[id] = true
		end
	end
	for _, id in ipairs(eligible) do
		Prepare(id)
	end
	for id in pairs(log) do
		if not Dropped(id) then
			Prepare(id)
		end
	end
	local held = LogSteps(data, player, log, Ready(data, log), function(id)
		local quest = data.quests[id]
		return quest ~= nil and not Dropped(id) and (belongs(quest) or preparation[id] == true)
	end, stops, candidates, { areas = {}, anchors = {} })
	local unplaced = {}
	for id, step in pairs(held) do
		local quest = data.quests[id]
		if not step and not log[id].complete and quest and (belongs(quest) or preparation[id]) then
			unplaced[#unplaced + 1] = id
		end
	end
	table.sort(unplaced)
	-- How many of the instance's own quests the player still has to collect once the card's chains are walked.
	local leftBehind = 0
	local engaged = Model.Engaged(data, log)[best]
	for id, quest in pairs(data.quests) do
		if
			quest.dungeon == best
			and not quest.raid
			and not log[id]
			and Model.Remaining(quest, id, completed, log)
			and not Dropped(id)
			and (engaged or not Hard(quest, player))
			and Model.CouldTake(quest, player)
		then
			leftBehind = leftBehind + 1
		end
	end
	local entrance = (entrances or NONE)[best]
	if (#unplaced > 0 or leftBehind > 0) and entrance and Model.ValidPlace(entrance) then
		candidates[#candidates + 1] = {
			kind = "dungeon",
			key = "entrance:" .. best,
			entrance = best,
			map = entrance.map,
			x = entrance.x,
			y = entrance.y,
			title = ns.L.GO_TO_ENTRANCE,
			reason = leftBehind > 0 and Count(ns.L.DUNGEON_LEFT_BEHIND_ONE, ns.L.DUNGEON_LEFT_BEHIND, leftBehind)
				or ns.L.QUESTS_IN_PROGRESS,
			detail = "",
			quests = unplaced,
			group = #unplaced,
			optional = true,
		}
	end
	PickupSteps(data, eligible, function(quest, id)
		return belongs(quest) or preparation[id] == true
	end, candidates, stops)
	for _, step in ipairs(TrainerSteps(data, player, prefs, "dungeon:" .. best)) do
		candidates[#candidates + 1] = step
	end
	local steps = Build(data, player, completed, log, candidates, prefs, mapName)
	-- The visit into the dungeon waits for every chain and pickup (docs/design.md §2.21): gathering the reachable quests
	-- comes before going in, and a hand-in outside comes first too, so the work done inside (the entrance, or a
	-- carried quest's objectives, which the client places at the door) closes the card. It says how much is left behind
	-- when it is not last. Only the target instance's own work closes it: a prerequisite objective in another instance
	-- that unlocks this chain (Menethil's Gift in Stratholme, for Scholomance) keeps its place among the pickups.
	local function InsideTarget(step)
		if step.entrance ~= nil then
			return true
		end
		if step.kind ~= "dungeon" then
			return false
		end
		local ids = step.quests or NONE
		for _, id in ipairs(ids) do
			local quest = data.quests[id]
			if not (quest and quest.dungeon == best) then
				return false
			end
		end
		return #ids > 0
	end
	-- The steps that open another of the dungeon's quests lead the card, then the rest (#574): a hand-in or objective
	-- of a quest on a chain the player has not finished comes before the dungeon's own work. Each group keeps the
	-- planner's order, within one continent so the route still crosses an ocean once, and the entrance still comes last.
	local function OpensStep(step)
		for _, id in ipairs(Model.Handins(step)) do
			if leads[id] then
				return true
			end
		end
		for _, objective in ipairs(step.objectives or NONE) do
			if leads[objective.id] then
				return true
			end
		end
		return false
	end
	local ordered = {}
	local opening, other = {}, {}
	local function Flush()
		for _, step in ipairs(opening) do
			ordered[#ordered + 1] = step
		end
		for _, step in ipairs(other) do
			ordered[#ordered + 1] = step
		end
		opening, other = {}, {}
	end
	local continent
	local insideSteps, entrancesLast = {}, {}
	for _, step in ipairs(steps) do
		if InsideTarget(step) then
			table.insert(step.entrance and entrancesLast or insideSteps, step)
		else
			local map = data.maps and data.maps[step.map]
			local at = map and map.continent
			if continent ~= nil and at ~= continent then
				Flush()
			end
			continent = at
			table.insert(OpensStep(step) and opening or other, step)
		end
	end
	Flush()
	for _, last in ipairs({ insideSteps, entrancesLast }) do
		for _, step in ipairs(last) do
			ordered[#ordered + 1] = step
		end
	end
	if ns.Order.Valid(data, ordered) then
		steps = Within(data, player, completed, log, ordered, steps)
	else
		steps = Within(data, player, completed, log, steps)
	end
	if #steps == 0 then
		return nil
	end
	-- Each chain is a labelled group on the steps that hold its quests; a single quest keeps no label.
	for _, step in ipairs(steps) do
		local labels, seen = {}, {}
		for _, id in ipairs(step.quests or NONE) do
			local summary = chainOf[id]
			if summary and not seen[summary] then
				seen[summary] = true
				labels[#labels + 1] = summary.label
			end
		end
		if #labels > 0 then
			step.chapter = table.concat(labels, ns.L.LIST_SEPARATOR)
		end
	end
	-- The card counts every quest filed under the instance that the guide lists: the ones open now, the later ones,
	-- and the ones picked up inside, which have no giver to step to. A prerequisite outside the instance is a step on
	-- the way, not one of its quests.
	local listed = 0
	for _, chain in ipairs(chains) do
		for _, id in ipairs(chain.direct) do
			local quest = data.quests[id]
			if quest and Model.Remaining(quest, id, completed, log) and Model.ForCharacter(quest, player) then
				listed = listed + 1
			end
		end
	end
	local name = instanceName and instanceName(best) or data.instances[best].name
	local L, inside = ns.L, 0
	for id in pairs(log) do
		inside = inside + ((data.quests[id] and not Dropped(id) and belongs(data.quests[id])) and 1 or 0)
	end
	local reason = inside == 1 and L.DUNGEON_INSIDE_ONE:format(name)
		or inside > 1 and L.DUNGEON_INSIDE:format(inside, name)
		or nil
	local subline = Count(L.DUNGEON_QUESTS_ONE, L.DUNGEON_QUESTS, listed)
	return {
		kind = "dungeon",
		key = "dungeon:" .. best,
		instance = best,
		title = name,
		subline = subline,
		count = subline,
		reason = reason,
		map = steps[1].map,
		steps = steps,
		chains = #summaries > 0 and summaries or nil,
	}
end

-- The eligible quests with the instance quests the Dungeons toggle holds back put in, in the index's order: each open
-- to the player now, as Choices judges its own.
---@param eligible integer[]
---@return integer[]
local function WithInstances(data, player, completed, log, index, eligible, prefs)
	local pool, engaged = {}, Model.Engaged(data, log)
	local eligibleIndex, dungeonIndex = 1, 1
	local dungeons = prefs.showOutgrown and nil or index.dungeonsByLevel[player.level]
	if not dungeons then
		dungeons = {}
		for _, id in ipairs(index.dungeons) do
			local quest = data.quests[id]
			if quest.min <= player.level and (prefs.showOutgrown or not Model.IsGray(quest.level, player.level)) then
				dungeons[#dungeons + 1] = id
			end
		end
		index.dungeonsByLevel[player.level] = dungeons
	end
	local eligibleCount, dungeonCount = #eligible, #dungeons
	while eligibleIndex <= eligibleCount or dungeonIndex <= dungeonCount do
		local eligibleID, dungeonID = eligible[eligibleIndex], dungeons[dungeonIndex]
		local id, alreadyEligible
		if not dungeonID or eligibleID and eligibleID < dungeonID then
			id, alreadyEligible, eligibleIndex = eligibleID, true, eligibleIndex + 1
		elseif not eligibleID or dungeonID < eligibleID then
			id, dungeonIndex = dungeonID, dungeonIndex + 1
		else
			id, alreadyEligible, eligibleIndex, dungeonIndex = eligibleID, true, eligibleIndex + 1, dungeonIndex + 1
		end
		local quest = data.quests[id]
		if
			alreadyEligible
			or (
				quest.dungeon
				and not Dropped(id)
				and (engaged[quest.dungeon] or not Hard(quest, player))
				and Eligible(data, player, completed, log, id, index.groups)
			)
		then
			pool[#pool + 1] = id
		end
	end
	return pool
end

-- The chain a card leads with (docs/design.md §2.3): of the chains among the quests `belongs` keeps that the player
-- can take up now, one they have already started before one they would begin, then the longest proven one, then the
-- lowest quest ID. A chapter whose chain was begun elsewhere, with the chapter before it not done, has no honest reason
-- to offer, so it never leads. Of an exclusive group only the first quest leads, the one PickupSteps offers.
---@param belongs fun(quest: AGFQuest, id: integer): boolean
---@return AGFStory?, integer?, boolean? the chain, the quest that takes it up, and whether it continues one
local function Lead(data, completed, eligible, belongs)
	local best, bestID, bestRank, continues
	local groups = {}
	for _, id in ipairs(eligible) do
		local quest = data.quests[id]
		local offered = belongs(quest, id) and not (quest.group and groups[quest.group])
		if offered and quest.group then
			groups[quest.group] = true
		end
		local story = offered and Model.Story(data, id)
		local started = story and story.chapter > 1 and completed[story.members[story.chapter - 1]] == true
		if story and (started or story.chapter == 1) then
			local rank = (started and 0 or 1000) - (story.total or 0)
			if not bestRank or rank < bestRank then
				best, bestID, bestRank, continues = story, id, rank, started
			end
		end
	end
	return best, bestID, continues
end

-- The nearest quest a calling can take: the class quests `belongs` keeps, in the order the player would reach them.
-- A chapter whose chain was begun elsewhere, with the chapter before it not done, has no honest reason to offer, so
-- it never leads. Of an exclusive group only the first quest leads, the one PickupSteps offers. Distance is the
-- travel cost from where the player stands; a tie takes a chain already started, then the longer proven one, then the
-- lower ID.
---@param belongs fun(quest: AGFQuest, id: integer): boolean
---@return AGFStory?, integer?, boolean? the chain, the quest that takes it up, and whether it continues one
local function NearestLead(data, player, completed, eligible, belongs)
	local travel = ns.Planner.Travel
	local origin = travel.Position(data, player, travel.Docks(data, player.side))
	local best, bestID, bestCost, bestRank, bestStarted, continues
	local groups = {}
	local function Better(cost, rank, started, id)
		if not bestCost then
			return true
		elseif cost ~= bestCost then
			return cost < bestCost
		elseif started ~= bestStarted then
			return started == true
		elseif rank ~= bestRank then
			return rank < bestRank
		end
		return id < bestID
	end
	for _, id in ipairs(eligible) do
		local quest = data.quests[id]
		local offered = belongs(quest, id) and not (quest.group and groups[quest.group])
		if offered and quest.group then
			groups[quest.group] = true
		end
		local story = offered and Model.Story(data, id) or nil
		local started = story and story.chapter > 1 and completed[story.members[story.chapter - 1]] == true
		if offered and (not story or started or story.chapter == 1) then
			local cost = travel.Cost(origin, travel.Position(data, quest.start))
			local rank = (started and 0 or 1000) - (story and story.total or 0)
			if Better(cost, rank, started, id) then
				best, bestID, bestCost, bestRank, bestStarted, continues = story, id, cost, rank, started, started
			end
		end
	end
	return best, bestID, continues
end

-- The overview header each kind shows under (Overview.GROUPS, docs/design.md §2.2); the map is the one place that
-- decides it, and no card is grouped by its title. A calling is the player's own class work, so it continues too,
-- and so does a companion guide's card: the RestedXP guide the player follows is their route, not a zone or an
-- instance. A kind this map does not know still gets a header rather than failing the whole rebuild (#233).
local SECTION_OF_KIND = {
	guide = "continue",
	carry = "continue",
	tracked = "continue",
	selected = "continue",
	turnins = "continue",
	story = "continue",
	calling = "continue",
	nextzone = "zones",
	library = "library",
	dungeon = "dungeons",
	battleground = "battlegrounds",
}

-- A card's hub line and group count: its first stop's place, how many stops follow it, and how
-- many of its quests need a group.
---@param journey AGFJourney
local function Summarise(journey)
	local first, group = journey.steps[1], 0
	for _, step in ipairs(journey.steps) do
		group = group + (step.group or 0)
	end
	journey.hub = first and (first.place or first.title)
	journey.more, journey.group = #journey.steps - 1, group
	journey.section = SECTION_OF_KIND[journey.kind] or "continue"
end

-- A zone card's reason in the world's voice, the first that applies: a story the player started, at least
-- GREY_REASON_MIN of its quests going grey at the next level (never at the cap), the giver who begins its chain, then
-- its first quest stop's town (the area's name, or its map's) with HANDS_MIN quests or more to pick up. Nil when
-- none applies; the caller falls back to its plain line. Only names the data has: a chain's giver, a town's area,
-- a town's map.
local GREY_REASON_MIN, HANDS_MIN = 2, 3
---@param journey AGFJourney
---@param chain? {continues: boolean, giver?: string}
---@return string?
local function WorldReason(data, log, player, journey, chain)
	local L = ns.L
	if chain and chain.continues then
		return L.CONTINUES_STORY
	end
	-- At the level cap there is no next level, so nothing is about to turn grey.
	local grey = 0
	for _, step in ipairs(player.level < player.maxLevel and journey.steps or NONE) do
		for _, id in ipairs(step.pickups or NONE) do
			grey = grey + (GreyRisk(QuestLevel(data, log, player, id), player) and 1 or 0)
		end
	end
	if grey >= GREY_REASON_MIN then
		return L.REASON_GREY:format(grey)
	elseif chain and chain.giver then
		return L.REASON_CHAIN_GIVER:format(chain.giver)
	end
	-- The first stop with quests: a trainer's stop ahead of its town never takes the town's reason.
	local first
	for _, step in ipairs(journey.steps) do
		first = first or (step.kind ~= "trainer" and step or nil)
	end
	local town = first and first.hub and data.hubs and data.hubs[first.hub]
	if town and #(first.pickups or {}) >= HANDS_MIN then
		return L.REASON_HANDS:format(Model.TownName(data, first))
	end
end

-- A card with a chain tells its chapter in place of its count, and the step that takes the chain up says so on the
-- map (docs/design.md §2.3). Only a step that offers the chapter's quest as a pickup takes the chapter reason; a step
-- for a quest already in the log keeps its own progress reason and detail.
-- Returns the chapter row's reason: the chain begins or continues.
---@param journey AGFJourney
---@param chain AGFStory
---@param lead AGFStep
---@param continues? boolean
---@return string
local function Chapter(journey, chain, lead, continues)
	local L = ns.L
	local begins = continues and L.CONTINUES_STORY or L.BEGINS_STORY
	journey.story = chain
	journey.subline = chain.total and L.CHAPTER_OF:format(chain.chapter, chain.total) or L.CHAPTER:format(chain.chapter)
	lead.chapter = journey.subline
	local chapterID, pickup = chain.members[chain.chapter], false
	for _, id in ipairs(Model.Pickups(lead)) do
		pickup = pickup or id == chapterID
	end
	if pickup then
		lead.reason = begins
		-- A lone quest's detail is its reason, so the row never says the chain continues under a card that begins it.
		lead.detail = #lead.quests == 1 and begins or lead.detail
	end
	return begins
end

-- The chapter of the first step in a zone story's built route that is on a chain: either a quest in the log on a chain
-- (Model.Story), or the pickup lead. Falls back to the pickup lead when no built step is on one.
---@param data AGFData
---@param log table<integer, AGFLogQuest>
---@param steps AGFStep[]
---@param chain? AGFStory
---@param chainID? integer
---@param lead? AGFStep
---@param continues? boolean
---@return AGFStory?, AGFStep?, boolean?
local function StoryStep(data, log, steps, chain, chainID, lead, continues)
	for _, step in ipairs(steps) do
		for _, id in ipairs(step.quests or NONE) do
			if log[id] then
				local found = Model.Story(data, id)
				if found then
					return found, step, true
				end
			end
		end
		if chain and lead and chainID then
			for _, id in ipairs(Model.Pickups(step)) do
				if id == chainID then
					return chain, step, continues
				end
			end
		end
	end
	if chain and lead then
		return chain, lead, continues
	end
end

-- The zone's story card, or nil when `zone` has no step: of a chain when the route works on one in the log or the zone
-- has one the player can take up.
---@param ready table<integer, AGFPlace>
---@return AGFJourney?, integer? the card, and how many new pickups its zone offers
local function StoryJourney(data, player, completed, log, ready, eligible, zone, prefs, mapName)
	local L = ns.L
	local chain, chainID, continues = Lead(data, completed, eligible, InZone(zone))
	local story, quests, lead = Pickups(
		data,
		player,
		completed,
		log,
		ready,
		eligible,
		InZone(zone),
		"zone:" .. zone,
		prefs,
		mapName,
		chainID,
		zone,
		true
	)
	if not story then
		return nil
	end
	story.kind, story.key, story.zone = "story", "zone:" .. zone, zone
	story.title = L.JOURNEY_STORY:format(ZoneName(data, zone, mapName))
	---@cast story AGFJourney
	local active, step, activeContinues = StoryStep(data, log, story.steps, chain, chainID, lead, continues)
	if active and step then
		local begins = Chapter(story, active, step, activeContinues)
		local start = data.quests[active.members[active.chapter]].start
		local giver = start and start.name
		story.reason = WorldReason(data, log, player, story, {
			continues = activeContinues == true,
			giver = giver and giver ~= "" and giver or nil,
		}) or begins
	else
		story.reason = WorldReason(data, log, player, story)
	end
	return story, quests
end

-- A class quest: one only the player's class may take. A mask of several classes is no calling: Vile
-- Familiars is every Horde class's but the warlock's, a starting zone's quest. A raid's is never offered, as the
-- dungeon card offers none.
---@return fun(quest: AGFQuest): boolean
local function ForClass(classBit)
	return function(quest)
		return quest.classes == classBit and not quest.raid
	end
end

-- Your calling (docs/design.md §2.2): the class quests the player can take now, as one card. It leads with the
-- nearest of them, a chain's current chapter included (§2.3), and its reason names that quest: "Your class trainer
-- has a task" only when the data proves its giver trains the player's class.
---@param data AGFData
---@param player AGFPlayer
---@param completed table<integer, boolean>
---@param log table<integer, AGFLogQuest>
---@param ready table<integer, AGFPlace>
---@param eligible integer[]
---@param prefs AGFPrefs
---@param mapName? AGFMapName
---@return AGFJourney?
local function CallingJourney(data, player, completed, log, ready, eligible, prefs, mapName)
	local laps = prefs.journey == "calling"
	local L, belongs = ns.L, ForClass(player.classBit)
	local chain, leadID, continues = NearestLead(data, player, completed, eligible, belongs)
	local calling =
		Pickups(data, player, completed, log, ready, eligible, belongs, "calling", prefs, mapName, leadID, nil, laps)
	if not calling then
		return nil
	end
	local pickups, offered = {}, {}
	for _, step in ipairs(calling.steps) do
		for _, id in ipairs(Model.Pickups(step)) do
			pickups[#pickups + 1], offered[id] = id, step
		end
	end
	if not leadID or not offered[leadID] then
		chain, leadID, continues = NearestLead(data, player, completed, pickups, belongs)
	end
	calling.kind, calling.key, calling.title = "calling", "calling", L.JOURNEY_CALLING
	calling.subline = Count(L.CALLING_QUESTS_ONE, L.CALLING_QUESTS, #pickups)
	calling.count = calling.subline
	---@cast calling AGFJourney
	if leadID and offered[leadID] then
		local quest = data.quests[leadID]
		local class = quest.start and quest.start.trainer
		local trainer = class and 2 ^ (class - 1) == player.classBit
		calling.reason = (trainer and L.CALLING_TRAINER or L.CALLING_TASK):format(quest.title)
		if chain then
			Chapter(calling, chain, offered[leadID], continues)
		end
	end
	return calling
end

-- A selectable chain holds only its own quests. Dungeon stories keep their instance title; outdoor stories
-- use the known head quest, never the title of an unseen later chapter.
---@param into table the chain's Pickups
---@param chain AGFStory
---@param step? AGFStep the chapter's step, when Build kept it
---@param instanceName? fun(id: integer): string?
---@return AGFJourney
local function WayIn(data, into, chain, step, continues, instanceName)
	local instance = Into(data, chain)
	into.kind, into.key, into.instance = "story", "chain:" .. chain.members[1], instance
	into.title = instance
			and ns.L.JOURNEY_INTO:format(instanceName and instanceName(instance) or data.instances[instance].name)
		or data.quests[chain.members[1]].title
	---@cast into AGFJourney
	local chapterID, target = chain.members[chain.chapter], nil
	for _, drawn in ipairs(into.steps) do
		for _, id in ipairs(drawn.quests or NONE) do
			if id == chapterID then
				target = drawn
				break
			end
		end
		if target then
			break
		end
	end
	target = target or step
	if target then
		into.reason = Chapter(into, chain, target, continues)
	end
	return into
end

-- How many of the eligible quests `belongs` keeps, and the highest level any of them opened at (its newest quest's
-- minimum); nil when it keeps none.
---@param belongs fun(quest: AGFQuest): boolean
---@return integer, integer?
local function Newest(data, eligible, belongs)
	local count, opened = 0, nil
	for _, id in ipairs(eligible) do
		local quest = data.quests[id]
		if belongs(quest) then
			count, opened = count + 1, math.max(opened or 0, quest.min)
		end
	end
	return count, opened
end

-- The diversions' order on a tie in newness: the calling, then the dungeon, then a way into an instance, then the
-- battleground the player asked for.
local DIVERSION_ORDER = { calling = 1, dungeon = 2, chain = 3, battleground = 4 }

-- Opt-in: a battleground open to the player (player.battlegrounds, newest first) as a diversion whose card
-- has one step, its nearest battlemaster: the chosen battleground while it is still open, else the newest one the data
-- places a battlemaster for and the player is interested in. None where the data places none, so a card never points
-- at coordinates the data lacks; none either while its step is skipped, which Skipped (n) then keeps.
---@param prefs AGFPrefs
---@param mapName? AGFMapName
local function Battleground(data, player, prefs, mapName)
	local L, dismissed, open = ns.L, prefs.notInterested or {}, {}
	for _, bg in ipairs(player.battlegrounds or NONE) do
		local key = "battleground:" .. bg.id
		if not dismissed[key] then
			table.insert(open, key == prefs.journey and 1 or #open + 1, bg)
		end
	end
	for _, bg in ipairs(open) do
		local npc, id = Model.Battlemaster(data, player, bg.id)
		if npc and id then
			local key, place = "battlemaster:" .. id, npc.place
			if prefs.skipped[key] then
				if State.skippedSeen then
					State.skippedSeen[key] = true
				end
				return nil
			end
			local reason = L.BATTLEMASTER_QUEUE:format(bg.name)
			local step = {
				kind = "battlemaster",
				key = key,
				hub = place.hub,
				title = L.BATTLEMASTER_IN:format(Model.TownName(data, place, mapName)),
				detail = reason,
				reason = reason,
				quests = {},
				map = place.map,
				x = place.x,
				y = place.y,
				z = place.z,
				place = place.name,
			}
			Locate(data, step, mapName)
			local journey = {
				kind = "battleground",
				key = "battleground:" .. bg.id,
				title = bg.name,
				level = bg.level,
				subline = L.BATTLEGROUND_SUBLINE,
				reason = step.title,
				map = step.map,
				steps = { step },
			}
			return {
				kind = "battleground",
				opened = bg.level,
				quests = 0,
				build = function()
					return journey
				end,
			}
		end
	end
end

-- Each card has its own frame in Core's rebuild; synchronous callers never yield. A Lua 5.2-style host names the main
-- thread too, and flags it.
local function Yield()
	local co, main = coroutine.running()
	if co and not main then
		coroutine.yield()
	end
end

---@param mapName? AGFMapName the client's (localised) name for a map; the data's English otherwise
---@param instanceName? fun(id: integer): string? the client's name for an instance Map.ID; the data's otherwise
---@param skippedQuests? table<string, integer[]> the build's AGFPlanInputs.skippedQuests
---@param lead? integer the map of the zone the story led with last build, while it still has useful work
---@param left? integer the map of the zone the story left the build before, which waits behind every other
---@param entrances? table<integer, AGFPoint>
---@return AGFJourney[] journeys
---@return boolean stranded no next zone
function Model.Journeys(
	data,
	player,
	completed,
	log,
	prefs,
	mapName,
	instanceName,
	skippedQuests,
	lead,
	left,
	entrances
)
	ReadDropped(prefs, skippedQuests)
	local index, L = Index(data), ns.L
	local zones, eligible = Choices(data, player, completed, log, index, prefs, Far(data, player))
	local ready = Ready(data, log)
	-- Keep eligibility and route construction in separate frames.
	Yield()
	-- The offer rules below only gate new choices (docs/design.md §2.10): a chosen zone or dungeon is built while it
	-- has a step, whatever would offer it now.
	local chosen = prefs.journey or ""
	local chosenZone, chosenDungeon = tonumber(chosen:match("^zone:(%d+)$")), tonumber(chosen:match("^dungeon:(%d+)$"))
	-- A journey the player is not interested in is never a card, chosen or not: the next best takes its
	-- place.
	local dismissed = prefs.notInterested or {}
	local function Open(map)
		return map ~= nil and not dismissed["zone:" .. map]
	end
	chosenZone = Open(chosenZone) and chosenZone or nil
	local journeys = {}
	-- The zone the story led with stays the lead while it still has a step: a player finishing a zone is not
	-- shuffled to the zone the ranking likes a little better this level. The zone it just left waits behind every
	-- other zone, so the story never flips back to it (A, B, A). The player's own choice of another zone, or
	-- turning this one off, ends it. The story holds its log quests, followed by the remaining quests in the log.
	local best
	for _, map in ipairs(zones) do
		best = best or (Open(map) and map ~= left and map or nil)
	end
	local kept = lead and Open(lead) and (chosenZone == nil or chosenZone == lead) and lead or nil
	local zone, here = best, chosenZone ~= nil and chosenZone == player.map
	-- Only a quest that isn't an outdoor elite or a raid's makes the zone the player's: an outdoor elite is optional,
	-- and no card offers a raid's. A dungeon's quest filed under the zone counts here, where the player stands, though
	-- it never ranks a zone to head to (Rank, #1038).
	local band, inZone = data.zones[player.map], InZone(player.map)
	if band and band.min <= player.level and player.level <= band.max then
		for _, id in ipairs(here and NONE or eligible) do
			local quest = data.quests[id]
			here = here or (not OutdoorElite(quest) and inZone(quest))
		end
		for id in pairs((here or not prefs.quests) and {} or log) do
			local quest = not Dropped(id) and data.quests[id] or nil
			here = here
				or (
					quest ~= nil
					and not quest.raid
					and quest.zone == player.map
					and not Model.IsGray(QuestLevel(data, log, player, id), player.level)
				)
		end
	end
	for place = 1, math.min(FITS, #zones) do
		here = here or zones[place] == player.map
	end
	-- The lead the story keeps outranks the zone the player stands in, which in turn outranks the ranking's best; with
	-- no lead, standing here is the story. So the zone the story already leads with is not dropped for a level's
	-- reshuffle, and the story cannot flip A, B, A around the zone the player walked into for one step.
	local tries = {}
	if kept then
		tries[#tries + 1] = kept
	end
	if here and Open(player.map) and player.map ~= kept and player.map ~= best then
		tries[#tries + 1] = player.map
	end
	if best and best ~= kept then
		tries[#tries + 1] = best
	end
	if not kept and #tries == 0 then
		tries[1] = best
	end
	local told
	for _, map in ipairs(tries) do
		local story, quests = StoryJourney(data, player, completed, log, ready, eligible, map, prefs, mapName)
		-- A zone held only by the log's hand-ins does not hold the lead: carry carries them, and a zone with new pickups
		-- leads. A chosen or only zone stays, however little it has left.
		if story and (quests > 0 or map == chosenZone or best == map or best == nil) then
			zone, told = map, story
			journeys[#journeys + 1] = story
			break
		end
	end
	-- The quest-log choice includes accepted quests on the story's zone too.
	local onStory = InZone(zone)
	local added = Added(data, player, completed, log, prefs, function(quest)
		return not onStory(quest)
	end)
	journeys[#journeys + 1] = Carry(data, player, completed, log, ready, prefs, mapName, added, eligible)
	journeys[#journeys + 1] = Turnins(data, player, completed, log, ready, prefs, mapName)
	journeys[#journeys + 1] = LogSubset(data, player, completed, log, ready, prefs, mapName, "tracked")
	journeys[#journeys + 1] = LogSubset(data, player, completed, log, ready, prefs, mapName, "selected")
	-- Story and carry routes can exhaust a frame before the alternative zones.
	Yield()
	-- Every zone with a useful pickup or a log quest other than the story's is an option, ranked for the player's level
	-- now. That includes the zone the player stands in when the lead kept the story elsewhere: standing there is not the
	-- story, so it still earns a card (#552). The current story already has a card, so it is never offered twice; chosen
	-- zones stay while they have a step; NextZone returns nil for a zone with neither a useful pickup nor a log quest.
	local headed = chosenZone ~= zone and chosenZone or nil
	local function NextZone(map)
		local key = "zone:" .. map
		local mine = chosen == key
		local nextZone = Pickups(
			data,
			player,
			completed,
			log,
			ready,
			eligible,
			InZone(map),
			key,
			prefs,
			mapName,
			nil,
			-- Every zone card holds its log quests, as the story does (#820): the ranking counts them, so a zone whose
			-- remaining work is all accepted is still offered, and a chosen zone whose build recommends no new pickup
			-- (Questie's live policy not in yet, say) still has the steps the player's choice stands on.
			map,
			mine
		)
		if not nextZone then
			return nil
		end
		nextZone.kind, nextZone.key, nextZone.zone = "nextzone", key, map
		nextZone.title = L.JOURNEY_NEXT_ZONE:format(ZoneName(data, map, mapName))
		nextZone.reason = WorldReason(data, log, player, nextZone --[[@as AGFJourney]])
		return nextZone
	end
	local offered = false
	for _, map in ipairs(zones) do
		local mine = map == chosenZone
		if map ~= zone and (mine or Open(map)) then
			local card = NextZone(map)
			journeys[#journeys + 1] = card
			if card then
				headed, offered = headed or map, offered or mine
			end
			Yield()
		end
	end
	if chosenZone and chosenZone ~= zone and not offered then
		journeys[#journeys + 1] = NextZone(chosenZone)
	end
	-- Each diversion offers itself with how many quests it holds and the level its newest one opened at, and the
	-- newest is built first (DIVERSION_ORDER on a tie), so a level just gained or a bracket just opened leads.
	local diversions = {}
	local dungeonAccepted, dungeonCounts
	local function Offer(kind, belongs, build, from)
		local quests, opened = Newest(data, from or eligible, belongs)
		if opened then
			diversions[#diversions + 1] = { kind = kind, opened = opened, quests = quests, build = build }
		end
	end
	if not dismissed.calling then
		Offer("calling", ForClass(player.classBit), function()
			return CallingJourney(data, player, completed, log, ready, eligible, prefs, mapName)
		end)
	end
	-- No next zone: at the level cap, or with no alternative and no story here. The dungeon card is offered
	-- then whatever the Dungeons toggle says, and a chain that leads into an instance shows as a story, so the guide
	-- never ends on "nothing fits".
	local stranded = player.level >= player.maxLevel or not (headed or told)
	local pool = (stranded and not prefs.dungeons)
			and WithInstances(data, player, completed, log, index, eligible, prefs)
		or eligible
	do
		local dungeonInstances, dungeonOpened
		dungeonInstances, dungeonCounts, dungeonOpened, dungeonAccepted =
			AllDungeons(data, pool, log, prefs, prefs.dungeons or stranded, chosenDungeon)
		for _, inst in ipairs(dungeonInstances) do
			local count, opened = dungeonCounts[inst], dungeonOpened[inst]
			if opened then
				diversions[#diversions + 1] = {
					kind = "dungeon",
					opened = opened,
					instance = inst,
					quests = count,
					build = function()
						return DungeonJourney(
							data,
							player,
							completed,
							log,
							pool,
							prefs,
							mapName,
							instanceName,
							inst,
							entrances
						)
					end,
				}
			end
		end
	end
	-- Offer each eligible chain once, so choosing another story never requires dismissing the suggested zone.
	-- The existing folded activity group contains the alternatives. Lead keeps exclusive-group and chapter rules.
	local chosenHead = tonumber(chosen:match("^chain:(%d+)$"))
	local storyPool, included = {}, {}
	for _, id in ipairs(pool) do
		storyPool[#storyPool + 1], included[id] = id, true
	end
	for id in pairs(prefs.quests and log or NONE) do
		if not included[id] and data.quests[id] and not Dropped(id) then
			storyPool[#storyPool + 1] = id
		end
	end
	table.sort(storyPool)
	-- Admission can come from a later chapter; membership below still comes from the first occurrence.
	local admitted = {}
	-- Continue lists zones (docs/design.md §2.3): a chain is offered only once chosen, or as the stranded character's
	-- dungeon preparation, where no zone card is left to follow.
	local function Available(way, head)
		return chosenHead == head or (stranded and way and Into(data, way) ~= nil)
	end
	for _, id in ipairs(storyPool) do
		local way = Model.Story(data, id)
		local head = way and way.members[1]
		if way and head and Available(way, head) then
			admitted[head] = true
		end
	end
	-- Partition the two ordered inputs separately: accepted log quests belong only to storyPool.
	-- Reverse membership preserves converging tails, whose own Story can be nil or have another head.
	local chainPools, memberships = {}, {}
	for _, id in ipairs(storyPool) do
		local way = Model.Story(data, id)
		local head = way and way.members[1]
		if way and head and admitted[head] and not chainPools[head] then
			local entry = { story = {}, eligible = {}, members = {} }
			chainPools[head] = entry
			for _, member in ipairs(way.members) do
				local quest = data.quests[member]
				if not entry.members[quest] then
					entry.members[quest] = true
					local entries = memberships[quest] or {}
					memberships[quest] = entries
					entries[#entries + 1] = entry
				end
			end
		end
	end
	for _, id in ipairs(storyPool) do
		for _, entry in ipairs(memberships[data.quests[id]] or NONE) do
			entry.story[#entry.story + 1] = id
		end
	end
	for _, id in ipairs(pool) do
		for _, entry in ipairs(memberships[data.quests[id]] or NONE) do
			entry.eligible[#entry.eligible + 1] = id
		end
	end
	local heads = {}
	for _, id in ipairs(storyPool) do
		local way = Model.Story(data, id)
		local head = way and way.members[1]
		if way and head and Available(way, head) and not heads[head] then
			heads[head] = true
			local chainPool = chainPools[head]
			local key, members = "chain:" .. head, chainPool.members
			local function Member(candidate)
				return members[candidate] == true
			end
			local chain, leadID, continues = Lead(data, completed, chainPool.story, Member)
			local duplicate = told and told.story and told.story.members[1] == head
			if chain and leadID and not dismissed[key] and (not duplicate or chosenHead == head) then
				Offer("chain", Member, function()
					local into, _, step = Pickups(
						data,
						player,
						completed,
						log,
						ready,
						chainPool.eligible,
						Member,
						key,
						prefs,
						mapName,
						leadID,
						nil,
						key == chosen,
						function(questID)
							return Member(data.quests[questID])
						end
					)
					if into then
						return WayIn(data, into, chain, step, continues, instanceName)
					end
				end, chainPool.story)
			end
			Yield()
		end
	end
	diversions[#diversions + 1] = prefs.battlegrounds and Battleground(data, player, prefs, mapName) or nil
	-- The libraries are their own section, so they join the cards once every story and diversion is built.
	local library = ns.Planner.Books and ns.Planner.Books.Card(data, player, completed, log, prefs, mapName) or nil
	if library then
		journeys[#journeys + 1] = library
	end
	table.sort(diversions, function(a, b)
		if a.opened ~= b.opened then
			return a.opened > b.opened
		end
		if a.kind ~= b.kind then
			return DIVERSION_ORDER[a.kind] < DIVERSION_ORDER[b.kind]
		end
		if a.quests ~= b.quests then
			return a.quests > b.quests
		end
		return a.kind == "dungeon" and a.instance < b.instance
	end)
	for _, diversion in ipairs(diversions) do
		journeys[#journeys + 1] = diversion.build()
		Yield()
	end
	SortDungeons(data, player, journeys, dungeonAccepted, dungeonCounts)
	for _, journey in ipairs(journeys) do
		Summarise(journey --[[@as AGFJourney]])
		Rest(data, player, journey.steps)
		Yield()
	end
	if journeys[1] then
		journeys[1].drop = Droppable(data, player, log)
	end
	return journeys, stranded
end

ns.Planner.Journeys = {
	Added = Added,
	Carry = Carry,
	Turnins = Turnins,
	Summarise = Summarise,
}
