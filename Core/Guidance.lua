---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end

--[[ The guidance lifecycle (docs/design.md §2.10, §4.2): choosing a journey, starting, stopping and restoring its
     route, following it as its steps change, and ending it. The cards, the tracker, the menus and the map's rings all
     come through here, so every route AGF starts runs on the chosen journey. This file alone writes prefs.guided
     (which journey's route AGF started) and prefs.waypoint (the native waypoint Go set); Integrations.lua is the seam
     to Shortest Path and the client's waypoint, and keeps nothing of its own. Core calls Guidance.Ended on each full
     build's commit and Guidance.RouteChanged ahead of every route listener. ]]

---@class AGFGuidanceModule : AGFGuidance
local Guidance = {}
ns.Guidance = Guidance

local Integrations = ns.Integrations

-- Go and Stop run from the footer, the step menu and the tracker; each tells these so the footer's Stop follows.
---@type fun()[]
local listeners = {}

---@param fn fun()
function Guidance.OnChange(fn)
	listeners[#listeners + 1] = fn
end

-- What the listeners read of guidance (CurrentStep, Guided, Owns, Status, another journey a click would replace) as
-- one string, and its value when they were
-- last told: a look that changed none of it tells no one (#836).
---@type string?
local told
---@return string
local function View()
	local step, prefs = Guidance.CurrentStep(), ns.Prefs()
	local handed = {}
	for index, each in ipairs(Guidance.Guided()) do
		handed[index] = each.key or ""
	end
	-- Owns forgets a waypoint that no longer matches, so the waypoint is read after it.
	local owns = tostring(Guidance.Owns())
	local waypoint = prefs.waypoint
	return table.concat({
		step and step.key or "",
		tostring(Integrations.Guiding() and Integrations.CurrentStop() or ""),
		table.concat(handed, ","),
		owns,
		tostring(Guidance.Status() or ""),
		tostring(prefs.guided or ""),
		tostring(Integrations.ReplacesJourney()),
		waypoint and ("%s:%s:%s"):format(waypoint.map, waypoint.x, waypoint.y) or "",
	}, "|")
end

local function Notify()
	told = View()
	for _, fn in ipairs(listeners) do
		fn()
	end
end

-- What the last Go handed Shortest Path, which may no longer be the chosen journey's steps.
---@type (AGFStep|AGFGiver)[]
local guided = {}
-- A full build of the followed journey planned from a new arrival since `guided` was sent: that stop is set aside.
local landed = false
-- Shortest Path held our journey at the last look, and it ended at its last stop since.
local ours, arrived = false, false
-- A quest was handed in since the last full build: a chosen journey that ends there was completed, not abandoned.
local turnedIn = false
-- A start waiting for the rebuild that has the chosen journey's steps, or for combat's end. Shortest Path refuses every
-- route in combat, and the rebuild PLAYER_REGEN_ENABLED brings (Core's afterCombat) runs it.
local pendingStart = false
-- The player pressed Stop: the prefs keep it per character, so a journey the autoStart (below) would otherwise start
-- itself stays off after a /reload too, until they choose one again.

-- QUEST_TURNED_IN, from State.lua: latched for the ending below, then the chapter-end fanfare.
---@param questID integer
function ns.TurnedIn(questID)
	turnedIn = true
	if ns.OnTurnIn then
		ns.OnTurnIn(questID)
	end
end

-- Keep the reached stops as the arrival record so the next look only extends guidance to new steps.
---@param steps (AGFStep|AGFGiver)[]
local function FinishAtDestination(steps)
	guided, ours, arrived, landed = steps, false, true, false
	ns.Prefs().paused = nil
	Integrations.Drop()
	ns.Pins.Refresh()
	Notify()
end

---@param steps (AGFStep|AGFGiver)[]
---@param hold? boolean
---@return boolean
local function Send(steps, hold)
	if ns.Setting("informationOnly") then
		return false
	end
	if steps[1] and steps[1].preview then
		return false
	end
	if steps[1] and steps[1].rxpIndex then
		steps = { steps[1] }
	end
	if #steps == 1 and not UnitOnTaxi("player") and Integrations.AtDestination(steps[1], hold) then
		FinishAtDestination(steps)
		return true
	end
	if not Integrations.Hand(steps, hold) then
		return false
	end
	guided, ours, arrived, landed = steps, true, false, false
	ns.Prefs().paused = nil
	ns.Pins.Refresh()
	Notify()
	return true
end

-- True when the guidance handed to Shortest Path no longer matches the journey (docs/design.md §2.10): a stop it has
-- yet to reach has left the steps (a town emptied, a step skipped, a quest abandoned or grey), step 1 is neither the
-- stop it heads for nor the one it just reached (the player was taken elsewhere, or a new chapter opens at another
-- town), or step 1's point has moved `far` or its objective text changed. Later stops reordering alone is not stale.
---@param handed AGFStep[] what was last handed, in order
---@param index integer the stop Shortest Path heads for (CurrentStop)
---@param steps AGFStep[] the chosen journey's steps now
---@param far fun(a: AGFStep, b: AGFStep): boolean
---@return boolean
function Guidance.Stale(handed, index, steps, far)
	local keys = {}
	for _, step in ipairs(steps) do
		keys[step.key] = true
	end
	for stop = index, #handed do
		if not keys[handed[stop].key] then
			return true
		end
	end
	local first, current, previous = steps[1], handed[index], handed[index - 1]
	if not first then
		return false
	end
	if current and first.key == current.key then
		return far(first, current) or first.title ~= current.title
	end
	-- The town just reached, where Shortest Path has already moved on: sending it again would arrive at once.
	return not (previous and first.key == previous.key)
end

---@param a AGFStep
---@param b AGFStep
---@return boolean
local function Far(a, b)
	return a.map ~= b.map or a.x ~= b.x or a.y ~= b.y or a.z ~= b.z
end

-- The stops handed from `index` on are still in the order the route has them. A stop that left was caught by Stale
-- already, and one added ahead of them (a pickup the player made) is not a reorder: only a stop moving past another
-- counts.
---@param handed AGFStep[]
---@param index integer
---@param steps AGFStep[]
---@return boolean
local function InOrder(handed, index, steps)
	local at = {}
	for position, step in ipairs(steps) do
		at[step.key] = position
	end
	local last = 0
	for stop = index, #handed do
		local position = at[handed[stop].key]
		if not position or position < last then
			return false
		end
		last = position
	end
	return true
end

-- The stops Shortest Path walks, while it guides; empty otherwise.
---@return (AGFStep|AGFGiver)[]
function Guidance.Guided()
	return Integrations.Guiding() and guided or {}
end

-- Core's commit of a build that planned from a new arrival (route.arrived, docs/design.md §4.2), ahead of saving the
-- held step: a followed journey's route head leads, not the stop sent before it, until Follow sends again or finds that
-- route stands. A one-off Go or Show on Map is never followed, so its stop keeps answering.
function Guidance.Landed()
	local prefs = ns.Prefs()
	landed = prefs.guided ~= nil and prefs.guided == prefs.journey
end

-- Resolve the exact stop handed to SPF, including a route which starts after an occupied objective area.
-- Standing in the head area pins the tracker to it until its objectives are done, whatever its own stop index has
-- advanced to: a step advances only when its state is satisfied (docs/design.md §4.2). `route` reads a given route
-- (Core's build reads the committed one without asking for another build); nil reads the current one.
---@param route? AGFRoute
---@return AGFStep?
function Guidance.CurrentStep(route)
	route = route or ns.Route()
	local head = route.steps[1]
	if head and head.here then
		return head
	end
	local index = not landed and Integrations.Guiding() and Integrations.CurrentStop()
	local sent = index and guided[index]
	if sent and (not (sent.key and sent.kind) or ns.Prefs().skipped[sent.key]) then
		return nil
	end
	if sent then
		---@cast sent AGFStep
		return (ns.Model.MatchHeld(ns.Model.Hold(sent), route.steps))
	end
	return route.steps[1]
end

-- With Shortest Path, the step and every step after it become one numbered journey. When it declines (it returns
-- false when it cannot plan the route) or is absent, the native waypoint takes the step instead, so Go always
-- leaves a destination on any map the client allows one on. True when something now guides the player. A wanderer
-- is never guided: nothing is set, and nothing is said.
---@param step AGFStep|AGFGiver
---@param follow? boolean the chosen journey will replace held quest stops when progress changes
---@return boolean
function Guidance.Navigate(step, follow)
	if ns.Setting("informationOnly") or ns.Setting("wanderer") or step.preview or not ns.Model.ValidPlace(step) then
		return false
	end
	local routed = Integrations.Provider() ~= nil
	-- Shortest Path refuses every route in combat, which is no sign it cannot plan this one: a journey an earlier Go
	-- started keeps guiding, and without one the waypoint takes the step as for any refusal.
	if routed and InCombatLockdown() then
		if Integrations.CurrentStop() ~= nil then
			return false
		end
		routed = false
	end
	if routed then
		local steps, found = {}, false
		for _, each in ipairs(ns.Route().steps) do
			found = found or each == step
			steps[#steps + 1] = found and each or nil
		end
		-- Whatever this guides, ns.StartRoute says whether it is the chosen journey's.
		ns.Prefs().guided = nil
		if Send(found and steps or { step }, follow and found) then
			return true
		end
	end
	if not Integrations.CanWaypoint(step.map) then
		-- The red line the world map shows when a pin can't go on a map, so Go never fails silently. Any journey an
		-- earlier Go started keeps guiding: a failed Go changes nothing.
		UIErrorsFrame:AddExternalErrorMessage(ns.L.NO_WAYPOINT)
		return false
	end
	-- A refusal leaves the journey an earlier Go started drawn; the waypoint below replaces it.
	if routed and Integrations.Drop() then
		ns.Pins.Refresh()
	end
	Integrations.SetWaypoint(step, true)
	-- Saved per character, so Stop still knows the waypoint as ours after a /reload.
	ns.Prefs().waypoint, ns.Prefs().guided = { map = step.map, x = step.x, y = step.y }, nil
	Notify()
	return true
end

-- Information mode's click: Questie's own icons for the stop's logged quests when it can show them, else AGF's own pin
-- reveal. Never a route, a waypoint or a queued start. Returns true when the Questie reveal was scheduled.
---@param step AGFStep|AGFGiver
---@return boolean
function Guidance.Reveal(step)
	if ns.Setting("wanderer") or not ns.Model.ValidPlace(step) then
		return false
	end
	local quests = {}
	if step.kind then
		---@cast step AGFStep
		for _, questID in ipairs(ns.LogQuests(step)) do
			quests[#quests + 1] = questID
		end
	else
		local log = ns.State.Log()
		for _, questID in ipairs(step.quests or {}) do
			if log[questID] then
				quests[#quests + 1] = questID
			end
		end
	end
	local reveal = ns.QuestieReveal
	if
		reveal
		and type(reveal.Show) == "function"
		and reveal.Show(step, quests, step.objectives, function()
			ns.Pins.Reveal(step)
		end)
	then
		return true
	end
	ns.Pins.Reveal(step)
	return false
end

-- Explicit place buttons reveal their destination; automatic route maintenance never opens a panel.
---@param step AGFStep|AGFGiver
---@return boolean
function Guidance.ShowOnMap(step)
	if ns.Setting("wanderer") or not ns.Model.ValidPlace(step) then
		return false
	end
	if ns.Setting("informationOnly") then
		Guidance.Reveal(step)
		return false
	end
	local routed = Guidance.Navigate(step)
	ns.Pins.Reveal(step)
	return routed
end

-- The native waypoint is ours while it is still where Go put it and focused, or while Naowh Journeys guides the player
-- there (its journey can be on a flight or a portal, so the focus is Naowh's to set). Moving, clearing or unfocusing
-- the plain waypoint yields navigation to the player or another addon, and the saved one is forgotten.
---@return boolean
local function OwnsWaypoint()
	local prefs = ns.Prefs()
	local same = Integrations.YieldedAt(prefs.waypoint)
		or (Integrations.WaypointAt(prefs.waypoint) and C_SuperTrack.IsSuperTrackingUserWaypoint())
	if not same then
		prefs.waypoint = nil
	end
	return same
end

-- Go's guidance is still running: our Shortest Path journey (guided or held), or the waypoint Go set.
---@return boolean
function Guidance.Owns()
	return OwnsWaypoint() or Integrations.CurrentStop() ~= nil
end

-- Ends only what Go started: Shortest Path's journey by our name, and the native waypoint only while it is ours.
local function CancelRoute()
	ns.Prefs().guided, ns.Prefs().paused, ours, arrived = nil, nil, false, false
	-- The step the tracker held went with the route it led (docs/design.md §4.2).
	ns.Prefs().heldStep = nil
	if Integrations.Drop() then
		ns.Pins.Refresh()
	end
	if OwnsWaypoint() then
		Integrations.ClearWaypoint(ns.Prefs().waypoint)
		ns.Prefs().waypoint = nil
	end
end

-- Stop: ends only what Go started. Shortest Path's journey by our name, and the native waypoint only while it is ours.
function Guidance.Cancel()
	CancelRoute()
	Notify()
end

-- The API's Pause: stops the chosen journey's route but keeps the choice, in the same paused state a route cleared in
-- Shortest Path leaves (Paused), so its card and the tracker title resume it. False when nothing is chosen.
---@return boolean
function Guidance.Pause()
	ns.QuestieOptions.CancelRequest()
	local route = ns.Route()
	if not route.chosen then
		return false
	end
	local key = route.journey
	CancelRoute()
	ns.Prefs().paused = key
	Notify()
	return true
end

-- A plan without the chosen journey, right after a turn-in Questie has yet to report, is no verdict: the plan may lack
-- the chain's next quest only because Questie's policy is a step behind the client. Ended and StopUnchosen both wait
-- for the plan Questie's update brings; a plan that has the chosen journey settles the wait.
---@param route AGFRoute
---@return boolean
local function Undecided(route)
	if route.chosen then
		ns.State.ProviderSettled()
		return false
	end
	return ns.State.ProviderPending()
end

-- Our journey ended since the last look (docs/design.md §2.10): arriving keeps the choice's guidance, so new steps
-- extend it; the player clearing it or another journey replacing it forgets it, so nothing sends it again. Our own
-- Cancel already forgot it.
local function Watch()
	local now = Integrations.CurrentStop() ~= nil
	if ours and not now then
		local reason = Integrations.EndReason(guided[#guided])
		if reason == "arrived" then
			arrived = true
		elseif reason == "cleared" or reason == "replaced" then
			local prefs = ns.Prefs()
			prefs.paused, prefs.guided, prefs.heldStep = prefs.guided, nil, nil
		end
		ns.Pins.Refresh()
	end
	ours = now
end

-- A step the route has that Shortest Path was never handed: arrived, the journey goes on.
---@param steps AGFStep[]
---@return boolean
local function Unhanded(steps)
	local handed = {}
	for _, step in ipairs(guided) do
		handed[step.key] = true
	end
	for _, step in ipairs(steps) do
		if not handed[step.key] then
			return true
		end
	end
	return false
end

-- Guidance follows the chosen journey (docs/design.md §2.10): on each rebuild, and on the frame after Shortest Path's
-- Subscribe callback (its super-tracking events for an older one), a route AGF started for the chosen journey that no
-- longer matches its steps is sent again, at most once, and one that arrived goes on to steps it was never handed.
-- Never in combat (Shortest Path refuses), in the air, where the player's position is unknown (at sea, in an
-- instance), or once it no longer guides.
local function Follow()
	if ns.Setting("informationOnly") then
		return
	end
	local spf, route, prefs = Integrations.Provider() ~= nil, ns.Route(), ns.Prefs()
	if spf then
		Watch()
	end
	if not (route.chosen and prefs.guided == route.journey and ns.State.Player().map) then
		return
	elseif InCombatLockdown() or UnitOnTaxi("player") or ns.Polestar.Active() then
		return
	end
	local first, saved = route.steps[1], prefs.waypoint
	-- The native waypoint Go set for the chosen journey moves to its new step 1, quietly: where the client allows no
	-- pin it stays, with no error line, since the player asked for nothing just now.
	if first and saved and OwnsWaypoint() then
		local moved = first.map ~= saved.map
			or math.abs(first.x - saved.x) >= 1e-4
			or math.abs(first.y - saved.y) >= 1e-4
		if moved and Integrations.CanWaypoint(first.map) then
			Integrations.SetWaypoint(first)
			prefs.waypoint = { map = first.map, x = first.x, y = first.y }
			Notify()
		end
		return
	end
	if not spf then
		return
	end
	if first and first.rxpIndex and not ns.Model.ValidPlace(first) then
		Integrations.Drop()
		guided, ours, landed = {}, false, false
		return
	end
	local index = Integrations.CurrentStop()
	if index then
		-- A town's arrow moves to the giver nearest the player as they walk (docs/design.md §2.10): that point alone is
		-- decoration, not a different route, so it does not restart the stops Shortest Path already walks. An area's
		-- point is the stop itself, and a route with nothing after its head has no stop to reorder, so both still send.
		local ordered = #guided > index and InOrder(guided --[[@as AGFStep[] ]], index, route.steps)
		---@param a AGFStep
		---@param b AGFStep
		---@return boolean
		local function FarHeaded(a, b)
			return not (ordered and a.kind == "town" and b.kind == "town") and Far(a, b)
		end
		if not Integrations.Guiding() then
			return
		end
		local final = route.steps[#route.steps]
		if
			index == #guided
			and final
			and final.key == guided[index].key
			and Integrations.AtDestination(final, true)
		then
			FinishAtDestination(guided)
		elseif
			Guidance.Stale(guided --[[@as AGFStep[] ]], index, route.steps, FarHeaded)
		then
			Send(route.steps, true)
		else
			-- The sent route stands, after an arrival too: the tracker follows its stops again (Guidance.Landed).
			landed = false
		end
	elseif first and first.rxpIndex and ns.Model.ValidPlace(first) then
		Send({ first }, true)
	elseif arrived and Unhanded(route.steps) then
		Send(route.steps, true)
	end
end

-- Shortest Path ending our journey and the player clearing or moving the waypoint. A Shortest Path with Subscribe says
-- itself when its guidance changes, on the next frame, so from login only the client's waypoint event is watched;
-- an older one is noticed through the super-tracking events it registers, handled on the next frame once its own
-- handler has run. Either way with the guide open or closed.
-- Look again: follow the chosen journey, then tell the views when what they read changed. Shortest Path's callback
-- and the super-tracking events come on most quest events, which mostly change nothing here (#836).
local function Look()
	Follow()
	if View() ~= told then
		Notify()
	end
end
local events, eventPending = CreateFrame("Frame"), false
events:RegisterEvent("SUPER_TRACKING_CHANGED")
events:RegisterEvent("USER_WAYPOINT_UPDATED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		if Integrations.Subscribe(function()
			ns.core.SafeCall("spf subscriber", Look)
		end) then
			events:UnregisterEvent("SUPER_TRACKING_CHANGED")
		end
		return
	end
	if not eventPending then
		eventPending = true
		C_Timer.After(0, function()
			eventPending = false
			Look()
		end)
	end
end)

-- Our journey reached its last stop, and nothing was handed since.
---@return boolean
local function Arrived()
	return arrived and not Integrations.Guiding()
end

-- The chosen journey's key a filter hides (Quests, Dungeons or Battlegrounds off in the cog): the player's own toggle
-- can bring it back, so the choice is kept. With no next zone Dungeons hides nothing, so a dungeon that
-- went ended.
---@param key string
---@param prefs AGFPrefs
---@param route AGFRoute
---@return boolean
local function Filtered(key, prefs, route)
	return (key:find("^dungeon:") ~= nil and not prefs.dungeons and not route.stranded)
		or ((key:find("^zone:") ~= nil or key:find("^chain:") ~= nil or key == "calling") and not prefs.quests)
		or (key:find("^battleground:") ~= nil and not prefs.battlegrounds)
end

-- A chosen journey the full build no longer has ends (docs/design.md §2.10): its route stops, and the choice is
-- cleared, so the cards are whole again; after a turn-in the tracker says it is complete. A filter keeps the key but
-- stops the route. Judged only on full builds (Core's commit, out of combat): combat's cheap one keeps the last
-- journeys.
---@param route AGFRoute
function Guidance.Ended(route)
	local prefs, completed = ns.Prefs(), turnedIn
	if ns.RouteStale() or Undecided(route) then
		return
	end
	turnedIn = false
	-- QuestieSource starts after the first login events. Until it has settled, the empty/log-only route is
	-- provisional; clearing a saved story here would make a reload lose the player's choice before Questie loads.
	if ns.QuestieBuilding() then
		return
	end
	local key = prefs.journey
	-- A RestedXP guide it has yet to load (#368): the choice and its route wait for it.
	if not key or route.chosen or ns.RestedXP.Awaits(key) then
		return
	end
	-- A zone story that ended after a turn-in moves to the next zone card (the planner's order, the lead first),
	-- never the one just finished and never one the player hid (#400). Its route starts when the finished one was
	-- guided. Other journey kinds still clear.
	local nextKey, nextTitle
	if not Filtered(key, prefs, route) then
		if completed and key:find("^zone:") and ns.Setting("autoNextZone") and not ns.Setting("informationOnly") then
			for _, journey in ipairs(route.journeys or {}) do
				if journey.key ~= key and journey.key:find("^zone:") and not prefs.notInterested[journey.key] then
					nextKey, nextTitle = journey.key, journey.title
					break
				end
			end
		end
		if nextKey then
			ns.Choose(nextKey, prefs.guided == key)
		else
			prefs.journey, prefs.heldStep, prefs.paused, pendingStart = nil, nil, nil, false
			-- The Turn-ins card has no hand-in left: end it the way the player's Stop does, so neither the tracker's
			-- first-card step nor autoStart on the next /reload sends them after unfinished work (#1012).
			if key == "turnins" then
				prefs.autoStartBlocked = true
			end
			-- This build was planned with the ended card still chosen, so it borrows no steps (#1012): the next build
			-- offers the default card again.
			C_Timer.After(0, ns.Invalidate)
		end
		if completed and ns.OnJourneyComplete then
			ns.OnJourneyComplete(nextTitle)
		end
	end
	if not nextKey and (prefs.guided == key or key == "turnins") then
		Guidance.Cancel()
	end
end

-- Chooses `key`, or none. With `start` its route starts on the rebuild that has its steps. Leaving the journey whose
-- route AGF started stops that route, unless the new choice's start replaces it; never anyone else's.
---@param key? string
---@param start? boolean
function ns.Choose(key, start)
	ns.QuestieOptions.CancelRequest()
	local prefs = ns.Prefs()
	local was = prefs.guided
	-- A different journey is a different route, so no step of the old one is held (docs/design.md §4.2). A fresh
	-- My tracked quests choice also orders afresh from where the player stands: its preview's automatic order was
	-- never the player's choice (the player's own order is merged after planning and stays).
	if prefs.journey ~= key then
		prefs.heldStep = nil
		if (prefs.journey == "tracked") ~= (key == "tracked") then
			ns.Shown.QuestChoice()
		end
		if key == "tracked" then
			ns.Shown.Forget(key, true)
		end
	end
	-- A pause belongs to the journey it stopped: choosing another forgets it, so it is not kept across /reload (#878).
	if prefs.paused ~= key then
		prefs.paused = nil
	end
	prefs.journey = key
	-- Choosing a journey, after Stop or any other time, asks for one to run again.
	if key ~= nil then
		prefs.autoStartBlocked = nil
	end
	-- A wanderer's choice starts nothing (StartRoute), so nothing waits for combat's end either.
	pendingStart = key ~= nil and start == true and not ns.Setting("wanderer") and not ns.Setting("informationOnly")
	if was and was ~= key and not pendingStart then
		Guidance.Cancel()
	end
	ns.Invalidate()
end

-- Guidance along the chosen journey from `step`, its first by default. With none chosen, the route's own journey (the
-- first card) is chosen first. With Shortest Path loaded a start in combat waits for
-- combat's end. True when something now guides the player, or the start waits.
---@param step? AGFStep
---@return boolean
function ns.StartRoute(step)
	if ns.Setting("informationOnly") then
		pendingStart = false
		return false
	end
	local route, prefs = ns.Route(), ns.Prefs()
	if step and step.preview then
		return false
	end
	if not route.journey then
		return false
	end
	-- Go is choosing a journey too, so a Stop before it no longer keeps the route off.
	prefs.autoStartBlocked = nil
	if not route.chosen then
		if route.journey == "tracked" then
			prefs.heldStep = nil
			ns.Shown.QuestChoice()
			ns.Shown.Forget(route.journey, true)
		end
		prefs.journey = route.journey
		ns.Invalidate()
	end
	-- A wanderer chooses the journey and sets off on foot: nothing to start, now or after combat.
	if ns.Setting("wanderer") then
		pendingStart = false
		return false
	elseif InCombatLockdown() and Integrations.Provider() then
		pendingStart = true
		return true
	end
	pendingStart = false
	step = step or route.steps[1]
	if step and step.rxpIndex and not ns.Model.ValidPlace(step) then
		prefs.guided = route.journey
		ns.Polestar.TakeOver()
		return true
	end
	if step and Guidance.Navigate(step, true) then
		prefs.guided = route.journey
		-- A route started while Polestar guides is the player taking over (Polestar.lua).
		ns.Polestar.TakeOver()
		return true
	end
	return false
end

-- Polestar started guiding (Polestar.lua): a start waiting for combat's end is dropped, and only what Go started stops.
function Guidance.StepAside()
	pendingStart = false
	if Guidance.Owns() then
		Guidance.Cancel()
	end
end

-- `key`'s route runs now: it is the chosen card, its route is ours and nothing paused it.
---@param key string
---@return boolean
function Guidance.Running(key)
	local route = ns.Route()
	return route.chosen
		and route.journey == key
		and Guidance.Status() ~= "paused"
		and ns.Prefs().guided == key
		and Guidance.Owns()
end

-- The guide's Start on a card: choose it and start its route on the rebuild that has its steps, or start the chosen
-- card's route when it is not running (paused, or never started). True when that is under way or already running;
-- false when the chosen card's route could not start. A wanderer's choice starts nothing, as everywhere.
---@param key string
---@return boolean
function ns.StartJourney(key)
	if ns.Setting("informationOnly") then
		return false
	end
	local route = ns.Route()
	if not route.chosen or route.journey ~= key then
		ns.Choose(key, true)
		return true
	end
	return Guidance.Running(key) or ns.StartRoute()
end

-- The player's Stop, from the footer or a step's menu: what the back arrow does while it runs, so no journey is left
-- chosen with nothing to resume it.
function ns.Stop()
	ns.Prefs().autoStartBlocked = true
	Guidance.Cancel()
	ns.Choose(nil)
end

-- The player reordered the chosen journey's steps: the route AGF runs for it starts again from its new first step,
-- on the frame after the rebuild the reorder asked for.
function Guidance.Reroute()
	if ns.Setting("informationOnly") then
		return
	end
	if ns.Prefs().guided == ns.Prefs().journey and Guidance.Owns() then
		C_Timer.After(0, function()
			ns.StartRoute()
		end)
	end
end

-- The route AGF started for the chosen journey stopped without the player's Stop: cleared in Shortest Path, replaced
-- by another journey, refused after a /reload, or its waypoint moved. Its first step has a place (a RestedXP step
-- without one waits for RestedXP, with nothing to resume), nothing of ours guides it and no start is on its way, so
-- its card and the tracker title resume it rather than clear the choice. A route that arrived at its last stop is
-- done, not paused.
---@return boolean
local function Paused()
	local route = ns.Route()
	local key = route.journey
	return route.chosen
		and not ns.Setting("informationOnly")
		and (ns.Prefs().guided == key or ns.Prefs().paused == key)
		and ns.Model.ValidPlace(route.steps[1]) == true
		and ns.Setting("titleStartsRoute") == true
		and not pendingStart
		and not Guidance.Owns()
		and not Arrived()
end

-- Where the chosen journey's guidance stands, when it is not simply running or absent: "queued" while a start waits
-- for combat's end, "paused" while its route stopped without the player's Stop (its card, the tracker title and Show
-- on Map resume it), "arrived" once it reached its last stop with nothing handed since. Whether anything of ours guides
-- at all is Guidance.Owns.
---@return AGFGuidanceStatus?
function Guidance.Status()
	if pendingStart and InCombatLockdown() then
		return "queued"
	elseif Paused() then
		return "paused"
	elseif Arrived() then
		return "arrived"
	end
end

-- A start waiting for the chosen journey's rebuild or combat's end runs. Empty routes stop their guidance.
local function StartWaiting()
	local route = ns.Route()
	if route.chosen and #route.steps == 0 and ns.Prefs().guided == route.journey and Guidance.Owns() then
		Guidance.Cancel()
	end
	if pendingStart and not InCombatLockdown() and ns.Route().chosen then
		ns.StartRoute()
	end
end

-- No journey chosen draws nothing (docs/design.md §2.10): however the choice went (a click, Not interested, Stop, the
-- journey ending or leaving the cards), what AGF guides stops with it. Only ours: Cancel ends Shortest Path's journey
-- by our name and the waypoint only while it sits where Go put it. Judged on full builds, as Ended is: combat's cheap
-- one can drop a card it will bring back.
local wasChosen = false
local function StopUnchosen()
	if InCombatLockdown() then
		return
	end
	-- A RestedXP guide between two loads is still chosen (#368).
	local route = ns.Route()
	if Undecided(route) then
		return
	end
	local chosen = route.chosen or ns.RestedXP.Awaits(ns.Prefs().journey)
	if wasChosen and not chosen and Guidance.Owns() then
		Guidance.Cancel()
	end
	wasChosen = chosen
end

-- Shortest Path's journeys end with the session, so a /reload or login brings back the route AGF had started for the
-- chosen journey (prefs.guided), once, on the first full build that has its steps. With autoStart (default on) a
-- journey the player has not started yet is started too, so the map route is drawn without a click. Never over someone
-- else's journey, never for a wanderer, and never once the player cleared the route themselves. The native waypoint
-- needs nothing: the client keeps it.
local restoring = true
local function Restore()
	if not restoring or InCombatLockdown() or not ns.State.Ready() or ns.QuestieBuilding() then
		return
	end
	-- Information mode restores and starts nothing, and the guidance saved before it was turned on goes, so no later
	-- build or another character brings back a route the player asked not to have. Cancel is ownership-safe: it drops
	-- only AGF's Shortest Path journey and clears the client waypoint only while it still sits where Go left it.
	if ns.Setting("informationOnly") then
		restoring, pendingStart = false, false
		Guidance.Cancel()
		return
	end
	-- Polestar guides: nothing comes back or starts itself until it stops or the player takes over (Polestar.lua).
	if ns.Polestar.Active() then
		return
	end
	local prefs, route = ns.Prefs(), ns.Route()
	-- The chosen RestedXP guide has yet to load (#368), or Questie has yet to hear of a hand-in: wait, rather than start
	-- another journey over the chosen one or give up on it.
	if ns.RestedXP.Awaits(prefs.journey) or Undecided(route) then
		return
	end
	-- Someone (this addon or the player) already holds the route: leave it be.
	if Guidance.Owns() then
		restoring = false
		return
	end
	-- The route AGF had started for the chosen journey comes back, as it was started. Never the waypoint: the client
	-- kept any that was ours.
	if prefs.guided and route.chosen and route.journey == prefs.guided then
		local first = route.steps[1]
		if not Integrations.Provider() or Integrations.ReplacesJourney() then
			restoring, prefs.guided = false, nil
		elseif first and first.rxpIndex and not ns.Model.ValidPlace(first) then
			restoring = false
		elseif not ns.Setting("wanderer") and Send(route.steps, true) then
			restoring = false
		end
		return
	end
	-- Nothing to restore: start the offered journey, unless the player set off on foot, cleared this route, or nothing
	-- can guide it (no Shortest Path, so no route line anyway).
	restoring = false
	if
		ns.Setting("autoStart")
		and not prefs.autoStartBlocked
		and route.journey
		and not ns.Setting("wanderer")
		and prefs.paused ~= route.journey
		and Integrations.Provider()
	then
		ns.StartRoute()
	end
end

-- Information mode came or went (Core's SetSetting). Entering cancels only what AGF guides and drops a waiting start;
-- leaving lets the next full build restore or auto-start the chosen journey as before.
---@param enabled boolean
function Guidance.ModeChanged(enabled)
	if enabled then
		pendingStart = false
		Guidance.Cancel()
		restoring = false
	else
		restoring = true
	end
end

-- The route changed (Core, ahead of every listener, so the views already read the route as started or stopped). The
-- order is the lifecycle's own: a waiting start, then a choice that went, then the restore; the quest selection
-- (Focus.lua) settles next, so one cleared on walking out is gone before the route is handed on.
function Guidance.RouteChanged()
	-- A route already out of date starts, stops and moves nothing: the build that is due decides.
	if ns.RouteStale() then
		return
	end
	StartWaiting()
	StopUnchosen()
	Restore()
	ns.Focus.Sync()
	Follow()
end

-- Guidance's part of /agf travel's line (Integrations.Debug).
---@return string
function Guidance.Debug()
	return Integrations.Debug(
		("arrived=%s paused=%s ours=%s guidedN=%d"):format(
			tostring(arrived),
			tostring(ns.Prefs().paused),
			tostring(ours),
			#guided
		)
	)
end
