-- Run from the repository root: luajit tests/controller_order_spec.lua
-- Moving a chosen journey's steps without a drag (docs/design.md §2.20), for a controller's cursor: the step menu's
-- "Move this step" holds a step until another row is clicked, and the cog leads with the route's own actions.
local harness = dofile("tests/harness.lua")
local checks = 0

local function equal(actual, expected, label)
	checks = checks + 1
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)), 2)
	end
end

local function same(actual, expected, label)
	equal(table.concat(actual, " "), table.concat(expected, " "), label)
end

local function Load()
	local log = {
		{ id = 845, title = "The Zhevra", level = 13, complete = true, map = 1413, x = 0.5223, y = 0.3101 },
		{ id = 843, title = "Gann's Reclamation", level = 23, complete = false },
	}
	return harness.load({
		planned = true,
		panelHeight = 1200,
		db = { autoStart = false },
		charDB = { journey = "zone:1413" },
		completed = { 844 },
		log = log,
	})
end

local function Shown(h, test)
	return h.Find(function(frame)
		return frame:IsVisible() and test(frame)
	end)
end

-- The chosen journey's shown step rows.
local function Rows(h)
	return Shown(h, function(frame)
		return frame.SkipButton ~= nil
	end)
end

-- A step row's menu entry by its text.
local function Entry(h, text)
	if not text then
		return nil
	end
	for _, entry in ipairs(h.menu.entries) do
		if entry.text == text then
			return entry
		end
	end
end

-- The route's step keys in order.
local function Keys(ns)
	local keys = {}
	for index, step in ipairs(ns.Route().steps) do
		keys[index] = step.key
	end
	return keys
end

-- `keys` with the one at `from` moved to `to`.
local function Moved(keys, from, to)
	local out = {}
	for index, key in ipairs(keys) do
		out[index] = key
	end
	table.insert(out, to, table.remove(out, from))
	return out
end

--[[ Pick up and put down ]]

do
	local h = Load()
	local ns = h.ns
	ns.OpenPanel()
	h.flush()
	local rows = Rows(h)
	local held = rows[1]
	h.Click(held, "RightButton")
	local move = Entry(h, ns.L.ORDER_MOVE)
	equal(move ~= nil, true, "hold: the step menu lists Move this step")
	equal(move:IsEnabled(), true, "hold: enabled when another row accepts the step")

	move.onClick()
	h.flush()
	equal(held.highlightLocked, true, "hold: the held row holds its highlight")
	local refused, target
	for _, row in ipairs(Rows(h)) do
		if row.index and row.index ~= 1 and row:IsShown() then
			if ns.Order.CanMove(ns.Data, 1, row.index) then
				target = target or row
			else
				refused = refused or row
			end
		end
	end
	equal(refused ~= nil, true, "hold: the route has a row the step cannot move to")
	equal(target ~= nil, true, "hold: the route has a row it can move to")
	equal(refused:GetAlpha(), 0.35, "hold: a refused row is dimmed")
	equal(target:GetAlpha(), target.step.optional and 0.6 or 1, "hold: a target keeps its own alpha")

	h.Hover(held)
	local tooltip = table.concat(h.tooltip, "\n")
	equal(
		tooltip:find("instruction: " .. ns.L.ORDER_PLACE, 1, true) ~= nil,
		true,
		"hold: the tooltip says how to place it"
	)

	-- A refused row's click moves nothing and keeps the hold.
	local before = Keys(ns)
	h.Click(refused)
	h.flush()
	same(Keys(ns), before, "hold: a refused row moves nothing")
	equal(refused:GetAlpha(), 0.35, "hold: and the hold stays on")

	-- A click on the held row cancels and puts every row's alpha back.
	h.Click(held)
	h.flush()
	same(Keys(ns), before, "cancel: the held row's click moves nothing")
	equal(refused:GetAlpha(), refused.step.optional and 0.6 or 1, "cancel: the refused row is restored")
	equal(held.highlightLocked, false, "cancel: the held row's highlight is released")

	-- Picking it up again and clicking a target moves the step as Order.Move would.
	h.Click(held, "RightButton")
	Entry(h, ns.L.ORDER_MOVE).onClick()
	h.flush()
	before = Keys(ns)
	h.Hover(target)
	h.Click(target)
	h.flush()
	same(Keys(ns), Moved(before, 1, target.index), "place: the step lands where the target was")
	local tip = table.concat(h.tooltip, "\n")
	equal(h.G.GameTooltip:GetOwner(), target, "place: the hovered row keeps its tooltip")
	equal(tip:find(target.step.title, 1, true) ~= nil, true, "place: the tooltip names the step now on that row")
	equal(h.tooltip[#h.tooltip], "instruction: " .. ns.L.ORDER_DRAG, "place: the tooltip drops the placing hint")
	equal(ns.Order.IsCustom(), true, "place: the move is saved as the player's order")
	equal(refused:GetAlpha(), refused.step.optional and 0.6 or 1, "place: the hold releases and rows are restored")
	equal(held.highlightLocked, false, "place: the held row's highlight is released")
	equal(#h.errors, 0, "hold: no errors\n" .. table.concat(h.errors, "\n"))
end

--[[ Right click, a journey switch, hidden rows and the order reset ]]

do
	local h = Load()
	local ns = h.ns
	ns.OpenPanel()
	h.flush()
	local rows = Rows(h)
	local held = rows[1]
	local other = rows[2]
	h.Click(held, "RightButton")
	Entry(h, ns.L.ORDER_MOVE).onClick()
	h.flush()
	equal(held.highlightLocked, true, "right click: the step starts held")

	-- A right click on another row releases the hold and opens that row's menu.
	h.Hover(other)
	equal(h.tooltip[#h.tooltip], "instruction: " .. ns.L.ORDER_PLACE, "right click: the hovered row says how to place")
	h.Click(other, "RightButton")
	h.flush()
	equal(h.tooltip[#h.tooltip], "instruction: " .. ns.L.ORDER_DRAG, "right click: the hovered row's hint is redrawn")
	equal(held.highlightLocked, false, "right click: the hold is released")
	equal(h.menu.entries[1].text, other.step.title, "right click: the other row's menu opens")
	h.Hover(held)
	equal(h.tooltip[#h.tooltip], "instruction: " .. ns.L.ORDER_DRAG, "right click: the tooltip is the drag hint again")
	equal(#h.errors, 0, "right click: no errors\n" .. table.concat(h.errors, "\n"))
end

do
	local h = Load()
	local ns = h.ns
	ns.OpenPanel()
	h.flush()
	local held = Rows(h)[1]
	h.Click(held, "RightButton")
	Entry(h, ns.L.ORDER_MOVE).onClick()
	h.flush()
	equal(held.highlightLocked, true, "switch: the step starts held")

	-- The carry journey shares this first step key, so a hold keyed only by the key would follow it there.
	ns.Choose("carry")
	h.flush()
	local locked, dimmed = false, false
	for _, row in ipairs(Rows(h)) do
		locked = locked or row.highlightLocked == true
		dimmed = dimmed or row:GetAlpha() == 0.35
	end
	equal(locked, false, "switch: no row stays highlight-locked")
	equal(dimmed, false, "switch: no row stays dimmed")
	local before, selected = Keys(ns), #h.selectedQuests
	h.Click(Rows(h)[1])
	h.flush()
	same(Keys(ns), before, "switch: a click moves nothing")
	equal(#h.selectedQuests, selected + 1, "switch: and selects the row's quest as usual")
	equal(#h.errors, 0, "switch: no errors\n" .. table.concat(h.errors, "\n"))
end

do
	local h = Load()
	local ns = h.ns
	ns.OpenPanel()
	h.flush()
	local held = Rows(h)[1]
	h.Click(held, "RightButton")
	Entry(h, ns.L.ORDER_MOVE).onClick()
	h.flush()

	-- A search hides the route rows; a hidden row with its old index must never take the hold's highlight.
	local search = h.Find(function(frame)
		return frame.stockTemplate == "SearchBoxTemplate"
	end)[1]
	h.Type(search, "Call of")
	h.flush()
	equal(held.highlightLocked, false, "hidden rows: no hidden row is left highlight-locked")
	h.Type(search, "")
	h.flush()
	equal(held.highlightLocked, true, "hidden rows: the hold returns with the rows")
	h.Click(held)
	h.flush()
	equal(held.highlightLocked, false, "hidden rows: the hold still cancels")
	equal(#h.errors, 0, "hidden rows: no errors\n" .. table.concat(h.errors, "\n"))
end

do
	local h = Load()
	local ns = h.ns
	ns.OpenPanel()
	h.flush()
	local cog = h.G.AdventureGuideForeverSettingsButton
	equal(ns.Order.Move(1, 2), true, "reset: the player moves a step")
	h.flush()
	local held = Rows(h)[1]
	h.Click(held, "RightButton")
	Entry(h, ns.L.ORDER_MOVE).onClick()
	h.flush()
	equal(held.highlightLocked, true, "reset: the step starts held")

	h.OpenMenu(cog)
	local reset = Entry(h, ns.L.ORDER_RESET)
	equal(reset ~= nil, true, "reset: the cog offers Back to suggested order")
	reset.onClick()
	h.flush()
	equal(ns.Order.IsCustom(), false, "reset: the suggested order is back")
	local locked = false
	for _, row in ipairs(Rows(h)) do
		locked = locked or row.highlightLocked == true
	end
	equal(locked, false, "reset: no row stays highlight-locked")
	equal(#h.errors, 0, "reset: no errors\n" .. table.concat(h.errors, "\n"))
end

--[[ The cog's actions at the top ]]

do
	local h = Load()
	local ns = h.ns
	ns.OpenPanel()
	h.flush()
	local cog = h.G.AdventureGuideForeverSettingsButton
	local function Has(text)
		return Entry(h, text) ~= nil
	end

	h.OpenMenu(cog)
	equal(Has(ns.L.STOP), false, "cog: no Stop while nothing runs")
	equal(Has(ns.L.ORDER_RESET), false, "cog: no reset for the suggested order")
	equal(h.menu.entries[1].text, ns.L.SETTING_RXP, "cog: the settings come first, with no divider above them")

	equal(ns.StartRoute(), true, "cog: the journey starts")
	h.flush()
	equal(ns.Guidance.Owns(), true, "cog: the route is ours")
	h.OpenMenu(cog)
	equal(h.menu.entries[1].text, ns.L.STOP, "cog: Stop leads while the route runs")
	equal(h.menu.entries[2].kind, "divider", "cog: and a divider follows it")
	equal(Has(ns.L.ORDER_RESET), false, "cog: no reset before the player reorders")
	h.menu.entries[1].onClick()
	h.flush()
	equal(ns.Guidance.Owns(), false, "cog: Stop ends the route")
	h.OpenMenu(cog)
	equal(Has(ns.L.STOP), false, "cog: Stop goes once it has stopped")
	equal(Has(ns.L.ORDER_RESET), false, "cog: still no reset")

	ns.Choose("zone:1413")
	h.flush()
	equal(ns.Order.Move(1, 2), true, "cog: the player moves a step")
	h.flush()
	equal(ns.Order.IsCustom(), true, "cog: the order is the player's")
	h.OpenMenu(cog)
	equal(h.menu.entries[1].text, ns.L.ORDER_RESET, "cog: Back to suggested order leads the menu")
	equal(h.menu.entries[2].kind, "divider", "cog: a divider follows it")
	equal(Has(ns.L.STOP), false, "cog: and no Stop while nothing runs")
	h.menu.entries[1].onClick()
	h.flush()
	equal(ns.Order.IsCustom(), false, "cog: the reset restores the suggested order")
	h.OpenMenu(cog)
	equal(Has(ns.L.ORDER_RESET), false, "cog: the reset goes with the custom order")
	equal(Has(ns.L.STOP), false, "cog: and neither action shows when neither applies")
	equal(h.menu.entries[1].text, ns.L.SETTING_RXP, "cog: the settings lead again, with no divider")
	equal(#h.errors, 0, "cog: no errors\n" .. table.concat(h.errors, "\n"))
end

print(("controller_order_spec: %d checks passed"):format(checks))
