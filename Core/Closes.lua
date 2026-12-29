---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end

-- Quests that taking another closes for good (docs/design.md §2.26). When a giver's detail window offers a quest
-- whose taking would close another quest of its exclusive group that this character could still do, one chat line
-- names what would be lost, before the player clicks Accept. Said once per quest a session; a quest the game took
-- itself (auto-accept) says nothing, and nor does anything while the setting is off or Polestar's own warning is on.

local L = ns.L
---@class AGFClosesModule
local Closes = {}
ns.Closes = Closes

---@type table<integer, true>
local warned = {}

-- The chat line for taking `questID`, or nil when it closes nothing the character could still do.
---@param questID integer
---@return string?
function Closes.Line(questID)
	local data, state = ns.Data, ns.State
	local quest = data.quests[questID]
	if not quest then
		return nil
	end
	local lost = ns.Model.Closes(data, state.Player(), state.Completed(), state.Log(), questID)
	if not lost[1] then
		return nil
	end
	-- Each title once: a chain's steps or a quest's versions can share one.
	local names, seen = {}, {}
	for _, id in ipairs(lost) do
		local name = state.QuestTitle(id) or data.quests[id].title
		if not seen[name] then
			seen[name] = true
			names[#names + 1] = name
		end
	end
	return L.CLOSES_WARNING:format(state.QuestTitle(questID) or quest.title, table.concat(names, L.LIST_SEPARATOR))
end

-- Incremented on every detail open, close or accept so a deferred warning fires only while that window stays open.
local detailSerial = 0

local function Offered()
	detailSerial = detailSerial + 1
	if not ns.Setting("warnClosing") or ns.Polestar.Setting("behavior.warnClosing") then
		return
	end
	if QuestGetAutoAccept and ns.Readable(QuestGetAutoAccept()) then
		return
	end
	local id = GetQuestID and ns.Readable(GetQuestID())
	if type(id) ~= "number" or id <= 0 or warned[id] then
		return
	end
	local this = detailSerial
	ns.WhenCatalogue(function()
		local line = this == detailSerial and Closes.Line(id)
		if line then
			warned[id] = true
			ns.Print(line)
		end
	end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("QUEST_DETAIL")
events:RegisterEvent("QUEST_FINISHED")
events:RegisterEvent("QUEST_ACCEPTED")
events:SetScript("OnEvent", function(_, event)
	if event ~= "QUEST_DETAIL" then
		detailSerial = detailSerial + 1
		return
	end
	ns.core.SafeCall("quest window", Offered)
end)
