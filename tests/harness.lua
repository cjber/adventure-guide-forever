-- Headless client for the UI specs. `harness.load(options)` loads AdventureGuideForever.toc in order into a fresh
-- global environment, against stubs of only the client API the addon calls, and returns a handle to drive it.
-- Paths are relative to the repository root: run the specs from there.
local harness = {}
local ForeverCore = dofile("tests/forever_core.lua")

local ADDON = "AdventureGuideForever"

local function noop() end

-- The client's string.format refuses a %d outside a signed 32-bit integer ("integer overflow"); LuaJIT prints it.
-- A race or class mask reaches bit 32, so the specs hold formats to the client's rule.
local format = string.format
---@diagnostic disable-next-line: duplicate-set-field
string.format = function(pattern, ...) -- luacheck: ignore 122
	local index = 0
	for spec in pattern:gmatch("%%[-+ #0]*%d*%.?%d*([%a%%])") do
		if spec ~= "%" then
			index = index + 1
			local value = select(index, ...)
			if spec == "d" and type(value) == "number" and (value >= 2 ^ 31 or value < -2 ^ 31) then
				error("integer overflow attempting to store " .. value, 2)
			end
		end
	end
	return format(pattern, ...)
end

-- IsObjectType walks this chain, as the client's widget hierarchy does.
local SUPER = {
	Frame = "Region",
	EventFrame = "Frame",
	Button = "Frame",
	CheckButton = "Button",
	DropdownButton = "Button",
	EditBox = "Frame",
	ScrollFrame = "Frame",
	Cooldown = "Frame",
	Texture = "Region",
	MaskTexture = "Region",
	FontString = "Region",
	Line = "Region",
}

-- Mainline/SharedUIPanelTemplates.xml:8-45: the Journal's paper-overlay texture templates, as CreateTexture
-- inherits them; only their file, native size and texcoords matter to a screenshot.
local TEXTURE_TEMPLATES = {
	["UI-PaperOverlay-AbilityTextBG"] = {
		file = "Interface\\EncounterJournal\\UI-EncounterJournalTextures",
		width = 256,
		height = 80,
		texCoord = { 0.00195313, 0.50195313, 0.02246094, 0.10058594 },
	},
	["UI-PaperOverlay-AbilityTextBottomBorder"] = {
		file = "Interface\\EncounterJournal\\UI-EncounterJournalTextures",
		width = 243,
		height = 9,
		texCoord = { 0.04492188, 0.51953125, 0.00097656, 0.00976563 },
	},
	["UI-PaperOverlay-Bullet"] = {
		file = "Interface\\EncounterJournal\\UI-EncounterJournalTextures",
		width = 13,
		height = 13,
		texCoord = { 0.974609375, 1, 0.7509765625, 0.763671875 },
	},
	["UI-PaperOverlay-PaperHeader-SelectUp-Left"] = {
		file = "Interface\\EncounterJournal\\UI-EncounterJournalTextures",
		width = 64,
		height = 29,
		texCoord = { 0.81445313, 0.93945313, 0.39453125, 0.42285156 },
	},
	["UI-PaperOverlay-PaperHeader-SelectUp-Right"] = {
		file = "Interface\\EncounterJournal\\UI-EncounterJournalTextures",
		width = 64,
		height = 29,
		texCoord = { 0.34570313, 0.47070313, 0.49316406, 0.52148438 },
	},
	["UI-PaperOverlay-PaperHeader-SelectUp-Mid"] = {
		file = "Interface\\EncounterJournal\\UI-EncounterJournalTextures_Tile",
		width = 64,
		height = 29,
		texCoord = { 0, 1, 0.22265625, 0.27929688 },
		horizTile = true,
	},
}

local function IsFrame(objectType)
	while objectType and objectType ~= "Frame" do
		objectType = SUPER[objectType]
	end
	return objectType == "Frame"
end

-- A tiny reader for the addon's own XML: tags and attributes only, which is all Panel.xml uses.
local function ParseXML(text)
	text = text:gsub("<!%-%-.-%-%->", ""):gsub("<%?.-%?>", "")
	local root = { tag = "#root", attrs = {}, children = {} }
	local stack = { root }
	for close, tag, attrs, empty in text:gmatch("<(/?)([%w_:]+)(.-)(/?)>") do
		if close == "/" then
			local open = table.remove(stack)
			assert(open.tag == tag, "unbalanced </" .. tag .. "> after <" .. open.tag .. ">")
		else
			local node = { tag = tag, attrs = {}, children = {} }
			for key, value in attrs:gmatch('([%w_:]+)="(.-)"') do
				node.attrs[key] = value
			end
			local parent = stack[#stack]
			parent.children[#parent.children + 1] = node
			if empty ~= "/" then
				stack[#stack + 1] = node
			end
		end
	end
	assert(#stack == 1, "unclosed <" .. stack[#stack].tag .. ">")
	return root
end

-- The test quest corpus (tests/.corpus/, built by tools/gen_corpus.py from the pinned QuestieDB release and never
-- committed, since the corpus is runtime-only). The addon no longer ships its own quest catalogue: in game, quests
-- come from QuestieDB. The specs keep this generated corpus as their deterministic model fixture.
-- Each file is parsed and checked once per process; every call runs the chunk again for fresh tables.
---@type table<string, function>
local corpora = {}
---@param name string "quests", "towns" or "books"
---@return function
local function Corpus(name)
	if corpora[name] then
		return corpora[name]
	end
	local path = "tests/.corpus/" .. name .. ".lua"
	local chunk, problem = loadfile(path)
	if not chunk then
		error(("%s: %s. Build the test corpus first: python3 tools/gen_corpus.py"):format(path, problem), 3)
	end
	-- Built from another QuestieDB release than the one pinned now (a pull moved the pin): build it again. The
	-- package check runs the smoke spec with tests/ laid over the packaged files and no tools/, so no pin to read.
	local pinned, header
	local generator = io.open("tools/gen_corpus.py", "r")
	for line in generator and generator:lines() or function() end do
		pinned = pinned or line:match('^QUESTIEDB_SHA256 = "(%x+)"')
	end
	if generator then
		generator:close()
	end
	local file = assert(io.open(path, "rb"))
	for _ = 1, 8 do
		header = (header or "") .. (file:read("*l") or "")
	end
	file:close()
	if pinned and not header:find(pinned, 1, true) then
		error(("%s was built from another QuestieDB release: python3 tools/gen_corpus.py"):format(path), 3)
	end
	corpora[name] = chunk
	return chunk
end

-- Built fresh each call, never shared: specs mutate quest records, and a shared table would leak between loads.
---@return table<integer, AGFQuest>
function harness.fixtureQuests()
	return Corpus("quests")()
end

-- Facts only the client gives at runtime, keyed by quest id (tests/fixtures/client.lua): the objective counts a
-- quest log would, the timed flag and the elite tag. The generated corpus carries none of them, since QuestieDB
-- has only icon overrides; a spec names the quests it needs. Cached: a QuestieDB build asks for every quest's tag.
---@return table<integer, {need?: table<integer, integer>, elite?: boolean, timed?: integer}>
function harness.clientFacts()
	harness.facts = harness.facts or assert(loadfile("tests/fixtures/client.lua"))()
	return harness.facts
end

-- Gives `data` the test corpus: its quests, and the towns that go with them (tests/.corpus/towns.lua: hub names,
-- role NPCs' sides and places, skill and faction names). In game the QuestieDB build composes all of these. The
-- client facts overlay the quests they name, the way the live client's quest log and tag API would.
---@param data AGFData
---@return AGFData
function harness.fixture(data)
	data.quests = harness.fixtureQuests()
	data.books = Corpus("books")()
	for key, value in pairs(Corpus("towns")()) do
		data[key] = value
	end
	local facts = harness.clientFacts()
	for id, quest in pairs(data.quests) do
		local client = facts[id]
		if client then
			if client.need then
				local need = {}
				for slot, count in pairs(client.need) do
					need[slot] = count
				end
				quest.need = need
			end
			if client.elite then
				quest.elite = true
			end
			if client.timed then
				quest.flags = quest.flags or {}
				quest.flags.timed = client.timed
			end
		end
	end
	return data
end

-- The shipped route geometry with the test quest corpus merged in: the model fixture and the source
-- harness.questieMirror mirrors.
---@return AGFData
function harness.data()
	local ns = {}
	assert(loadfile("Data/Geometry.lua"))(ADDON, ns)
	return harness.fixture(ns.Data)
end

-- options: spf ("v1" or "v1+"; absent by default), waypointui (Waypoint UI loaded with its public API), db and
-- charDB (saved variables), log ({id, title, level, groupSize, complete, map, x, y} entries), completed (quest IDs),
-- player (overrides), initialLogin (default true), waypoint (the user waypoint the client kept across a /reload, a
-- UiMapPoint), completedPending (the client has no completed quests to give until the spec sets h.completedPending to
-- false).
function harness.load(options)
	options = options or {}
	local G = setmetatable({}, { __index = _G })
	G._G = G
	local h = {
		G = G,
		ns = {},
		errors = {},
		frames = {},
		prints = {},
		uiErrors = {},
		tooltip = {},
		counts = {
			CreateFrame = 0,
			After = 0,
			displayModeWrites = 0,
			tickers = 0,
			SetMouseClickEnabled = 0,
			SetMapID = 0,
			OpenQuestLog = 0,
			OpenWorldMap = 0,
			QuestPinWalks = 0,
			secureCalls = 0,
		},
		modelCalls = {},
		fanfares = {},
		sounds = {},
		waypoint = options.waypoint,
		combat = false,
		-- Friendly nameplates: on by default in the specs, so a talk step's one-line hint never changes an unrelated
		-- layout check. tests/npc_highlight_spec.lua turns it off to exercise the hint.
		nameplateShowFriends = true,
	}
	local player = {
		level = 18,
		faction = "Horde",
		raceID = 2,
		classID = 7,
		map = 1413,
		x = 0.52,
		y = 0.30,
		rested = 5000,
		xpMax = 10000,
	}
	for key, value in pairs(options.player or {}) do
		player[key] = value
	end
	h.player = player
	function G.GetMoney()
		return options.money or 1000000
	end
	h.completedPending = options.completedPending

	-- Errors never stop the run: like the client's error handler they are collected, and specs assert none.
	function h.call(fn, ...)
		local n, args = select("#", ...), { ... }
		local ok, err = xpcall(function()
			return fn(unpack(args, 1, n))
		end, debug.traceback)
		if not ok then
			h.errors[#h.errors + 1] = err
		end
	end

	--[[ Regions ]]

	-- An unknown method is an error, not a silent no-op, so a field test such as
	-- `frame.Edge ~= nil` means what it says and each new client call is stubbed on purpose.
	local Methods = {}
	local regionMeta = { __index = Methods }
	-- Client methods whose effect no spec reads: accepted and ignored.
	for _, name in ipairs({
		"RegisterForDrag",
		"SetClampedToScreen",
		"SetClampRectInsets",
		"SetMaxLetters",
		"SetAutoFocus",
		"SetMultiLine",
		"SetMotionScriptsWhileDisabled",
		"SetToplevel",
		"StartMoving",
		"StopMovingOrSizing",
		"Layout",
	}) do
		Methods[name] = noop
	end
	-- Setters no spec reads but tools/screenshots.py draws: each stores its arguments under `field` for h.Describe.
	for name, field in pairs({
		SetDontSavePosition = "dontSavePosition",
		SetBlendMode = "alphaMode",
		SetFrameStrata = "frameStrata",
		SetFixedFrameStrata = "fixedFrameStrata",
		SetFixedFrameLevel = "fixedFrameLevel",
		SetMovable = "movable",
		SetPushedAtlas = "pushedAtlas",
		SetDisabledAtlas = "disabledAtlas",
		SetButtonState = "buttonState",
		SetTextColor = "textColor",
		SetClipsChildren = "clipsChildren",
		SetHighlightFontObject = "highlightFont",
		SetDisabledFontObject = "disabledFont",
		SetJustifyH = "justifyH",
		SetJustifyV = "justifyV",
		SetMaxLines = "maxLines",
		SetTexCoord = "texCoord",
		SetVertexColor = "vertexColor",
		SetTextureSliceMargins = "slice",
		SetWordWrap = "wordWrap",
		SetSpacing = "spacing",
	}) do
		Methods[name] = function(self, first, ...)
			self[field] = select("#", ...) > 0 and { first, ... } or first -- multi-value: every argument
		end
	end
	local setTexCoord = Methods.SetTexCoord
	function Methods:SetTexCoord(...)
		self.atlasCrop = nil
		return setTexCoord(self, ...)
	end
	-- A texture's draw layer and its order within it, which the client takes as two arguments.
	function Methods:SetDrawLayer(drawLayer, subLevel)
		self.layer, self.subLevel = drawLayer, subLevel
	end
	local function visibilityChanged(frame, shown)
		local script = frame.scripts and frame.scripts[shown and "OnShow" or "OnHide"]
		if script then
			h.call(script, frame)
		end
		for _, child in ipairs(frame.childFrames or {}) do
			if child:IsShown() then
				visibilityChanged(child, shown)
			end
		end
	end

	-- `internal` regions belong to a stock template: code can reach them by key, but they are not listed by
	-- GetChildren/GetRegions, so a layout dump shows the stock template itself and none of its innards.
	local function NewRegion(objectType, name, parent, internal)
		local region = setmetatable({ objectType = objectType, name = name, parent = parent, points = {} }, regionMeta)
		if IsFrame(objectType) then
			region.scripts, region.childFrames, region.regions = {}, {}, {}
			h.frames[#h.frames + 1] = region
		end
		if parent and not internal then
			local list = region.childFrames and parent.childFrames or parent.regions
			list[#list + 1] = region
		end
		if name then
			G[name] = region
		end
		return region
	end

	function Methods:SetHitRectInsets(left, right, top, bottom)
		self.hitRectInsets = { left, right, top, bottom }
	end

	G.SetCursor = function(cursor)
		h.cursor = cursor
	end
	G.ResetCursor = function()
		h.cursor = nil
	end
	-- The pointer in screen pixels, and Blizzard_SharedXML's helpers that ForeverCore's ContextMenu places a menu with:
	-- at the cursor, or under the gamepad interface (h.gamepad) beside its owner by screen quadrant.
	G.GetCursorPosition = function()
		return h.cursorX or 0, h.cursorY or 0
	end
	G.InputUtil = {
		IsGamepadUIEnabled = function()
			return h.gamepad == true
		end,
		AnchorRegionToCursor = function(region, point)
			local x, y = G.GetCursorPosition()
			local scale = G.UIParent:GetEffectiveScale()
			region:ClearAllPoints()
			region:SetPoint(point, G.UIParent, "BOTTOMLEFT", x / scale, y / scale)
		end,
	}
	G.FrameUtilQuadrantEnum = { BottomLeft = 1, BottomRight = 2, TopLeft = 3, TopRight = 4 }
	G.FrameUtil = {
		GetScreenQuadrant = function(frame)
			local x, y = frame:GetCenter()
			x, y = x * frame:GetScale(), y * frame:GetScale()
			local left, bottom = x < G.UIParent:GetWidth() / 2, y < G.UIParent:GetHeight() / 2
			local quadrant = G.FrameUtilQuadrantEnum
			if bottom then
				return left and quadrant.BottomLeft or quadrant.BottomRight
			end
			return left and quadrant.TopLeft or quadrant.TopRight
		end,
	}

	function Methods:GetObjectType()
		return self.objectType
	end
	function Methods:IsObjectType(objectType)
		local current = self.objectType
		while current do
			if current == objectType then
				return true
			end
			current = SUPER[current]
		end
		return false
	end
	function Methods:GetName()
		return self.name
	end
	function Methods:GetParent()
		return self.parent
	end
	function Methods:SetParent(parent)
		local previous = self.parent
		if previous then
			for index, child in ipairs(previous.childFrames) do
				if child == self then
					table.remove(previous.childFrames, index)
					break
				end
			end
		end
		self.parent = parent
		parent.childFrames[#parent.childFrames + 1] = self
	end
	function Methods:GetParentKey()
		return self.parentKey
	end
	function Methods:IsShown()
		return not self.hidden
	end
	function Methods:IsVisible()
		return not self.hidden and (not self.parent or self.parent:IsVisible())
	end
	function Methods:Show()
		local wasVisible = self:IsVisible()
		self.hidden = false
		if not wasVisible and self:IsVisible() then
			visibilityChanged(self, true)
		end
	end
	function Methods:Hide()
		if self.hidden then
			return
		end
		local wasVisible = self:IsVisible()
		self.hidden = true
		if wasVisible then
			visibilityChanged(self, false)
		end
	end
	function Methods:SetShown(shown)
		if shown then
			self:Show()
		else
			self:Hide()
		end
	end
	function Methods:SetCooldown(start, duration)
		self.cooldownStart, self.cooldownDuration = start, duration
		self.hidden = duration <= 0
	end
	function Methods:Clear()
		self.cooldownStart, self.cooldownDuration = nil, nil
		self.hidden = true
	end
	function Methods:SetAlpha(alpha)
		self.alpha = alpha
	end
	function Methods:GetAlpha()
		return self.alpha or 1
	end
	function Methods:SetDesaturated(desaturated)
		self.desaturated = desaturated
	end
	-- A spec puts the mouse on a frame by setting mouseOver, then runs its OnEnter/OnLeave.
	function Methods:EnableMouse(enabled)
		self.mouseEnabled = not not enabled
	end
	function Methods:IsMouseEnabled()
		return self.mouseEnabled == true
	end
	function Methods:EnableKeyboard(enabled)
		self.keyboardEnabled = not not enabled
	end
	function Methods:IsKeyboardEnabled()
		return self.keyboardEnabled == true
	end
	function Methods:SetMouseClickEnabled(enabled)
		assert(not h.combat, "mouse click configuration is refused in combat")
		h.counts.SetMouseClickEnabled = h.counts.SetMouseClickEnabled + 1
		self.mouseClickEnabled = enabled
	end
	function Methods:SetMouseMotionEnabled(enabled)
		assert(not h.combat, "mouse motion configuration is refused in combat")
		self.mouseMotionEnabled = enabled
	end
	function Methods:SetPassThroughButtons(...)
		assert(not h.combat, "mouse passthrough is refused in combat")
		self.passThrough = { ... }
	end
	function Methods:IsMouseOver()
		return self.mouseOver == true
	end

	-- Anchors keep every point, normalised to the client's GetPoint form: point, relativeTo, relativePoint, x, y.
	function Methods:SetPoint(point, a, b, c, d)
		local relativeTo, relativePoint, x, y
		if type(a) == "number" then
			x, y = a, b
		elseif a ~= nil then
			relativeTo = a
			if type(b) == "string" then
				relativePoint, x, y = b, c, d
			else
				x, y = b, c
			end
		end
		if type(relativeTo) == "string" then
			relativeTo = G[relativeTo]
		end
		local anchor = { point, relativeTo or self.parent, relativePoint or point, x or 0, y or 0 }
		for index, existing in ipairs(self.points) do
			if existing[1] == point then
				self.points[index] = anchor
				return
			end
		end
		self.points[#self.points + 1] = anchor
	end
	function Methods:SetAllPoints(relativeTo)
		relativeTo = relativeTo or self.parent
		self.points = { { "TOPLEFT", relativeTo, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", relativeTo, "BOTTOMRIGHT", 0, 0 } }
	end
	function Methods:ClearAllPoints()
		self.points = {}
	end
	function Methods:GetNumPoints()
		return #self.points
	end
	function Methods:GetPoint(index)
		local anchor = self.points[index or 1]
		if anchor then
			return anchor[1], anchor[2], anchor[3], anchor[4], anchor[5]
		end
	end

	-- No layout engine: a size is only what was set explicitly, which is what GetSize(true) reports in game. Only
	-- h.SetRects (tools/screenshots.py's layout pass) gives regions a laid-out rect; specs never do, so there the
	-- edges stay nil and a size is the explicit one.
	function Methods:SetSize(width, height)
		self.width, self.height = width, height
	end
	function Methods:SetWidth(width)
		self.width = width
	end
	function Methods:SetHeight(height)
		self.height = height
	end
	-- A laid-out rect is in UIParent's units; a size is in the region's own, so a scaled frame's is the rect's over its
	-- scale, as in the client.
	local function OwnScale(region)
		local scale = 1
		while region do
			scale = scale * (region.scale or 1)
			region = region.parent
		end
		return scale
	end
	function Methods:GetSize(explicit)
		if self.rect and not explicit then
			local scale = OwnScale(self)
			return self.rect[3] / scale, self.rect[4] / scale
		end
		return self.width or 0, self.height or 0
	end
	function Methods:GetWidth()
		return (self:GetSize())
	end
	function Methods:GetHeight()
		return (select(2, self:GetSize()))
	end
	function Methods:GetBottom()
		return self.rect and self.rect[2]
	end
	function Methods:GetTop()
		return self.rect and self.rect[2] + self.rect[4]
	end
	function Methods:GetLeft()
		return self.rect and self.rect[1]
	end
	function Methods:GetRight()
		return self.rect and self.rect[1] + self.rect[3]
	end
	function Methods:GetRect()
		if self.rect then
			return unpack(self.rect) -- multi-value: left, bottom, width, height
		end
	end
	-- The client answers nil for a frame with no resolved rect, as GetLeft and the others here do.
	function Methods:GetCenter()
		if self.rect then
			return self.rect[1] + self.rect[3] / 2, self.rect[2] + self.rect[4] / 2
		end
	end
	function Methods:GetScale()
		return self.scale or 1
	end
	function Methods:GetEffectiveScale()
		return self.scale or 1
	end
	function Methods:GetDontSavePosition()
		return self.dontSavePosition == true
	end
	function Methods:IsClampedToScreen()
		return self.clamped == true
	end
	function Methods:SetScale(scale)
		self.scale = scale
	end
	-- A texture masked by a MaskTexture: tools/screenshots.py masks it with its frame's mask.
	function Methods:AddMaskTexture(mask)
		assert(mask.objectType == "MaskTexture", "AddMaskTexture takes a MaskTexture")
		self.masks = self.masks or {}
		self.masks[#self.masks + 1] = mask
		self.masked = true
	end

	-- Frames.
	function Methods:IsProtected()
		return false, false
	end
	function Methods:SetScript(scriptType, fn)
		self.scripts[scriptType] = fn
	end
	function Methods:GetScript(scriptType)
		return self.scripts[scriptType]
	end
	function Methods:HookScript(scriptType, fn)
		local original = self.scripts[scriptType]
		self.scripts[scriptType] = function(...)
			if original then
				original(...)
			end
			fn(...)
		end
	end
	function Methods:RegisterEvent(event)
		self.events = self.events or {}
		self.events[event] = true
	end
	function Methods:RegisterUnitEvent(event)
		self:RegisterEvent(event)
	end
	function Methods:UnregisterEvent(event)
		if self.events then
			self.events[event] = nil
		end
	end
	function Methods:GetChildren()
		return unpack(self.childFrames) -- multi-value: every child, as the client returns them
	end
	function Methods:GetNumChildren()
		return #self.childFrames
	end
	function Methods:DoesClipChildren()
		return self.clipsChildren == true
	end
	function Methods:GetRegions()
		return unpack(self.regions) -- multi-value: every region, as the client returns them
	end
	function Methods:SetFrameLevel(level)
		self.level = level
	end
	function Methods:GetFrameLevel()
		return self.level or 0
	end
	function Methods:GetFrameStrata()
		return self.frameStrata or "MEDIUM"
	end
	function Methods:CreateTexture(name, layer, template, subLevel)
		local texture = NewRegion("Texture", name, self)
		texture.layer, texture.subLevel = layer, subLevel
		local stock = template and TEXTURE_TEMPLATES[template]
		if stock then
			texture.file, texture.width, texture.height = stock.file, stock.width, stock.height
			texture.texCoord, texture.horizTile = stock.texCoord, stock.horizTile
		end
		return texture
	end
	function Methods:CreateMaskTexture(name, layer)
		local texture = NewRegion("MaskTexture", name, self)
		texture.layer = layer
		return texture
	end
	function Methods:CreateFontString(name, layer, font)
		local text = NewRegion("FontString", name, self)
		text.layer, text.font = layer, font
		return text
	end
	function Methods:GetVerticalScroll()
		return self.verticalScroll or 0
	end
	-- The client measures a scroll frame's range when it lays the child out, a frame after the child changes
	-- size, or at once on UpdateScrollChildRect; a scroll past the measured range is clamped to it.
	function Methods:UpdateScrollChildRect()
		self.scrollRange = math.max(0, self.scrollChild:GetHeight() - self:GetHeight())
	end
	function Methods:SetVerticalScroll(value)
		if self.scrollRange then
			value = math.min(value, self.scrollRange)
		end
		self.verticalScroll = value
		if self.scripts.OnVerticalScroll then
			self.scripts.OnVerticalScroll(self, value)
		end
	end
	function Methods:SetScrollChild(child)
		self.scrollChild = child
	end
	function Methods:EnableMouseWheel(enabled)
		self.mouseWheelEnabled = enabled
	end
	function Methods:SetCustomOnMouseUpHandler(handler)
		self.mouseUpHandler = handler
	end
	function Methods:SetChecked(checked)
		self.checked = checked
	end

	function Methods:SetAttribute(key, value)
		self.attributes = self.attributes or {}
		self.attributes[key] = value
	end
	function Methods:GetAttribute(key)
		return self.attributes and self.attributes[key]
	end
	-- Buttons.
	-- The click directions a button hears; SecureActionButtonTemplate's stub dispatches on them, as the client does.
	function Methods:RegisterForClicks(...)
		self.clicks = { ... }
	end
	function Methods:SetEnabled(enabled)
		self.disabled = not enabled
	end
	function Methods:IsEnabled()
		return not self.disabled
	end
	function Methods:SetNormalAtlas(atlas)
		self.normalAtlas = atlas
	end
	function Methods:SetHighlightAtlas(atlas)
		self.highlightAtlas = atlas
	end
	function Methods:SetHighlightTexture(texture, blend)
		self.highlightTexture, self.highlightBlend = texture, blend
	end
	function Methods:SetID(id)
		self.id = id
	end
	function Methods:GetID()
		return self.id or 0
	end
	-- Texture:SetGradient's colours, kept as plain numbers for tools/screenshots.py.
	function Methods:SetGradient(orientation, from, to)
		self.gradient = { orientation, { from.r, from.g, from.b, from.a or 1 }, { to.r, to.g, to.b, to.a or 1 } }
	end
	function Methods:SetNormalFontObject(font)
		self.normalFont = font
	end
	function Methods:SetNormalTexture(file)
		if not self.NormalTexture then
			self.NormalTexture = self:CreateTexture(nil, "ARTWORK")
			self.NormalTexture:SetAllPoints()
		end
		self.NormalTexture:SetTexture(file)
	end
	function Methods:LockHighlight()
		self.highlightLocked = true
	end
	function Methods:UnlockHighlight()
		self.highlightLocked = false
	end

	-- Textures.
	function Methods:SetAtlas(atlas, useAtlasSize)
		self.atlas, self.useAtlasSize, self.file, self.color = atlas, useAtlasSize == true, nil, nil
		self.texCoord = nil
		-- The client leaves the atlas's place on its sheet as the texture's coordinates until they are set again.
		self.atlasCrop = atlas
	end
	function Methods:GetAtlas()
		return self.atlas
	end
	function Methods:SetTexture(file)
		-- A file over an atlas's crop draws a corner of the file: Art.Icon resets the coordinates first.
		if self.atlasCrop and file ~= nil then
			h.errors[#h.errors + 1] = ("SetTexture(%s) over the crop %s left: use Art.Icon"):format(
				tostring(file),
				self.atlasCrop
			)
		end
		self.file, self.atlas, self.texCoord = file, nil, nil
		if type(file) == "string" and file:sub(1, #h.SHEET) == h.SHEET then
			self.file, self.atlas = nil, file:sub(#h.SHEET + 1)
		end
	end
	function Methods:SetColorTexture(r, g, b, a)
		self.color, self.atlas = { r, g, b, a }, nil
	end

	-- Text: font strings, buttons and edit boxes. An edit box's OnTextChanged fires on every change.
	function Methods:SetFontString(text)
		self.fontString = text
	end
	function Methods:SetText(text)
		self.text = text
		if self.fontString then
			self.fontString:SetText(text)
		end
		if self.objectType == "EditBox" and self.scripts.OnTextChanged then
			h.call(self.scripts.OnTextChanged, self, self.userInput == true)
		end
	end
	-- An edit box's keyboard focus and selection: h.focus is the edit box that has it, and `highlighted` says the
	-- whole text is selected, until the text changes.
	function Methods:SetFocus()
		h.focus = self
	end
	function Methods:ClearFocus()
		h.focus = h.focus ~= self and h.focus or nil
	end
	function Methods:HighlightText()
		self.highlighted = self.text
	end
	function Methods:GetText()
		if self.objectType == "EditBox" then
			return self.text or ""
		end
		return self.text
	end
	function Methods:GetStringHeight()
		if self.text == "" then
			return 0
		end
		return self.rect and self.rect[4] or (self.font == "GameFontNormal" and 12 or 10)
	end
	function Methods:GetStringWidth()
		return #(self.text or "") * 6
	end
	-- The client's font's width once tools/screenshots.py's layout pass has measured this text, else the estimate.
	function Methods:GetUnboundedStringWidth()
		local measured = self.measured
		return measured and measured.text == self.text and measured.width or self:GetStringWidth()
	end
	-- A button's label, as wide as a font string's.
	Methods.GetTextWidth = Methods.GetStringWidth
	-- A button's label font string: the button itself stands in, measuring the text SetText gave it.
	function Methods:GetFontString()
		return self.objectType == "Button" and self or nil
	end
	-- The lines the text wraps to: as the layout pass counted them in the client's font, else each word's estimate
	-- wrapped greedily in the width set; at most SetMaxLines'.
	function Methods:GetNumLines()
		local measured, text = self.measured, self.text or ""
		local lines = measured and measured.text == text and measured.lines
		local width = self.rect and self.rect[3] or self.width
		if not lines then
			lines = 1
			if self.wordWrap ~= false and width and width > 0 then
				local used = 0
				for word in text:gmatch("%S+") do
					local size = #word * 6
					if used > 0 and used + 6 + size > width then
						lines, used = lines + 1, size
					else
						used = used + (used > 0 and 6 or 0) + size
					end
				end
			end
		end
		return math.min(lines, self.maxLines and self.maxLines > 0 and self.maxLines or lines)
	end
	function Methods:SetFontObject(font)
		self.font = font
	end
	function Methods:GetFontObject()
		local name = self.font
		if type(name) == "table" then
			return name
		end
		return name and {
			GetName = function()
				return name
			end,
		}
	end

	--[[ Templates: AGF's own from its XML, stock ones by name ]]

	local templates = {}

	-- A virtual template another addon's XML declares, as the TOC reader lists it (tools/forever_sim/toc.lua): the
	-- client registers it before it runs the files after that XML, so a frame built from it inherits what it names.
	-- ForeverCore's UI/TrackerSection.xml declares ForeverTrackerInteractiveLineTemplate this way.
	local function RegisterTemplate(template)
		templates[template.name] = {
			tag = template.type,
			attrs = { name = template.name, inherits = template.inherits, virtual = "true" },
			children = {},
		}
	end

	local function Internal(objectType, parent, key)
		local region = NewRegion(objectType, nil, parent, true)
		region.parentKey = key
		parent[key] = region
		parent.internals = parent.internals or {}
		parent.internals[key] = region
		return region
	end

	-- The tracker's animation groups and templates, as far as the fanfare path reaches. A line's template decides
	-- whether it carries FadeInAnim (Blizzard_ObjectiveTrackerAnimTemplates.xml:3-70, only
	-- ObjectiveTrackerAnimLineTemplate does), and a block's template decides whether it carries AddAnim
	-- (Blizzard_ObjectiveTrackerAnimTemplates.xml:74-95). PlayAddAnimation then restarts every used line's
	-- FadeInAnim with no guard, exactly as Blizzard_ObjectiveTrackerAnimTemplates.lua:143 does.
	local function AnimationGroup()
		local group = { plays = 0, stops = 0, restarts = 0 }
		function group:Play()
			self.plays = self.plays + 1
		end
		function group:Stop()
			self.stops = self.stops + 1
		end
		function group:Restart()
			self.restarts = self.restarts + 1
		end
		return group
	end

	-- ObjectiveTrackerLineTemplate (Blizzard_ObjectiveTrackerShared.xml:217) and, inheriting it,
	-- ObjectiveTrackerAnimLineTemplate: the icon and both glows start hidden or transparent, and
	-- ObjectiveTrackerAnimLineMixin:OnFree (Blizzard_ObjectiveTrackerAnimTemplates.lua:77) touches the animation
	-- members only once a state was set, so a line laid out without a fanfare is released without side effects.
	local function Line(template)
		local line = { template = template, used = false }
		if template == "ObjectiveTrackerAnimLineTemplate" then
			line.Icon = { shown = false }
			function line.Icon:Hide()
				self.shown = false
			end
			function line.Icon:Show()
				self.shown = true
			end
			line.CheckGlow, line.Glow = { alpha = 0 }, { alpha = 0 }
			line.CheckAnim, line.GlowAnim = AnimationGroup(), AnimationGroup()
			line.FadeOutAnim, line.FadeInAnim = AnimationGroup(), AnimationGroup()
			function line:OnFree()
				if self.state then
					self.state, self.noIcon = nil, nil
					self.Glow.alpha, self.CheckGlow.alpha = 0, 0
					self.GlowAnim:Stop()
					self.CheckAnim:Stop()
					self.FadeOutAnim:Stop()
					self.FadeInAnim:Stop()
				end
				self.Icon:Hide()
			end
		end
		return line
	end

	-- ObjectiveTrackerAnimBlockMixin (Blizzard_ObjectiveTrackerAnimTemplates.lua:95-155): a fanfare block plays
	-- AddAnim from OnLayout, and the animation restarts each used line's FadeInAnim.
	G.ObjectiveTrackerAnimBlockMixin = {
		OnLayout = function(self)
			if self.parentModule:NeedsFanfare(self.id) then
				self:TryPlayAnim(self.AddAnim)
			end
		end,
	}
	local function AnimBlock(block)
		block.AddAnim = AnimationGroup()
		block.activeAnim = nil
		function block:ForEachUsedLine(func)
			for key, line in pairs(self.frames) do
				if line.used and func(line, key) then
					return
				end
			end
		end
		function block:FreeUnusedLines()
			for key, line in pairs(self.frames) do
				if not line.used then
					self.frames[key] = nil
					if line.OnFree then
						line:OnFree(self)
					end
				end
			end
		end
		function block:PlayAddAnimation()
			self.activeAnim = self.AddAnim
			self:ForEachUsedLine(function(line)
				line.FadeInAnim:Restart()
			end)
			self.AddAnim:Play()
		end
		function block:TryPlayAnim(anim)
			if self.activeAnim == anim then
				return
			end
			if anim == self.AddAnim then
				if self.activeAnim then
					self.activeAnim:Stop()
				else
					self:PlayAddAnimation()
				end
			end
		end
		block.OnLayout = G.ObjectiveTrackerAnimBlockMixin.OnLayout
	end

	-- The tracker module's block stubs: a block records its header and objective lines, and each objective line is
	-- acquired from the module's lineTemplate, as ObjectiveTrackerBlockMixin:GetLine does
	-- (Blizzard_ObjectiveTrackerBlock.lua:79).
	-- Normal fixture quests have no special quest tag appended to their title.
	G.QuestObjectiveTrackerMixin = {
		GetQuestTagText = noop,
		lineTemplate = "QuestObjectiveLineTemplate",
		blockTemplate = "ObjectiveTrackerQuestPOIBlockTemplate",
	}
	local function TrackerModule(module)
		module.liveBlocks, module.layoutOrder = {}, {}
		module.blockTemplate = module.blockTemplate or "ObjectiveTrackerBlockTemplate"
		module.lineTemplate = module.lineTemplate or "ObjectiveTrackerLineTemplate"
		Internal("FontString", Internal("Frame", module, "Header"), "Text")
		function module:SetContainer(container)
			self.parentContainer = container
			self:SetParent(container)
		end
		function module:Update()
			self:MarkDirty()
		end
		function module:GetContentsHeight()
			return #self.layoutOrder > 0 and 25 + #self.layoutOrder * 40 or 0
		end
		-- The room a layout has (h.trackerRoom, unlimited by default) and what its blocks used, as
		-- Blizzard_ObjectiveTrackerModule.lua's CanFitBlock reads them: a header and each line 14 high with 2 between.
		function module:GetNextBlockAnchoring()
			return nil, -4
		end
		function module:SetHeader(text)
			self.Header.Text:SetText(text)
		end
		function module:GetBlock(id)
			local block = self.liveBlocks[id]
			if not block then
				block = {
					childFrames = {},
					id = id,
					parentModule = module,
					template = self.blockTemplate,
					lines = {},
					frames = {},
					order = {},
					dashes = {},
					full = {},
					styles = {},
					height = 0,
				}
				-- Native blocks are frames, including parent visibility for their POI buttons.
				local frame = NewRegion("Frame", nil, module)
				for key, value in pairs(block) do
					frame[key] = value
				end
				block = frame
				if
					block.template == "ObjectiveTrackerAnimBlockTemplate"
					or block.template == "ObjectiveTrackerQuestPOIBlockTemplate"
				then
					AnimBlock(block)
				end
				block.SetHeader = function(this, text)
					this.header, this.height = text, 14
				end
				block.GetExistingLine = function(this, key)
					return this.frames[key]
				end
				block.SetPOIInfo = function(this, questID, complete, superTracked, worldQuest)
					this.poiQuestID, this.poiIsComplete = questID, complete
					this.poiIsSuperTracked, this.poiIsWorldQuest = superTracked, worldQuest
				end
				block.SetExtraAddAnimation = function(this, anim)
					this.extraAddAnim = anim
				end
				block.AddPOIButton = function(this)
					local style = this.poiIsComplete and 3 or 2 -- POIButtonUtil.Style
					local button = this:GetPOIButton(style)
					button:SetPoint("TOPRIGHT", this.HeaderText, "TOPLEFT", -7, 5)
					button:SetPingWorldMap(nil)
				end
				block.AddObjective = function(this, key, text, lineTemplate, useFullHeight, dashStyle, colorStyle)
					if not this.lines[key] then
						this.order[#this.order + 1] = key
					end
					this.lines[key], this.dashes[key] = text, dashStyle
					this.full[key], this.styles[key] = useFullHeight, colorStyle
					this.height = this.height + 16
					this.last = key
					lineTemplate = lineTemplate or this.parentModule.lineTemplate
					local line = this.frames[key]
					if line and line.template ~= lineTemplate then
						if line.OnFree then
							line:OnFree(this)
						end
						line = nil
					end
					if not line then
						line = Line(lineTemplate)
						this.frames[key] = line
					end
					line.used, line.objectiveKey = true, key
					return { Text = {
						GetText = function()
							return text
						end,
					} }
				end
				-- ObjectiveTrackerBlockMixin:AddProgressBar: under the last line, nil without one; its percent
				-- (ObjectiveTrackerProgressBarMixin:SetPercent) lands in block.bars by that line's key.
				block.AddProgressBar = function(this)
					local key = this.last
					if key == nil then
						return nil
					end
					this.bars = this.bars or {}
					this.height = this.height + 25
					return {
						SetPercent = function(_, percent)
							this.bars[key] = percent
						end,
					}
				end
				-- ObjectiveTrackerBlockMixin:AddTimerBar (#1078): under the last region, nil without one; each call is
				-- recorded in block.timers as {parent, duration, startTime}, in call order, and the bar becomes the last
				-- region as the client makes it, so a second call in a row would anchor on the first bar.
				block.AddTimerBar = function(this, duration, startTime)
					local key = this.last
					if key == nil then
						return nil
					end
					this.timers = this.timers or {}
					this.timers[#this.timers + 1] = { parent = key, duration = duration, startTime = startTime }
					this.last = "timer:" .. tostring(key)
					this.height = this.height + 25
					return {}
				end
				self.liveBlocks[id] = block
			end
			block.used = true
			return block
		end
		function module:LayoutBlock(block)
			if self.contentsHeight + block.height + 4 > self.availableHeight then
				return false
			end
			self.contentsHeight = self.contentsHeight + block.height + 4
			self.layoutOrder[#self.layoutOrder + 1] = block.id
			-- ObjectiveTrackerModuleMixin:LayoutBlock (Blizzard_ObjectiveTrackerModule.lua:349): release the lines
			-- this layout no longer uses, then let an anim block play its fanfare.
			if block.FreeUnusedLines then
				block:FreeUnusedLines()
			end
			if block.OnLayout then
				block:OnLayout()
			end
			return true
		end
		function module:GetContextMenuParent()
			return self
		end
		-- Blizzard_ObjectiveTrackerModule.lua:634-649; an anim block glows on layout while its key needs a fanfare
		-- (Blizzard_ObjectiveTrackerAnimTemplates.lua:97-100), recorded in h.fanfares, and every layout ends clearing
		-- them (EndLayout).
		function module:SetNeedsFanfare(key)
			self.fanfares = self.fanfares or {}
			self.fanfares[key] = true
		end
		function module:NeedsFanfare(key)
			return self.fanfares and self.fanfares[key]
		end
		function module:MarkDirty()
			self.layoutOrder = {}
			self.availableHeight, self.contentsHeight = h.trackerRoom or math.huge, 0
			for _, block in pairs(self.liveBlocks) do
				block.used, block.lines, block.order, block.dashes = false, {}, {}, {}
				block.bars, block.last, block.timers = nil, nil, nil
				block.full, block.styles, block.height = {}, {}, 0
				for _, line in pairs(block.frames) do
					line.used = false
				end
			end
			h.call(self.LayoutContents, self)
			for _, id in ipairs(self.layoutOrder) do
				if
					self.blockTemplate == "ObjectiveTrackerAnimBlockTemplate"
					and self.fanfares
					and self.fanfares[id]
				then
					h.fanfares[#h.fanfares + 1] = id
				end
			end
			self.fanfares = nil
		end
	end

	-- Shared/Scroll (ScrollBox.lua, ScrollBoxLinearView.lua, ScrollUtil.lua, DataProvider.lua): the list mixin and
	-- its view, emulated enough that a list builds only the elements its viewport shows, as the client's does. The
	-- specs read the rows through the frame tree, so what is off screen must not exist.
	local ScrollBoxListMixin = {}
	function ScrollBoxListMixin:Init(view)
		self.view = view
		view.scrollBox = self
		self.scrollPercentage, self.active, self.pool, self.frames = 0, {}, {}, {}
		self:Refresh()
	end
	function ScrollBoxListMixin:GetView()
		return self.view
	end
	function ScrollBoxListMixin:SetDataProvider(provider, retainScrollPosition)
		self.dataProvider = provider
		if not retainScrollPosition then
			self.scrollPercentage = 0
		end
		self:Refresh()
	end
	function ScrollBoxListMixin:RemoveDataProvider()
		self.dataProvider = nil
		self:Refresh()
	end
	function ScrollBoxListMixin:HasDataProvider()
		return self.dataProvider ~= nil
	end
	function ScrollBoxListMixin:GetScrollPercentage()
		return self.scrollPercentage
	end
	function ScrollBoxListMixin:SetScrollPercentage(percentage)
		percentage = math.max(0, math.min(1, percentage))
		if percentage ~= self.scrollPercentage then
			self.scrollPercentage = percentage
			self:Refresh()
		end
	end
	function ScrollBoxListMixin:SetScrollAllowed() end
	function ScrollBoxListMixin:ScrollToBegin()
		self:SetScrollPercentage(0)
	end
	function ScrollBoxListMixin:ScrollToEnd()
		self:SetScrollPercentage(1)
	end
	function ScrollBoxListMixin:GetPanExtent()
		return self.panExtent or 0
	end
	function ScrollBoxListMixin:GetDerivedScrollRange()
		return math.max(0, self:GetPanExtent() - self:GetHeight())
	end
	function ScrollBoxListMixin:GetDerivedScrollOffset()
		return self:GetDerivedScrollRange() * self.scrollPercentage
	end
	function ScrollBoxListMixin:ScrollToOffset(offset)
		local range = self:GetDerivedScrollRange()
		self:SetScrollPercentage(range > 0 and offset / range or 0)
	end
	function ScrollBoxListMixin:GetFrames()
		return unpack(self.active) -- multi-value: every active frame, as the client returns them
	end
	function ScrollBoxListMixin:GetFrameCount()
		return #self.active
	end
	function ScrollBoxListMixin:FindFrame(elementData)
		for _, frame in ipairs(self.active) do
			if frame.elementData == elementData then
				return frame
			end
		end
	end
	function ScrollBoxListMixin:Acquire()
		local frame = table.remove(self.pool)
		if frame then
			return frame
		end
		frame = G.CreateFrame(self.view.template, nil, self)
		self.frames[#self.frames + 1] = frame
		return frame
	end
	-- Lays the data provider's elements out from the fixed extents and keeps only the ones the viewport shows.
	function ScrollBoxListMixin:Refresh()
		local provider = self.dataProvider
		local total = provider and provider:GetSize() or 0
		local spacing = self.view.spacing or 0
		local extents, offsets, pan = {}, {}, 0
		for index = 1, total do
			local extent = self.view:GetElementExtent(index, provider:Find(index))
			extents[index] = extent
			offsets[index] = pan
			pan = pan + extent + spacing
		end
		self.panExtent = pan > 0 and pan - spacing or 0
		for index = 1, #self.active do
			local frame = self.active[index]
			frame:Hide()
			self.pool[#self.pool + 1] = frame
		end
		self.active = {}
		if total == 0 then
			return
		end
		local scroll, viewport = self:GetDerivedScrollOffset(), self:GetHeight()
		local first = 1
		while first <= total and offsets[first] + extents[first] <= scroll do
			first = first + 1
		end
		for index = first, total do
			if offsets[index] >= scroll + viewport then
				break
			end
			local data = provider:Find(index)
			local frame = self:Acquire()
			frame.elementData = data
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", 0, -(offsets[index] - scroll))
			frame:Show()
			self.view.initializer(frame, data)
			self.active[#self.active + 1] = frame
		end
	end
	G.CreateScrollBoxListLinearView = function(_, _, _, _, spacing)
		local view = { spacing = spacing or 0 }
		function view:SetElementExtent(extent)
			self.elementExtent = extent
		end
		function view:SetElementExtentCalculator(calculator)
			self.extentCalculator = calculator
		end
		function view:SetElementInitializer(template, initializer)
			self.template, self.initializer = template, initializer
		end
		function view:SetPadding(_, _, _, _, pad)
			self.spacing = pad or self.spacing
		end
		function view:SetFrameFactoryResetter() end
		function view:GetElementExtent(index, elementData)
			if self.elementExtent ~= nil then
				return self.elementExtent
			end
			if self.extentCalculator then
				return self.extentCalculator(index, elementData)
			end
			return 0
		end
		return view
	end
	G.ScrollUtil = {
		InitScrollBoxListWithScrollBar = function(scrollBox, scrollBar, view)
			scrollBox.scrollBar = scrollBar
			scrollBox:Init(view)
		end,
	}
	G.CreateDataProvider = function(tbl)
		local values = {}
		for index, value in ipairs(tbl or {}) do
			values[index] = value
		end
		return {
			GetSize = function()
				return #values
			end,
			Find = function(_, index)
				return values[index]
			end,
		}
	end

	local STOCK = {
		-- Mainline/SharedUIPanelTemplates.xml:1587 and .lua:1763: the highlight is the normal art, or the pushed art
		-- while the mouse is down.
		AlphaHighlightButtonTemplate = function(frame)
			function frame.UpdateHighlightForState(self)
				local art = self.isPressed and self.PushedTexture or self.NormalTexture
				self:SetHighlightAtlas(art:GetAtlas())
			end
			frame.scripts.OnLoad = frame.UpdateHighlightForState
		end,
		-- The client's tutorial box; ForeverCore's tracker hint uses it for art only, with no Blizzard script.
		GlowBoxTemplate = noop,
		QuestLogBorderFrameTemplate = noop,
		-- Blizzard_FrameXML/SecureTemplates.lua: SecureActionButton_ShouldUseOnKeyDown follows the
		-- ActionButtonUseKeyDown CVar when the button has no useOnKeyDown attribute, and SecureActionButton_OnClick
		-- runs the action on the down event that setting picks. A click the button did not RegisterForClicks for
		-- never reaches OnClick. Each action that runs is recorded in `actions` for the specs.
		SecureActionButtonTemplate = function(frame)
			frame.clicks, frame.actions = {}, {}
			local function Registered(mouseButton, down)
				local event = mouseButton .. (down and "Down" or "Up")
				for _, name in ipairs(frame.clicks) do
					if name == event or name == (down and "AnyDown" or "AnyUp") then
						return true
					end
				end
				return false
			end
			frame.scripts.OnClick = function(self, mouseButton, down)
				down = down == true
				mouseButton = mouseButton or "LeftButton"
				if not Registered(mouseButton, down) then
					return
				end
				local useOnKeyDown = self:GetAttribute("useOnKeyDown")
				if useOnKeyDown == nil then
					useOnKeyDown = G.GetCVar("ActionButtonUseKeyDown") ~= "0"
				end
				if not ((down and useOnKeyDown) or (not down and not useOnKeyDown)) then
					return
				end
				frame.actions[#frame.actions + 1] = {
					type = self:GetAttribute("type1"),
					item = self:GetAttribute("item"),
					macrotext = self:GetAttribute("macrotext"),
				}
			end
		end,
		CooldownFrameTemplate = noop,
		-- Blizzard_SharedXML/Camelot/ProgressBars/ColoredProgressBar.xml: the reputation and skills bars' stat bar, its
		-- background, its masked fill and the mixin that sizes the fill to a percent. The bar's own background art has
		-- no anchors and fills the frame, and its fill is masked by the template's own mask.
		ColoredProgressBarTemplate = function(frame)
			frame:SetSize(67, 29)
			local background = frame:CreateTexture(nil, "BACKGROUND")
			background:SetAtlas("common-stat-bar-BG")
			background:SetAllPoints()
			local fill = frame:CreateTexture(nil, "BORDER")
			fill.parentKey, frame.Fill = "Fill", fill
			fill:SetAtlas("common-stat-bar-white", true)
			fill:SetSize(0, 15)
			fill:SetPoint("LEFT")
			local mask = frame:CreateMaskTexture(nil, "BORDER")
			mask.parentKey, frame.Mask = "Mask", mask
			mask:SetAtlas("common-stat-bar-Mask", true)
			mask:SetSize(67, 29)
			mask:SetPoint("LEFT")
			mask:SetPoint("RIGHT")
			fill:AddMaskTexture(mask)
			local text = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
			text.parentKey, frame.Text = "Text", text
			text:SetSize(0, 20)
			text:SetPoint("LEFT")
			text:SetPoint("RIGHT")
			function frame:SetText(value)
				self.Text:SetText(value)
			end
			function frame:SetFillWidth(width)
				self.Fill:SetWidth(width)
			end
			function frame:SetFillPercent(percent)
				local p = math.min(1, math.max(0, percent))
				self:SetFillWidth(p * self:GetWidth())
				self.Fill:SetTexCoord(0, p, 1, 0)
			end
			frame:SetFillPercent(0)
		end,
		-- Mainline/AlertFrameSystems.xml:173-327: the achievement toast's art and text where the template puts them; the
		-- glow and shine only animate, and are left out.
		AchievementAlertFrameTemplate = function(frame)
			frame.hidden = true
			frame:SetSize(300, 101)
			local function Key(region, key)
				region.parentKey, frame[key] = key, region
				return region
			end
			Key(frame:CreateTexture(nil, "BACKGROUND"), "Background"):SetAtlas("ui-achievement-alert-background", true)
			frame.Background:SetPoint("CENTER")
			local unlocked = Key(frame:CreateFontString(nil, "BACKGROUND", "GameFontBlackTiny"), "Unlocked")
			unlocked:SetSize(200, 12)
			unlocked:SetPoint("TOP", 7, -23)
			unlocked:SetText("Achievement Unlocked")
			local name = Key(frame:CreateFontString(nil, "BACKGROUND", "GameFontHighlight"), "Name")
			name:SetSize(155, 36)
			name:SetPoint("TOP", unlocked, "BOTTOM")
			name:SetMaxLines(2)
			name:SetJustifyH("CENTER")
			name:SetJustifyV("MIDDLE")
			local icon = Key(NewRegion("Frame", nil, frame), "Icon")
			icon:SetSize(78, 75)
			icon:SetPoint("TOPLEFT", -4, -15)
			local texture = icon:CreateTexture(nil, "ARTWORK")
			texture.parentKey, icon.Texture = "Texture", texture
			texture:SetSize(52, 52)
			texture:SetPoint("CENTER")
			local overlay = icon:CreateTexture(nil, "OVERLAY")
			overlay.parentKey, icon.Overlay = "Overlay", overlay
			overlay:SetAtlas("ui-achievement-iconframe", true)
			overlay:SetPoint("CENTER", -1, 2)
			local shield = Key(NewRegion("Frame", nil, frame), "Shield")
			shield:SetSize(64, 64)
			shield:SetPoint("TOPRIGHT", -8, -15)
			local shieldIcon = shield:CreateTexture(nil, "BACKGROUND")
			shieldIcon:SetAtlas("ui-achievement-shield-1", true)
			shieldIcon:SetPoint("TOPRIGHT", 1, -6)
		end,
		-- SharedTooltipTemplates.xml: the stock bordered tooltip backdrop.
		SharedButtonSmallTemplate = noop,
		-- SharedXMLBase InputBoxTemplate: the stock single-line edit box art (the Forever addons link window's).
		InputBoxTemplate = noop,
		SearchBoxTemplate = function(frame)
			Internal("FontString", frame, "Instructions")
		end,
		ScrollFrameTemplate = function(frame)
			Internal("Frame", frame, "ScrollBar")
		end,
		-- Shared/Scroll/ScrollTemplates.xml:4: the list scroll box's own mixin.
		WowScrollBoxList = function(frame)
			G.Mixin(frame, ScrollBoxListMixin)
			-- ScrollBox.xml:20: ScrollBoxBaseTemplate sets clipChildren, so a row past the viewport's edge is cut.
			frame.clipsChildren = true
		end,
		MinimalScrollBar = noop,
		LargeSideTabButtonTemplate = function(frame)
			Internal("Texture", frame, "Icon")
		end,
		-- Blizzard_ObjectiveTrackerShared.xml:217: the plain objective line, a text region and an icon that start out
		-- empty or hidden. ForeverCore's UI/TrackerSection.xml declares a line inheriting this one, so the chain a
		-- frame built from ForeverTrackerInteractiveLineTemplate resolves ends here.
		ObjectiveTrackerLineTemplate = function(frame)
			Internal("FontString", frame, "Text"):SetText("")
			Internal("Texture", frame, "Icon"):Hide()
		end,
		ObjectiveTrackerModuleTemplate = TrackerModule,
		ObjectiveTrackerPOIButtonTemplate = noop,
		-- Mainline/SharedUIPanelTemplates.xml:566-662: the portrait's container is a real child (level 400) so a dump
		-- has the portrait the addon sets and what it adds there; the title and close button are stock innards.
		PortraitFrameTemplate = function(frame)
			local container = NewRegion("Frame", nil, frame)
			container.parentKey, frame.PortraitContainer, container.level = "PortraitContainer", container, 400
			container:SetSize(1, 1)
			container:SetPoint("TOPLEFT")
			local portrait = container:CreateTexture(nil, "OVERLAY")
			portrait.parentKey, container.portrait = "portrait", portrait
			portrait:SetSize(62, 62)
			portrait:SetPoint("TOPLEFT", -5, 7)
			local mask = container:CreateMaskTexture(nil, "OVERLAY")
			mask.parentKey, container.CircleMask = "CircleMask", mask
			mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
			mask:SetPoint("TOPLEFT", portrait, "TOPLEFT", 2, 0)
			mask:SetPoint("BOTTOMRIGHT", portrait, "BOTTOMRIGHT", -2, 4)
			portrait:AddMaskTexture(mask)
			Internal("FontString", frame, "TitleText")
			Internal("Button", frame, "CloseButton")
			frame.SetTitle = function(self, title)
				self.TitleText:SetText(title)
			end
			frame.GetPortrait = function(self)
				return self.PortraitContainer.portrait
			end
		end,
		-- Mainline/SharedUIPanelTemplates.xml (InsetFrameTemplate): the marble Bg and the inner NineSlice.
		InsetFrameTemplate = function(frame)
			Internal("Texture", frame, "Bg")
			Internal("Frame", frame, "NineSlice")
		end,
		-- Shared/Button/CheckButtonTemplates.xml: the stock label beside the square art.
		UICheckButtonTemplate = function(frame)
			frame.Text = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
			frame.Text:SetPoint("LEFT", frame, "RIGHT", -2, 0)
		end,
		-- Blizzard_Menu/Mainline/MenuTemplates.xml: the drop-down's text holder and arrow. SetupMenu runs the
		-- caller's generator once and keeps its radios, so a spec can pick one the way a click on the menu would.
		WowStyle1DropdownTemplate = function(frame)
			Internal("Texture", frame, "Arrow")
			local text = Internal("FontString", frame, "Text")
			function frame:SetupMenu(generator)
				self.menuGenerator = generator
				return self
			end
			-- The client builds the menu when it is opened; a spec asks for the same list to pick one.
			function frame:RefreshMenu()
				self.radios = {}
				self.menuGenerator(self, {
					CreateRadio = function(_, label, isSelected, setSelected, data)
						local radio = { label = label, isSelected = isSelected, setSelected = setSelected, data = data }
						self.radios[#self.radios + 1] = radio
						if isSelected() then
							text:SetText(label)
						end
					end,
				})
				return self
			end
			function frame:SelectRadio(index)
				self:RefreshMenu()
				local radio = assert(self.radios[index], "no drop-down radio " .. tostring(index))
				radio.setSelected(radio.data)
				text:SetText(radio.label)
				return self
			end
		end,
		-- Shared/TabSystem/TabSystemTemplates.xml: the top-tab art and selected font.
		TabSystemTopButtonTemplate = function(frame)
			Internal("FontString", frame, "Text")
			frame.HandleRotation = noop
			frame.SetTabSelected = function(self, selected)
				self:SetEnabled(not selected)
				self:SetNormalFontObject(selected and "GameFontHighlightSmall" or "GameFontNormalSmall")
			end
		end,
		MapPinPingTemplate = function(frame)
			G.Mixin(frame, G.MapPinPingMixin)
		end,
		-- Blizzard_PagedContent/Blizzard_PagingControls.xml: the spellbook's page arrows, 32px file art.
		PagingControlsPrevPageButtonTemplate = function(frame)
			frame:SetSize(32, 32)
		end,
		PagingControlsNextPageButtonTemplate = function(frame)
			frame:SetSize(32, 32)
		end,
		CollapseButtonTemplate = function(frame)
			Internal("Texture", frame, "Icon")
			frame.UpdateCollapsedState = function(self, collapsed)
				self.Icon:SetAtlas(collapsed and "common-button-list-plus" or "common-button-list-minus", true)
			end
		end,
		-- Mainline/SharedUIPanelTemplates.xml:932: parentArray="Tabs", its label the ButtonText.
		PanelTabButtonTemplate = function(frame)
			Internal("FontString", frame, "Text")
			local parent = frame.parent
			parent.Tabs = parent.Tabs or {}
			parent.Tabs[#parent.Tabs + 1] = frame
		end,
	}

	local ApplyTemplate

	-- Anchors are applied after the whole template is built, so a relativeKey may name a later sibling.
	local function Anchor(region, node, deferred)
		deferred[#deferred + 1] = function()
			local attrs, relativeTo = node.attrs, nil
			if attrs.relativeKey then
				relativeTo = region
				for part in attrs.relativeKey:gmatch("[^.]+") do
					relativeTo = part == "$parent" and relativeTo:GetParent() or relativeTo[part]
				end
			elseif attrs.relativeTo then
				relativeTo = G[attrs.relativeTo]
			end
			local x, y = tonumber(attrs.x), tonumber(attrs.y)
			for _, child in ipairs(node.children) do
				assert(child.tag == "Offset", "unsupported <" .. child.tag .. "> in <Anchor>")
				x, y = tonumber(child.attrs.x), tonumber(child.attrs.y)
			end
			region:SetPoint(attrs.point, relativeTo or region.parent, attrs.relativePoint or attrs.point, x, y)
		end
	end

	local Build

	local function BuildRegion(frame, node, layer, deferred)
		local attrs = node.attrs
		local region = NewRegion(node.tag, nil, frame)
		region.layer, region.subLevel = layer.level, tonumber(layer.textureSubLevel)
		if attrs.parentKey then
			region.parentKey = attrs.parentKey
			frame[attrs.parentKey] = region
		end
		if attrs.atlas then
			region:SetAtlas(attrs.atlas, attrs.useAtlasSize == "true")
		end
		if attrs.file then
			region:SetTexture(attrs.file)
		end
		if node.tag == "FontString" then
			region.font = attrs.inherits
			region.text = attrs.text
			region.justifyH = attrs.justifyH
			region.wordWrap = attrs.wordwrap and attrs.wordwrap == "true"
		end
		region.alphaMode = attrs.alphaMode
		region.hidden = attrs.hidden == "true"
		if attrs.setAllPoints == "true" then
			region:SetAllPoints()
		end
		Build(region, node, deferred)
	end

	-- Applies one element's children to a region: sizes, anchors, layers, child frames and scripts.
	function Build(region, node, deferred)
		for _, child in ipairs(node.children) do
			local tag, attrs = child.tag, child.attrs
			if tag == "Size" then
				region:SetSize(tonumber(attrs.x), tonumber(attrs.y))
			elseif tag == "Anchors" then
				for _, anchor in ipairs(child.children) do
					Anchor(region, anchor, deferred)
				end
			elseif tag == "Layers" then
				for _, layer in ipairs(child.children) do
					for _, element in ipairs(layer.children) do
						assert(SUPER[element.tag] == "Region", "unsupported layer <" .. element.tag .. ">")
						BuildRegion(region, element, layer.attrs, deferred)
					end
				end
			elseif tag == "Frames" then
				for _, element in ipairs(child.children) do
					local frame = NewRegion(element.tag, element.attrs.name, region)
					if element.attrs.parentKey then
						frame.parentKey = element.attrs.parentKey
						region[element.attrs.parentKey] = frame
					end
					ApplyTemplate(frame, element, deferred)
				end
			elseif tag == "Scripts" then
				for _, script in ipairs(child.children) do
					local method = assert(script.attrs.method, "only method= scripts are supported")
					region.scripts[script.tag] = function(self, ...)
						return self[method](self, ...) -- multi-value: a script returns what its method returns
					end
				end
			elseif tag == "NormalTexture" or tag == "PushedTexture" then
				-- A button's state art fills the button; the pushed art shows only while it is pressed.
				local art = { tag = "Texture", attrs = attrs, children = child.children }
				BuildRegion(region, art, { level = "ARTWORK" }, deferred)
				local texture = region[assert(attrs.parentKey, "a state texture needs a parentKey")]
				texture:SetAllPoints()
				texture.hidden = tag == "PushedTexture"
			elseif tag == "Color" then
				region:SetColorTexture(tonumber(attrs.r), tonumber(attrs.g), tonumber(attrs.b), tonumber(attrs.a))
			elseif tag == "MaskedTextures" then
				-- No spec sees a mask; the masked texture keeps the mask's file for tools/screenshots.py.
				for _, masked in ipairs(child.children) do
					deferred[#deferred + 1] = function()
						region.parent[masked.attrs.childKey].maskFile = region.file
					end
				end
			else
				error("unsupported <" .. tag .. "> in the addon XML")
			end
		end
	end

	-- A frame element or a named template: its inherits, then its mixin, then its own children, then OnLoad.
	function ApplyTemplate(frame, node, deferred)
		local attrs = node.attrs
		for name in (attrs.inherits or ""):gmatch("[^,%s]+") do
			if templates[name] then
				ApplyTemplate(frame, templates[name], deferred)
			else
				local stock = assert(STOCK[name], "unknown template " .. name .. ": add it to the harness's STOCK list")
				frame.stockTemplate = frame.stockTemplate and frame.stockTemplate .. ", " .. name or name
				stock(frame)
			end
		end
		if attrs.mixin then
			for name in attrs.mixin:gmatch("[^,%s]+") do
				G.Mixin(frame, (assert(G[name], "unknown mixin " .. name)))
			end
		end
		frame.hidden = frame.hidden or attrs.hidden == "true"
		if attrs.setAllPoints == "true" then
			frame:SetAllPoints()
		end
		Build(frame, node, deferred)
	end

	local function Instantiate(frame, templateNames)
		local deferred = {}
		ApplyTemplate(frame, { attrs = { inherits = templateNames }, children = {} }, deferred)
		for _, apply in ipairs(deferred) do
			apply()
		end
		if frame.scripts.OnLoad then
			h.call(frame.scripts.OnLoad, frame)
		end
	end

	local function LoadXML(path)
		local file = assert(io.open(path))
		local tree = ParseXML(file:read("*a"))
		file:close()
		for _, ui in ipairs(tree.children) do
			for _, element in ipairs(ui.children) do
				if element.tag == "Binding" then
					assert(element.attrs.name and element.attrs.default, path .. ": binding needs a name and default")
				else
					assert(element.attrs.virtual == "true", path .. ": only virtual templates are supported")
					templates[element.attrs.name] = element
				end
			end
		end
	end

	--[[ The client API ]]

	G.CreateFrame = function(objectType, name, parent, template)
		h.counts.CreateFrame = h.counts.CreateFrame + 1
		local frame = NewRegion(objectType, name, parent)
		-- The map sidebar starts laid out; screenshots feed its measured rect back on later passes.
		if name == "AdventureGuideForeverPanel" then
			-- options.panelHeight: a spec about every card at once asks for a panel tall enough to hold them.
			frame.rect = { 0, 0, 306, options.panelHeight or 535 }
		end
		frame.template = template
		if template then
			Instantiate(frame, template)
		end
		return frame
	end

	local timers = {}
	G.C_Timer = {
		After = function(_, fn)
			h.counts.After = h.counts.After + 1
			timers[#timers + 1] = fn
		end,
		NewTicker = function(_, fn)
			h.counts.tickers = h.counts.tickers + 1
			local ticker = { fn = fn }
			function ticker.Cancel()
				h.ticking[ticker] = nil
			end
			h.ticking[ticker] = true
			return ticker
		end,
	}
	-- The tickers still running, each with its `fn`.
	h.ticking = {}
	-- Runs each running ticker once, as its period passing would.
	function h.tickers()
		for ticker in pairs(h.ticking) do
			h.call(ticker.fn)
		end
	end
	-- How many tickers run now, ForeverCore's own included.
	function h.TickerCount()
		local count = 0
		for _ in pairs(h.ticking) do
			count = count + 1
		end
		return count
	end
	-- One rendered frame: GetTime moves on, as the client's per-frame clock does, then every visible OnUpdate runs.
	function h.frame()
		h.time = h.time + 1 / 60
		for _, frame in ipairs(h.frames) do
			if frame.scripts.OnUpdate and frame:IsVisible() then
				h.call(frame.scripts.OnUpdate, frame, 1 / 60)
			end
		end
	end
	-- Runs one frame: the timers queued now, not the ones they queue. Returns how many ran.
	function h.tick()
		h.clock = h.clock + h.frameTime
		local due = timers
		timers = {}
		for _, fn in ipairs(due) do
			h.call(fn)
		end
		h.frame()
		return #due
	end
	-- Runs queued timers, and any they queue, the way the next frames would.
	function h.flush()
		for _ = 1, 1000 do
			if #timers == 0 then
				h.frame()
				if #timers == 0 then
					return
				end
			end
			h.clock = h.clock + h.frameTime
			local due = timers
			timers = {}
			for _, fn in ipairs(due) do
				h.call(fn)
			end
		end
		error("C_Timer.After keeps queueing itself")
	end

	local loaded, onLoaded, afterAll = {}, {}, {}
	function h.fire(event, ...)
		if event == "ADDON_LOADED" then
			local name = ...
			loaded[name] = true
			for _, callback in ipairs(onLoaded[name] or {}) do
				h.call(callback)
			end
			onLoaded[name] = nil
		end
		for _, frame in ipairs(h.frames) do
			if frame.events and frame.events[event] and frame.scripts.OnEvent then
				h.call(frame.scripts.OnEvent, frame, event, ...)
			end
		end
		-- As the client's wait does: only an event fired after the wait was asked counts toward it.
		for index = #afterAll, 1, -1 do
			local waiting = afterAll[index]
			waiting.seen[event] = true
			local ready = true
			for _, name in ipairs(waiting.events) do
				ready = ready and waiting.seen[name] == true
			end
			if ready then
				table.remove(afterAll, index)
				h.call(waiting.callback)
			end
		end
	end
	G.EventUtil = {
		ContinueOnAddOnLoaded = function(name, callback)
			if loaded[name] then
				callback()
			else
				onLoaded[name] = onLoaded[name] or {}
				table.insert(onLoaded[name], callback)
			end
		end,
		ContinueAfterAllEvents = function(callback, ...)
			afterAll[#afterAll + 1] = { callback = callback, events = { ... }, seen = {} }
		end,
	}
	local registry = {}
	G.ShowUIPanel = function(frame)
		if h.combat then
			error("cannot manage panels in combat")
		end
		if frame:GetAttribute("UIPanelLayout-area") then
			if h.uiPanel and h.uiPanel ~= frame then
				h.uiPanel:Hide()
			end
			h.uiPanel = frame
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", G.UIParent, "TOPLEFT", 16, -116)
		end
		frame:Show()
		-- The panel manager tells its callbacks the panel is shown, after the show, as the client's ShowUIPanel does.
		if frame:IsShown() then
			G.EventRegistry:TriggerEvent("UIParentPanelManager.ShowUIPanel", frame)
		end
	end
	G.HideUIPanel = function(frame)
		if h.combat then
			return
		end
		if h.uiPanel == frame then
			h.uiPanel = nil
		end
		frame:Hide()
		-- The panel manager tells its callbacks the panel is hidden, after the hide, as the client's HideUIPanel does.
		G.EventRegistry:TriggerEvent("UIParentPanelManager.HideUIPanel", frame)
	end
	G.EventRegistry = {
		RegisterCallback = function(_, event, callback, owner)
			registry[event] = registry[event] or {}
			table.insert(registry[event], { callback = callback, owner = owner })
		end,
		TriggerEvent = function(_, event, ...)
			for _, entry in ipairs(registry[event] or {}) do
				h.call(entry.callback, entry.owner, ...)
			end
		end,
	}
	function h.TriggerEvent(event, ...)
		G.EventRegistry:TriggerEvent(event, ...)
	end
	-- The world map's panel manager (UIParentPanelManager.lua) shows or hides the frame and then fires the event
	-- every panel under the map listens to. The map's own show and hide paths drive the guide's shown callback.
	function h.SetWorldMapShown(shown)
		h.map:SetShown(shown)
		G.EventRegistry:TriggerEvent(
			shown and "UIParentPanelManager.ShowUIPanel" or "UIParentPanelManager.HideUIPanel",
			h.map
		)
	end
	-- CreateSecureDelegate: the client wraps a Lua function so a call from addon code runs with secure execution
	-- taint. The sim models it (forever_sim/tooltip.lua) as clearing taint for the call then restoring the caller's.
	-- Calls through a delegate are counted, so a spec can tell an opener that ran through the shared secure opener
	-- from a caller that ran the restricted client function itself (cjber/forever-core#333).
	local function CountedDelegate(fn)
		return function(...)
			h.counts.secureCalls = h.counts.secureCalls + 1
			return fn(...) -- multi-value: the wrapped client function's results pass through
		end
	end
	G.CreateSecureDelegate = G.CreateSecureDelegate or CountedDelegate
	-- Core 1.8 dispatches restricted client APIs through securecallfunction. The harness does not model the
	-- client's taint boundary, so preserve the call contract with a direct invocation and count it like the
	-- historical delegate path.
	G.securecallfunction = function(fn, ...)
		h.counts.secureCalls = h.counts.secureCalls + 1
		return fn(...) -- multi-value: the wrapped client function's results pass through
	end
	G.hooksecurefunc = function(target, name, hook)
		if type(target) == "string" then
			target, name, hook = G, target, name
		end
		local original = assert(target[name], "hooksecurefunc: no " .. tostring(name))
		target[name] = function(...)
			local results = { original(...) }
			hook(...)
			return unpack(results) -- multi-value: a secure hook returns the original's results
		end
	end
	G.CreateFromMixins = function(...)
		return G.Mixin({}, ...)
	end
	G.Mixin = function(object, ...)
		for _, mixin in ipairs({ ... }) do
			for key, value in pairs(mixin) do
				object[key] = value
			end
		end
		return object
	end
	G.InCombatLockdown = function()
		return h.combat
	end
	-- ForeverCore drives the game's tracker visibility through a state driver; only the fixed "show"/"hide" states
	-- it registers are modelled.
	G.RegisterStateDriver = function(frame, attribute, state)
		if attribute == "visibility" then
			if state == "hide" then
				frame:Hide()
			elseif state == "show" then
				frame:Show()
			end
		end
	end
	G.UnregisterStateDriver = function() end
	G.IsInGroup = function()
		return h.group == true
	end
	-- The client's console variables (h.cvars, from options.cvars); SetCVar fires CVAR_UPDATE as the client does.
	-- Forever's ActionButtonUseKeyDown is 1 by default, as on the client the guide runs against.
	h.cvars = { questPOI = "1", ActionButtonUseKeyDown = "1", questLogOpen = "1", miniWorldMap = "1" }
	for key, value in pairs(options.cvars or {}) do
		h.cvars[key] = value
	end
	G.GetCVar = function(name)
		return h.cvars[name]
	end
	G.SetCVar = function(name, value)
		h.cvars[name] = tostring(value)
		h.fire("CVAR_UPDATE", name, tostring(value))
	end
	-- Shift held while `fn` runs: a shift-click.
	G.IsShiftKeyDown = function()
		return h.shift == true
	end
	function h.Shift(fn)
		h.shift = true
		fn()
		h.shift = false
	end
	-- Entering or leaving combat fires the same events the client does.
	function h.SetCombat(on)
		if on then
			h.fire("PLAYER_REGEN_DISABLED")
			h.combat = true
		else
			h.combat = false
			h.fire("PLAYER_REGEN_ENABLED")
		end
	end
	G.strtrim = function(text)
		return (text:match("^%s*(.-)%s*$"))
	end
	G.strlenutf8 = function(text)
		local _, count = text:gsub("[^\128-\191]", "")
		return count
	end
	G.GetBuildInfo = function()
		return "1.60.1", "69913", "Sep 1 2026", 16001
	end
	G.DEFAULT_CHAT_FRAME = {
		AddMessage = function(_, message)
			h.prints[#h.prints + 1] = message
		end,
	}
	-- The red error line; h.uiErrors holds each message in order. MAP_PIN_INVALID_MAP is left unset, so Core's
	-- fallback copy is what the specs read.
	G.UIErrorsFrame = {
		AddExternalErrorMessage = function(_, message)
			h.uiErrors[#h.uiErrors + 1] = message
		end,
	}
	-- Mainline/AlertFrames.lua:91-256: a queued subsystem shows up to maxAlerts toasts of its template, each from a
	-- pool and filled by its setUp, and queues up to maxQueue more; a toast's hide frees its place for the next.
	-- h.alerts holds every toast shown, in order.
	h.alerts = {}
	-- Blizzard_AchievementUI/Blizzard_AchievementUI_Bootstrap.lua:1: the UI the toast's Shield child needs (it calls
	-- AchievementShield_OnLoad from there). h.achievementUILoads counts the loads, and h.alertSystemUILoads freezes
	-- that count at the moment the subsystem is queued, so a spec can see the UI loaded first.
	h.achievementUILoads = 0
	G.AchievementFrame_LoadUI = function()
		h.achievementUILoads = h.achievementUILoads + 1
		return true
	end
	G.AlertFrame = NewRegion("Frame", "AlertFrame", G.UIParent)
	function G.AlertFrame.AddQueuedAlertFrameSubSystem(_, template, setUp, maxAlerts, maxQueue)
		h.alertSystemUILoads = h.achievementUILoads
		local system, free, shown, queued = {}, {}, 0, {}
		local function Show(...)
			local frame = table.remove(free)
			if not frame then
				frame = G.CreateFrame("Button", nil, G.UIParent, template)
				frame:SetScript("OnHide", function(self)
					shown = shown - 1
					free[#free + 1] = self
					local waiting = table.remove(queued, 1)
					if waiting then
						Show(unpack(waiting, 1, waiting.n))
					end
				end)
			end
			setUp(frame, ...)
			shown = shown + 1
			h.alerts[#h.alerts + 1] = frame
			frame:Show()
		end
		function system.AddAlert(_, ...)
			if shown < (maxAlerts or 2) then
				Show(...)
			elseif #queued < (maxQueue or 6) then
				queued[#queued + 1] = { n = select("#", ...), ... }
			else
				return false
			end
			return true
		end
		return system
	end
	G.AchievementAlertSystem = {}
	G.SlashCmdList = {}
	-- Mainline/SharedUIPanelTemplates.lua:439-640: tab i > 1 after tab i - 1, and the selected tab disabled.
	G.geterrorhandler = function()
		return function(message)
			h.errors[#h.errors + 1] = message
		end
	end
	G.PanelTemplates_SetNumTabs = function(frame, count)
		frame.numTabs = count
		for index = 2, count do
			frame.Tabs[index]:SetPoint("TOPLEFT", frame.Tabs[index - 1], "TOPRIGHT", 3, 0)
		end
	end
	G.PanelTemplates_SetTab = function(frame, id)
		frame.selectedTab = id
		for index = 1, frame.numTabs do
			local tab = frame.Tabs[index]
			tab.disabled = index == id
		end
	end
	G.UISpecialFrames = {}
	-- Key bindings: h.bindings maps a key to its action ("" when free); h.savedBindings counts SaveBindings calls.
	h.bindings, h.savedBindings = options.bindings or {}, {}
	G.GetBindingAction = function(key)
		return h.bindings[key] or ""
	end
	G.GetBindingKey = function(action)
		for key, bound in pairs(h.bindings) do
			if bound == action then
				return key
			end
		end
	end
	G.SetBinding = function(key, action)
		h.bindings[key] = action
		return true
	end
	G.GetCurrentBindingSet = function()
		return 1
	end
	G.SaveBindings = function(set)
		h.savedBindings[#h.savedBindings + 1] = set
	end
	-- C_CurrencyInfo.GetCoinTextureString (Blizzard_SharedXML/FormattingUtil.lua): copper as coins; plain here, since no
	-- spec reads the icons.
	G.C_CurrencyInfo = G.C_CurrencyInfo or {}
	G.C_CurrencyInfo.GetCoinTextureString = function(copper)
		local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
		local parts = {}
		parts[#parts + 1] = gold > 0 and gold .. "g" or nil
		parts[#parts + 1] = silver > 0 and silver .. "s" or nil
		parts[#parts + 1] = (rest > 0 or #parts == 0) and rest .. "c" or nil
		return table.concat(parts, " ")
	end
	-- C_Texture.GetAtlasInfo for the atlases AGF draws that aren't square, at their native sizes (wago.tools
	-- UiTextureAtlasMember; the Legacy ones from Forever's own set); any other is unknown, and Art takes it as square.
	-- Each atlas fills its own sheet here, so a texCoord in the dump is within the atlas, and the sheet stands for the
	-- atlas: SetTexture of it records the atlas, as tools/screenshots.py draws it.
	local ATLAS_SIZES = {
		["ui-journeys-renown-divider"] = { 733, 16 },
		["ui-journeys-renown-button"] = { 374, 112 },
		["tradeskills-star"] = { 20, 19 },
		["redbutton-expand"] = { 18, 19 },
		["redbutton-expand-pressed"] = { 18, 19 },
		["redbutton-highlight"] = { 18, 19 },
		["questlog-icon-setting"] = { 15, 16 },
		["options_listexpand_left"] = { 12, 26 },
		["options_listexpand_right"] = { 28, 26 },
		["common-button-list-collapseexpand"] = { 64, 22 },
		["common-button-list-large"] = { 169, 69 },
		["common-button-list-large-hover"] = { 169, 69 },
		["common-button-list-large-selected"] = { 169, 69 },
		["minortalents-icon-book"] = { 40, 38 },
		["legacy-rewards-tracker-icon"] = { 108, 155 },
		["legacy-tree-frame-points-icon"] = { 50, 73 },
		["legacy-tree-frame-background"] = { 813, 510 },
		["pvpqueue-background-casual-alliance"] = { 387, 291 },
		["pvpqueue-background-casual-horde"] = { 387, 291 },
		["professions-recipe-background"] = { 675, 548 },
		["ui-ej-classic"] = { 786, 425 },
		-- The targeting frame's skull over a high-level target, set 1 at 1x (Blizzard_UnitFrame TargetFrame.xml).
		["ui-hud-unitframe-target-highleveltarget_icon"] = { 18, 23 },
		["questlog-main-background"] = { 307, 510 },
		["islands-queue-prop-compass"] = { 300, 297 },
		["adventureguide-ring"] = { 94, 95 },
	}
	h.SHEET = "atlas:"
	G.C_Texture = {
		GetAtlasInfo = function(atlas)
			local name = atlas:lower()
			local size = ATLAS_SIZES[name]
				or (name:match("^services%-number%-%d+$") and { 71, 79 })
				or (name:match("^professions%-recipe%-background%-") and { 675, 548 })
			if size then
				return {
					width = size[1],
					height = size[2],
					leftTexCoord = 0,
					rightTexCoord = 1,
					topTexCoord = 0,
					bottomTexCoord = 1,
					filename = h.SHEET .. atlas,
				}
			end
		end,
	}
	-- Items and spells: options.items maps an item ID to {name, icon}; anything else has neither yet. options.bags maps
	-- an item ID to how many the bags hold (h.bags, changed in place), and options.bank those the bank holds, which
	-- only a read asking for the bank counts (h.bank, changed in place).
	local items = options.items or {}
	h.bags = options.bags or {}
	h.bank = options.bank or {}
	G.C_Item = {
		RequestLoadItemDataByID = noop,
		-- Cached when the item's info reads, as the client's cache backs both (a spec's GetItemInfo stub counts).
		IsItemDataCachedByID = function(itemID)
			return G.C_Item.GetItemInfo(itemID) ~= nil
		end,
		GetItemCount = function(itemID, includeBank)
			return (h.bags[itemID] or 0) + (includeBank and (h.bank[itemID] or 0) or 0)
		end,
		GetItemNameByID = function(itemID)
			return items[itemID] and items[itemID].name
		end,
		GetItemQualityByID = function(itemID)
			return items[itemID] and items[itemID].quality
		end,
		GetItemIconByID = function(itemID)
			return items[itemID] and items[itemID].icon
		end,
		GetItemCooldown = function()
			return 0, 0, 1
		end,
		IsItemInRange = function()
			return nil
		end,
		IsUsableItem = function()
			return true, false
		end,
		GetItemInfo = function(itemID)
			local item = items[itemID]
			if not item then
				return nil
			end
			return item.name,
				item.link,
				item.quality,
				item.itemLevel,
				item.requiredLevel,
				item.itemType,
				item.itemSubType,
				item.maxStack,
				item.equipSlot,
				item.icon
		end,
	}
	G.ITEM_QUALITY_COLORS = {
		[1] = { r = 1, g = 1, b = 1 },
		[2] = { r = 0.12, g = 1, b = 0 },
		[3] = { r = 0, g = 0.44, b = 0.87 },
		[4] = { r = 0.64, g = 0.21, b = 0.93 },
	}
	G.INVTYPE_HEAD = "Head"
	G.C_Spell = {
		GetSpellTexture = function()
			return nil
		end,
	}
	function h.Slash(message)
		h.call(G.SlashCmdList.ADVENTUREGUIDEFOREVER, message)
	end

	G.QUESTS_LABEL = "Quests"
	G.UIParent = NewRegion("Frame", "UIParent")
	-- The minimap's addon compartment button (Blizzard_Minimap Mainline/AddonCompartment.xml).
	NewRegion("DropdownButton", "AddonCompartmentFrame", G.UIParent)

	-- The player.
	G.GetUnitSpeed = function()
		return 0, 7
	end
	-- Secret values (Core/Secret.lua): a value in h.secrets reads as secret, every other one as readable.
	-- h.Secret() makes a stand-in for a secret the client hands over: in h.secrets, and indexing, matching,
	-- concatenating, comparing or printing it raises an error, as the client's does.
	h.secrets = {}
	G.canaccessvalue = function(value)
		return value == nil or not h.secrets[value]
	end
	local function Refuse()
		error("attempt to use a secret value", 2)
	end
	function h.Secret()
		local secret = newproxy(true)
		local meta = getmetatable(secret)
		meta.__index, meta.__concat, meta.__eq, meta.__lt, meta.__le, meta.__len, meta.__tostring, meta.__call =
			Refuse, Refuse, Refuse, Refuse, Refuse, Refuse, Refuse, Refuse
		h.secrets[secret] = true
		return secret
	end
	G.UnitLevel = function()
		return player.level
	end
	-- Portraits are the client's; specs that read one replace this with their own texture.
	G.SetPortraitTexture = function(texture, unit)
		texture:SetTexture("portrait:" .. tostring(unit))
	end
	-- h.onTaxi stands for a flight in the air.
	G.UnitOnTaxi = function()
		return h.onTaxi == true
	end
	-- WoW: Forever's cap.
	G.GetMaxPlayerLevel = function()
		return 60
	end
	G.UnitFactionGroup = function()
		return player.faction, player.faction
	end
	G.UnitRace = function()
		return "Race", "Race", player.raceID
	end
	G.UnitClass = function()
		return "Class", "CLASS", player.classID
	end
	-- The client's class tokens by class ID; QuestieDB's corrections switch on the token UnitClassBase returns.
	local CLASS_TOKEN = {
		"WARRIOR",
		"PALADIN",
		"HUNTER",
		"ROGUE",
		"PRIEST",
		"DEATHKNIGHT",
		"SHAMAN",
		"MAGE",
		"WARLOCK",
		"MONK",
		"DRUID",
	}
	G.UnitClassBase = function()
		return CLASS_TOKEN[player.classID] or "WARRIOR"
	end
	-- Rest: a spec sets player.rested (false for none: the client gives nil), player.xpMax and
	-- player.resting; by default the bar is half rested, so no route ends at an inn.
	G.GetXPExhaustion = function()
		return player.rested or nil
	end
	G.UnitXPMax = function()
		return player.xpMax
	end
	G.IsResting = function()
		return player.resting == true
	end
	function h.MovePlayer(map, x, y)
		player.map, player.x, player.y = map, x, y
	end

	-- Quest log and completion: `log` entries are {id, title, level, complete, map, x, y, objectives, poi}; a spec
	-- edits h.log.
	local log = options.log or {}
	h.log = log
	h.titleRequests = {}
	h.watched = {}
	G.GetQuestLogQuestText = function(index)
		local quest = log[index]
		return quest and quest.description, quest and quest.objectiveText
	end
	G.BreakUpLargeNumbers = function(value)
		local text = tostring(value)
		while true do
			local changed
			text, changed = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
			if changed == 0 then
				return text
			end
		end
	end
	-- GetQuestUiMapID answers 0 for a quest with no zone of its own.
	G.GetQuestUiMapID = function(id)
		for _, quest in ipairs(log) do
			if quest.id == id then
				return quest.map or 0
			end
		end
		return 0
	end
	h.selectedQuests = {}
	G.GetNumQuestLeaderBoards = function(index)
		local entry = log[index]
		return entry and #(entry.objectives or {}) or 0
	end
	G.GetQuestLogLeaderBoard = function(objectiveIndex, index)
		local entry = log[index]
		local objective = entry and entry.objectives and entry.objectives[objectiveIndex]
		if objective then
			return objective.text or "", objective.type, objective.done
		end
	end
	G.GetQuestLogCompletionText = function(index)
		local entry = log[index]
		return entry and entry.completionText
	end
	-- Ordinary fixture quests have neither sequenced objectives nor a folded tracker entry.
	G.IsQuestSequenced = function()
		return false
	end
	G.IsQuestFolded = function()
		return false
	end
	-- The harness has no quest-level or difficulty-colour CVars enabled.
	G.SetQuestTitleLevelAndDifficultyColor = function(_, title)
		return title
	end
	G.C_QuestInfoSystem = {
		GetQuestClassification = function()
			return G.Enum.QuestClassification.Normal
		end,
	}
	G.C_QuestLog = {
		GetNextWaypointText = noop,
		-- No distance is available for the harness's quest locations.
		GetDistanceSqToQuest = noop,
		ReadyForTurnIn = function(questID)
			return G.C_QuestLog.IsComplete(questID)
		end,
		IsQuestDisabledForSession = function()
			return false
		end,
		SetSelectedQuest = function(id)
			h.selectedQuests[#h.selectedQuests + 1] = id
		end,
		GetLogIndexForQuestID = function(id)
			for index, quest in ipairs(log) do
				if quest.id == id then
					return index
				end
			end
		end,
		GetAllCompletedQuestIDs = function()
			if h.completedPending then
				return nil
			end
			return options.completed or {}
		end,
		GetNumQuestLogEntries = function()
			return #log
		end,
		-- The quests the log may hold: options.logMax, else the 40 of the Forever log the design's probe saw full.
		GetMaxNumQuestsCanAccept = function()
			return options.logMax or 40
		end,
		GetInfo = function(index)
			local entry = log[index]
			return entry
				and {
					questID = entry.id,
					title = entry.title,
					level = entry.level,
					suggestedGroup = entry.groupSize or 0,
					isHeader = false,
				}
		end,
		IsComplete = function(questID)
			for _, entry in ipairs(log) do
				if entry.id == questID then
					return entry.complete == true
				end
			end
			return false
		end,
		IsFailed = function(questID)
			for _, entry in ipairs(log) do
				if entry.id == questID then
					return entry.failed == true
				end
			end
			return false
		end,
		-- An entry's `timer` {total, elapsed} is the live quest timer C_QuestLog.GetTimeAllowed answers; no timer
		-- answers nothing, as the client's MayReturnNothing does.
		GetTimeAllowed = function(questID)
			for _, entry in ipairs(log) do
				if entry.id == questID and entry.timer then
					return entry.timer.total, entry.timer.elapsed
				end
			end
		end,
		-- As the live client: a waypoint only once the quest is finished (its turn-in).
		GetNextWaypoint = function(questID)
			for _, entry in ipairs(log) do
				if entry.id == questID and entry.complete then
					return entry.map, entry.x, entry.y
				end
			end
		end,
		-- An entry's `objectives` are {type, done, have, need}, as State.lua reads them back.
		GetQuestObjectives = function(questID)
			for _, entry in ipairs(log) do
				if entry.id == questID then
					local objectives = {}
					for index, objective in ipairs(entry.objectives or {}) do
						objectives[index] = {
							text = objective.text or "",
							type = objective.type,
							finished = objective.done,
							numFulfilled = objective.have,
							numRequired = objective.need,
						}
					end
					return objectives
				end
			end
			return {}
		end,
		-- An entry's `poi` {map, x, y} is the client's point for it on that map.
		GetQuestsOnMap = function(uiMapID)
			local quests = {}
			for _, entry in ipairs(log) do
				if entry.poi and entry.poi.map == uiMapID then
					quests[#quests + 1] = { questID = entry.id, x = entry.poi.x, y = entry.poi.y }
				end
			end
			return quests
		end,
		GetTitleForQuestID = noop,
		IsOnQuest = function(questID)
			for _, entry in ipairs(log) do
				if entry.id == questID then
					return true
				end
			end
			return false
		end,
		GetQuestDifficultyLevel = noop,
		-- Tracked quests, in order: a spec seeds h.watched; the client's limit is 25.
		GetNumQuestWatches = function()
			return #h.watched
		end,
		-- Enum.QuestWatchType.Manual (1) for a tracked quest, nil for one the tracker does not show.
		GetQuestWatchType = function(questID)
			for _, watched in ipairs(h.watched) do
				if watched == questID then
					return 1
				end
			end
			return nil
		end,
		GetQuestIDForQuestWatchIndex = function(index)
			return h.watched[index]
		end,
		AddQuestWatch = function(questID)
			for _, watched in ipairs(h.watched) do
				if watched == questID then
					return false
				end
			end
			if #h.watched >= 25 then
				return false
			end
			h.watched[#h.watched + 1] = questID
			return true
		end,
		RemoveQuestWatch = function(questID)
			for index, watched in ipairs(h.watched) do
				if watched == questID then
					table.remove(h.watched, index)
					return true
				end
			end
			return false
		end,
		RequestLoadQuestByID = function(questID)
			h.titleRequests[#h.titleRequests + 1] = questID
		end,
	}
	-- No client names for races and classes: Model.Why's English stands in, as on a client that lacks them.
	G.C_CreatureInfo = { GetRaceInfo = noop, GetClassInfo = noop }
	-- Skill lines and standings: options.skills is {skillID, name, rank, maxRank?, category?} entries, the lines the
	-- character has (maxRank defaults to 300, no next rank; category to 11, a profession's), and options.reputation
	-- maps a faction ID to {name, currentStanding}; a spec edits h.skills and h.reputation. Without options.skills the
	-- character has two professions and every secondary skill at rank 1, lines whose ranks open no quest the scenes
	-- reach (Enchanting and Engineering gate only at 200, First Aid at 225), so the profession aside says nothing.
	h.skills = options.skills
		or {
			{ skillID = 333, name = "Enchanting", rank = 1, maxRank = 75 },
			{ skillID = 202, name = "Engineering", rank = 1, maxRank = 75 },
			{ skillID = 129, name = "First Aid", rank = 1, maxRank = 75, category = 9 },
			{ skillID = 185, name = "Cooking", rank = 1, maxRank = 75, category = 9 },
			{ skillID = 356, name = "Fishing", rank = 1, maxRank = 75, category = 9 },
		}
	h.reputation = options.reputation or {}
	local function SkillInfo(entry)
		return entry
			and {
				skillID = entry.skillID,
				name = entry.name,
				rank = entry.rank,
				maxRank = entry.maxRank or 300,
				skillLineCategoryID = entry.category or 11,
				isHeader = false,
			}
	end
	G.C_SkillInfo = {
		GetNumSkillLines = function()
			return #h.skills
		end,
		GetSkillLineInfo = function(index)
			return SkillInfo(h.skills[index])
		end,
		GetSkillLineInfoByID = function(id)
			for _, entry in ipairs(h.skills) do
				if entry.skillID == id then
					return SkillInfo(entry)
				end
			end
		end,
	}
	G.C_Reputation = {
		GetFactionDataByID = function(id)
			local entry = h.reputation[id]
			return entry and { factionID = id, name = entry.name, currentStanding = entry.currentStanding }
		end,
	}

	-- PvP and talents, each only when a spec gives it, so by default the client lacks the API: options.battlegrounds
	-- maps a level to the {id, name} list C_PvP.GetLevelUpBattlegrounds gives there (h.levelUpAsks counts the asks);
	-- options.rank is {info, rewards} for C_MajorFactions (rewards: rank -> reward list); options.talents is the unspent
	-- count; options.instanceType what IsInInstance names. A spec edits h.rank, h.talents and h.instanceType.
	if options.battlegrounds then
		h.levelUpAsks = 0
		G.C_PvP = {
			GetLevelUpBattlegrounds = function(level)
				h.levelUpAsks = h.levelUpAsks + 1
				return options.battlegrounds[level] or {}
			end,
		}
	end
	h.rank, h.talents, h.instanceType = options.rank, options.talents, options.instanceType
	if options.rank then
		G.C_MajorFactions = {
			GetMajorFactionProgressionInfo = function(id)
				return id == 2800 and h.rank.info or nil
			end,
			GetRenownRewardsForLevel = function(id, rank)
				return id == 2800 and h.rank.rewards[rank] or {}
			end,
		}
	end
	if options.talents then
		G.GetNumUnspentTalents = function()
			return h.talents
		end
	end
	if options.instanceType then
		G.IsInInstance = function()
			return h.instanceType ~= "none", h.instanceType
		end
	end

	G.GetInstanceInfo = function()
		return "", h.instanceType or "none", 0, "", 5, 0, false, h.instanceID or 0
	end

	-- Maps and waypoints: the user waypoint is a value store, with every call counted.
	h.counts.SetUserWaypoint, h.counts.ClearUserWaypoint, h.noWaypoint = 0, 0, {}
	-- The client names an instance Map.ID; a headless client knows none, as it answers for an unknown one.
	G.GetRealZoneText = function()
		return ""
	end
	G.C_Map = {
		GetBestMapForUnit = function()
			return player.map
		end,
		GetPlayerMapPosition = function(map)
			if map ~= player.map then
				return nil
			end
			return {
				GetXY = function()
					return player.x, player.y
				end,
			}
		end,
		-- h.noWaypoint[map] = true stands for a map the client refuses a user waypoint on.
		CanSetUserWaypointOnMap = function(mapID)
			return not h.noWaypoint[mapID]
		end,
		-- The client's names for the fixture's zones, so the panel reads as in game; "Map <id>" elsewhere, which no
		-- data name matches, so a spec can tell the client's name from the data's.
		GetMapInfo = function(mapID)
			local names = {
				[1411] = "Durotar",
				[1413] = "The Barrens",
				[1442] = "Stonetalon Mountains",
				[1456] = "Thunder Bluff",
			}
			local record = h.ns.Data.maps[mapID] or h.ns.Data.zones[mapID]
			return { mapID = mapID, name = names[mapID] or record and record.name or "Map " .. mapID }
		end,
		-- A zone's base art (C_Map.GetMapArtLayerTextures): h.mapArt[map] when a scene gives the real tiles, else
		-- twelve made-up FileDataIDs, the 4x3 tiles of a zone's 1002x668 canvas.
		GetMapArtLayerTextures = function(mapID, layer)
			assert(layer == 1, "the zone art has one layer")
			if h.mapArt and h.mapArt[mapID] then
				return h.mapArt[mapID]
			end
			local tiles = {}
			for index = 1, 12 do
				tiles[index] = mapID * 100 + index
			end
			return tiles
		end,
		SetUserWaypoint = function(point)
			h.counts.SetUserWaypoint = h.counts.SetUserWaypoint + 1
			h.waypoint = point
			return true
		end,
		GetUserWaypoint = function()
			return h.waypoint
		end,
		ClearUserWaypoint = function()
			h.counts.ClearUserWaypoint = h.counts.ClearUserWaypoint + 1
			h.waypoint = nil
		end,
	}
	G.UiMapPoint = {
		CreateFromCoordinates = function(map, x, y)
			return { uiMapID = map, position = { x = x, y = y } }
		end,
	}
	-- The selected quest: 0 when none, as the client returns it.
	h.superTrackedQuest = 0
	h.superTracked = options.waypoint ~= nil
	G.C_SuperTrack = {
		IsSuperTrackingUserWaypoint = function()
			return h.superTracked == true
		end,
		SetSuperTrackedUserWaypoint = function(on)
			h.superTracked = on
		end,
		GetSuperTrackedQuestID = function()
			return h.superTrackedQuest
		end,
		SetSuperTrackedQuestID = function(questID)
			h.counts.SetSuperTrackedQuestID = (h.counts.SetSuperTrackedQuestID or 0) + 1
			h.superTrackedQuest = questID
		end,
	}

	-- Tooltips: every GameTooltip_* line is recorded, reset by SetOwner.
	G.GameTooltip = NewRegion("Frame", "GameTooltip")
	G.GameTooltip:Hide()
	function G.GameTooltip:SetOwner(owner, anchor)
		self.owner, self.anchor = owner, anchor
		h.tooltip, h.tooltipColors = {}, {}
	end
	function G.GameTooltip:GetOwner()
		return self.owner
	end
	function G.GameTooltip:NumLines()
		return #h.tooltip
	end
	function G.GameTooltip:SetItemByID(id)
		h.tooltip[#h.tooltip + 1] = "item: " .. id
	end
	function G.GameTooltip:IsOwned(owner)
		return self:IsShown() and self.owner == owner
	end
	for kind, name in pairs({
		title = "GameTooltip_SetTitle",
		normal = "GameTooltip_AddNormalLine",
		highlight = "GameTooltip_AddHighlightLine",
		instruction = "GameTooltip_AddInstructionLine",
		error = "GameTooltip_AddErrorLine",
		disabled = "GameTooltip_AddDisabledLine",
	}) do
		G[name] = function(_, text)
			h.tooltip[#h.tooltip + 1] = kind .. ": " .. tostring(text)
		end
	end
	-- A coloured line records its colour as well, for tools/screenshots.py.
	h.tooltipColors = {}
	G.GameTooltip_AddColoredLine = function(_, text, color)
		h.tooltip[#h.tooltip + 1] = "colored: " .. tostring(text)
		h.tooltipColors[#h.tooltip] = { color:GetRGB() } -- multi-value: r, g, b
	end
	G.CreateColor = function(r, g, b, a)
		return {
			r = r,
			g = g,
			b = b,
			a = a,
			WrapTextInColorCode = function(self, text)
				return ("|cff%02x%02x%02x%s|r"):format(
					math.floor(self.r * 255),
					math.floor(self.g * 255),
					math.floor(self.b * 255),
					text
				)
			end,
			GetRGB = function(self)
				return self.r, self.g, self.b -- multi-value: the three channels, as ColorMixin returns them
			end,
		}
	end
	-- UIParent.lua GetRelativeDifficultyColor's bands, with QuestDifficultyColors' values; grey is Model.IsGray's.
	G.NORMAL_FONT_COLOR = G.CreateColor(1, 0.82, 0)
	G.GRAY_FONT_COLOR = G.CreateColor(0.5, 0.5, 0.5)
	for _, quality in pairs(G.ITEM_QUALITY_COLORS) do
		quality.color = G.CreateColor(quality.r, quality.g, quality.b)
	end
	-- SharedColorConstants and the generated colour table: white, and the hostile and friendly reaction colours.
	G.HIGHLIGHT_FONT_COLOR = G.CreateColor(1, 1, 1)
	G.FACTION_RED_COLOR = G.CreateColor(0.8, 0.3, 0.22)
	G.FACTION_GREEN_COLOR = G.CreateColor(0, 0.6, 0.1)
	-- Blizzard_ObjectiveTrackerShared.lua:1-11: the tracker's text styles.
	G.OBJECTIVE_TRACKER_COLOR = {
		Normal = { r = 0.8, g = 0.8, b = 0.8 },
		NormalHighlight = { r = 1, g = 1, b = 1 },
		Complete = { r = 0.6, g = 0.6, b = 0.6 },
	}
	G.GameTooltip.SetText = noop
	G.GameTooltip.AddLine = noop
	-- SharedTooltipTemplates.lua: the tooltip a frame's OnEnter should use; outside a menu or the world map, GameTooltip.
	G.GetAppropriateTooltip = function()
		return G.GameTooltip
	end
	G.NORMAL_FONT_COLOR.GetRGB = function()
		return 1, 0.82, 0
	end
	G.GRAY_FONT_COLOR.GetRGB = function()
		return 0.5, 0.5, 0.5
	end
	G.GetQuestDifficultyColor = function(level)
		local difference = level - player.level
		if difference >= 5 then
			return { r = 1, g = 0.1, b = 0.1 }
		elseif difference >= 3 then
			return { r = 1, g = 0.5, b = 0.25 }
		elseif difference >= -2 then
			return { r = 1, g = 1, b = 0 }
		elseif h.ns.Model.IsGray(level, player.level) then
			return { r = 0.5, g = 0.5, b = 0.5 }
		end
		return { r = 0.25, g = 0.75, b = 0.25 }
	end
	G.GameTooltip_Hide = function()
		G.GameTooltip:Hide()
	end
	-- Unit tooltips: TooltipDataProcessor's post calls, run by h.HoverUnit on the unit's GUID (UnitGUID).
	G.Enum = { TooltipDataType = { Unit = 2 }, QuestClassification = { Normal = 0, Campaign = 2 } }
	G.Lerp = function(a, b, t)
		return a + (b - a) * t
	end
	G.Saturate = function(value)
		return math.max(0, math.min(1, value))
	end
	local postCalls, guids = {}, {}
	G.TooltipDataProcessor = {
		AddTooltipPostCall = function(kind, fn)
			postCalls[kind] = postCalls[kind] or {}
			table.insert(postCalls[kind], fn)
		end,
	}
	G.UnitGUID = function(unit)
		return guids[unit]
	end
	G.UnitName = function(unit)
		local names = h.unitNames
		if names and names[unit] ~= nil then
			return names[unit]
		end
		local fallback = rawget(_G, "UnitName")
		if fallback and fallback ~= G.UnitName then
			return fallback(unit)
		end
	end
	-- Nameplates (#401): the client's nameplate frame per unit, and the CVar the friendly-nameplate hint reads.
	G.C_NamePlate = {
		GetNamePlateForUnit = function(unit)
			return (h.namePlates or {})[unit]
		end,
	}
	G.GetCVarBool = function(name)
		local value = h.cvars[name]
		if value ~= nil then
			return value == "1" or value == 1 or value == true
		end
		return name == "nameplateShowFriends" and h.nameplateShowFriends == true
	end
	function G.GameTooltip:GetUnit()
		return self.unitName, self.unit
	end
	-- Talking to an NPC (Offers.lua): `guid` becomes the "npc" unit's, and `event` opens its window, GOSSIP_SHOW with
	-- `offered` as C_GossipInfo.GetAvailableQuests' {questID, title} entries, QUEST_GREETING with `offered` as the
	-- titles GetAvailableTitle gives (and no IDs, as on a client without GetAvailableQuestInfo).
	G.C_GossipInfo = {
		GetAvailableQuests = function()
			return h.gossipOffered or {}
		end,
	}
	G.GetNumAvailableQuests = function()
		return #(h.greetingOffered or {})
	end
	G.GetAvailableTitle = function(index)
		return (h.greetingOffered or {})[index]
	end
	function h.Talk(guid, event, offered)
		guids.npc = guid
		h.gossipOffered = event == "GOSSIP_SHOW" and offered or nil
		h.greetingOffered = event == "QUEST_GREETING" and offered or nil
		h.fire(event)
	end
	-- A giver's detail window offering one quest (Closes.lua): GetQuestID gives `id` (a secret stand-in works too),
	-- and QuestGetAutoAccept `auto`, a quest the game took itself.
	G.GetQuestID = function()
		return h.detailQuest or 0
	end
	G.QuestGetAutoAccept = function()
		return h.detailAuto == true
	end
	function h.Offer(id, auto)
		h.detailQuest, h.detailAuto = id, auto
		h.fire("QUEST_DETAIL")
	end
	-- h.forbiddenTooltip stands for a tooltip the client has marked forbidden.
	function G.GameTooltip:IsForbidden()
		return h.forbiddenTooltip == true
	end
	-- The mouseover unit's tooltip, as the client builds it for `guid`; its lines land in h.tooltip. With `unitOnly`
	-- the tooltip data carries no GUID, so only the unit token leads to it.
	function h.HoverUnit(guid, unitOnly)
		G.GameTooltip:SetOwner(G.UIParent, "ANCHOR_CURSOR")
		G.GameTooltip.unitName, G.GameTooltip.unit, guids.mouseover = "Unit", "mouseover", guid
		for _, fn in ipairs(postCalls[G.Enum.TooltipDataType.Unit] or {}) do
			h.call(fn, G.GameTooltip, { type = G.Enum.TooltipDataType.Unit, guid = not unitOnly and guid or nil })
		end
		G.GameTooltip:Show()
	end
	G.UIFrameFlash = function(frame, _, _, _, showWhenDone)
		frame.flashing, frame.showWhenDone = true, showWhenDone
		frame:SetAlpha(0)
		frame:Show()
	end
	G.UIFrameFlashStop = function(frame)
		frame.flashing = nil
		frame:SetAlpha(1)
		frame:SetShown(frame.showWhenDone)
	end

	-- Menus: a recording root. Each entry is {kind, text, onClick?, entries} so submenus nest.
	local descriptionMeta
	local function Description(kind, text)
		return setmetatable({ kind = kind, text = text, entries = {} }, descriptionMeta)
	end
	local DescriptionMethods = {}
	descriptionMeta = { __index = DescriptionMethods }
	local function Add(parent, entry)
		parent.entries[#parent.entries + 1] = entry
		return entry
	end
	function DescriptionMethods:SetTag(tag)
		self.tag = tag
	end
	function DescriptionMethods:CreateTitle(text)
		return Add(self, Description("title", text))
	end
	function DescriptionMethods:CreateButton(text, onClick)
		local entry = Add(self, Description("button", text))
		entry.onClick = onClick
		return entry
	end
	function DescriptionMethods:CreateCheckbox(text, isSelected, setSelected)
		local entry = Add(self, Description("checkbox", text))
		entry.isSelected, entry.onClick = isSelected, setSelected
		return entry
	end
	function DescriptionMethods:CreateRadio(text, isSelected, setSelected, data)
		local entry = Add(self, Description("radio", text))
		entry.isSelected, entry.data = isSelected, data
		entry.onClick = function()
			return setSelected(data)
		end
		return entry
	end
	-- MenuUtil.lua:293: the menu calls it with GameTooltip on hover; h.HoverEntry does the same.
	function DescriptionMethods:SetScrollMode(extent)
		self.scrollExtent = extent
	end
	function DescriptionMethods:SetTooltip(tooltip)
		self.tooltip = tooltip
	end
	function DescriptionMethods:SetEnabled(isEnabled)
		self.isEnabled = isEnabled
	end
	-- As Blizzard_Menu's IsEnabled: unset is enabled, a function is asked each time.
	function DescriptionMethods:IsEnabled()
		if type(self.isEnabled) == "function" then
			return self.isEnabled(self)
		end
		return self.isEnabled ~= false
	end
	function DescriptionMethods:CreateDivider()
		return Add(self, Description("divider"))
	end
	G.MenuUtil = {
		CreateContextMenu = function()
			error("Blizzard_Menu.AcquireMenu can assert in Forever 70009; use the owned menu")
		end,
	}
	-- Opens a menu button's menu into h.menu by clicking it.
	function h.OpenMenu(dropdown)
		h.menu = Description("root")
		h.Click(dropdown)
		return h.menu
	end
	-- "kind: text" per entry, a submenu's entries indented under it.
	function h.MenuLines(description, lines, indent)
		lines, indent = lines or {}, indent or ""
		for _, entry in ipairs((description or h.menu).entries) do
			lines[#lines + 1] = indent .. entry.kind .. (entry.text and ": " .. entry.text or "")
			h.MenuLines(entry, lines, indent .. "  ")
		end
		return lines
	end
	-- Open the real shared header menu, including core's Tracker submenu.
	function h.OpenTrackerMenu(module)
		module.Header:GetScript("OnMouseUp")(module.Header, "RightButton")
		return h.menu
	end

	-- Settings > AddOns: the addon's page holds index buttons, each opening a subcategory of rows.
	-- h.settings is the registered rows; h.addonSettings the setting object per row, so a spec can drive the
	-- real value-changed callback the checkbox fires, not only ns.SetSetting.
	h.settings, h.taintedRows, h.subcategories, h.openedSettings, h.addonSettings = {}, 0, {}, nil, {}
	-- The restricted wrapper's own counter and the scroll target the secure opener asked for, for specs that check
	-- the settings open path (cjber/forever-core#333).
	h.openedSettingsRestricted, h.openedSettingsElement = 0, nil
	-- h.canvasPages: the pages the addon draws itself, by name.
	h.canvasPages = {}
	local settingsCategory = 0
	local function Category(name, parent)
		settingsCategory = settingsCategory + 1
		local id = settingsCategory
		return {
			name = name,
			parent = parent,
			GetID = function()
				return id
			end,
		}
	end
	G.MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
	G.Settings = {
		VarType = { Boolean = "boolean", Number = "number", String = "string" },
		RegisterVerticalLayoutCategory = function(name)
			return Category(name)
		end,
		RegisterVerticalLayoutSubcategory = function(parent, name)
			local subcategory = Category(name, parent)
			h.subcategories[#h.subcategories + 1] = subcategory
			return subcategory
		end,
		-- A page the addon draws itself (the Forever addons page): kept apart from the vertical subpages, by name.
		RegisterCanvasLayoutSubcategory = function(parent, frame, name)
			local subcategory = Category(name, parent)
			subcategory.frame = frame
			h.canvasPages[name] = subcategory
			return subcategory
		end,
		RegisterAddOnSetting = function(_, _, key, storage, _, _, default)
			if storage[key] == nil then
				storage[key] = default
			end
			local setting = { key = key }
			function setting:SetValue(value)
				storage[key] = value
				if self.valueChanged then
					self.valueChanged(self, value)
				end
			end
			function setting:SetValueChangedCallback(callback)
				self.valueChanged = callback
			end
			h.addonSettings[#h.addonSettings + 1] = setting
			return setting
		end,
		RegisterProxySetting = function(_, variable, _, _, _default, get, set)
			local setting = { key = variable:gsub("^AdventureGuideForever_", ""), GetValue = get }
			function setting:SetValue(value)
				set(value)
				if self.valueChanged then
					self.valueChanged(self, value)
				end
			end
			function setting:SetValueChangedCallback(callback)
				self.valueChanged = callback
			end
			h.addonSettings[#h.addonSettings + 1] = setting
			return setting
		end,
		NotifyUpdate = function() end,
		-- Inserting a row from addon code taints the settings search (Blizzard_Settings.lua:383-396): a restricted
		-- button in its results is then blocked and blamed on the addon. h.taintedRows counts each one.
		CreateCheckbox = function()
			h.taintedRows = h.taintedRows + 1
		end,
		CreateDropdown = function()
			h.taintedRows = h.taintedRows + 1
		end,
		CreateSliderOptions = function(minimum, maximum, step)
			return {
				minimum = minimum,
				maximum = maximum,
				step = step,
				SetLabelFormatter = function(self, _, formatter)
					self.formatter = formatter
				end,
			}
		end,
		CreateSliderInitializer = function(setting, sliderOptions, tooltip)
			return { key = setting.key, options = sliderOptions, tooltip = tooltip }
		end,
		CreateCheckboxInitializer = function(setting, _, tooltip)
			return {
				key = setting.key,
				tooltip = tooltip,
				SetParentInitializer = function()
					error("native settings parent links taint search")
				end,
				Indent = function(self)
					self.indented = true
				end,
				AddEvaluateStateCVar = function(self, variable)
					self.evaluateCVar = variable
				end,
				AddModifyPredicate = function(self, predicate)
					self.enabled = predicate
				end,
			}
		end,
		CreateControlTextContainer = function()
			local container = { values = {} }
			function container:Add(value, label)
				self.values[#self.values + 1] = { value = value, label = label }
			end
			function container:GetData()
				return self.values
			end
			return container
		end,
		CreateDropdownInitializer = function(setting, values, tooltip)
			return { kind = "dropdown", key = setting.key, values = values(), tooltip = tooltip }
		end,
		-- A plain list element (descriptive text, no control): Settings.CreateElementInitializer's template + data.
		CreateElementInitializer = function(template, data)
			return { kind = "element", template = template, name = data and data.name }
		end,
		-- The secure delegate's path: the row as it was when registered, in order.
		RegisterInitializer = function(category, initializer)
			initializer.category = category.name
			h.settings[#h.settings + 1] = initializer
		end,
		RegisterAddOnCategory = noop,
		-- Blizzard's Lua wrapper runs the restricted C_SettingsUtil.OpenSettingsPanel in the addon's taint, which the
		-- client refuses and blames the addon (cjber/forever-core#333). The addon asks ForeverCore.OpenSettingsPanel
		-- instead; this count lets a spec fail if a call site goes back to the wrapper.
		OpenToCategory = function(categoryID)
			h.openedSettingsRestricted = h.openedSettingsRestricted + 1
			h.openedSettings = categoryID
		end,
	}
	-- The client's own restricted opener, counted: ForeverCore.OpenSettingsPanel reaches it through
	-- CreateSecureDelegate.
	G.C_SettingsUtil = {
		OpenSettingsPanel = function(categoryID, element)
			h.openedSettings = categoryID
			h.openedSettingsElement = element
		end,
	}
	function G.CreateSettingsButtonInitializer(name, tooltip, onClick, _, addSearchTags)
		return { kind = "button", name = name, tooltip = tooltip, onClick = onClick, addSearchTags = addSearchTags }
	end

	G.Minimap = NewRegion("Frame", "Minimap", G.UIParent)
	G.Minimap:SetSize(140, 140)
	G.C_Minimap = {
		GetViewRadius = function()
			return 200
		end,
	}

	-- The native map exposes reads; addon providers and native pin-pool writes are forbidden.
	local map = NewRegion("Frame", "WorldMapFrame", G.UIParent)
	map.ScrollContainer = NewRegion("Frame", nil, map)
	map.ScrollContainer:SetSize(830, 560)
	map.mapID, map.canvasScale, map.zoom, map.pinScale = player.map, 1, 0, 1
	-- QuestLogOwnerMixin:SetQuestLogPanelShown uses the map's own widths (Blizzard_WorldMap.lua:116).
	map.minimizedWidth, map.questLogWidth = 702, 333
	map:SetWidth(map.minimizedWidth)
	map:Hide()
	function map:SetMapID(mapID)
		h.counts.SetMapID = h.counts.SetMapID + 1
		self.mapID = mapID
	end
	function map:GetMapID()
		return self.mapID
	end
	-- WorldMapMixin:IsMaximized (Blizzard_WorldMap.lua:138): the maximized map has no quest sidebar and no toggle.
	map.maximized = not G.GetCVarBool("miniWorldMap")
	function map:IsMaximized()
		return self.maximized == true
	end
	function map:IsMinimized()
		return self.maximized ~= true
	end
	function map:GetCanvas()
		return self.ScrollContainer
	end
	function map:GetCanvasScale()
		return self.canvasScale
	end
	function map:GetCanvasZoomPercent()
		return self.zoom
	end
	function map:GetGlobalPinScale()
		return self.pinScale
	end
	local levels =
		{ PIN_FRAME_LEVEL_AREA_POI = 20, PIN_FRAME_LEVEL_WAYPOINT_LOCATION = 30, PIN_FRAME_LEVEL_QUEST_PING = 40 }
	function map:GetPinFrameLevelsManager()
		return {
			GetValidFrameLevel = function(_, kind)
				return levels[kind]
			end,
		}
	end
	-- The game's quest pins, as the provider acquired them: a spec registers one with h.AddQuestPin, and the addon
	-- may only walk them and read the quest ID field, never call a pin's methods but Hide and Show (#468).
	h.mapPins = {}
	function h.AddQuestPin(questID, shown)
		local pin = NewRegion("Frame", nil, map)
		pin.template = "QuestPinTemplate"
		pin.questID = questID
		pin.hidden = shown == false
		h.mapPins[#h.mapPins + 1] = pin
		return pin
	end
	-- The client's own iterator skips the pins of other templates. It hands back one iterator each call but allocates
	-- nothing per pin; this one keeps that shape while allocating nothing at all, so a spec can measure what the
	-- addon's walk costs (WFA-13).
	local pinCursor, pinTemplate
	local function NextPin()
		repeat
			pinCursor = pinCursor + 1
		until h.mapPins[pinCursor] == nil or h.mapPins[pinCursor].template == pinTemplate
		return h.mapPins[pinCursor]
	end
	function map:EnumeratePinsByTemplate(template)
		h.counts.QuestPinWalks = h.counts.QuestPinWalks + 1
		pinCursor, pinTemplate = 0, template
		return NextPin
	end
	for _, name in ipairs({ "AddDataProvider", "AcquirePin", "RemoveAllPinsByTemplate" }) do
		map[name] = function()
			error("addon called native map mutation " .. name)
		end
	end
	-- Real MapPinPingMixin methods used by the template, with animation completion outside this harness's scope.
	G.MapPinPingMixin = {
		OnLoad = function(self)
			self:SetScalingLimits(1, 0.65, 0.65)
		end,
		SetNumLoops = function(self, loops)
			self.loops = loops
		end,
		PlayAt = function(self, x, y)
			self:SetPosition(x, y)
			self:Show()
		end,
		Stop = function(self)
			self:Hide()
		end,
	}
	function h.Pins(template)
		if template == "AdventureGuideForeverAreaPinTemplate" then
			return nil
		end
		local pins = {}
		for _, frame in ipairs(h.frames) do
			if frame.template == template and frame:IsShown() then
				pins[#pins + 1] = frame
			end
		end
		return pins
	end
	-- Blizzard_Menu/Mainline/MenuTemplates.xml: the drop-down template's own mixin.
	G.WowStyle1DropdownMixin = {}
	-- Blizzard_WorldMap.lua:1329: the world map's own Lua opener, which runs as its caller and taints the map fields
	-- AGF must leave native. Kept for specs that mimic it; addon code never calls it (#534).
	G.OpenWorldMap = function(mapID)
		h.counts.OpenWorldMap = h.counts.OpenWorldMap + 1
		map:Show()
		if mapID then
			map:SetMapID(mapID)
		end
	end
	-- The client's own opener: WORLD_MAP_OPEN, which Blizzard_WorldMap.lua:198 turns into its own OpenWorldMap(mapID)
	-- from Blizzard's code, so the map fields stay secure.
	-- WorldMapMixin:OnShow (Blizzard_WorldMap.lua:377): the first show takes the map's display state from the
	-- client's cvars, so the quest sidebar follows questLogOpen and the window follows miniWorldMap; a later show
	-- keeps the sidebar the player left it with, as the client does. The client fires WorldMapOnShow at the end.
	local mapStateSet = false
	local function ClientShowsMap(mapID)
		if map:IsShown() then
			-- A map already on screen is only turned: ShowUIPanel returns early and OnShow never runs.
			if mapID then
				map:SetMapID(mapID)
			end
			return
		end
		map.maximized = not G.GetCVarBool("miniWorldMap")
		map:Show()
		if mapID then
			map:SetMapID(mapID)
		end
		if not mapStateSet then
			mapStateSet = true
			map:SetQuestLogPanelShown(map:IsMinimized() and G.GetCVarBool("questLogOpen"))
		end
		G.EventRegistry:TriggerEvent("WorldMapOnShow")
	end
	-- C_Map.OpenWorldMap posts the client's WORLD_MAP_OPEN, so the map and the quest sidebar inside it show on a
	-- later frame, never before the call returns (#664). A spec advances with h.flush().
	G.C_Map.OpenWorldMap = function(mapID)
		G.C_Timer.After(0, function()
			ClientShowsMap(mapID)
		end)
	end

	-- The quest log: every write to displayMode is counted and raises, since AGF must never write it.
	local questMap = NewRegion("Frame", "QuestMapFrame", map)
	questMap.displayMode = "Quests"
	Internal("Frame", questMap, "ContentsAnchor")
	Internal("Frame", questMap, "DetailsFrame")
	Internal("Frame", questMap, "QuestsFrame").displayMode = "Quests"
	Internal("Frame", questMap, "MapLegendFrame").displayMode = "MapLegend"
	Internal("Frame", questMap, "QuestsTab")
	Internal("Frame", questMap, "MapLegendTab")
	questMap.ContentFrames = { questMap.QuestsFrame, questMap.MapLegendFrame }
	questMap.MapLegendFrame:Hide()
	G.QuestMapFrame = setmetatable({}, {
		__index = questMap,
		__newindex = function(_, key, value)
			if key == "displayMode" then
				h.counts.displayModeWrites = h.counts.displayModeWrites + 1
				error("QuestMapFrame.displayMode written")
			end
			questMap[key] = value
		end,
	})
	map.QuestLog = questMap
	-- WorldMapMixin:AttachQuestLog (Blizzard_WorldMap.lua:1287): the quest log is hidden until the map's display
	-- state shows it, so a sidebar nobody has shown yet is not up when the guide first reads it.
	questMap:Hide()
	-- Blizzard_UIPanels_Game/Camelot/QuestMapFrameOverrides.lua.
	G.QuestMapFrameOverrides = {
		questTabHidden = true,
		GetQuestsTabAnchorOffset = function()
			return 5, -28
		end,
	}
	-- QuestLogOwnerMixin:SetQuestLogPanelShown: Blizzard sets the map's width before it shows or hides the quest
	-- sidebar, firing OnSizeChanged before the visibility changes. The guide panel lives inside it, and core's hook
	-- reads the final state on the next frame.
	function map:SetQuestLogPanelShown(shown)
		if shown ~= self.QuestLog:IsShown() then
			self:SetWidth(self.minimizedWidth + (shown and self.questLogWidth or 0))
			local script = self.scripts and self.scripts.OnSizeChanged
			if script then
				local width, height = self:GetSize()
				h.call(script, self, width, height)
			end
			self.QuestLog:SetShown(shown)
		end
	end
	-- QuestLogOwnerMixin:HandleUserActionOpenQuestLog: the map opens with its quest sidebar shown.
	G.OpenQuestLog = function()
		h.counts.OpenQuestLog = h.counts.OpenQuestLog + 1
		map:Show()
		questMap:Show()
	end
	-- Blizzard's own details view, opened by the player; the addon never calls it.
	h.questDetails = {}
	G.QuestMapFrame_GetFocusedQuestID = function()
		return questMap.DetailsFrame.questID
	end
	G.QuestMapFrame_ShowQuestDetails = function(questID)
		h.questDetails[#h.questDetails + 1] = questID
		questMap.DetailsFrame.questID = questID
	end

	-- Sounds are recorded by kit ID (Blizzard_SharedXML/Mainline/SoundKitConstants.lua:125).
	G.SOUNDKIT = {
		UI_SCENARIO_STAGE_END = 31757,
		IG_ABILITY_PAGE_TURN = 836,
		IG_CHARACTER_INFO_OPEN = 839,
		IG_CHARACTER_INFO_CLOSE = 840,
		IG_CHARACTER_INFO_TAB = 841,
	}
	G.PlaySound = function(kit)
		h.sounds[#h.sounds + 1] = kit
		return true
	end
	-- Blizzard_SharedXML/TableUtil.lua.
	G.tContains = function(list, value)
		for _, each in ipairs(list) do
			if each == value then
				return true
			end
		end
		return false
	end

	-- The objective tracker (Blizzard_ObjectiveTrackerShared.lua:21-23).
	G.OBJECTIVE_DASH_STYLE_HIDE_AND_COLLAPSE = 3
	G.ObjectiveTrackerFrame = NewRegion("Frame", "ObjectiveTrackerFrame", G.UIParent)
	G.ObjectiveTrackerFrame:SetSize(250, 600)
	-- The shared tracker host post-hooks the native layout (Blizzard_ObjectiveTrackerFrame.lua).
	G.ObjectiveTrackerFrame.UpdateHeaderPosition = function() end
	G.ObjectiveTrackerFrame.UpdateHeight = function() end
	-- Core 1.12 post-hooks the container's own AddModule to join and leave the native list.
	G.ObjectiveTrackerFrame.AddModule = function() end
	G.ObjectiveTrackerFrame.RemoveModule = function() end
	-- Core 1.15.3 places its column by whether the game's tracker is collapsed to its header.
	G.ObjectiveTrackerFrame.IsCollapsed = function()
		return false
	end
	G.ObjectiveTrackerManager = setmetatable({}, {
		__index = function(_, key)
			error("addon entered native tracker manager: " .. key)
		end,
	})
	G.CreateFramePoolCollection = function()
		return {
			GetOrCreatePool = function()
				error("pooled native blocks require the shared tracker host")
			end,
		}
	end
	G.CreateFramePool = function(frameType, parent, template)
		-- CreateFrame accepts case-insensitive type names; the region model uses canonical spelling.
		if frameType:upper() == "BUTTON" then
			frameType = "Button"
		end
		local unused = {}
		return {
			Acquire = function()
				local frame = table.remove(unused) or G.CreateFrame(frameType, nil, parent, template)
				frame.AddAnim = frame.AddAnim or AnimationGroup()
				frame.SetQuestID = function(self, id)
					self.questID = id
				end
				frame.SetStyle = function(self, style)
					self.style = style
				end
				frame.SetSelected = function(self, selected)
					self.selected = selected
				end
				frame.SetPingWorldMap = function(self, ping)
					self.pingWorldMap = ping
				end
				frame.UpdateButtonStyle = noop
				return frame
			end,
			Release = function(_, frame)
				frame:Hide()
				frame:ClearAllPoints()
				unused[#unused + 1] = frame
			end,
		}
	end

	-- Shortest Path Forever: absent, v1 (Estimate, Navigate, NavigateRoute, CurrentStop, Cancel), v1+ (adds
	-- EstimateDetail and Active), "ended" (v1+ and Ended) or "subscribe" (ended, minor 1 and Subscribe). Each
	-- profile counts its calls per function in h.spf. One journey runs at a time, as in its API.lua: h.spfRoute is
	-- {owner, index, stops}, and a spec moves it on with h.spfAdvance or ends it with h.spfEnd(reason) ("arrived",
	-- "cleared"), h.spfOther (another addon's journey) or h.spfHeld (its "Guide me" off:
	-- the journey stays, Active is false).
	if options.spf then
		local api, ended = { version = options.spfAPIVersion or 1 }, {}
		h.spf, h.spfSeconds = {}, 360
		local function Counted(name, fn)
			h.spf[name] = 0
			api[name] = function(...)
				h.spf[name] = h.spf[name] + 1
				return fn(...) -- multi-value: the stub returns what its profile returns
			end
		end
		local function Start(owner, stops)
			local last = h.spfRoute
			if last and last.owner ~= owner then
				ended[last.owner] = "replaced"
			end
			h.spfRoute, ended[owner] = { owner = owner, index = 1, stops = stops }, nil
			return true
		end
		function h.spfAdvance()
			h.spfRoute.index = h.spfRoute.index + 1
		end
		function h.spfEnd(reason)
			ended[h.spfRoute.owner], h.spfRoute = reason, nil
		end
		function h.spfOther()
			Start("Player", { { map = 1413, x = 0.1, y = 0.1 } })
		end
		Counted("Estimate", function()
			return h.spfSeconds
		end)
		Counted("Navigate", function(owner, mapID, x, y)
			return Start(owner, { { map = mapID, x = x, y = y } })
		end)
		-- h.spfDeclines = true makes Shortest Path refuse the route, as it does when it cannot plan one; it refuses
		-- every route in combat too (its API.lua Ready).
		Counted("NavigateRoute", function(owner, stops)
			if h.spfDeclines or h.combat then
				return false
			end
			return Start(owner, stops)
		end)
		Counted("CurrentStop", function(owner)
			return h.spfRoute and h.spfRoute.owner == owner and h.spfRoute.index or nil
		end)
		Counted("Cancel", function(owner)
			if not (h.spfRoute and h.spfRoute.owner == owner) then
				return false
			end
			h.spfEnd("cancelled")
			return true
		end)
		local later = options.spf == "ended" or options.spf == "subscribe"
		if options.spf == "v1+" or later then
			-- h.spfLegs replaces the one flight leg, and false is no route; seconds add up as Shortest Path's do.
			Counted("EstimateDetail", function()
				if h.spfLegs == false then
					return nil, "unreachable"
				end
				local legs = h.spfLegs or { { mode = "flight", to = "Sentinel Hill", seconds = h.spfSeconds } }
				local seconds = 0
				for _, leg in ipairs(legs) do
					seconds = seconds + leg.seconds
				end
				return { seconds = seconds, legs = legs }
			end)
			Counted("Active", function()
				return h.spfRoute ~= nil and not h.spfHeld
			end)
		end
		if later then
			Counted("Ended", function(owner)
				return not (h.spfRoute and h.spfRoute.owner == owner) and ended[owner] or nil
			end)
		end
		-- "subscribe" (minor 1): Subscribe keeps each callback in h.spfSubscribers, and a journey starting, moving on
		-- or ending calls them all on the next frame, once per burst, as Shortest Path does; h.spfNotify(changes) calls
		-- them at once.
		if options.spf == "subscribe" then
			api.minor = 1
			h.spfSubscribers = {}
			Counted("Subscribe", function(callback)
				h.spfSubscribers[#h.spfSubscribers + 1] = callback
				return function() end
			end)
			function h.spfNotify(changes)
				for _, callback in ipairs(h.spfSubscribers) do
					h.call(callback, changes)
				end
			end
			local burst
			local function Changed(field)
				if not burst then
					burst = {}
					G.C_Timer.After(0, function()
						local changes = burst
						burst = nil
						h.spfNotify(changes)
					end)
				end
				burst[field], burst.stop = true, true
			end
			local start, advance, finish = Start, h.spfAdvance, h.spfEnd
			Start = function(owner, stops)
				Changed(h.spfRoute and "changed" or "started")
				return start(owner, stops)
			end
			function h.spfAdvance()
				advance()
				Changed("changed")
			end
			function h.spfEnd(reason)
				finish(reason)
				Changed("ended")
			end
		end
		G.ShortestPathForever = { API = api }
	end

	-- QuestieDB (QuestieSource.lua): a synthetic stand-in with the public shape QuestieSource.lua reads, never
	-- Questie's data. options.questiedb gives rows by field name (quests, npcs, objects), ZoneDB's tables (zones: area,
	-- areaOverride, parent, parentOverride, instances), and to fail a check `contract` (the newest it supports),
	-- `flavor`, `missing` (a field name its schema lacks) or `noZones`. harness.questieMirror builds one from the
	-- bundled data. h.clockStep is how far debugprofilestop moves on each call, 0 by default: one slice builds all.
	-- h.frameTime is how far debugprofilestop moves between frames (each tick, or each round of a flush), 0 by default.
	h.metadata, h.clock, h.clockStep, h.frameTime = {}, 0, 0, 0
	G.debugprofilestop = function()
		h.clock = h.clock + h.clockStep
		return h.clock
	end
	-- h.framerate is GetFramerate's answer, 60 by default.
	h.framerate = 60
	G.GetFramerate = function()
		return h.framerate
	end
	-- An addon is loaded when it has metadata or its global (every companion's global is its folder name);
	-- options.installed names addons on disk but not loaded (turned off); options.version is this addon's TOC version.
	h.installed = options.installed or {}
	-- The client answers GetAddOnMetadata from the TOC, so the harness reads the same fields the client would,
	-- including the identity icon every Forever addon declares once.
	local metadata = {}
	for tocline in io.lines(ADDON .. ".toc") do
		local key, value = tocline:match("^##%s*([^:]+):%s*(.-)%s*$")
		if key then
			metadata[key] = value
		end
	end
	-- options.version overrides the TOC's @project-version@ placeholder, exactly as a built addon reports it.
	metadata.Version = options.version
	h.metadata[ADDON] = metadata
	local function Loaded(addon)
		return addon ~= ADDON and (h.metadata[addon] ~= nil or G[addon] ~= nil)
	end
	-- The AddOns list: this addon first, then each addon with metadata, by name.
	local function List()
		local names = {}
		for name in pairs(h.metadata) do
			if name ~= ADDON then
				names[#names + 1] = name
			end
		end
		table.sort(names)
		table.insert(names, 1, ADDON)
		return names
	end
	G.C_AddOns = {
		GetAddOnMetadata = function(addon, field)
			return h.metadata[addon] and h.metadata[addon][field]
		end,
		IsAddOnLoaded = function(addon)
			if type(addon) == "number" then
				addon = List()[addon]
			end
			return Loaded(addon), Loaded(addon)
		end,
		GetNumAddOns = function()
			return #List()
		end,
		GetAddOnInfo = function(index)
			local name = List()[index]
			return name, name
		end,
		DoesAddOnExist = function(addon)
			return Loaded(addon) or h.installed[addon] == true
		end,
	}
	-- Waypoint UI (github.com/Adaptvx/Waypoint-UI): options.waypointui loads it with its public Navigation API, which
	-- NewUserNavigation creates and tracks the client's own waypoint for, as the real API does. h.waypointUI holds
	-- each handover's options, its clear count and the session it tracks.
	if options.waypointui then
		h.metadata.WaypointUI = {}
		h.waypointUI = { newCalls = {}, cleared = 0, navigation = nil }
		G.WaypointUIAPI = {
			Navigation = {
				IsUserNavigationTracked = function()
					return h.waypointUI.navigation ~= nil and h.superTracked == true
				end,
				GetUserNavigation = function()
					return h.waypointUI.navigation
				end,
				NewUserNavigation = function(handover)
					h.waypointUI.newCalls[#h.waypointUI.newCalls + 1] = handover
					h.waypointUI.navigation =
						{ name = handover.name, mapID = handover.mapID, x = handover.x / 100, y = handover.y / 100 }
					h.waypoint = G.UiMapPoint.CreateFromCoordinates(handover.mapID, handover.x / 100, handover.y / 100)
					h.superTracked = handover.superTracked ~= false
					return h.waypointUI.navigation
				end,
				ClearUserNavigation = function()
					h.waypointUI.cleared = h.waypointUI.cleared + 1
					h.waypointUI.navigation, h.waypoint, h.superTracked = nil, nil, false
				end,
			},
		}
	end
	if options.questiedb then
		local fake = options.questiedb
		local function Copy(value)
			if type(value) ~= "table" then
				return value
			end
			local copy = {}
			for key, inner in pairs(value) do
				copy[key] = Copy(inner)
			end
			return copy
		end
		local function Entity(rows)
			return {
				GetAllIds = function()
					local ids = {}
					for id in pairs(rows or {}) do
						ids[#ids + 1] = id
					end
					table.sort(ids)
					return ids
				end,
				GetAll = function(id, keys)
					local row = rows and rows[id]
					if not row then
						return nil
					end
					local values = { n = #keys }
					for index, key in ipairs(keys) do
						values[index] = Copy(row[key])
					end
					return values
				end,
			}
		end
		-- Every field name has an index, except the one `missing` names.
		local keys = setmetatable({}, {
			__index = function(_, name)
				return name ~= fake.missing and 1 or nil
			end,
		})
		-- ZoneDB keeps these as Lua source.
		local function Source(values)
			local parts = {}
			for key, value in pairs(values or {}) do
				parts[#parts + 1] = ("[%d] = %d"):format(key, value)
			end
			return "return { " .. table.concat(parts, ", ") .. " }"
		end
		local zones = fake.zones or {}
		local lib = {
			-- QuestieDB's own encoding: the old races by their number, Forever's Skyborne at bits 32 and 33.
			Enum = {
				raceMaskById = {
					[1] = 1,
					[2] = 2,
					[3] = 4,
					[4] = 8,
					[5] = 16,
					[6] = 32,
					[7] = 64,
					[8] = 128,
					[95] = 2 ^ 32,
					[96] = 2 ^ 33,
				},
			},
			Meta = {
				QuestMeta = { questKeys = keys },
				NpcMeta = { npcKeys = keys },
				ObjectMeta = { objectKeys = keys },
				ItemMeta = { itemKeys = keys },
			},
			Quest = Entity(fake.quests),
			Npc = Entity(fake.npcs),
			Object = Entity(fake.objects),
			Item = Entity(fake.items),
			Support = {
				Get = function(name)
					if name ~= "ZoneDB" or fake.noZones then
						return nil
					end
					return {
						private = {
							dungeons = Copy(zones.dungeons or {}),
							areaIdToUiMapId = Source(zones.area),
							areaIdToUiMapIdOverride = Source(zones.areaOverride),
							subZoneToParentZone = Source(zones.parent),
							subZoneToParentZoneOverride = Source(zones.parentOverride),
						},
						instanceIdToAreaId = Copy(zones.instances or {}),
					}
				end,
			},
		}
		-- The global stays, as in QuestieDB's first contract 6 release. options.questiedb.legacy is a QuestieDB from
		-- before contract 6 (no GetLibQuestieDB); `contract` is the newest contract it serves, and a request above it
		-- is refused with nil. `library` stands in for the fake: the real QuestieDB the corpus build loads.
		G.LibQuestieDB = fake.library or lib
		if not fake.legacy then
			G.GetLibQuestieDB = function(contract, addonName)
				h.questieAsked = { contract = contract, addon = addonName }
				if contract > (fake.contract or 6) then
					return nil, "refused"
				end
				return G.LibQuestieDB
			end
		end
		h.metadata.QuestieDB = { Version = fake.version or "0.0-test", ["X-Flavor"] = fake.flavor or "Forever" }
	end

	-- The client's quest tag, from the client facts table. The corpus generator asks for no client facts
	-- (options.clientFacts = false), so the corpus keeps only what QuestieDB itself carries.
	if options.clientFacts ~= false then
		G.C_QuestLog.GetQuestTagInfo = function(questID)
			local client = harness.clientFacts()[questID]
			return client and client.elite and { tagID = 1 } or nil
		end
	end

	-- Tweaks Forever (its API.lua, version 1 or, with options.tf.version, 2): options.tf.spells is what
	-- TrainableSpells answers (nil before login and in combat), options.tf.trainers what v2's Trainers answers; fresh
	-- copies each call; h.tf counts the calls. No options.tf is no Tweaks Forever.
	if options.tf then
		h.tf = { TrainableSpells = 0, Trainers = 0 }
		G.TweaksForever = {
			API = {
				version = options.tf.version or 1,
				TrainableSpells = function()
					h.tf.TrainableSpells = h.tf.TrainableSpells + 1
					local spells = options.tf.spells
					if not spells then
						return nil
					end
					local copies = {}
					for index, spell in ipairs(spells) do
						copies[index] = {}
						for key, value in pairs(spell) do
							copies[index][key] = value
						end
						if copies[index].cost == nil and not options.preserveUnknownCosts then
							copies[index].cost = 0
						end
					end
					return copies
				end,
				Trainers = options.tf.version and options.tf.version >= 2 and function()
					h.tf.Trainers = h.tf.Trainers + 1
					local copies = {}
					for index, trainer in ipairs(options.tf.trainers or {}) do
						copies[index] = {}
						for key, value in pairs(trainer) do
							copies[index][key] = value
						end
					end
					return copies
				end or nil,
			},
		}
	end

	h.time = 100
	G.GetTime = function()
		return h.time
	end
	-- The client's own date for the shared log's lines (Core/Log.lua), fixed so its specs are deterministic.
	G.date = function()
		return "2026-11-08 12:00:00"
	end
	G.GetBindLocation = noop
	-- The client's language: English unless a spec names another, which also loads that Locales file.
	G.GetLocale = function()
		return options.locale or "enUS"
	end
	if options.entrances then
		G.TweaksForever = G.TweaksForever or { API = { version = 1 } }
		G.TweaksForever.API.DungeonEntrance = function(id)
			return options.entrances[id]
		end
	end
	if options.legacy then
		G.LegacyForever = {}
	end

	-- SkillUp Forever (its API.lua, version 1): options.skillup.professions is what Professions answers, the same
	-- table each call as SkillUp's cache is; options.skillup.version overrides 1, and options.skillup.noAPI stands for
	-- a SkillUp too old to have one. h.skillup records Navigate and OpenRecipes calls. No options.skillup is no
	-- SkillUp Forever.
	if options.skillup then
		local fake = options.skillup
		h.skillup = { navigate = {}, open = {} }
		h.metadata.SkillUpForever = { Version = "test" }
		G.SkillUpForever = fake.noAPI and {}
			or {
				API = {
					version = fake.version or 1,
					Professions = function()
						return fake.professions or {}
					end,
					Navigate = function(skillLineID, stepIndex)
						h.skillup.navigate[#h.skillup.navigate + 1] = { skillLineID, stepIndex }
						return true
					end,
					OpenRecipes = function(skillLineID)
						h.skillup.open[#h.skillup.open + 1] = skillLineID
						return true
					end,
				},
			}
	end

	-- The planned (beta) route order, opt-in: `planned = true` runs the legacy smarter ordering, while the default
	-- (absent) is the nearest-action order the product ships (docs/design.md §4.1).
	if options.planned then
		options.db = options.db or {}
		options.db.optimisedRoute = true
	end

	--[[ ForeverCore, then the addon: the dependency's TOC files first, each given (addonName, ns) ]]

	-- ForeverCore loads first, as the client loads a dependency before the addon that requires it. The specs use the
	-- real shared modules, never a fake, so a change in core reaches them.
	G.ForeverCoreDB = options.coreDB or {}
	local coreNamespace = ForeverCore.load(G, nil, RegisterTemplate)
	-- options.coreWithout names facade fields ("SettingsSections.RegisterTrackerAttach") an older standalone ForeverCore
	-- lacks: the loader adopts an installed standalone as it is, even when it is older than the copy the addon embeds.
	for _, path in ipairs(options.coreWithout or {}) do
		local parent, key = G.ForeverCore, path
		for head, rest in path:gmatch("([^.]+)%.(.+)") do
			parent, key = parent[head], rest
		end
		parent[key] = nil
	end
	h.fire("ADDON_LOADED", "ForeverCore")
	-- Frames made so far belong to ForeverCore; the addon's own start at the next index.
	h.coreFrameCount = #h.frames
	-- Keep the menu a spec opens, whether the addon asked core for it or core's tracker column did.
	for _, menu in ipairs({ coreNamespace, G.ForeverCore }) do
		local original = menu.ContextMenu
		menu.ContextMenu = function(owner, generator)
			h.menu = original(owner, generator)
			return h.menu
		end
	end

	--[[ Load the addon: the TOC's files in order, each given (addonName, ns) ]]

	G.AdventureGuideForeverDB, G.AdventureGuideForeverCharDB = options.db, options.charDB
	-- options.deferred: the files run as the package's runner runs them when the bundled ForeverCore activates, at
	-- PLAYER_LOGIN: the addon's own load and the login have fired already, a startup callback waits in the runner's
	-- queue, and the runner hands the two missed events to the frames the files registered.
	local before = #h.frames
	if options.deferred then
		h.fire("ADDON_LOADED", ADDON)
		h.fire("PLAYER_LOGIN")
		h.ns.ForeverCoreHostAfter, h.ns.ForeverCoreHostDeferred = {}, true
	end
	for line in io.lines(ADDON .. ".toc") do
		line = line:gsub("\r", "")
		if line ~= "" and not line:match("^#") then
			local path = line:gsub("\\", "/")
			if path:match("%.xml$") then
				LoadXML(path)
			else
				-- UI/model specs use the bundled data as a deterministic fixture. Source integration specs
				-- explicitly supply questiedb (false tests absence) and exercise the production adapter.
				-- The stand-in takes the file's place in a package too: there each file joins the bundled runner's
				-- list, and the runner counts that list before it lets the addon start.
				local function Unavailable(_, ns)
					ns.QuestieStatus = { state = "unavailable", settled = true, timing = { work = 0, frames = 0 } }
					ns.WhenCatalogue = function(fn)
						fn()
					end
					ns.ReadDungeonDetails = function()
						return nil
					end
					ns.DungeonEntrance = function()
						return nil
					end
				end
				local chunk = path == "Integrations/QuestieSource.lua"
						and options.questiedb == nil
						and function(addon, ns)
							local chunks = ns.ForeverCoreHostChunks
							if type(chunks) == "table" then
								chunks[#chunks + 1] = Unavailable
							else
								Unavailable(addon, ns)
							end
						end
					or assert(loadfile(path))
				setfenv(chunk, G)
				h.call(chunk, ADDON, h.ns)
			end
		end
	end
	-- The shipped Data/Geometry.lua carries no quest records; give the loaded ns.Data the test corpus so the model
	-- specs and harness.questieMirror have one. In game QuestieSource swaps in the QuestieDB quests instead.
	-- Any `questiedb` option means the spec drives the QuestieDB path (mirror or a broken/false stand-in): leave the
	-- quests to QuestieSource, so the no-stale-fallback specs hold. Only a plain load gets the model corpus.
	if h.ns.Data and options.questiedb == nil then
		harness.fixture(h.ns.Data)
	end
	-- Counts the model's entry points, so specs can prove what a rebuild ran.
	for _, name in ipairs({ "Plan", "Journeys" }) do
		local original = h.ns.Model and h.ns.Model[name]
		if original then
			h.modelCalls[name] = 0
			h.ns.Model[name] = function(...)
				h.modelCalls[name] = h.modelCalls[name] + 1
				return original(...) -- multi-value: the wrapper is transparent
			end
		end
	end
	-- Rendering fixtures can decorate the real route without replacing the model modules.
	if options.decorate then
		local route = h.ns.Route
		h.ns.Route = function()
			local built = route()
			options.decorate(built)
			return built
		end
	end
	-- options.setup(h) runs before the client's load events: a /reload into combat, or into someone else's journey.
	if options.setup then
		options.setup(h)
	end
	h.trackerHostSettings = G.ForeverCoreDB.trackerHost
	if options.deferred then
		local after = h.ns.ForeverCoreHostAfter
		h.ns.ForeverCoreHostAfter = nil
		for _, callback in ipairs(after) do
			h.call(callback)
		end
		for _, missed in ipairs({ { "ADDON_LOADED", ADDON }, { "PLAYER_LOGIN" } }) do
			for index = before + 1, #h.frames do
				local frame = h.frames[index]
				if frame.events and frame.events[missed[1]] and frame.scripts.OnEvent then
					h.call(frame.scripts.OnEvent, frame, unpack(missed))
				end
			end
		end
	else
		h.fire("ADDON_LOADED", ADDON)
	end
	h.fire("ADDON_LOADED", "Blizzard_WorldMap")
	if not options.deferred then
		h.fire("PLAYER_LOGIN")
	end
	h.fire("PLAYER_ENTERING_WORLD", options.initialLogin ~= false, options.initialLogin == false)
	h.fire("VARIABLES_LOADED")
	h.flush()
	-- ForeverCore's own tickers, running from its load events, are not idle work the addon added.
	h.idleTickers = h.TickerCount()
	h.map, h.questMap, h.tracker = map, questMap, G.AdventureGuideForeverObjectiveTracker

	--[[ Driving the UI ]]

	function h.Click(frame, button, down)
		h.call(assert(frame.scripts.OnClick, "no OnClick"), frame, button or "LeftButton", down)
	end
	-- LargeSideTabButtonTemplate's OnMouseUp runs the custom handler; a HookScript on OnMouseUp runs after it.
	function h.ClickTab(tab)
		h.call(assert(tab.mouseUpHandler, "no tab handler"), tab, "LeftButton", true)
		if tab.scripts and tab.scripts.OnMouseUp then
			h.call(tab.scripts.OnMouseUp, tab, "LeftButton", true)
		end
	end
	local hoveredFrame
	function h.Hover(frame)
		if hoveredFrame then
			local leave = hoveredFrame.scripts.OnLeave or hoveredFrame.OnMouseLeave
			if leave then
				h.call(leave, hoveredFrame)
			end
		end
		hoveredFrame = frame
		if frame.scripts.OnEnter then
			h.call(frame.scripts.OnEnter, frame)
		else
			h.call(assert(frame.OnMouseEnter, "no OnEnter"), frame)
		end
	end
	function h.Type(editBox, text)
		editBox.userInput = true
		editBox:SetText(text)
		editBox.userInput = false
	end
	-- Every frame in creation order that passes the test.
	function h.Find(test)
		local found = {}
		for _, frame in ipairs(h.frames) do
			if test(frame) then
				found[#found + 1] = frame
			end
		end
		return found
	end
	-- Layout-dump extras only the harness knows, for tools/screenshots.py: the stock template a frame stands in for,
	-- what the client's dump leaves out (layers, colours, button text and fonts) and the
	-- state of the stock innards the addon reached into (an inset's Bg, a search box's instructions).
	local EXTRAS = {
		"activeAtlas",
		"alphaMode",
		"checked",
		"clipsChildren",
		"color",
		"disabled",
		"file",
		"gradient",
		"highlightAtlas",
		"highlightFont",
		"highlightLocked",
		"inactiveAtlas",
		"justifyH",
		"layer",
		"maskFile",
		"masked",
		"maxLines",
		"normalAtlas",
		"normalFont",
		"scale",
		"slice",
		"subLevel",
		"texCoord",
		"textColor",
		"vertexColor",
		"desaturated",
		"wordWrap",
		"spacing",
	}
	function h.Describe(region, entry)
		entry.stockTemplate = region.stockTemplate
		for _, key in ipairs(EXTRAS) do
			entry[key] = region[key]
		end
		if region:GetAlpha() ~= 1 then
			entry.alpha = region:GetAlpha()
		end
		if entry.type ~= "FontString" and region.text and region.text ~= "" then
			entry.text = region.text
		end
		for key, inner in pairs(region.internals or {}) do
			entry.stock = entry.stock or {}
			local points = {}
			for index, point in ipairs(inner.points) do
				assert(point[2] == region, "a stock innard anchored off its frame")
				points[index] = { point = point[1], relativePoint = point[3], x = point[4], y = point[5] }
			end
			entry.stock[key] = {
				shown = inner:IsShown(),
				text = inner.text,
				atlas = inner.atlas,
				file = inner.file,
				size = inner.width and { inner.width, inner.height } or nil,
				anchors = #points > 0 and points or nil,
			}
		end
	end
	-- tools/screenshots.py's layout pass: each region under `root` whose path `rects` names takes that rect ({left,
	-- bottom, width, height}, y up) and runs OnSizeChanged when its size changed, as the client's layout does. A font
	-- string's rect carries a fifth number, its text's width in the client's font, for GetUnboundedStringWidth.
	function h.SetRects(root, rects)
		h.ns.DumpLayout(root, function(region, entry)
			local rect = rects[entry.path]
			if rect then
				local old = region.rect
				region.rect = rect
				region.measured = rect[5] and { text = entry.text, width = rect[5], lines = rect[6] } or nil
				local script = region.scripts and region.scripts.OnSizeChanged
				if script and not (old and old[3] == rect[3] and old[4] == rect[4]) then
					h.call(script, region, region:GetSize())
				end
			end
		end)
	end
	return h
end

-- The shared modules a headless model spec reads: the text fold and the services Core/Core.lua registers with.
-- Loaded once into the global environment, which the planner files read for ForeverCore.Text.
local coreLoaded = false
local function EnsureCore()
	if coreLoaded then
		return
	end
	-- The shared files only need a frame factory at load; the model specs never draw one.
	if type(rawget(_G, "CreateFrame")) ~= "function" then
		_G.CreateFrame = function()
			return { SetScript = function() end, RegisterEvent = function() end }
		end
	end
	ForeverCore.load(_G, {
		"Core/SafeCall.lua",
		"Core/Open.lua",
		"Core/Log.lua",
		"Core/Text.lua",
		"UI/Report.lua",
		"UI/Credits.lua",
		"UI/MapCanvas.lua",
		"Data/Credits.lua",
		"UI/Credits.lua",
		"Expose.lua",
	})
	coreLoaded = true
end

-- The planner alone: locale strings and route geometry, then Core with its client hooks stubbed,
-- then the planner in TOC order. The namespace may already hold the data.
---@param ns table
---@return AGFModel
function harness.model(ns)
	EnsureCore()
	if not ns.Data then
		assert(loadfile("Data/Geometry.lua"))(ADDON, ns)
	end
	assert(loadfile("Locales/enUS.lua"))(ADDON, ns)
	local core = assert(loadfile("Core/Core.lua"))
	setfenv(
		core,
		setmetatable({
			EventUtil = { ContinueOnAddOnLoaded = function() end },
			SlashCmdList = {},
			CreateFrame = function()
				return { SetScript = function() end }
			end,
		}, { __index = _G })
	)
	ns.OnFilesLoaded = function() end
	core(ADDON, ns)
	harness.planner(ns)
	return ns.Model
end

-- Reload only the planner and its caches, in the same order as the client.
---@param ns table
function harness.planner(ns)
	EnsureCore()
	local planner = false
	for line in io.lines("AdventureGuideForever.toc") do
		local path = line:gsub("\\", "/")
		if path == "Planning/Model.lua" then
			planner = true
		elseif path == "Planning/Shown.lua" then
			break
		end
		if planner then
			assert(loadfile(path))(ADDON, ns)
		end
	end
end

-- The route as shown, without the UI: harness.model's files, then Shown.Build.
---@param ns table
---@return AGFShown
function harness.shown(ns)
	harness.model(ns)
	assert(loadfile("Planning/Shown.lua"))(ADDON, ns)
	return ns.Shown
end

-- Whether a step stands on a point `data` has: a place the data has (keyed to 4 places), or, for an area, where the
-- player enters it: inside the ring of one of its shapes, centred on a place the data has. The second return is the
-- key a point is indexed by, for a spec's messages.
---@param data AGFData
---@param Model AGFModel
---@return fun(step: AGFStep): boolean placed
---@return fun(map?: integer, x?: number, y?: number): string key
function harness.placement(data, Model)
	local places = {}
	local function Key(map, x, y)
		return ("%d:%.4f:%.4f"):format(map or 0, x or -1, y or -1)
	end
	local function Add(place)
		if place and place.map then
			places[Key(place.map, place.x, place.y)] = true
		end
	end
	for _, quest in pairs(data.quests) do
		Add(quest.start)
		Add(quest.finish)
		for _, area in ipairs(quest.obj or {}) do
			places[Key(area[5] or quest.zone, area[2] / 1000, area[3] / 1000)] = true
		end
	end
	for _, npc in pairs(data.npcs or {}) do
		Add(npc.place)
	end
	local function Placed(step)
		if places[Key(step.map, step.x, step.y)] then
			return true
		end
		for _, shape in ipairs(step.shapes or {}) do
			local yards = Model.Yards(data, step, shape)
			if places[Key(shape.map, shape.x, shape.y)] and yards and yards <= shape.r then
				return true
			end
		end
		return false
	end
	return Placed, Key
end

-- A synthetic QuestieDB (harness.load's options.questiedb) that says what `data` says: each map is its own area, a
-- dungeon quest's area sits in its instance, and a place's NPC or object gives or takes the quest there. From the
-- bundled data only, so none of Questie's data is copied.
---@param data AGFData
local SIDE_RACES = { 77 + 2 ^ 32, 178 + 2 ^ 33 }
function harness.questieMirror(data)
	local fake = { quests = {}, npcs = {}, objects = {}, zones = { area = {}, instances = {} } }
	for map in pairs(data.maps) do
		fake.zones.area[map] = map
	end
	for instance in pairs(data.instances) do
		fake.zones.instances[instance] = 100000 + instance
	end
	local ids, objectCount = {}, 0
	for id, quest in pairs(data.quests) do
		ids[#ids + 1] = id
		objectCount =
			math.max(objectCount, quest.start and quest.start.object or 0, quest.finish and quest.finish.object or 0)
	end
	table.sort(ids)
	-- An exclusive group is a component id in the model; QuestieDB names the other members directly.
	local grouped, exclusiveTo = {}, {}
	for _, id in ipairs(ids) do
		local group = data.quests[id].group
		if group then
			grouped[group] = grouped[group] or {}
			grouped[group][#grouped[group] + 1] = id
		end
	end
	-- The corpus keeps each link's direction as closedBy; a group a spec wrote without it links every member to the rest.
	for _, members in pairs(grouped) do
		local directed = false
		for _, id in ipairs(members) do
			directed = directed or data.quests[id].closedBy ~= nil
		end
		for _, id in ipairs(members) do
			if directed then
				exclusiveTo[id] = data.quests[id].closedBy
			else
				local others = {}
				for _, other in ipairs(members) do
					if other ~= id then
						others[#others + 1] = other
					end
				end
				exclusiveTo[id] = others
			end
		end
	end
	local objects, homes = {}, {}
	-- Preserve the selected NPC or object ID. Hand-written fixtures may identify an object only by its place.
	local function Giver(place)
		local rows, id = fake.npcs, place.npc
		if place.object then
			rows, id = fake.objects, place.object
		elseif not id then
			local key = ("%s|%d|%s|%s"):format(place.name, place.map, place.x, place.y)
			if not objects[key] then
				objectCount = objectCount + 1
				objects[key] = objectCount
			end
			rows, id = fake.objects, objects[key]
		end
		local giver = rows[id] or { name = place.name, spawns = {} }
		rows[id] = giver
		-- QuestieDB's usual map for a giver on more than one, from the corpus's npcHomes: the real build's Place
		-- takes the quest's zone first, then this home, then the lowest map.
		if place.npc and data.npcHomes and data.npcHomes[id] then
			giver.zoneID = data.npcHomes[id]
		end
		local spots = giver.spawns[place.map] or {}
		giver.spawns[place.map] = spots
		local seen = false
		for _, spot in ipairs(spots) do
			seen = seen or (spot[1] == place.x * 100 and spot[2] == place.y * 100)
		end
		if not seen then
			spots[#spots + 1] = { place.x * 100, place.y * 100 }
		end
		homes[giver] = homes[giver] or {}
		homes[giver][place.map] = (homes[giver][place.map] or 0) + 1
		return place.npc and { { id } } or { nil, { id } }
	end
	for _, id in ipairs(ids) do
		local quest = data.quests[id]
		fake.quests[id] = {
			name = quest.title,
			questLevel = quest.level,
			requiredLevel = quest.min,
			-- QuestieDB states a side's quest as that side's whole race mask.
			requiredRaces = quest.races or SIDE_RACES[quest.side] or 0,
			requiredClasses = quest.classes or 0,
			zoneOrSort = quest.dungeon and 100000 + quest.dungeon or quest.zone or 0,
			startedBy = quest.start and Giver(quest.start),
			finishedBy = quest.finish and Giver(quest.finish),
			preQuestGroup = quest.pre,
			preQuestSingle = quest.preAny,
			requiredSkill = quest.skill and { quest.skill.id, quest.skill.value } or nil,
			requiredMinRep = quest.rep and quest.rep.min and { quest.rep.faction, quest.rep.min } or nil,
			requiredMaxRep = quest.rep and quest.rep.max and { quest.rep.faction, quest.rep.max } or nil,
			exclusiveTo = exclusiveTo[id],
			nextQuestInChain = quest.next,
			breadcrumbForQuestId = quest.breadcrumb,
			parentQuest = quest.parentQuest,
			availableUntilCompleted = quest.availableUntilCompleted,
			availableStartingWith = quest.availableStartingWith,
			specialFlags = quest.repeatable and 1 or 0,
		}
	end
	-- Each role NPC stands at its place, serves its side, and an innkeeper carries QuestieDB's flag.
	for id, npc in pairs(data.npcs or {}) do
		fake.npcs[id] = fake.npcs[id] or { name = npc.place.name, spawns = {} }
		local row, place = fake.npcs[id], npc.place
		row.spawns[place.map] = row.spawns[place.map] or { { place.x * 100, place.y * 100 } }
		row.zoneID = row.zoneID or place.map
		row.friendlyToFaction = ({ "A", "H", "AH" })[npc.side]
		row.npcFlags = npc.inn and 128 or 16
	end
	for giver, counts in pairs(homes) do
		if giver.zoneID == nil then
			for map, count in pairs(counts) do
				local best = giver.zoneID and counts[giver.zoneID]
				if not best or count > best or (count == best and map < giver.zoneID) then
					giver.zoneID = map
				end
			end
		end
	end
	return fake
end

-- Questie through its loader, for the integrations that read its modules (Core/State.lua, UI/Pins.lua). Questie has no
-- public per-quest pin API, so a spec drives the same modules AGF feature-detects. options:
--   ready = false            Questie.API.isReady is false
--   profile = {...}          Questie.db.profile, default enabled/enableMapIcons true
--   char = {...}             Questie.db.char, kept for the no-mutation checks
--   frames = { [id] = n }    n world map icons for a quest, or an array of icon specs: { name, shown, miniMap,
--                            hiddenByFlash, data, map }
--   objectives = { [id] = objectives } QuestieDB.GetQuest(id).Objectives
--   finisherError / objectivesError make that pcall throw; noFrames/noTracker/noDB/noMap/noQuest leave a module out
-- h.questie records every import and every call, including the calls a reveal must never make.
function harness.questie(h, options)
	options = options or {}
	local calls = {
		imports = {},
		finisher = {},
		objectives = {},
		forbidden = { FocusQuest = 0, Unfocus = 0, UnhideQuest = 0, HideQuest = 0, ToggleNotes = 0 },
	}
	local frames = {}
	for id, spec in pairs(options.frames or {}) do
		local icons = {}
		if type(spec) == "number" then
			for index = 1, spec do
				icons[index] = { name = ("QuestieMapIcon%d_%d"):format(id, index) }
			end
		else
			icons = spec
		end
		local names = {}
		for index, icon in ipairs(icons) do
			local name = type(icon) == "string" and icon or icon.name or ("QuestieMapIcon%d_%d"):format(id, index)
			local entry = type(icon) == "table" and icon or {}
			if not h.G[name] then
				h.G[name] = {
					miniMapIcon = entry.miniMap == true,
					_hidden_by_flash = entry.hiddenByFlash == true,
					data = entry.data or { Id = id },
					UiMapID = entry.map,
					IsShown = function()
						return entry.shown ~= false
					end,
				}
			end
			names[index] = name
		end
		frames[id] = names
	end
	local db = options.db
		or {
			profile = { enabled = true, enableMapIcons = true, trackerEnabled = true },
			char = { TrackerFocus = nil, TrackerHiddenQuests = {} },
		}
	for key, value in pairs(options.profile or {}) do
		db.profile[key] = value
	end
	for key, value in pairs(options.char or {}) do
		db.char[key] = value
	end
	local questieQuest = {
		ToggleNotes = function()
			calls.forbidden.ToggleNotes = calls.forbidden.ToggleNotes + 1
		end,
		UnhideQuest = function()
			calls.forbidden.UnhideQuest = calls.forbidden.UnhideQuest + 1
		end,
		HideQuest = function()
			calls.forbidden.HideQuest = calls.forbidden.HideQuest + 1
		end,
	}
	local tracker = {
		FlashFinisher = function(_, quest)
			calls.finisher[#calls.finisher + 1] = quest
			if options.finisherError then
				error("flash finisher failed")
			end
		end,
		FlashObjectives = function(_, objectives)
			calls.objectives[#calls.objectives + 1] = objectives
			if options.objectivesError then
				error("flash objectives failed")
			end
		end,
		FocusQuest = function()
			calls.forbidden.FocusQuest = calls.forbidden.FocusQuest + 1
		end,
		UnFocus = function()
			calls.forbidden.Unfocus = calls.forbidden.Unfocus + 1
		end,
	}
	local questieDB = {
		GetQuest = function(id)
			return { Id = id, Objectives = (options.objectives or {})[id] or {} }
		end,
	}
	local questieMap = { questIdFrames = frames, manualFrames = {} }
	h.G.Questie = { API = { isReady = options.ready ~= false }, db = db }
	h.G.QuestieLoader = {
		ImportModule = function(_, name)
			calls.imports[#calls.imports + 1] = name
			if name == "QuestieQuest" and not options.noQuest then
				return questieQuest
			elseif name == "TrackerUtils" and not options.noTracker then
				return tracker
			elseif name == "QuestieDB" and not options.noDB then
				return questieDB
			elseif name == "QuestieMap" and not options.noMap and not options.noFrames then
				return questieMap
			end
		end,
	}
	h.questie = {
		calls = calls,
		frames = frames,
		db = db,
		tracker = tracker,
		questieDB = questieDB,
		questieMap = questieMap,
		questieQuest = questieQuest,
	}
	return h.questie
end

return harness
