---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end
local Model = ns.Model
local State = ns.Planner.State
local NONE = {}
local FinishRoute = ns.Planner.Decoration.FinishRoute
local Continent = ns.Planner.Travel.Continent

-- Follow the chosen journey, otherwise accepted quests or the first available journey.
-- A player choice this build lacks (its card ended, or combat's cheap rebuild dropped it) yields no steps: another
-- card's steps would guide the player to work they did not choose, while Guidance.Ended settles the choice on the
-- full build. A default suggestion does not count as a player choice or start guidance.
local function Route(journeys, prefs)
	local chosen, accepted
	for _, journey in ipairs(journeys) do
		chosen = journey.key == prefs.journey and journey or chosen
		accepted = journey.kind == "carry" and #journey.steps > 0 and journey or accepted
	end
	local route
	if prefs.journey then
		route = chosen
	else
		route = accepted or journeys[1]
	end
	return {
		journeys = journeys,
		journey = route and route.key,
		chosen = chosen ~= nil,
		steps = route and route.steps or {},
	}
end

---@param mapName? AGFMapName the client's (localised) name for a map; the data's English otherwise
---@param instanceName? fun(id: integer): string? the client's name for an instance Map.ID; the data's otherwise
---@param last? AGFRoute the route before, whose committed orders (`orders`) this one keeps to
---@param inputs? AGFPlanInputs what the player's order and skips ask of this build; none of them when nil
function Model.Plan(data, player, completed, log, prefs, mapName, instanceName, last, inputs)
	-- An ocean crossing or a loading screen into a different known zone invalidates the route's origin.
	-- Ordinary zone changes keep the commitment. Unknown positions defer the arrival to a later build.
	local was, here = last and last.continent or prefs.continent, Continent(data, player)
	local plannedMap, worldEntry = last and last.plannedMap, last and last.worldEntry
	local changedWorld = worldEntry and player.worldEntry and player.worldEntry > worldEntry
	local arrived = here ~= nil and was ~= nil and (here ~= was or (changedWorld and plannedMap ~= player.map))
	State.skippedSeen, State.committedOrders, State.planDocks, State.heldHere, State.camps, State.held =
		{}, {}, { data = data }, last and last.here, prefs.camps, not arrived and inputs and inputs.held or nil
	State.onOffer = {}
	-- The card the held step came from: the chosen journey's, else the default the last build showed.
	State.heldCard = prefs.journey or last and last.journey
	local forget = inputs and inputs.forget or NONE
	for key, order in pairs(not arrived and last and last.orders or NONE) do
		State.committedOrders[key] = not forget[key] and order or nil
		for id in pairs(order.offers or NONE) do
			State.onOffer[id] = true
		end
	end
	local lead = last and last.lead or prefs.lead
	local left = last and last.left or prefs.left
	local journeys, stranded = Model.Journeys(
		data,
		player,
		completed,
		log,
		prefs,
		mapName,
		instanceName,
		inputs and inputs.skippedQuests,
		lead,
		left,
		inputs and inputs.dungeonEntrances
	)
	local route = Route(journeys, prefs)
	local story = journeys[1]
	route.lead = story and story.kind == "story" and story.zone or nil
	route.left = lead and lead ~= route.lead and lead or left
	route.continent, route.arrived = here or was, arrived or nil
	route.plannedMap = here and player.map or plannedMap
	route.worldEntry = here and player.worldEntry or worldEntry
	route.skipped, State.skippedSeen, route.stranded = State.skippedSeen, nil, stranded or nil
	route.orders, State.committedOrders, State.planDocks, State.heldHere, State.camps, State.held =
		State.committedOrders, nil, nil, nil, nil, nil
	State.onOffer, State.heldCard = nil, nil
	FinishRoute(data, player, completed, log, route, last, prefs)
	return route
end

ns.Planner.Plan = {
	Route = Route,
}
