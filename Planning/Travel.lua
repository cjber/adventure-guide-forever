---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end
local Model = ns.Model
local State = ns.Planner.State
local NONE = {}
local HasBit = ns.Model.HasBit
local ValidPlace = ns.Model.ValidPlace

local CLOSE = 0.03 * 0.03
-- The frame of a continent the world map does not place: its own world coordinates (Point).
local OWN = { x = 0, y = 0 }

local function Distance(a, b)
	if not ValidPlace(a) or a.map ~= b.map then
		return 1000000
	end
	return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2
end

-- One cost in yards, offline, so a rebuild never waits on travel maths (docs/design.md §4.1). A place goes into one
-- frame: its map's world rectangle, then its continent's place on the Azeroth map, so two steps an ocean apart still
-- get a distance. Across an ocean it runs through the player's side's boat or zeppelin docks, so the far side's step
-- nearest the landing is the one the route enters at. A continent the world map does not place (Zephras Isle) is
-- framed in its own world coordinates, where its zone maps and its taxi docks agree, so steps there are measured in
-- yards and its crossings stay measurable; two frames meet only through a dock.
local CROSSING = 10000 -- the wait and the sail, which the distance to and from the docks cannot see
local UNKNOWN = 1000000 -- no way to measure: dearer than any crossing, so it never ties by accident

-- A place's point in its frame, without a table: x, y, continent and whether the data frames it, plus whether that
-- frame is its continent's own rather than the Azeroth map's.
---@return number?, number, integer|string, boolean, boolean
local function Point(data, place)
	if not ValidPlace(place) then
		return nil, 0, "", false, false
	end
	local map = data.maps and data.maps[place.map]
	-- A map the data names but gives no world rectangle, or no continent to frame that rectangle on, has no frame at
	-- all: its places stay unplaced, as before a continent of its own could frame them.
	if not (map and map.cx and map.cy and map.sx and map.sy and map.continent) then
		return place.x, place.y, "map " .. place.map, false, false
	end
	local shift = data.continents and data.continents[map.continent]
	local island = shift == nil
	shift = shift or OWN
	return shift.x - map.cy + (place.x - 0.5) * map.sx,
		shift.y - map.cx + (place.y - 0.5) * map.sy,
		map.continent,
		true,
		island
end

---@return AGFPosition?
local function Position(data, place, docks)
	local x, y, continent, known, island = Point(data, place)
	if not x then
		return nil
	end
	return { x = x, y = y, continent = continent, known = known, island = island, docks = known and docks or nil }
end

-- Both directions of every crossing `side` may take, its docks in the frame Point gives their continents.
---@return AGFFrameCrossing[]
local function Docks(data, side)
	local kept = State.planDocks and State.planDocks.data == data and State.planDocks[side]
	if kept then
		return kept
	end
	local docks = {}
	local function Frame(dock)
		local shift = (data.continents and data.continents[dock.continent]) or OWN
		return { x = shift.x - dock.y, y = shift.y - dock.x }
	end
	for _, crossing in ipairs(data.crossings or NONE) do
		if HasBit(crossing.side, side) then
			local a, b = Frame(crossing.a), Frame(crossing.b)
			docks[#docks + 1] = { from = crossing.a.continent, to = crossing.b.continent, leave = a, land = b }
			docks[#docks + 1] = { from = crossing.b.continent, to = crossing.a.continent, leave = b, land = a }
		end
	end
	if State.planDocks and State.planDocks.data == data then
		State.planDocks[side] = docks
	end
	return docks
end

local function Yards(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

-- Yards between two places on one continent the data frames; nil when it cannot say (another continent, or a map
-- the data has no geometry for).
---@param a {map: integer, x: number, y: number}
---@param b {map: integer, x: number, y: number}
---@return number?
function Model.Yards(data, a, b)
	local ax, ay, here, aKnown = Point(data, a)
	local bx, by, there, bKnown = Point(data, b)
	if aKnown and bKnown and here == there then
		return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
	end
end

---@param a AGFPosition?
local function CostTo(a, bx, by, bContinent, bKnown, bIsland)
	if not (a and bx) or (a.continent ~= bContinent and not (a.known and bKnown)) then
		return UNKNOWN
	end
	if a.continent == bContinent then
		return math.sqrt((a.x - bx) ^ 2 + (a.y - by) ^ 2)
	end
	local best
	for _, dock in ipairs(a.docks or NONE) do
		if dock.from == a.continent and dock.to == bContinent then
			local via = Yards(a, dock.leave) + math.sqrt((dock.land.x - bx) ^ 2 + (dock.land.y - by) ^ 2)
			best = (best and best < via) and best or via
		end
	end
	if best then
		return CROSSING + best
	end
	-- No crossing for this side between them. A continent the world map does not place is reached and left only by a
	-- crossing, so its trip goes through a continent this side has docks to both ways: two crossings and the walks
	-- before, between and after them, all measured in the frame of the continent they stand on. With no such trip the
	-- place is out of reach from here: two crossings would be a guess, and a cheap one.
	if a.island or bIsland then
		local via
		local docks = a.docks or NONE
		for _, first in ipairs(docks) do
			if first.from == a.continent then
				local walked = Yards(a, first.leave)
				for _, second in ipairs(docks) do
					if second.from == first.to and second.to == bContinent then
						local route = walked
							+ Yards(first.land, second.leave)
							+ math.sqrt((second.land.x - bx) ^ 2 + (second.land.y - by) ^ 2)
						via = (via and via < route) and via or route
					end
				end
			end
		end
		return via and 2 * CROSSING + via or UNKNOWN
	end
	-- Between two continents the world map places: the straight line across the sea.
	return CROSSING + math.sqrt((a.x - bx) ^ 2 + (a.y - by) ^ 2)
end

---@param a AGFPosition?
---@param b AGFPosition?
local function Cost(a, b)
	if not b then
		return UNKNOWN
	end
	return CostTo(a, b.x, b.y, b.continent, b.known, b.island)
end

-- Whether the data frames both on different continents.
local function Oversea(data, a, b)
	local _, _, here, aKnown = Point(data, a)
	local _, _, there, bKnown = Point(data, b)
	return aKnown and bKnown and here ~= there
end

-- The continent the data frames `place` on; nil when it cannot say (an unknown position, an instance).
local function Continent(data, place)
	local _, _, continent, known = Point(data, place)
	return known and continent or nil
end

-- The cost between two stops: an area is entered at its ring, so both radii come off.
local function Gap(a, ra, b, rb)
	return math.max(0, Cost(a, b) - ra - rb)
end

ns.Planner.Travel = {
	CLOSE = CLOSE,
	CROSSING = CROSSING,
	Continent = Continent,
	Cost = Cost,
	CostTo = CostTo,
	Distance = Distance,
	Docks = Docks,
	Gap = Gap,
	Oversea = Oversea,
	Point = Point,
	Position = Position,
	UNKNOWN = UNKNOWN,
	Yards = Yards,
}
