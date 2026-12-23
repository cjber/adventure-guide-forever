---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end
local Model = ns.Model
local State = ns.Planner.State
local NONE = {}
local Cost = ns.Planner.Travel.Cost
local Describe = ns.Planner.Steps.Describe
local Docks = ns.Planner.Travel.Docks
local Enter = ns.Planner.Steps.Enter
local Gap = ns.Planner.Travel.Gap
local Locate = ns.Planner.Steps.Locate
local Opens = ns.Planner.Steps.Opens
local Position = ns.Planner.Travel.Position
local TownPoint = ns.Planner.Steps.TownPoint
local UNKNOWN = ns.Planner.Travel.UNKNOWN
local ValidPlace = ns.Model.ValidPlace
local AboveCeiling = ns.Model.AboveCeiling
local QuestLevel = ns.Planner.Steps.QuestLevel

-- A stop the player only hands in at: a turn-in, or a town with hand-ins and nothing to pick up. Never a trainer's.
---@param step AGFStep
local function HandInOnly(step)
	return step.kind == "turnin" or (step.kind == "town" and #step.pickups == 0)
end

-- Party quests (docs/design.md §4.5): a step holding a quest someone in the player's party also has (`party`, the
-- player's: quest ID -> how many members have it) costs half as much to reach, but never more than PARTY_YARDS less,
-- so the route leans towards work the party shares and a quest a member carries can be shared on the spot. It stays
-- the nearest action at every step: a shared step more than PARTY_YARDS farther than the nearest still waits.
local PARTY_SHARE = 0.5
local PARTY_YARDS = 300
---@param party? table<integer, integer>
---@param quests? integer[]
---@param cost number
---@return number
function Model.PartyCost(party, quests, cost)
	if party then
		for _, id in ipairs(quests or NONE) do
			if party[id] then
				return cost - math.min(cost * PARTY_SHARE, PARTY_YARDS)
			end
		end
	end
	return cost
end
local PartyCost = Model.PartyCost

-- The highest level of the mobs an area step sends the player to (obj[i][6], the same field Steps.lua reads as
-- area[6]): every spot on the step's map for the objectives the step holds, including a spot harder than the camp
-- AreaNode points at first. Nil when the data gives none.
---@param data AGFData
---@param step AGFStep
---@param id integer
---@return integer?
local function MobLevel(data, step, id)
	local quest = data.quests[id]
	local slots, highest = {}, nil
	for _, objective in ipairs(step.objectives or NONE) do
		if objective.id == id then
			slots[objective.slot] = true
		end
	end
	for _, area in ipairs(quest and quest.obj or NONE) do
		local level = area[6]
		if level and slots[area[1]] and (area[5] or quest.zone or 0) == step.map then
			highest = math.max(highest or level, level)
		end
	end
	return highest
end

-- A stop's tier (docs/design.md §4.1): 1 when every quest the player would act on there is past their level ceiling
-- and it holds no ready hand-in, 0 otherwise. A quest is past the ceiling when Model.AboveCeiling says so for its own
-- level or, on an area step, for the highest mob level (obj[i][6]) among that quest's spots the step sends the player
-- to. A ready hand-in, a quest within the ceiling, and a stop with no quest at all (a trainer, a battlemaster, an
-- entrance) are work for now. The route takes every "now" stop before an "above" one, so a quest several levels up,
-- or an area whose mobs are, waits behind near-level and lower-level work.
---@param data AGFData
---@param log table<integer, AGFLogQuest>
---@param player AGFPlayer
---@param step AGFStep
---@return integer
function Model.StopTier(data, log, player, step)
	-- A turn-in is a ready hand-in, whatever its own quest's level is.
	if step.kind == "turnin" then
		return 0
	end
	local above = false
	for _, id in ipairs(step.quests or NONE) do
		local entry = log[id]
		local past = AboveCeiling(QuestLevel(data, log, player, id), player)
		if not past and step.kind == "area" then
			local mob = MobLevel(data, step, id)
			past = mob ~= nil and AboveCeiling(mob, player)
		end
		if (entry and entry.complete) or not past then
			return 0
		end
		above = true
	end
	return above and 1 or 0
end
local StopTier = Model.StopTier

-- Orders `stops` greedily by what the player should do now (docs/design.md §4.1): from `from`, repeatedly the
-- unvisited "now" stop before any "above" one; within a tier, the cheapest to reach, so near-level and lower-level
-- work and ready hand-ins lead a quest several levels above the player. `group` (optional) names the town or area a
-- stop belongs to; a stop in the group the route is already in comes before the route leaves it, so nearby stops of
-- one town are finished first and the route never zig-zags between them. A stop already placed is never revisited,
-- and ties break by key, so a rebuild gives the same order. `party` (optional) favours the party's quests (PartyCost).
-- `rank` (optional) gives each stop's tier; without it the order is the nearest action alone.
---@param from? AGFPosition
---@param stops AGFStep[]
---@param at fun(step: AGFStep): AGFPosition?
---@param group? fun(step: AGFStep): unknown
---@param party? table<integer, integer>
---@param rank? fun(step: AGFStep): integer
---@return AGFStep[]
local function NearestStop(from, stops, at, group, party, rank)
	local path, left = {}, {}
	for _, step in ipairs(stops) do
		left[#left + 1] = step
	end
	local here, was = from, nil
	while #left > 0 do
		local pick, pickIndex, pickCost, pickSame, pickTier
		for index, step in ipairs(left) do
			local home = group and group(step) or nil
			local same = home ~= nil and home == was
			local tier = rank and rank(step) or 0
			local cost = PartyCost(party, step.quests, Gap(here, 0, at(step), step.r or 0))
			if
				not pick
				or tier < pickTier
				or (
					tier == pickTier
					and (
						(same ~= pickSame and same)
						or (
							same == pickSame
							and (cost < pickCost - 1e-6 or (cost <= pickCost + 1e-6 and step.key < pick.key))
						)
					)
				)
			then
				pick, pickIndex, pickCost, pickSame, pickTier = step, index, cost, same, tier
			end
		end
		table.remove(left, pickIndex)
		path[#path + 1] = pick
		here, was = at(pick), group and group(pick) or nil
	end
	return path
end

-- The greedy order is a planner primitive: the ordering specs call it directly (tests/order_spec.lua).
Model.Nearest = NearestStop

-- Groups the selected steps by continent, the player's first and the rest by how dear they are to reach, so the
-- route crosses each ocean once. In each group the turn-ins in `away` (another continent than the player's) go last,
-- and within a part the stops go in Nearest order: work for now before work above the player, then the player's
-- nearest action at every step.
local function Order(selected, origin, where, away, planned, party, rank)
	local groups, byContinent = {}, {}
	for _, step in ipairs(selected) do
		local continent = where[step].continent
		local group = byContinent[continent]
		if not group then
			group = { continent = continent, main = {}, last = {}, reach = math.huge }
			byContinent[continent] = group
			groups[#groups + 1] = group
		end
		table.insert(away[step] and group.last or group.main, step)
		group.reach = math.min(group.reach, Cost(origin, where[step]))
	end
	local home = origin and origin.continent
	table.sort(groups, function(a, b)
		if (a.continent == home) ~= (b.continent == home) then
			return a.continent == home
		end
		if a.reach ~= b.reach then
			return a.reach < b.reach
		end
		return tostring(a.continent) < tostring(b.continent)
	end)
	local steps, from = {}, origin
	local function At(step)
		return where[step]
	end
	-- The planned mode finishes a town before leaving it (Group); the nearest mode takes the nearest stop alone.
	local function Group(step)
		return planned and step.hub ~= nil and tostring(step.hub) or nil
	end
	for _, group in ipairs(groups) do
		for _, part in ipairs({ group.main, group.last }) do
			for _, step in ipairs(NearestStop(from, part, At, Group, party, rank)) do
				steps[#steps + 1] = step
				from = where[step]
			end
		end
	end
	return steps
end

-- Only the final head can be "here". Restore the area's anchor if a previous order picked an entry node for it.
---@param data AGFData
---@param player AGFPlayer
---@param head AGFStep?
---@param held string?
---@param camps table<string, table<string, true>>?
local function MarkHead(data, player, head, held, camps)
	if not head or head.kind ~= "area" then
		return
	end
	local anchor = head.shapes and head.shapes[1]
	head.here = anchor and Model.Here(data, player, { head }, held, camps) == 1 or nil
	if head.here and anchor then
		head.map, head.x, head.y = anchor.map, anchor.x, anchor.y
	end
end

-- Chooses up to MAX_STEPS of `candidates` and orders them from the player (docs/design.md §4.1). `lead`, the story
-- card's chapter, is chosen first, then ordered by cost like the rest. `join` adds to the chosen steps (hand-ins to
-- their towns) before they are described and ordered, so it never adds a step. `log` titles the hand-ins.
---@param join? fun(selected: AGFStep[])
local function Build(data, player, completed, log, candidates, prefs, mapName, lead, join)
	local pool, where, docks = {}, {}, Docks(data, player.side)
	for _, step in ipairs(candidates) do
		if not prefs.skipped[step.key] then
			pool[#pool + 1] = step
			where[step] = Position(data, step, docks)
		elseif State.skippedSeen then
			State.skippedSeen[step.key] = true
		end
	end
	local origin = Position(data, player, docks)

	-- Selection grows from the player: each pick is the step cheapest to reach from the player or any step already
	-- picked, so the route is the nearest pickup, objective area or turn-in at every step (docs/design.md §4.1).
	-- Without a known place for the player (no position in an instance, a map the data lacks) most steps cost UNKNOWN
	-- from them. A turn-in among those leads, and the route grows from it instead of
	-- dropping it for whichever key sorts first.
	local measured = origin ~= nil and origin.known
	local reach, chosen, selected = {}, {}, {}
	-- A trainer's stop opens only once a stop in its town is chosen, its hub, and one at most: the route stops to
	-- train only where it passes anyway.
	local near, trained = {}, false
	local function Open(step)
		return step.chosenTrainer or step.kind ~= "trainer" or (near[step] and not trained)
	end
	for _, step in ipairs(pool) do
		local cost = Cost(origin, where[step])
		reach[step] = (not measured and cost >= UNKNOWN and HandInOnly(step)) and 0 or cost
	end
	local function Take(step)
		chosen[step] = true
		selected[#selected + 1] = step
		trained = trained or step.kind == "trainer"
		for _, other in ipairs(pool) do
			if not chosen[other] then
				local cost = Cost(where[step], where[other])
				reach[other] = math.min(reach[other], cost)
				near[other] = near[other]
					or (
						other.kind == "trainer"
						and step.kind ~= "trainer"
						and step.hub ~= nil
						and step.hub == other.hub
					)
			end
		end
	end
	-- The planned mode chooses the story card's chapter first; the nearest mode picks purely by distance.
	if prefs.optimisedRoute == true and lead and where[lead] then
		Take(lead)
	end
	-- Explicit destinations reserve their place in the step budget; Order still places them by travel cost.
	for _, step in ipairs(pool) do
		if (step.chosenTrainer or step.chosenQuest) and not chosen[step] and #selected < Model.MAX_STEPS - 1 then
			Take(step)
		end
	end
	-- Each pick is the nearest step to the player or to any step already picked; Order then keeps the continents.
	while #selected < Model.MAX_STEPS do
		local best, bestKey
		for _, step in ipairs(pool) do
			if not chosen[step] and Open(step) then
				local key = PartyCost(player.party, step.quests, reach[step])
				if not best or key < bestKey or (key == bestKey and step.key < best.key) then
					best, bestKey = step, key
				end
			end
		end
		if not best then
			break
		end
		Take(best)
	end
	if join then
		join(selected)
	end
	for _, step in ipairs(selected) do
		if step.kind == "town" then
			Describe(data, log, player, step)
			Opens(data, player, completed, log, step)
		elseif step.kind == "trainer" then
			Describe(data, log, player, step)
		end
	end

	-- A turn-in across an ocean waits for the rest of that continent's steps, and says where it is.
	local away = {}
	for _, step in ipairs(selected) do
		local position = where[step]
		if
			HandInOnly(step)
			and origin
			and origin.known
			and position.known
			and position.continent ~= origin.continent
		then
			away[step] = true
			local name = (mapName and mapName(step.map)) or data.maps[step.map].name
			if name then
				step.reason = ns.L.HAND_IN_WHEN:format(name)
				step.detail = step.reason
			end
		end
	end
	-- The order starts from the player when some step is measurable from them, from the first pick otherwise.
	local start = selected[1] and where[selected[1]]
	for _, step in ipairs(selected) do
		if Cost(origin, where[step]) < UNKNOWN then
			start = origin
			break
		end
	end
	-- Each town's point is the place of its quest nearest the stop before it (the player, for the first): a real
	-- giver, never a centre, so Shortest Path takes the player to the nearest door of the town.
	local function Rank(step)
		return StopTier(data, log, player, step)
	end
	local steps, from =
		Order(
			selected,
			start,
			where,
			away,
			prefs.optimisedRoute == true,
			player.party,
			prefs.optimisedRoute ~= true and Rank or nil
		),
		start
	MarkHead(data, player, steps[1], State.heldHere, prefs.camps)
	for _, step in ipairs(steps) do
		if step.spots then
			TownPoint(data, step, from)
		elseif step.objectives then
			Enter(data, step, not step.here and from or nil)
		end
		Locate(data, step, mapName)
		from = Position(data, step, docks)
	end
	return steps
end

local SETTLE_SHARE = 0.15 -- a fresh order replaces the committed one only when it saves this share of the rest...
local SETTLE_YARDS = 200 -- ...and this many yards

-- Each step's identity in a card's committed order: its key, "<<" on a lap's visit back to hand in what it did, "<"
-- on another town visited only to hand in (the hand-ins split from a later lap's town), and "#n" on the nth step with
-- the same (Idents).
---@param step AGFStep|AGFAnchor
local function Ident(step)
	local only = step.pickups and #step.pickups == 0
	return step.key .. (only and (step.returns and "<<" or "<") or "")
end

---@param route AGFStep[]
---@return string[]
local function Idents(route)
	local idents, seen = {}, {}
	for index, step in ipairs(route) do
		local ident = Ident(step)
		seen[ident] = (seen[ident] or 0) + 1
		idents[index] = seen[ident] > 1 and ("%s#%d"):format(ident, seen[ident]) or ident
	end
	return idents
end

-- Each step's place in the committed order, by index, or nil for a new one: its identity's, and a town that hands in
-- and hands out at once takes the place of its committed hand-in-only visit when no step holds that, as the visit
-- split from its pickups by the last build is one again.
---@param route AGFStep[]
---@param rank table<string, integer>
---@return table<integer, number>
local function Ranks(route, rank)
	local idents, ranks, claimed = Idents(route), {}, {}
	for index, ident in ipairs(idents) do
		ranks[index], claimed[ident] = rank[ident], true
	end
	for index, step in ipairs(route) do
		-- A newly split hand-in stays before the combined visit's pickups, which need the freed log slots.
		if step.kind == "town" and not step.returns and #step.pickups == 0 and not ranks[index] and rank[step.key] then
			ranks[index] = rank[step.key] - 0.5
		end
		local back = step.kind == "town" and #step.handins > 0 and idents[index] == step.key and step.key .. "<"
		if back and rank[back] and not claimed[back] and rank[back] < (ranks[index] or math.huge) then
			ranks[index], claimed[back] = rank[back], true
		end
	end
	return ranks
end

-- The yards along `route` from `from`, else from its first stop.
---@param route AGFStep[]
---@param at fun(step: AGFStep): AGFPosition?
local function Length(route, from, at)
	local total, a, ra = 0, from, 0
	for index, step in ipairs(route) do
		local p, r = at(step), step.r or 0
		total = total + ((from or index > 1) and Gap(a, ra, p, r) or 0)
		a, ra = p, r
	end
	return total
end

-- The route in the card's committed order (docs/design.md §4.3), so a rebuild never shuffles what the player follows:
-- the steps the order holds keep their places, each new one goes where it adds the fewest yards after the head, and
-- the fresh order (after the same head) replaces it only when that saves SETTLE_SHARE of the rest and
-- SETTLE_YARDS. A route that shares no step with the order (its lap ended), or whose steps the order cannot hold, is
-- the fresh one. A new stop may precede the committed head when the route cannot keep it anywhere later.
---@param data AGFData
---@param route AGFStep[] the fresh route
---@param rank table<string, integer> each identity's place in the committed order
---@param holds fun(steps: AGFStep[], original: AGFStep[]): boolean checks the complete reorder
---@param keeps fun(steps: AGFStep[], original: AGFStep[]): boolean the same, for the committed order's pickups only
---@param at fun(step: AGFStep): AGFPosition?
---@param origin AGFPosition
---@return AGFStep[]
local function Stabilise(data, route, rank, holds, keeps, at, origin)
	local ranks, kept, fresh, place = Ranks(route, rank), {}, {}, {}
	for index, step in ipairs(route) do
		place[step] = ranks[index]
		table.insert(place[step] and kept or fresh, step)
	end
	if #kept == 0 then
		return route
	end
	table.sort(kept, function(a, b)
		return place[a] < place[b]
	end)
	-- A partial route need only respect dependencies between stops already inserted. A missing
	-- pickup may be the next fresh stop, including when its objective is in the committed head.
	local edges = #fresh > 0 and ns.Order.Dependencies(data, route) or {}
	local indexOf = {}
	for index, step in ipairs(route) do
		indexOf[step] = index
	end
	for _, step in ipairs(fresh) do
		local first, last, index = 1, #kept + 1, indexOf[step]
		for position, other in ipairs(kept) do
			local peer = indexOf[other]
			if edges[index][peer] then
				first = position + 1
			end
			if edges[peer][index] then
				last = math.min(last, position)
			end
		end
		if first > last then
			break
		end
		local best, bestAdded
		local p, r = at(step), step.r or 0
		for k = math.max(first, 2), last do
			local prev, nextStop = kept[k - 1], kept[k]
			local added = Gap(at(prev), prev.r or 0, p, r)
			if nextStop then
				local q, rn = at(nextStop), nextStop.r or 0
				added = added + Gap(p, r, q, rn) - Gap(at(prev), prev.r or 0, q, rn)
			end
			if not bestAdded or added < bestAdded - 1e-6 then
				best, bestAdded = k, added
			end
		end
		table.insert(kept, best or 1, step)
	end
	if #kept < #route or not holds(kept, route) then
		-- Keep the prior order with fresh stops at its end if that is a legal fallback.
		local fallback = {}
		for _, step in ipairs(kept) do
			if place[step] then
				fallback[#fallback + 1] = step
			end
		end
		for _, step in ipairs(fresh) do
			fallback[#fallback + 1] = step
		end
		if holds(fallback, route) then
			return fallback
		end
		-- No order carries all of the fresh route's pickups: the committed one wins over a pickup it never held.
		return keeps(fallback, route) and fallback or route
	end
	local head, alt = kept[1], { kept[1] }
	for _, step in ipairs(route) do
		alt[#alt + 1] = step ~= head and step or nil
	end
	alt = holds(alt, kept) and alt or route
	local from = alt[1] ~= head and origin or nil
	local was, now = Length(kept, from, at), Length(alt, from, at)
	if was - now >= math.max(SETTLE_SHARE * was, SETTLE_YARDS) and (alt ~= route or holds(alt, kept)) then
		return alt
	end
	return kept
end

-- Whether `where` stands in area `step`, `margin` yards past its edge: within one of its shapes, the data's objective
-- circles, or within the ring merged round them, so a broad area counts the ground between its objectives as reached.
---@param where {map: integer, x: number, y: number}
---@param step AGFStep
---@param margin number
---@param camps? boolean the step's other camps count too (Model.Spots, #187): only for the head, so a camp of a later
--- step the player passes on the way never makes it lead
---@return boolean
local function InArea(data, where, step, margin, camps)
	for _, shape in ipairs(camps and Model.Spots(step) or step.shapes or NONE) do
		local yards = Model.Yards(data, where, shape)
		if yards and yards <= shape.r + margin then
			return true
		end
	end
	-- The merged ring reaches past the shapes, so a broad area whose objectives are spread out counts the ground
	-- between them as reached; the ring is centred on the area's first shape, the radius Gather grew from it.
	local first, yards = step.shapes[1], nil
	if first then
		yards = Model.Yards(data, where, first)
	end
	return yards ~= nil and yards <= step.r + margin
end

-- Whether an area is open: it holds at least one objective the player can work on. A merged area stays open while
-- any objective is not the pickup the route still has to make (`step.planned`), so an in-progress quest does not lose
-- its area to a nearby quest the same step would hand out.
---@param step AGFStep
---@return boolean
local function Workable(step)
	if not step.planned then
		return true
	end
	for _, objective in ipairs(step.objectives or NONE) do
		if not step.planned[objective.id] then
			return true
		end
	end
	return false
end

-- A ready hand-in or a pickup this close to the player comes before the step the route heads for (docs/design.md
-- §4.1): it is a word away, and a step whose own target point is farther sends them the wrong way first. The named
-- length is about ten seconds on foot, so the detour to something beside them is no detour at all.
local NEAR_ACTION = 60 -- yards

-- Whether `step` is something the player can settle in a word: a ready hand-in, or a pickup. A visit back to hand in
-- the route's own work (`returns`) is not ready, and its hand-in waits for its objectives like any other.
---@param step AGFStep
---@param log table<integer, AGFLogQuest>
local function Beside(step, log)
	if step.kind == "turnin" then
		return true
	end
	if step.kind ~= "town" or step.returns then
		return false
	end
	if #(step.pickups or NONE) > 0 then
		return true
	end
	for _, id in ipairs(step.handins or NONE) do
		local entry = log[id]
		if entry and entry.complete then
			return true
		end
	end
	return false
end

-- How far `from` is from the word `step` is: a town's nearest giver with a pickup or a ready hand-in (its `spots`),
-- since the town's own point is its first giver, which can be another one across the town; any other step's point.
---@param step AGFStep
---@param log table<integer, AGFLogQuest>
---@param at fun(place: AGFStep|AGFPlace): AGFPosition?
local function WordCost(from, step, log, at)
	if step.kind ~= "town" then
		return Cost(from, at(step))
	end
	local best
	local function Try(id)
		local spot = step.spots[id]
		local cost = spot and Cost(from, at(spot))
		if cost and (not best or cost < best) then
			best = cost
		end
	end
	for _, id in ipairs(step.pickups or NONE) do
		Try(id)
	end
	for _, id in ipairs(step.handins or NONE) do
		local entry = log[id]
		if entry and entry.complete then
			Try(id)
		end
	end
	return best or Cost(from, at(step))
end

-- The step of `steps` beside `from` that goes first (docs/design.md §4.1), or nil: the nearest ready hand-in or
-- pickup within NEAR_ACTION yards, measured to the giver who has it (WordCost), while the head's own target point is
-- farther away. A step already at the head is not chosen, so a rebuild with nothing changed keeps the route and the
-- choice never thrashes.
---@param from? AGFPosition
---@param log table<integer, AGFLogQuest>
---@param steps AGFStep[]
---@param at fun(place: AGFStep|AGFPlace): AGFPosition?
---@return AGFStep?
function Model.NearAction(from, log, steps, at)
	local head = steps[1]
	if not (head and from and from.known) then
		return nil
	end
	local headCost = Cost(from, at(head))
	local best, bestCost
	for _, step in ipairs(steps) do
		if step ~= head and Beside(step, log) then
			local cost = WordCost(from, step, log, at)
			if cost <= NEAR_ACTION and cost < headCost and (not best or cost < bestCost) then
				best, bestCost = step, cost
			end
		end
	end
	return best
end

-- The open area the player stands in (docs/design.md §4.2): the head when it is one, else the first on the route.
-- An area is open while it holds an objective the player can work on; a merged-step pickup the route has yet to make
-- does not close it (Workable). While the head is an open area it is the only area that can lead, so walking into a
-- later area does not advance the route past objectives the player has not finished (a step advances only when its
-- state is satisfied). Inside is within one of its shapes or the ring round them (InArea); the area they stood in
-- (`held`, its key) lets go only past HERE_MARGIN more, so its edge never flickers. Standing at a spot "Next spot"
-- passed over (AtPassedSpot, `camps`) is not standing in it. Nil when they stand in none.
local HERE_MARGIN = 30
-- How much nearer a spot's edge must be before standing at it changes from a spot "Next spot" passed over to one it
-- didn't, or back: the area's "here" never flickers on the line between two spots.
local CAMP_SWITCH = 15

-- Whether `where` stands at a spot of area `step` that "Next spot" passed over (docs/design.md §2.8), so the area isn't
-- theirs to clear there and the arrow leads on (Model.Camp): the passed-over spot whose edge is nearest them is nearer
-- than every spot not passed over, by CAMP_SWITCH while the area is `held` here and less CAMP_SWITCH otherwise. False
-- with no spot passed over, or none left that isn't. An area's spots are close and their rings often overlap, so the
-- nearest edge says which one they are at, not a ring test.
---@param where {map: integer, x: number, y: number}
---@param step AGFStep
---@param passed? table<string, true> the spots passed over, by Model.SpotKey
---@param held boolean
---@return boolean
local function AtPassedSpot(data, where, step, passed, held)
	if not (passed and next(passed)) then
		return false
	end
	local passedEdge, freshEdge
	for _, spot in ipairs(Model.Spots(step)) do
		local yards = Model.Yards(data, where, spot)
		if yards then
			local edge = yards - spot.r
			if passed[Model.SpotKey(spot)] then
				passedEdge = math.min(passedEdge or edge, edge)
			else
				freshEdge = math.min(freshEdge or edge, edge)
			end
		end
	end
	if not (passedEdge and freshEdge) then
		return false
	end
	return freshEdge - passedEdge > (held and CAMP_SWITCH or -CAMP_SWITCH)
end
Model.AtPassedSpot = AtPassedSpot

---@param where? {map?: integer, x?: number, y?: number}
---@param steps AGFStep[]
---@param held? string
---@param camps? table<string, table<string, true>> the spots "Next spot" passed over, by area step key
---@return integer?
function Model.Here(data, where, steps, held, camps)
	if not ValidPlace(where) then
		return nil
	end
	---@cast where {map: integer, x: number, y: number}
	local head = steps[1]
	if
		head
		and not head.preview
		and (head.kind == "area" or (head.kind == "guide" and head.shapes and #head.shapes > 0))
		and Workable(head)
	then
		local mine = head.key == held
		return InArea(data, where, head, mine and HERE_MARGIN or 0, true)
				and not AtPassedSpot(data, where, head, camps and camps[head.key], mine)
				and 1
			or nil
	end
	for index, step in ipairs(steps) do
		if
			not step.preview
			and (step.kind == "area" or (step.kind == "guide" and step.shapes and #step.shapes > 0))
			and Workable(step)
			and InArea(data, where, step, step.key == held and HERE_MARGIN or 0)
			and not AtPassedSpot(data, where, step, camps and camps[step.key], step.key == held)
		then
			return index
		end
	end
	return nil
end

ns.Planner.Routing = {
	Build = Build,
	MarkHead = MarkHead,
	HandInOnly = HandInOnly,
	Ident = Ident,
	Idents = Idents,
	NearAction = Model.NearAction,
	Stabilise = Stabilise,
}
