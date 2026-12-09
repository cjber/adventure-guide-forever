local addonName, ns = ...

-- QuestieDB's library, asked for by contract: the one place the guide reaches it. QuestieDB is an optional dependency,
-- so it has loaded by now. nil when it is absent or refuses contract 6 (it tells the player); a QuestieDB from before
-- contract 6 has no GetLibQuestieDB and still serves the global.
if GetLibQuestieDB then
	ns.LibQuestieDB = GetLibQuestieDB(6, addonName)
else
	ns.LibQuestieDB = rawget(_G, "LibQuestieDB")
end

-- The one client icon this addon shows for itself in game, declared once in the TOC and read here so no other file
-- repeats the path.
ns.Icon = C_AddOns.GetAddOnMetadata(addonName, "X-Forever-Icon")

-- The game refuses to load this addon when ForeverCore is absent (## Dependencies), but an older ForeverCore still
-- loads. API 1 has the tracker host, the family suggestions, the map, settings and context menu openers, the
-- the report window, which this addon calls. The shared API kit, the tracker
-- section and line plumbing and the shared step markers (ForeverCore.Art, minor 2) arrived after it, so a core missing
-- any of those members is older than this addon and the shared warning (Core/ForeverRequire.lua) names the addon whose
-- bundled core to update. Never a version comparison.
local ready = ForeverCore ~= nil
	and type(ForeverCore.APIKit) == "table"
	and type(ForeverCore.APIKit.Hub) == "function"
	and type(ForeverCore.APIKit.NotReady) == "function"
	and type(ForeverCore.TrackerSection) == "table"
	and type(ForeverCore.TrackerSection.Create) == "function"
	and type(ForeverCore.TrackerSection.Room) == "function"
	and type(ForeverCore.TrackerLine) == "table"
	and type(ForeverCore.TrackerLine.SetHeaderTooltip) == "function"
	and type(ForeverCore.Art) == "table"
	and type(ForeverCore.Art.Marker) == "function"
	and type(ForeverCore.Art.Ring) == "function"

-- Core/Core.lua's slash words; the pin gate (forever_tools.require_slash) keeps the two lists equal. A
-- stopped addon still answers them with the line that names the fix, as its addon compartment entry does.
ns.Slash = { key = "ADVENTUREGUIDEFOREVER", "/agf", "/adventureguide" }

ns.ForeverRequire(ready, ns.Slash)
