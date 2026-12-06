-- luacheck: read globals scenario ADDON
local core = dofile("tests/sim/forever_core.lua")

scenario("closing the map with the guide open keeps the gamepad secure", { addons = core }, function(sim)
	sim.world.maps[1429] = { name = "Elwynn Forest", parent = 1415, mapType = 3 }
	sim.world.maps[1415] = { name = "Eastern Kingdoms", parent = 947, mapType = 2 }
	sim:login()
	sim:openWorldMap(1429)
	local G = sim.G
	local tab = G.AdventureGuideForeverTab
	assert(tab, "the guide tab exists")
	sim:input(function()
		G.WorldMapFrame:SetQuestLogPanelShown(true)
	end)
	sim:input(function()
		tab:GetScript("OnMouseUp")(tab, "LeftButton", true)
	end)
	sim:advance(0.1)
	local panel = G.AdventureGuideForeverPanel
	assert(panel:IsVisible(), "the guide panel shows")
	-- The simulator does not load QuestFrame, whose function the quest log's OnHide calls.
	G.QuestFrame_HideQuestPortrait = G.QuestFrame_HideQuestPortrait or function() end
	sim:setGamepad(true)
	local seen = { count = 0 }
	G.EventRegistry:RegisterCallback("UIParentPanelManager.HideUIPanel", function()
		seen.count = seen.count + 1
		seen[seen.count] = sim.taint.current
	end, seen)
	sim:closeWorldMap()
	assert(seen.count == 1, "the map close is heard once, heard " .. tostring(seen.count))
	assert(seen[1] == nil, "the close's broadcast is untainted")
	assert(panel:GetScript("OnShow") == nil, "the panel carries no OnShow script")
	assert(panel:GetScript("OnHide") == nil, "the panel carries no OnHide script")
	assert(not panel:IsVisible(), "the guide panel hides with the map")
	sim:openWorldMap(1429)
	assert(panel:IsVisible(), "reopening the map shows the guide again")
	sim:gamepadNavigate()
	sim:expectNoErrors(ADDON)
end)

scenario(
	"the map's side panel and maximize keep the guide in step without hooking its method",
	{ addons = core },
	function(sim)
		sim.world.maps[1429] = { name = "Elwynn Forest", parent = 1415, mapType = 3 }
		sim.world.maps[1415] = { name = "Eastern Kingdoms", parent = 947, mapType = 2 }
		sim:login()
		sim:openWorldMap(1429)
		local G = sim.G
		local map = G.WorldMapFrame
		local panel = G.AdventureGuideForeverPanel
		local tab = G.AdventureGuideForeverTab
		assert(tab, "the guide tab exists")
		assert(
			map.SetQuestLogPanelShown == G.QuestLogOwnerMixin.SetQuestLogPanelShown,
			"the guide leaves the map's own SetQuestLogPanelShown alone"
		)
		local resizeCount = 0
		map:HookScript("OnSizeChanged", function()
			resizeCount = resizeCount + 1
		end)
		local function ToggleSidePanel()
			local before = resizeCount
			assert(map.SidePanelToggle, "the map has its side panel toggle")
			sim:input(function()
				map.SidePanelToggle:OnClick()
			end)
			sim:advance(0.1)
			assert(resizeCount > before, "the client toggle changes the map's size and emits OnSizeChanged")
		end
		if map.QuestLog:IsShown() then
			ToggleSidePanel()
		end
		assert(not map.QuestLog:IsShown(), "the side panel starts collapsed")
		ToggleSidePanel()
		assert(map.QuestLog:IsShown(), "the side panel toggle shows the quest log")
		local wide = map:GetWidth()
		assert(wide == map.minimizedWidth + map.questLogWidth, "the shown side panel widens the map")
		sim:input(function()
			tab:GetScript("OnMouseUp")(tab, "LeftButton", true)
		end)
		sim:advance(0.1)
		assert(panel:IsVisible(), "choosing the guide shows it beside the map")
		local ns
		for _, entry in ipairs(sim.loader.addons) do
			if entry.name == ADDON then
				ns = entry.ns
			end
		end
		assert(ns, "full addon namespace loaded")
		local refreshes, closed, opened = 0, 0, 0
		local refresh, close, open = ns.Pins.Refresh, ns.Moments.Closed, ns.Moments.Opened
		ns.Pins.Refresh = function()
			refreshes = refreshes + 1
			return refresh()
		end
		ns.Moments.Closed = function()
			closed = closed + 1
			return close()
		end
		ns.Moments.Opened = function()
			opened = opened + 1
			return open()
		end
		ToggleSidePanel()
		assert(not map.QuestLog:IsShown(), "the side panel toggle hides the quest log")
		assert(map:GetWidth() == map.minimizedWidth, "the collapsed side panel narrows the map")
		assert(not panel:IsVisible(), "the guide hides with the side panel")
		assert(refreshes > 0, "the collapse refreshes the guide's pins")
		assert(closed == 1, "and closes its moments")
		ToggleSidePanel()
		assert(map.QuestLog:IsShown(), "the side panel comes back")
		assert(map:GetWidth() == wide, "and widens the map again")
		assert(panel:IsVisible(), "the guide returns with the side panel")
		assert(refreshes > 1, "the expansion refreshes the guide's pins")
		assert(opened == 1, "and opens its moments")
		ns.Pins.Refresh, ns.Moments.Closed, ns.Moments.Opened = refresh, close, open
		sim:input(function()
			map:HandleUserActionMaximizeSelf()
		end)
		sim:advance(0.1)
		assert(map:IsMaximized(), "the map maximizes")
		assert(not panel:IsVisible(), "a maximized map hides the guide")
		sim:input(function()
			map:HandleUserActionMinimizeSelf()
		end)
		sim:advance(0.1)
		assert(map:IsMinimized(), "the map minimizes")
		assert(map.QuestLog:IsShown(), "the minimized map keeps the quest log it had")
		assert(panel:IsVisible(), "and the guide returns with it")
		G.QuestFrame_HideQuestPortrait = G.QuestFrame_HideQuestPortrait or function() end
		sim:setGamepad(true)
		sim:closeWorldMap()
		assert(not panel:IsVisible(), "the guide hides with the closed map")
		sim:openWorldMap(1429)
		assert(panel:IsVisible(), "and returns when the map reopens")
		sim:gamepadNavigate()
		sim:expectNoErrors(ADDON)
	end
)
