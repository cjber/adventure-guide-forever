---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end
-- The route as shown: one pass from a snapshot of the player to the steps the views draw. The planner's route
-- (Plan.lua and Refresh.lua, which read no client state), then the player's own order (docs/design.md §2.20) and
-- giver skips, all over the same player and log. Core.lua's rebuild is the one caller.
---@class AGFShown
local Shown = {}
ns.Shown = Shown

-- Journeys whose committed order the next full build lets go (Order.Reset), and whether that build also lets go
-- of the old route's held step (a fresh My tracked quests choice).
---@type table<string, true>
local forget = {}
local releaseHeld = false
local trackedRevision = 0

---@param journey string
---@param release? boolean let go of the held step on that build too
function Shown.Forget(journey, release)
	forget[journey] = true
	if release then
		releaseHeld = true
	end
end

-- Every explicit choice that enters or leaves My tracked quests bumps this, so a build that started under the old
-- choice cannot commit its steps or start its guidance.
function Shown.TrackedChoice()
	trackedRevision = trackedRevision + 1
end

---@return integer
function Shown.TrackedRevision()
	return trackedRevision
end

-- The player's saved order, merged into each card it names; the head's "you're here" and the card's hub line follow
-- the new first step.
---@param route AGFRoute
---@param input AGFShownInput
local function Reorder(route, input)
	local orders = input.prefs.customOrders
	if not orders or not next(orders) then
		return
	end
	local player = input.player
	for _, card in ipairs(route.journeys) do
		local keys = orders[card.key]
		if keys then
			card.steps = ns.Order.Merge(card.steps, keys, player.logMax, input.log, input.data)
			-- As the plan reckoned it: the area it held, and the spots "Next spot" passed over.
			local here = ns.Model.Here(input.data, player, card.steps, route.here, input.prefs.camps)
			for index, step in ipairs(card.steps) do
				step.here = index == 1 and here == 1 or nil
			end
			local first, camps = card.steps[1], input.prefs.camps
			if first and first.kind == "area" then
				ns.Model.PlaceCamp(input.data, player, first, camps and camps[first.key])
			end
			ns.Planner.Journeys.Summarise(card)
		end
		if route.journey == card.key then
			route.steps = card.steps
		end
	end
end

-- Move the tracker's held step to the head after planning or a combat refresh (docs/design.md §4.2).
-- The planner uses the key to suppress promotions based on where the player stands. The final visit keys are
-- available after visits merge. An arrival that invalidates the route's origin releases the hold, and the order check
-- preserves quest dependencies and log capacity.
---@param route AGFRoute
---@param input AGFShownInput
---@param held? string the held step this build uses; nil lets it go
local function Hold(route, input, held)
	if not held or route.arrived then
		return
	end
	local at
	for index, step in ipairs(route.steps) do
		if step.key == held then
			at = index
			break
		end
	end
	-- A step whose bag item runs out leads with its reason shown, ahead of the held one.
	if not (at and at > 1) or route.steps[1].hurry then
		return
	end
	local moved = { route.steps[at] }
	for index, step in ipairs(route.steps) do
		if index ~= at then
			moved[#moved + 1] = step
		end
	end
	if not ns.Order.Valid(moved, input.player.logMax, input.log, input.data) then
		return
	end
	route.steps = moved
	for _, card in ipairs(route.journeys) do
		if card.key == route.journey then
			card.steps = moved
		end
	end
	-- "You're here" follows the head: only the area it stands in counts, and the step that led before is no longer it.
	for _, step in ipairs(moved) do
		step.here = nil
	end
	local index = ns.Model.Here(input.data, input.player, moved, route.here, input.prefs.camps)
	if index == 1 then
		moved[1].here = true
	end
	route.here = moved[1].here and moved[1].key or nil
end

-- Planning and presentation use separate frames; only the finished route is committed by Core.
---@param input AGFShownInput
---@return AGFRoute shown what the views draw: the chosen journey's steps in the player's order
---@return AGFRoute full the same route: the next build's `last`
function Shown.Build(input)
	local Model = ns.Model
	local completed = input.completed
	---@type AGFPlanInputs
	local inputs = {
		skippedQuests = ns.Order.SkippedQuests(),
		dungeonEntrances = input.dungeonEntrances,
	}
	local full
	local held = input.held
	if input.repaint then
		full = Model.Repaint(input.data, input.log, input.last)
	elseif input.combat then
		full = Model.Refresh(
			input.data,
			input.player,
			completed,
			input.log,
			input.prefs,
			input.last,
			input.mapName,
			inputs
		)
	else
		inputs.forget, forget = forget, {}
		-- A fresh tracked choice starts from where the player stands, not from the head of the route it replaces.
		if releaseHeld then
			releaseHeld = false
			if input.prefs.journey == "tracked" then
				held = nil
			end
		end
		inputs.held = held
		full = Model.Plan(
			input.data,
			input.player,
			completed,
			input.log,
			input.prefs,
			input.mapName,
			input.instanceName,
			input.last,
			inputs
		)
		-- Synchronous callers never yield; a Lua 5.2-style host names the main thread too, and flags it.
		local co, main = coroutine.running()
		if co and not main then
			coroutine.yield("frame")
		end
	end
	if not input.repaint then
		Hold(full, input, held)
	end
	Reorder(full, input)
	if input.observe then
		input.observe(full)
	end
	return full, full
end
