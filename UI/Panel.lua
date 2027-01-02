---@type string, AGFNamespace
local _, ns = ...

if ns.broken then
	return
end
local L = ns.L
local Art = ns.Art
local Overview = ns.Overview
local KIND_ICONS, ShowTooltip = Overview.KIND_ICONS, Overview.ShowTooltip
local RowEnter, RowClick, CardClick, CardTooltip =
	Overview.RowEnter, Overview.RowClick, Overview.CardClick, Overview.CardTooltip
local HubLine, DropLine, CleanupLine, Progress, IconStep, Stops =
	Overview.HubLine, Overview.DropLine, Overview.CleanupLine, Overview.Progress, Overview.IconStep, Overview.Stops
local CreateBar, SetBar = Overview.CreateBar, Overview.SetBar

local PAD = 8
local ROW_HEIGHT = 44
-- The header's height and one more line of its subtitle: a long zone line wraps, and the header grows rather than
-- cutting it.
local GUIDE_HEADER_HEIGHT, SUBTITLE_LINE = 34, 11
-- The guide icon, and the gap it leaves before the header's text. The title and the line under it share the span
-- between the icon's right edge and the panel's right inset, so neither can run back over the icon or the back arrow.
local PORTRAIT_LEFT, PORTRAIT_LEFT_CHOSEN, PORTRAIT_SIZE, HEADER_TEXT_GAP = 2, 22, 30, 8
-- A row's detail runs under the skip button, to 10px short of the row's edge; the tag follows it within that room.
local DETAIL_WIDTH = 230
local GROUP_ICON = 12
local ROW_GAP = 2
local CARD_HEIGHT = 86
local CARD_GAP = 4
-- A card not chosen while another is (docs/design.md §2.2): the Settings list's collapsible category header, its "+"
-- saying the row opens, at its own 26px height (ROW_ART the tiling middle, ROW_CAPS the caps at their atlas size),
-- with the kind icon alone, so nothing is squashed and the chosen card's steps start near the top.
local COMPACT_HEIGHT, COMPACT_ICON = 26, 16
-- A guide card's provider mark, at the card's top right: its own square file icon from the provider's theme, the
-- chosen card larger than a compact row or the map overview's card. The mark shortens the title's run so the two never
-- overlap.
local PROVIDER_MARK, PROVIDER_MARK_COMPACT, PROVIDER_MARK_OVERVIEW = 18, 14, 14
local PROVIDER_INSET = 10
local PROVIDER_GAP = 6
local ROW_ART = "_options_listexpand_middle"
local ROW_CAPS = { { "options_listexpand_left", 12, "LEFT" }, { "options_listexpand_right", 28, "RIGHT" } }
local CARD_RING, CARD_ICON = 46, 18
-- A card's text column: its title, subline and reason are this wide. The minutes and group tag at its right sit this
-- far inside it, clear of the card's bevel (Panel.xml).
local CARD_TEXT, CARD_INSET = 212, 8
-- The honest-coverage line under the cards: two lines of GameFontDisableSmall.
local UNLISTED_HEIGHT = 26
local EMPTY_HEIGHT = 40
-- The content above the cards: the header 4px down and 34px tall, then 6px to the first card.
local LIST_TOP = 4 + GUIDE_HEADER_HEIGHT + 6
-- Something new (docs/design.md §2.13): the Adventure Guide's own "new" mark (CSV:2024) on a card the character
-- hasn't been offered before, over its ring's top-right, or beside a one-line row's "+"; the Adventure Guide alert
-- pip (CSV:2025) on the tab.
local NEW_MARK, NEW_SIZE, NEW_COMPACT = "adventureguide-icon-whatsnew", 24, 18
local TAB_PIP = "adventureguide-microbutton-alert"
-- The chosen card keeps this art and is lit instead: the renown card's pressed art is drawn a few pixels over, which
-- reads as the card slipping out of line.
local CARD_ART = "ui-journeys-renown-button"
-- The chapter track (docs/design.md §2.3): Blizzard's delve squares at 12px, with their meanings kept
-- (RewardTrackTemplates.lua:427-436): done, the one most recently finished in green, the rest grey.
local TRACK_MAX, SQUARE, SQUARE_GAP = 8, 12, 3
-- The quest log's own geometry: a 29px search bar above the list, a 40px footer below it for the Stop button
-- and the paused line.
local TOP_BAR = 29
local SKIPPED_HEIGHT = 16
-- A step's kind badge (Overview.CreateBadge) on its 26 ring.
local BADGE, BADGE_OUT = 16, 3
local ORDER_HEIGHT, CHECK_LEFT = 16, 46
local ASIDE_HEIGHT, ASIDE_GAP = 14, 2
local FOOTER = 40
-- With nothing in the footer the list runs to the frame's bottom, less the 4px its scrollbar reaches below it.
local NO_FOOTER = 4
-- The map overview uses compact full-width rows. The renown atlas has a 6px empty margin;
-- slicing its rim keeps the same card art at this shorter height.
local ART_BLEED, ART_SLICE = 6, 12
local OVERVIEW_WIDTH = 288 -- The chosen journey's checklist width.
local OVERVIEW_HEIGHT, OVERVIEW_GAP, OVERVIEW_ICON, OVERVIEW_BADGE, OVERVIEW_SPAN = 64, 4, 30, 13, 240
local OVERVIEW_INSET, OVERVIEW_TEXT = 12, 54
-- The overview's quest log headers (docs/design.md §2.2): the stock list header's height, art and font, a gap under
-- each before its first card.
local HEADER_HEIGHT, HEADER_GAP, HEADER_ART = 22, 4, "common-button-list-collapseExpand"
-- Room over each group's header, and the stock page arrows (PagingControls, 32px) at the header's height.
local GROUP_GAP = 6

---@type Frame?
local panel
-- Whether the guide panel is visible as the last Sync saw it.
local reported = false
-- An open the player asked for before the world map was on screen (#664).
local pendingOpen = false
-- Defined in Attach, before the map can show or hide.
local Sync
---@type ForeverQuestLogTab?
---@type ForeverQuestLogTab?
local guideTab
---@type Texture?
local tabPip
---@type AGFRouteRow[]
local rows = {}
---@type AGFGuideRow[]
local laterRows = {}
---@type AGFJourneyCard[]
local cards = {}
---@type Frame?
local list
---@type Frame?
local content
---@type AGFSearchBox?
local searchBox
-- Defined below the builders; the search box's handler needs it.
local Refresh
---@type FontString?
local emptyText
-- One line per aside the player still wants (Asides.All), from the top of the list.
---@type AGFAsideLine[]
local asideLines = {}
---@type AGFOverviewCard[]
local overviewCards = {}
---@type AGFOverviewHeader[]
local overviewHeaders = {}
---@type AGFOverviewMore[]
local overviewMores = {}
---@type Frame
local viewport
---@type AGFScrollFrame?
local scroll
---@type Frame?
local scrollContent
-- The header's title, and the player's zone and level under it in the overview.
---@type FontString?
local headerTitle
---@type FontString?
local subtitle
---@type Frame?
local headerBox
---@type FontString?
local unlistedText
---@type FontString?
local queuedText
---@type Button?
local stopButton
-- The header's back arrow, and the portrait it pushes aside while a card is chosen.
---@type Button?
local backButton
---@type Texture?
local portrait
---@type Frame?
local track
---@type Button?
local skippedButton
---@type Texture[]
local squares = {}
-- The chosen journey's order line over its rows while the order is the player's (docs/design.md §2.20).
---@type Frame
local orderLine
-- The town checklist's lines under their rows.
---@type AGFCheckLine[]
local checks = {}

---@class AGFSkipButton : Button
---@field Icon Texture the X, shaded apart from the highlight

-- The aside's line above the cards.
---@class AGFAsideLine : Button
---@field Icon Texture
---@field Text FontString
---@field Skip AGFSkipButton
---@field aside? AGFAside the aside it draws

---@class AGFRouteRow : Button, AGFDraggableRow
---@field Selected Texture
---@field Number Texture
---@field Title FontString
---@field Detail FontString
---@field Group Texture
---@field Tag FontString
---@field SkipButton AGFSkipButton
---@field Kind AGFBadge the step's kind, badged on its ring
---@field step? AGFStep
---@field index? integer

-- A row's or an aside line's icon button (the skip X), its art fitted to the box (Art.Fit, never stretched).
---@param parent Frame
---@param atlas string a square icon, so the button's highlight is the icon itself
---@param size number
---@param tip fun(): string
---@param action fun() what a click does
---@return AGFSkipButton
local function CreateRowIcon(parent, atlas, size, tip, action)
	local button = CreateFrame("Button", nil, parent) --[[@as AGFSkipButton]]
	button:SetSize(size, size)
	button.Icon = button:CreateTexture(nil, "ARTWORK")
	Art.Fit(button.Icon, atlas, size, size)
	button.Icon:SetPoint("CENTER")
	Art.Highlight(button, atlas, size, size)
	button:SetScript("OnClick", action)
	button:SetScript("OnEnter", function(self)
		ShowTooltip(self, { tip() })
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	return button
end

-- A red X at rest reads as an error, so a skip shows only while its line is under the mouse: grey, then red once the
-- mouse is on it, as the stock lists do. Right-click keeps the same skip in the menu.
---@param button AGFSkipButton
---@param line Frame
local function HoverOnly(button, line)
	local function Shade()
		local on = button:IsMouseOver()
		button:SetAlpha((on or line:IsMouseOver()) and 1 or 0)
		button.Icon:SetDesaturated(not on)
		button.Icon:SetAlpha(on and 1 or 0.6)
	end
	Shade()
	line:HookScript("OnEnter", Shade)
	line:HookScript("OnLeave", Shade)
	button:HookScript("OnEnter", Shade)
	button:HookScript("OnLeave", Shade)
end

---@param parent Frame
---@return AGFRouteRow
local function CreateRow(parent)
	local row = CreateFrame("Button", nil, parent) --[[@as AGFRouteRow]]
	row:SetHeight(ROW_HEIGHT)
	-- The Who list's rows: background, hover and selected art (Blizzard_GroupFinder_VanillaStyle WhoList.xml).
	row.Selected = ns.Art.RowArt(row, true) --[[@as Texture]]

	row.SkipButton = CreateRowIcon(row, "common-icon-redx", 14, function()
		return ns.L.SKIP_STEP
	end, function()
		if row.step then
			ns.Skip(row.step.key, row.step.title)
		end
	end)
	row.SkipButton:SetPoint("TOPRIGHT", -6, -7)

	row.Number = row:CreateTexture(nil, "OVERLAY")
	row.Number:SetPoint("LEFT", 6, 0)
	ns.Art.SetStepMarker(row.Number, 1, 26)

	row.Title = row:CreateFontString(nil, "ARTWORK", "GameFontNormalMed3")
	row.Title:SetPoint("TOPLEFT", row.Number, "TOPRIGHT", 8, 4)
	row.Title:SetPoint("RIGHT", row.SkipButton, "LEFT", -4, 0)
	row.Title:SetJustifyH("LEFT")
	row.Title:SetWordWrap(false)

	row.Detail = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.Detail:SetPoint("TOPLEFT", row.Title, "BOTTOMLEFT", 0, -4)
	row.Detail:SetJustifyH("LEFT")
	row.Detail:SetWordWrap(false)
	-- Blizzard's group quest tag (QUEST_TAG_ATLAS), after the detail when a quest at the stop needs a group.
	row.Group = row:CreateTexture(nil, "ARTWORK")
	Art.Fit(row.Group, "questlog-questtypeicon-group", GROUP_ICON, GROUP_ICON)
	row.Group:SetPoint("LEFT", row.Detail, "RIGHT", 4, 0)
	row.Tag = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	row.Tag:SetText(ns.L.OPTIONAL)

	row:SetScript("OnEnter", RowEnter)
	row:SetScript("OnLeave", ns.Overview.RowLeave)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnClick", RowClick)
	HoverOnly(row.SkipButton, row)
	row.Kind = Overview.CreateBadge(row, row.Number, BADGE, BADGE_OUT)
	Overview.Draggable(row, rows, function()
		Refresh()
	end)
	return row
end

-- Back to every suggestion: clears the choice and stops the route AGF started for it (ns.Choose).
local function Back()
	if ns.Route().chosen then
		GameTooltip_Hide()
		ns.Choose(nil)
	end
end

---@param parent Frame
---@return Frame
local function BuildHeader(parent)
	local header = CreateFrame("Frame", nil, parent)
	headerBox = header
	header:SetPoint("TOPLEFT", PAD, -4)
	header:SetPoint("RIGHT", -PAD, 0)
	header:SetHeight(GUIDE_HEADER_HEIGHT)
	-- The game's own back arrow (CSV:4624), as Forever's character creation draws on its Back button; shown only while
	-- a card is chosen (Refresh). A right-click anywhere on the header goes back too.
	backButton = CreateFrame("Button", nil, header) --[[@as Button]]
	backButton:SetSize(22, 22)
	backButton:SetPoint("LEFT", 0, 0)
	local arrow = backButton:CreateTexture(nil, "ARTWORK")
	Art.Fit(arrow, "common-icon-backarrow", 22, 22)
	arrow:SetPoint("CENTER")
	Art.Highlight(backButton, "common-icon-backarrow", 22, 22)
	backButton:SetScript("OnClick", Back)
	backButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip_SetTitle(GameTooltip, L.ALL_SUGGESTIONS)
		if ns.Guidance.Owns() then
			GameTooltip_AddNormalLine(GameTooltip, L.BACK_STOPS_ROUTE)
		end
		GameTooltip:Show()
	end)
	backButton:SetScript("OnLeave", GameTooltip_Hide)
	backButton:Hide()
	header:EnableMouse(true)
	header:SetScript("OnMouseUp", function(_, mouseButton)
		if mouseButton == "RightButton" then
			Back()
		end
	end)
	portrait = header:CreateTexture(nil, "ARTWORK")
	Art.Fit(portrait, "islands-queue-prop-compass", PORTRAIT_SIZE, PORTRAIT_SIZE)
	portrait:SetPoint("LEFT", PORTRAIT_LEFT, 0)
	headerTitle = header:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	headerTitle:SetText(ns.TITLE)
	headerTitle:SetJustifyH("CENTER")
	-- In the overview, the player's zone and level under the title (Refresh). The line is anchored to the title's span
	-- (Refresh), so the line wraps inside it and the header grows for it.
	subtitle = header:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	subtitle:SetPoint("TOPLEFT", headerTitle, "BOTTOMLEFT", 0, -3)
	subtitle:SetPoint("TOPRIGHT", headerTitle, "BOTTOMRIGHT", 0, -3)
	subtitle:SetJustifyH("CENTER")
	subtitle:SetWordWrap(true)
	return header
end

---@class AGFJourneyCardIcon : Frame
---@field Border Texture
---@field Icon Texture

-- What a card's click and tooltip read, on the chosen view's cards and the overview's alike.
---@class AGFCardButton : Button
---@field journey? AGFJourney
---@field state? "shown"|"chosen"|"compact"
---@field detail? string the map overview row's full detail
---@field noBack? true the window's: every card stays in view, so there is no back arrow to point to

-- AdventureGuideForeverJourneyCardTemplate (Panel.xml).
---@class AGFJourneyCard : AGFCardButton
---@field NormalTexture Texture
---@field PushedTexture Texture
---@field IconFrame AGFJourneyCardIcon
---@field Title FontString
---@field Subline FontString
---@field Chapter FontString
---@field Reason FontString
---@field Group Texture
---@field Travel FontString
---@field UpdateHighlightForState fun(self: AGFJourneyCard)
---@field Caps Texture[]
---@field New Texture
---@field Provider Texture the provider's mark at the card's top right, hidden for Adventure Guide's own cards

-- An aside (Asides.lua) above the cards: its icon, its line and a row's skip. Its click goes to its place when it
-- has one; right-click is its menu.
---@param parent Frame
---@return AGFAsideLine
local function CreateAsideLine(parent)
	local line = CreateFrame("Button", nil, parent) --[[@as AGFAsideLine]]
	line:SetHeight(ASIDE_HEIGHT)
	line:SetPoint("RIGHT", -10, 0)
	local hover = ns.Art.RowTexture(line, "common-button-list-large-hover", "HIGHLIGHT")
	hover:SetBlendMode("ADD")
	line.Icon = line:CreateTexture(nil, "ARTWORK")
	line.Icon:SetPoint("LEFT")
	line.Skip = CreateRowIcon(line, "common-icon-redx", ASIDE_HEIGHT, function()
		return L.SKIP
	end, function()
		if line.aside then
			ns.Asides.Skip(line.aside.key)
		end
	end)
	line.Skip:SetPoint("RIGHT")
	line.Text = line:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	line.Text:SetPoint("LEFT", line.Icon, "RIGHT", 4, 0)
	line.Text:SetPoint("RIGHT", line.Skip, "LEFT", -4, 0)
	line.Text:SetJustifyH("LEFT")
	line.Text:SetWordWrap(false)
	line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	line:SetScript("OnClick", function(self, mouseButton)
		ns.Asides.Click(self, mouseButton, self.aside)
	end)
	line:SetScript("OnEnter", function(self)
		ns.Asides.Enter(self, self.aside)
	end)
	line:SetScript("OnLeave", GameTooltip_Hide)
	HoverOnly(line.Skip, line)
	return line
end

---@class AGFOverviewCard : AGFCardButton
---@field Icon AGFZoneIcon
---@field New Texture
---@field Title FontString
---@field Reason FontString
---@field Foot FontString
---@field Level FontString
---@field Bar AGFProgressBar
---@field Provider Texture the provider's mark at the card's top right, hidden for Adventure Guide's own cards

---@param parent Frame
---@return AGFOverviewCard
local function CreateOverviewCard(parent)
	local card = CreateFrame("Button", nil, parent) --[[@as AGFOverviewCard]]
	card:SetHeight(OVERVIEW_HEIGHT)
	for _, layer in ipairs({ "BACKGROUND", "HIGHLIGHT" }) do
		local art = card:CreateTexture(nil, layer)
		art:SetAtlas(CARD_ART) -- art-ok: nine-slice, margins set on the next line
		art:SetTextureSliceMargins(ART_SLICE, ART_SLICE, ART_SLICE, ART_SLICE)
		art:SetPoint("TOPLEFT", -ART_BLEED, ART_BLEED)
		art:SetPoint("BOTTOMRIGHT", ART_BLEED, -ART_BLEED)
		if layer == "HIGHLIGHT" then
			art:SetBlendMode("ADD")
			art:SetAlpha(0.4)
		end
	end
	card.Icon = ns.ZoneIcon.Create(card, OVERVIEW_ICON, OVERVIEW_BADGE)
	card.Icon:SetPoint("LEFT", OVERVIEW_INSET, 0)
	card.New = card.Icon.Border:CreateTexture(nil, "OVERLAY", nil, 2)
	Art.Fit(card.New, NEW_MARK, NEW_COMPACT, NEW_COMPACT)
	card.New:SetPoint("CENTER", card.Icon, "TOPRIGHT", -2, -2)
	card.Provider = card:CreateTexture(nil, "OVERLAY", nil, 3)
	card.Provider:Hide()
	card.Bar = CreateBar(card)
	card.Title = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	card.Level = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	card.Level:SetPoint("TOPRIGHT", -OVERVIEW_INSET, -10)
	card.Level:SetJustifyH("RIGHT")
	card.Title:SetPoint("TOPLEFT", OVERVIEW_TEXT, -10)
	card.Title:SetPoint("RIGHT", card.Level, "LEFT", -6, 0)
	card.Reason = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	card.Reason:SetPoint("TOPLEFT", OVERVIEW_TEXT, -27)
	card.Reason:SetPoint("RIGHT", -OVERVIEW_INSET, 0)
	card.Foot = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	card.Foot:SetPoint("TOPRIGHT", -OVERVIEW_INSET, -44)
	card.Foot:SetJustifyH("RIGHT")
	for _, text in ipairs({ card.Title, card.Reason, card.Foot }) do
		text:SetWordWrap(false)
		text:SetMaxLines(1)
	end
	card.Title:SetJustifyH("LEFT")
	card.Reason:SetJustifyH("LEFT")
	card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	card:SetScript("OnClick", CardClick)
	card:SetScript("OnEnter", CardTooltip)
	card:SetScript("OnLeave", GameTooltip_Hide)
	return card
end

-- Allocate cards only when a newly available destination needs one.
local function CreateJourneyCard()
	local card = CreateFrame("Button", nil, list, "AdventureGuideForeverJourneyCardTemplate") --[[@as AGFJourneyCard]]
	card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	card:SetScript("OnClick", CardClick)
	card:HookScript("OnEnter", CardTooltip)
	card:HookScript("OnLeave", GameTooltip_Hide)
	card.Chapter = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	card.Chapter:SetPoint("TOPLEFT", card.Reason, "BOTTOMLEFT", 0, -2)
	card.Chapter:SetSize(CARD_TEXT, 14)
	card.Chapter:SetJustifyH("LEFT")
	card.Chapter:SetWordWrap(false)
	card.Caps = {}
	for _, cap in ipairs(ROW_CAPS) do
		local texture = card:CreateTexture(nil, "OVERLAY")
		-- art-ok: a row cap at the row art's native 46 high, its width the cap's own share of it
		texture:SetAtlas(cap[1])
		texture:SetSize(cap[2], COMPACT_HEIGHT)
		texture:SetPoint(cap[3])
		card.Caps[#card.Caps + 1] = texture
	end
	card.New = card:CreateTexture(nil, "OVERLAY", nil, 2)
	card.Provider = card:CreateTexture(nil, "OVERLAY", nil, 3)
	card.Provider:Hide()
	return card
end

-- The cards, and the chosen card's step rows under it; the list lays them out from its top.
---@param parent Frame
---@param below Region
local function BuildJourneys(parent, below)
	list = CreateFrame("Frame", nil, parent)
	list:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -6)
	list:SetPoint("RIGHT", parent, "RIGHT", -PAD, 0)
	track = CreateFrame("Frame", nil, list)
	track:SetSize(TRACK_MAX * (SQUARE + SQUARE_GAP), SQUARE)
	for index = 1, TRACK_MAX do
		local square = track:CreateTexture(nil, "ARTWORK")
		square:SetSize(SQUARE, SQUARE)
		square:SetPoint("LEFT", (index - 1) * (SQUARE + SQUARE_GAP), 0)
		squares[index] = square
	end
	for index = 1, ns.Model.MAX_STEPS do
		rows[index] = CreateRow(list)
	end
	ns.PanelSearch.Build(list)
	-- "Your order" over the chosen journey's rows while the player has moved one, and the way back as a small gold
	-- text button (docs/design.md §2.20).
	orderLine = CreateFrame("Frame", nil, list)
	orderLine:SetHeight(ORDER_HEIGHT)
	local tag = orderLine:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	tag:SetPoint("LEFT", 4, 0)
	tag:SetText(L.ORDER_CUSTOM)
	local reset = CreateFrame("Button", nil, orderLine) --[[@as Button]]
	reset:SetHeight(ORDER_HEIGHT)
	reset:SetNormalFontObject("GameFontNormalSmall")
	reset:SetHighlightFontObject("GameFontHighlightSmall")
	reset:SetText(L.ORDER_RESET)
	reset:SetWidth(reset:GetTextWidth() + 4)
	reset:SetPoint("RIGHT", -4, 0)
	reset:SetScript("OnClick", function()
		Overview.ResetOrder()
	end)
	-- "Skipped (n)" under the cards (design §2.18), a small gold text button that opens the Skipped submenu on its own.
	skippedButton = CreateFrame("Button", nil, list) --[[@as Button]]
	skippedButton:SetHeight(SKIPPED_HEIGHT)
	skippedButton:SetNormalFontObject("GameFontNormalSmall")
	skippedButton:SetHighlightFontObject("GameFontHighlightSmall")
	skippedButton:SetScript("OnClick", function(self)
		ForeverCore.ContextMenu(self, function(_, root)
			ns.Menu.Skipped(root)
		end)
	end)
	emptyText = list:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	emptyText:SetPoint("TOPLEFT", 10, -8)
	emptyText:SetPoint("RIGHT", -10, 0)
	emptyText:SetJustifyH("LEFT")
	unlistedText = list:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	unlistedText:SetPoint("RIGHT", -10, 0)
	unlistedText:SetJustifyH("LEFT")
	unlistedText:SetText(L.UNLISTED)
end

---@param parent Frame
local function BuildFooter(parent)
	-- Choosing a card starts its route when the setting says so (Overview.CardClick). A choice made in combat says it
	-- waits, so it never reads as failed, and a route that stopped says its card resumes it.
	queuedText = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	queuedText:SetPoint("BOTTOMLEFT", PAD, 15)
	-- Shown only while our guidance runs (design §2.10): it never stops what the player or another addon started.
	stopButton = CreateFrame("Button", nil, parent, "SharedButtonSmallTemplate") --[[@as Button]]
	stopButton:SetSize(90, 26)
	stopButton:SetPoint("BOTTOMRIGHT", -PAD, 8)
	stopButton:SetText(L.STOP)
	stopButton:SetScript("OnClick", ns.Stop)
end

-- The quest log's top bar: a search box for any quest across its width, and the settings cog. No step count.
---@param panelFrame Frame
local function BuildTopBar(panelFrame)
	searchBox = CreateFrame("EditBox", nil, panelFrame, "SearchBoxTemplate") --[[@as AGFSearchBox]]
	searchBox.Instructions:SetText(L.SEARCH_QUESTS)
	searchBox:SetHeight(20)
	searchBox:SetPoint("TOPLEFT", 6, -2)
	searchBox:SetPoint("TOPRIGHT", -3, -2)
	searchBox:SetMaxLetters(60)
	searchBox:HookScript("OnTextChanged", function()
		Refresh()
	end)

	local cog = CreateFrame("Button", "AdventureGuideForeverSettingsButton", panelFrame) --[[@as Button]]
	cog:SetPoint("TOPRIGHT", 19, 25 - TOP_BAR)
	cog:SetSize(15, 16)
	local icon = cog:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("CENTER")
	icon:SetAtlas("questlog-icon-setting", true)
	Art.Highlight(cog, "questlog-icon-setting", 15, 16)
	cog:SetScript("OnClick", function(self)
		ForeverCore.ContextMenu(self, ns.Menu.Settings)
	end)
end

-- Every view uses the quest log's scrolling behaviour so no available destination is hidden.
local function EnsureScroll()
	---@cast content -?
	if not scroll then
		scroll = CreateFrame("ScrollFrame", nil, viewport, "ScrollFrameTemplate") --[[@as AGFScrollFrame]]
		scroll:SetAllPoints()
		scroll.ScrollBar:ClearAllPoints()
		scroll.ScrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 8, 2)
		scroll.ScrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 8, -4)
		scrollContent = CreateFrame("Frame", nil, scroll)
		scroll:SetScrollChild(scrollContent)
		scroll:SetScript("OnSizeChanged", function(_, width)
			scrollContent:SetWidth(width)
		end)
	end
	local parent = scrollContent
	if content:GetParent() ~= parent then
		content:SetParent(parent)
		content:ClearAllPoints()
		content:SetPoint("TOPLEFT")
		content:SetPoint("RIGHT")
	end
end

---@param panelFrame Frame
local function BuildContent(panelFrame)
	BuildTopBar(panelFrame)
	local body = CreateFrame("Frame", nil, panelFrame)
	body:SetPoint("TOPLEFT", 0, -TOP_BAR)
	body:SetPoint("BOTTOMRIGHT")
	CreateFrame("Frame", nil, body, "QuestLogBorderFrameTemplate")
	viewport = CreateFrame("Frame", nil, body)
	viewport:SetPoint("TOPLEFT")
	viewport:SetPoint("BOTTOMRIGHT", 0, FOOTER)
	content = CreateFrame("Frame", nil, viewport)
	content:SetPoint("TOPLEFT")
	content:SetPoint("RIGHT")
	-- The quest log's scrolling list is part of the window's chrome, made with the rest of it at load: the first open
	-- then has no scroll frame (and its stock scrollbar's frames) to make in the slash handler.
	EnsureScroll()
	local header = BuildHeader(content)
	BuildJourneys(content, header)
	BuildFooter(panelFrame)
end

---@param row AGFRouteRow
---@param step AGFStep
---@param index integer
local function RefreshRow(row, step, index)
	row.index = index
	ns.Art.SetStepMarker(row.Number, index, 26)
	row.Title:SetText(ns.StepStyle.StepTitle(step))
	-- Step 1 adds how long it takes when Shortest Path knows; its tooltip gives the way.
	local minutes = index == 1 and ns.Integrations.TravelMinutes(step)
	local detail = minutes and L.TRAVEL:format(step.detail, minutes) or step.detail
	row.Detail:SetText(ns.StepStyle.Step(step, detail))
	local group = (step.group or 0) > 0
	row.Group:SetShown(group)
	row.Tag:SetShown(step.optional == true)
	row.Tag:ClearAllPoints()
	row.Tag:SetPoint("LEFT", group and row.Group or row.Detail, "RIGHT", group and 4 or 6, 0)
	-- The detail has no right anchor, so the icon and tag can follow its text; a width cap cuts it short with "..."
	-- instead.
	local room = DETAIL_WIDTH
		- (group and GROUP_ICON + 4 or 0)
		- (row.Tag:IsShown() and row.Tag:GetUnboundedStringWidth() + (group and 4 or 6) or 0)
	row.Detail:SetWidth(math.min(row.Detail:GetUnboundedStringWidth(), room))
	row:SetAlpha(step.optional and 0.6 or 1)
	row.Selected:SetShown(index == 1)
	Overview.SetVerbIcon(row.Kind, step)
end

-- `state`: "chosen" (whole and lit) or "compact" (another is shown: icon and title only).
---@param card AGFJourneyCard
---@param journey AGFJourney
---@param state "chosen"|"compact"
---@return number height
local function RefreshCard(card, journey, state)
	local compact, chosen = state == "compact", state == "chosen"
	card.journey, card.state = journey, state
	card:SetHeight(compact and COMPACT_HEIGHT or CARD_HEIGHT)
	local ring = compact and COMPACT_ICON or CARD_RING
	card.IconFrame:SetSize(ring, ring)
	card.IconFrame:SetPoint("LEFT", compact and 12 or 15, 0)
	card.IconFrame.Border:SetShown(not compact)
	for _, cap in ipairs(card.Caps) do
		cap:SetShown(compact)
	end
	card.New:SetShown(ns.Moments.IsNew(journey.key))
	card.New:ClearAllPoints()
	local provider, mark = journey.providerIcon, compact and PROVIDER_MARK_COMPACT or PROVIDER_MARK
	local fresh = card.New:IsShown()
	if compact then
		Art.Fit(card.New, NEW_MARK, NEW_COMPACT, NEW_COMPACT)
		-- The provider's mark sits by the row's right cap; a "new" badge beside it moves left so the two never meet.
		local badge = ROW_CAPS[2][2]
		if provider and fresh then
			badge = badge + 4 + PROVIDER_MARK_COMPACT + 4
		end
		card.New:SetPoint("RIGHT", -badge, 0)
	else
		Art.Fit(card.New, NEW_MARK, NEW_SIZE, NEW_SIZE)
		card.New:SetPoint("CENTER", card.IconFrame, "TOPRIGHT", -4, -4)
	end
	local icon = compact and COMPACT_ICON or CARD_ICON
	Art.Fit(card.IconFrame.Icon, KIND_ICONS[journey.kind], icon, icon)
	-- An imported guide's own mark at the card's top right, clear of its title and the row's right cap.
	card.Provider:SetShown(provider ~= nil)
	if provider then
		Art.Icon(card.Provider, provider, mark)
		card.Provider:ClearAllPoints()
		if compact then
			card.Provider:SetPoint("RIGHT", -(ROW_CAPS[2][2] + 4), 0)
		else
			card.Provider:SetPoint("TOPRIGHT", -PROVIDER_INSET, -8)
		end
	end
	-- Both badges take their room from the title's run, so neither is ever drawn over it.
	local reserved = provider and (mark + 2 * PROVIDER_GAP) or 0
	if compact and provider and fresh then
		reserved = reserved + NEW_COMPACT + PROVIDER_GAP
	end
	card.Title:SetWidth(CARD_TEXT - reserved)
	card.Title:SetText(journey.title)
	card.Title:ClearAllPoints()
	if compact then
		card.Title:SetPoint("LEFT", card.IconFrame, "RIGHT", 6, 0)
	else
		card.Title:SetPoint("TOPLEFT", card.IconFrame, "TOPRIGHT", 6, journey.chapter and 10 or 4)
	end
	card.Chapter:SetShown(chosen and journey.chapter ~= nil)
	card.Chapter:SetText(journey.chapter or "")
	card.Subline:SetShown(not compact)
	card.Reason:SetShown(not compact)
	card.Subline:SetText(journey.subline)
	card.Reason:SetText(
		Overview.VisitWarning(journey)
			or DropLine(journey)
			or CleanupLine(journey)
			or journey.reason
			or HubLine(journey)
			or ""
	)
	-- Shortest Path's minutes, naming a boat or zeppelin when the subline leaves room for it.
	local travel = not compact and ns.Integrations.CardTravel(journey) or nil
	local minutes = travel and travel.minutes
	card.Travel:SetShown(minutes ~= nil)
	card.Subline:ClearAllPoints()
	card.Subline:SetPoint("TOPLEFT", card.Title, "BOTTOMLEFT", 0, -2)
	if travel and minutes then
		local crossing = travel.crossing
		local long = (crossing == "boat" and L.CARD_BY_BOAT) or (crossing == "zeppelin" and L.CARD_BY_ZEPPELIN)
		card.Travel:SetText((long or L.CARD_MINUTES):format(minutes))
		local room = CARD_TEXT - CARD_INSET - 6 - card.Subline:GetUnboundedStringWidth()
		if long and card.Travel:GetUnboundedStringWidth() > room then
			card.Travel:SetText(L.CARD_MINUTES:format(minutes))
		end
		card.Subline:SetPoint("RIGHT", card.Travel, "LEFT", -6, 0)
	end
	-- The dungeon card's own icon already says it needs a group.
	local group = not compact and (journey.group or 0) > 0 and journey.kind ~= "dungeon"
	card.Group:SetShown(group)
	card.Reason:ClearAllPoints()
	card.Reason:SetPoint("TOPLEFT", card.Subline, "BOTTOMLEFT", 0, -2)
	if group then
		card.Reason:SetPoint("RIGHT", card.Group, "LEFT", -4, 0)
	end
	-- The pushed art is the normal art, so a press moves nothing; the highlight follows it (AlphaHighlightButton).
	local art = compact and ROW_ART or CARD_ART
	card.NormalTexture:SetAtlas(art) -- art-ok: the card's own 374x112 at 0.77, or the row's tiling middle
	card.PushedTexture:SetAtlas(art) -- art-ok: the card's own 374x112 at 0.77, or the row's tiling middle
	card:UpdateHighlightForState()
	-- The chosen card keeps its hover highlight (its own art, added) lit, the way a stock list keeps its selected row
	-- lit, and never moves.
	if chosen then
		card:LockHighlight()
	else
		card:UnlockHighlight()
	end
	-- A card under the pointer can change journey (Not interested, a rebuild): its tooltip speaks for the new one.
	Overview.RefreshCardTooltip(card)
	return compact and COMPACT_HEIGHT or CARD_HEIGHT
end

-- The story's squares under its card, from `top` down, when the data proves the chain's length and it is 8 or fewer;
-- otherwise the card's "Chapter N" says all there is. Squares only: the card already names the chapter.
---@param journey AGFJourney
---@param top number
---@return number top below the track
local function LayoutTrack(journey, top)
	---@cast track -?
	local story = journey.story
	local total = story and story.total
	local shown = total ~= nil and total <= TRACK_MAX
	track:SetShown(shown)
	if not (story and shown) then
		return top
	end
	for index, square in ipairs(squares) do
		square:SetShown(index <= total)
		-- art-ok: one of three square atlases of one shape, in the square the track built
		square:SetAtlas(
			(index >= story.chapter and "ui-journeys-delve-level-square-grey")
				or (index == story.chapter - 1 and "ui-journeys-delve-level-square-green")
				or "ui-journeys-delve-level-square"
		)
	end
	track:SetPoint("TOPLEFT", 14, -top)
	return top + SQUARE + CARD_GAP
end

-- The shown card's rows, from `top` down, each town's checklist under its row; over them the order line while the
-- chosen journey's order is the player's. `hidden` (a search, or no
-- card) hides them all.
---@param route AGFRoute
---@param world AGFSnapshot
---@param top number
---@param hidden? boolean
---@param journey? AGFJourney
---@return number top below the last row shown
local function LayoutRows(route, world, top, hidden, journey)
	---@cast orderLine -?
	local custom = not hidden and route.chosen and ns.Order.IsCustom()
	orderLine:SetShown(custom)
	if custom then
		orderLine:SetPoint("TOPLEFT", 6, -top)
		orderLine:SetPoint("TOPRIGHT", -6, -top)
		top = top + ORDER_HEIGHT + ROW_GAP
	end
	local check = 1
	for index, row in ipairs(rows) do
		---@type AGFStep?
		local step = not hidden and route.steps[index] or nil
		row.step = step
		row:SetShown(step ~= nil)
		if step then
			RefreshRow(row, step, index)
			row:SetPoint("TOPLEFT", 6, -top)
			row:SetPoint("TOPRIGHT", -6, -top)
			top = top + row:GetHeight() + ROW_GAP
			if step.checklist then
				---@cast list -?
				top, check = Overview.LayoutChecklist(
					checks,
					check,
					list,
					step,
					CHECK_LEFT,
					top,
					OVERVIEW_WIDTH - CHECK_LEFT - 6
				)
				top = top + ROW_GAP
			end
		end
	end
	Overview.HideChecklist(checks, check)
	-- A click-to-move hold dims its own rows after RefreshRow has set each row's alpha (docs/design.md §2.20).
	Overview.PaintOrder()
	local future = not hidden
			and #route.steps < ns.Model.MAX_STEPS
			and journey
			and ns.Widgets.GuideOutline(ns.Data, world.player, world.completed, journey, route.steps, world.log)
		or {}
	for index = 1, math.max(#laterRows, math.min(#future, math.max(0, ns.Model.MAX_STEPS - #route.steps))) do
		local row = laterRows[index]
		if not row then
			row = ns.Widgets.CreateStepRow(assert(list), ROW_HEIGHT) --[[@as AGFGuideRow]]
			row:SetEnabled(false)
			row:SetMotionScriptsWhileDisabled(true)
			row:SetScript("OnEnter", function(self)
				if self.questID then
					ShowTooltip(self, { (ns.Pins.QuestLineText(self.questID)), L.GUIDE_OUTLINE_TOOLTIP })
				end
			end)
			row:SetScript("OnLeave", GameTooltip_Hide)
			laterRows[index] = row
		end
		local id = index + #route.steps <= ns.Model.MAX_STEPS and future[index] or nil
		row.questID = id
		row:SetShown(id ~= nil)
		if id then
			local title, color = ns.Pins.QuestLineText(id)
			ns.Widgets.SetStepRow(row, 1, title, ns.Widgets.OutlineDetail(ns.Data, journey --[[@as AGFJourney]], id))
			row.Number:Hide()
			row.Selected:Hide()
			row.Title:SetTextColor(color.r, color.g, color.b)
			row:SetPoint("TOPLEFT", 6, -top)
			row:SetPoint("TOPRIGHT", -6, -top)
			top = top + ROW_HEIGHT + ROW_GAP
		end
	end
	return top
end

---@param card AGFOverviewCard
---@param journey AGFJourney
---@param span number
local function RefreshIcon(card, journey, span)
	local step = IconStep(journey)
	ns.ZoneIcon.Set(card.Icon, KIND_ICONS[journey.kind], step and step.map, step and step.x, step and step.y, span)
	card.New:SetShown(ns.Moments.IsNew(journey.key))
end

---@param card AGFOverviewCard
---@param journey AGFJourney
---@param width number
local function RefreshOverviewCard(card, journey, width)
	card.journey, card.state = journey, "shown"
	card:SetWidth(width)
	RefreshIcon(card, journey, OVERVIEW_SPAN)
	card.Title:SetText(journey.title)
	-- An imported guide's own mark at the card's top right; the level range sits just left of it.
	local provider = journey.providerIcon
	card.Provider:SetShown(provider ~= nil)
	if provider then
		Art.Icon(card.Provider, provider, PROVIDER_MARK_OVERVIEW)
		card.Provider:ClearAllPoints()
		card.Provider:SetPoint("TOPRIGHT", -OVERVIEW_INSET, -9)
	end
	-- Never hidden: the title's right edge hangs off it, and an empty one is no wider than nothing.
	local levels, color = Overview.Levels(journey, ns.State.Level())
	card.Level:ClearAllPoints()
	if provider then
		card.Level:SetPoint("RIGHT", card.Provider, "LEFT", -PROVIDER_GAP, 0)
	else
		card.Level:SetPoint("TOPRIGHT", -OVERVIEW_INSET, -10)
	end
	card.Level:SetText(levels or "")
	if color then
		card.Level:SetTextColor(color.r, color.g, color.b)
	end
	local value, label = Progress(journey)
	local foot = label or Stops(journey)
	local reason = journey.reason ~= foot and journey.reason or nil
	card.detail = Overview.VisitWarning(journey)
		or DropLine(journey)
		or CleanupLine(journey)
		or reason
		or HubLine(journey)
		or journey.subline
	card.Reason:SetText(card.detail)
	card.Foot:SetText(foot)
	card.Foot:SetWidth(width - OVERVIEW_TEXT - OVERVIEW_INSET)
	local room = width - OVERVIEW_TEXT - OVERVIEW_INSET - card.Foot:GetUnboundedStringWidth() - 8
	if value and room > 0 then
		SetBar(card.Bar, OVERVIEW_TEXT, 46, math.min(room, 60), value)
	else
		card.Bar:Hide()
	end
	Overview.RefreshCardTooltip(card)
end

-- A group's header: the stock quest log header (QuestLogHeaderTemplate), its list art, Game15Font_Shadow and a
-- 20px collapse button; the count of its cards sits at the right of the name while it is collapsed. Clicking it
-- toggles the group for this character (Overview.ToggleCollapsed).
---@class AGFOverviewHeader : Button
---@field key AGFJourneySection
---@field Name FontString
---@field Count FontString
---@field CollapseButton AGFCollapseButton

---@param parent Frame
---@return AGFOverviewHeader
local function CreateOverviewHeader(parent)
	local header = CreateFrame("Button", nil, parent) --[[@as AGFOverviewHeader]]
	header:SetHeight(HEADER_HEIGHT)
	for _, layer in ipairs({ "BACKGROUND", "HIGHLIGHT" }) do
		local art = header:CreateTexture(nil, layer)
		art:SetAtlas(HEADER_ART) -- art-ok: the stock list header's own nine-slice (ListHeaderVisualTemplate)
		art:SetAllPoints()
		if layer == "HIGHLIGHT" then
			art:SetBlendMode("ADD")
			art:SetAlpha(0.4)
		end
	end
	header.CollapseButton = CreateFrame("Button", nil, header, "CollapseButtonTemplate") --[[@as AGFCollapseButton]]
	header.CollapseButton:SetPoint("RIGHT", -6, 0)
	header.Count = header:CreateFontString(nil, "ARTWORK", "Game15Font_Shadow")
	-- Clear of the fold button's place, whether or not the button is shown.
	header.Count:SetPoint("RIGHT", -28, 0)
	header.Count:SetJustifyH("RIGHT")
	header.Name = header:CreateFontString(nil, "ARTWORK", "Game15Font_Shadow")
	header.Name:SetPoint("LEFT", 8, 0)
	header.Name:SetPoint("RIGHT", header.Count, "LEFT", -4, 0)
	header.Name:SetJustifyH("LEFT")
	header.Name:SetWordWrap(false)
	header.Name:SetMaxLines(1)
	for _, text in ipairs({ header.Name, header.Count }) do
		text:SetTextColor(NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b)
	end
	header:RegisterForClicks("LeftButtonUp")
	header:SetScript("OnClick", function(self)
		Overview.ToggleCollapsed(self.key)
		Refresh()
	end)
	return header
end

-- Folded groups keep leading cards visible; expansion shows all cards in the scrollable list.
---@class AGFOverviewMore : Button
---@field key AGFJourneySection
---@field Text FontString

-- The row under a folded header's last card: how many cards the fold hides, and that a click shows them. It wears
-- the guide's own collapsible row (the compact card's art and caps), so it reads as part of the same list.
---@param parent Frame
---@return AGFOverviewMore
local function CreateOverviewMore(parent)
	local row = CreateFrame("Button", nil, parent) --[[@as AGFOverviewMore]]
	row:SetHeight(COMPACT_HEIGHT)
	for _, layer in ipairs({ "BACKGROUND", "HIGHLIGHT" }) do
		local art = row:CreateTexture(nil, layer)
		art:SetAtlas(ROW_ART) -- art-ok: the guide's own collapsible row's tiling middle
		art:SetAllPoints()
		if layer == "HIGHLIGHT" then
			art:SetBlendMode("ADD")
			art:SetAlpha(0.4)
		end
	end
	for _, cap in ipairs(ROW_CAPS) do
		local texture = row:CreateTexture(nil, "OVERLAY")
		-- art-ok: a row cap at the row art's native 46 high, its width the cap's own share of it
		texture:SetAtlas(cap[1])
		texture:SetSize(cap[2], COMPACT_HEIGHT)
		texture:SetPoint(cap[3])
	end
	row.Text = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	row.Text:SetPoint("LEFT", 12, 0)
	row.Text:SetPoint("RIGHT", -34, 0)
	row.Text:SetJustifyH("LEFT")
	row.Text:SetWordWrap(false)
	row:RegisterForClicks("LeftButtonUp")
	row:SetScript("OnClick", function(self)
		Overview.ToggleCollapsed(self.key)
		Refresh()
	end)
	return row
end

-- Folded groups keep leading cards visible; expansion shows all cards in the scrollable list. Hidden cards are
-- counted by the same Open rule that chooses which ones show, so the row never disagrees with the list.
---@param group AGFJourneyGroup
---@param header AGFOverviewHeader
---@param more AGFOverviewMore
---@param journeys AGFJourney[]
---@param top number
---@param width number
---@param pool table
---@param route AGFRoute
---@return number top
local function LayoutGroup(group, header, more, journeys, top, width, pool, route)
	local shown = 0
	for _, journey in ipairs(journeys) do
		if Overview.Open(route, journey) then
			shown = shown + 1
		end
	end
	local hidden = #journeys - shown
	local preview = group.key == "continue" and 2 or 1
	header.key = group.key
	header:SetWidth(width)
	header.Name:SetText(group.label)
	header.Count:SetText(#journeys > preview and tostring(#journeys) or "")
	header.CollapseButton:UpdateCollapsedState(Overview.Collapsed(group.key))
	header.CollapseButton:SetShown(#journeys > preview)
	header:SetPoint("TOPLEFT", 0, -top)
	top = top + HEADER_HEIGHT + HEADER_GAP
	for index = 1, shown do
		pool.next = pool.next + 1
		local card = overviewCards[pool.next] or CreateOverviewCard(assert(list))
		overviewCards[pool.next] = card
		card:SetShown(true)
		RefreshOverviewCard(card, journeys[index], width)
		card:SetPoint("TOPLEFT", 0, -top)
		top = top + OVERVIEW_HEIGHT + OVERVIEW_GAP
	end
	more.key = group.key
	more.Text:SetText(L.MORE_CARDS:format(hidden))
	more:SetShown(hidden > 0)
	if hidden > 0 then
		more:SetWidth(width)
		more:SetPoint("TOPLEFT", 0, -top)
		top = top + COMPACT_HEIGHT + OVERVIEW_GAP
	end
	return top
end

-- Overview previews and expanded groups share the panel's scrolling list.
---@param route AGFRoute
---@param top number
---@param shown boolean
---@return number
local function LayoutOverview(route, top, shown)
	---@cast panel -?
	---@cast list -?
	local width = math.max(0, panel:GetWidth() - 2 * PAD)
	-- The chosen view and the search draw no card and no header, so neither is even built for them.
	if not shown then
		-- Headers and fold rows are keyed by group, so a group with no cards can leave a hole; `pairs` visits them all.
		for _, header in pairs(overviewHeaders) do
			header:Hide()
		end
		for _, card in ipairs(overviewCards) do
			card:Hide()
		end
		for _, more in pairs(overviewMores) do
			more:Hide()
		end
		return top
	end
	local pool, shownGroups = { next = 0 }, 0
	for index, group in ipairs(Overview.GROUPS) do
		local journeys = Overview.InGroup(route.journeys, group.key)
		if #journeys > 0 then
			local header = overviewHeaders[index] or CreateOverviewHeader(assert(list))
			overviewHeaders[index] = header
			local more = overviewMores[index] or CreateOverviewMore(assert(list))
			overviewMores[index] = more
			more:Hide()
			header:SetShown(true)
			top = top + (shownGroups > 0 and GROUP_GAP or 0)
			top = LayoutGroup(group, header, more, journeys, top, width, pool, route)
			shownGroups = shownGroups + 1
		else
			-- A group that had cards earlier is empty now: its header and fold row go with them.
			local header = overviewHeaders[index]
			if header then
				header:Hide()
			end
			local more = overviewMores[index]
			if more then
				more:Hide()
			end
		end
	end
	for index = pool.next + 1, #overviewCards do
		overviewCards[index]:Hide()
	end
	return top
end

-- A chosen journey leads with its steps; alternative destinations stay folded below the route.
---@param route AGFRoute
---@return boolean searching
---@return integer found
local function LayoutJourneys(route)
	---@cast searchBox -?
	---@cast list -?
	---@cast content -?
	---@cast track -?
	---@cast panel -?
	local query = ns.PanelSearch.Query(searchBox:GetText())
	local searching = query ~= nil
	EnsureScroll()
	local top, found = ns.PanelSearch.Layout(query)
	track:Hide()
	-- Every aside the player still wants, a line each (docs/design.md §2.11).
	local asides = not searching and ns.Asides.All() or {}
	for index = 1, math.max(#asides, #asideLines) do
		local aside = asides[index]
		local line = asideLines[index] or CreateAsideLine(list)
		asideLines[index] = line
		line.aside = aside
		line:SetShown(aside ~= nil)
		if aside then
			if aside.texture then
				Art.Icon(line.Icon, aside.texture, ASIDE_HEIGHT)
			else
				Art.Fit(line.Icon, aside.icon, ASIDE_HEIGHT, ASIDE_HEIGHT)
			end
			line.Text:SetText(aside.text)
			line:SetPoint("TOPLEFT", 8, -top)
			top = top + ASIDE_HEIGHT + ASIDE_GAP
		end
	end
	top = top + (top > 0 and #asides > 0 and GROUP_GAP - ASIDE_GAP or 0)
	-- The empty line goes under the asides, never over them; the search's results, when it has any, hide it.
	---@cast emptyText -?
	local emptyTop = #asides > 0 and top or 0
	emptyText:SetPoint("TOPLEFT", 10, -emptyTop - 8)
	emptyText:SetMaxLines(0)
	-- Honest coverage: quests here the data lacks, so the cards can't be every story.
	local world = ns.Snapshot()
	local sourceHint = ns.SourceHint and ns.SourceHint()
	local unlisted = not searching
		and (sourceHint ~= nil or ns.Model.Unlisted(ns.Data, (ns.State.Where()), world.completed, world.log))
	local skipped = not searching and #ns.Skipped() or 0
	top = LayoutOverview(route, top, not searching and not route.chosen)
	local chosenJourneys = not searching and route.chosen and route.journeys or nil
	local shownCard, shownJourney = nil, nil
	for index = 1, math.max(chosenJourneys and #chosenJourneys or 0, #cards) do
		local journey = chosenJourneys and chosenJourneys[index] or nil
		local card = cards[index]
		if journey and not card then
			card = CreateJourneyCard()
			cards[index] = card
		end
		if card then
			card:SetShown(journey ~= nil)
			if journey and journey.key == route.journey then
				shownCard, shownJourney = card, journey
			end
		end
	end
	if shownCard and shownJourney then
		RefreshCard(shownCard, shownJourney, "chosen")
		shownCard:SetPoint("TOP", list, "TOP", 0, -top)
		top = LayoutTrack(shownJourney, top + CARD_HEIGHT + CARD_GAP)
		top = LayoutRows(route, world, top, false, shownJourney) + CARD_GAP
	else
		LayoutRows(route, world, top, true)
		top = math.max(top, emptyTop + EMPTY_HEIGHT)
	end
	for index, card in ipairs(cards) do
		local journey = not searching and route.chosen and route.journeys[index] or nil
		if journey and journey ~= shownJourney then
			card:SetPoint("TOP", list, "TOP", 0, -top)
			top = top + RefreshCard(card, journey, "compact") + ROW_GAP
		end
	end
	---@cast unlistedText -?
	unlistedText:SetText(sourceHint or L.UNLISTED)
	unlistedText:SetMaxLines(0)
	unlistedText:SetShown(unlisted)
	if unlisted then
		unlistedText:SetPoint("TOPLEFT", 10, -top)
		top = top + UNLISTED_HEIGHT + CARD_GAP
	end
	---@cast skippedButton -?
	skippedButton:SetShown(skipped > 0)
	if skipped > 0 then
		skippedButton:SetText(L.SKIPPED:format(skipped))
		skippedButton:SetWidth(skippedButton:GetTextWidth() + 4)
		skippedButton:SetPoint("TOPLEFT", 10, -top)
		top = top + SKIPPED_HEIGHT + CARD_GAP
	end
	list:SetHeight(top)
	local grown = headerBox and headerBox:GetHeight() - GUIDE_HEADER_HEIGHT or 0
	content:SetHeight(LIST_TOP + grown + top + PAD)
	if scrollContent then
		scrollContent:SetSize(panel:GetWidth(), LIST_TOP + grown + top + PAD)
	end
	return searching, found
end

-- The line under the guide's title: the player's zone and level in the overview. It shares the title's span, so a
-- long line wraps inside it and the header grows rather than cutting it.
---@param route AGFRoute
local function RefreshHeader(route)
	---@cast headerTitle -?
	---@cast subtitle -?
	---@cast headerBox -?
	local map = ns.State.Where()
	local zone = map and ns.State.ZoneName(map)
	local where = not route.chosen and zone ~= nil
	subtitle:SetShown(where)
	subtitle:SetText(where and L.OVERVIEW_WHERE:format(zone, ns.State.Level()) or "")
	-- The title's span runs from the guide icon's right edge to the panel's right inset; its text is centred in it.
	-- Anchored before the line is measured, since the line wraps inside this span.
	headerTitle:ClearAllPoints()
	if where then
		headerTitle:SetPoint("TOPLEFT", portrait, "TOPRIGHT", HEADER_TEXT_GAP, -1)
		headerTitle:SetPoint("TOPRIGHT", headerBox, "TOPRIGHT", 0, -1)
	else
		headerTitle:SetPoint("LEFT", portrait, "RIGHT", HEADER_TEXT_GAP, 0)
		headerTitle:SetPoint("RIGHT", headerBox, "RIGHT", 0, 0)
	end
	local lines = subtitle:IsShown() and subtitle:GetNumLines() or 1
	headerBox:SetHeight(GUIDE_HEADER_HEIGHT + math.max(0, lines - 1) * SUBTITLE_LINE)
end

---@param parent Frame
---@param level number
---@param left number
---@param bottom number
---@param right number
---@param top number
local function SlotLevel(parent, level, left, bottom, right, top)
	for _, child in ipairs({ parent:GetChildren() }) do -- multi-value: every child of this frame
		if child ~= panel and child:IsShown() then
			local x, y, width, height = child:GetRect()
			local hasChildren = child:GetNumChildren() > 0
			local clipLeft, clipBottom, clipRight, clipTop = left, bottom, right, top
			if x then
				local scale = child:GetEffectiveScale()
				local overlapLeft, overlapBottom = math.max(left, x * scale), math.max(bottom, y * scale)
				local overlapRight, overlapTop =
					math.min(right, (x + width) * scale), math.min(top, (y + height) * scale)
				if overlapLeft < overlapRight and overlapBottom < overlapTop then
					level = math.max(level, child:GetFrameLevel() + 1)
				end
				-- Children can extend outside their parent's rectangle unless the parent clips them.
				if hasChildren and child:DoesClipChildren() then
					clipLeft, clipBottom, clipRight, clipTop = overlapLeft, overlapBottom, overlapRight, overlapTop
				end
			end
			if hasChildren and clipLeft < clipRight and clipBottom < clipTop then
				level = SlotLevel(child, level, clipLeft, clipBottom, clipRight, clipTop)
			end
		end
	end
	return level
end

---@param frame Frame
local function RestoreSlotSurface(frame)
	-- A quest journal skin can set the guide's alpha to zero without hiding it.
	if frame:GetAlpha() ~= 1 then
		frame:SetAlpha(1)
	end
	local map = QuestMapFrame
	local level = map:GetFrameLevel() + 20
	local left, bottom, width, height = frame:GetRect()
	if left then
		local scale = frame:GetEffectiveScale()
		level = SlotLevel(map, level, left * scale, bottom * scale, (left + width) * scale, (bottom + height) * scale)
	end
	if frame:GetFrameLevel() ~= level then
		frame:SetFrameLevel(level)
	end
end

function Refresh()
	if not (panel and panel:IsShown()) then
		return
	end
	if panel:IsVisible() then
		RestoreSlotSurface(panel)
	end
	-- BuildContent() always sets every upvalue below before Attach() registers this listener.
	---@cast emptyText -?
	---@cast queuedText -?
	---@cast stopButton -?
	local route = ns.Route()
	---@cast backButton -?
	---@cast portrait -?
	-- The leading art first: the title and the line under it are anchored in the span the icon leaves.
	backButton:SetShown(route.chosen)
	portrait:SetPoint("LEFT", route.chosen and PORTRAIT_LEFT_CHOSEN or PORTRAIT_LEFT, 0)
	-- Before the list lays itself out, so the room its taller header takes is known.
	RefreshHeader(route)

	local ready = ns.State.Ready()
	local searching, found = LayoutJourneys(route)
	emptyText:SetText((not ready and L.LOADING) or (searching and L.SEARCH_NONE) or L.NO_JOURNEY)
	emptyText:SetShown(not ready or (searching and found == 0) or (not searching and #route.journeys == 0))

	local status = ns.Guidance.Status()
	local queued = status == "queued"
	queuedText:SetText(queued and L.STARTS_AFTER_COMBAT or L.ROUTE_PAUSED)
	queuedText:SetShown(queued or status == "paused")
	stopButton:SetShown(ns.Guidance.Owns())
	---@cast viewport -?
	viewport:SetPoint("BOTTOMRIGHT", 0, (stopButton:IsShown() or queuedText:IsShown()) and FOOTER or NO_FOOTER)
end

local function Attach()
	local map = QuestMapFrame
	panel = CreateFrame("Frame", "AdventureGuideForeverPanel", map)
	panel:SetPoint("TOPLEFT", map.ContentsAnchor)
	panel:SetPoint("BOTTOMRIGHT", map.ContentsAnchor, -22, 0)
	-- The quest list's own background and gold frame, so the guide reads as another page of the same log.
	local background = panel:CreateTexture(nil, "BACKGROUND")
	background:SetPoint("TOPLEFT", 0, -TOP_BAR)
	background:SetPoint("BOTTOMRIGHT")
	panel:SetFrameLevel(map:GetFrameLevel() + 20)
	panel:EnableMouse(true)
	panel:Hide()
	-- The cards' minutes, while the guide is open: on opening it and on each new route. A card its header hides is
	-- never queued.
	local function QueueCards()
		if panel:IsShown() then
			local route, shown = ns.Route(), {}
			for _, journey in ipairs(route.journeys) do
				if Overview.Open(route, journey) then
					shown[#shown + 1] = journey
				end
			end
			ns.Integrations.RefreshCards(shown)
		end
	end
	ns.OnRouteChange(QueueCards)
	-- The rings preview the chosen journey only while the guide is visible: its tab, the quest sidebar collapsing and
	-- the map closing all come through here. No OnShow or OnHide script on the panel (#493): one runs inside the
	-- client's own hide and taints the gamepad interface's protected interact target. Sync reads visibility after the
	-- client has finished showing or hiding it.
	Sync = function()
		local visible = panel:IsVisible()
		if visible == reported then
			return
		end
		reported = visible
		ns.Pins.Refresh()
		if visible then
			QueueCards()
			-- Something new: seen once the guide shows; its cards' marks go when it closes.
			ns.Moments.Opened()
			Refresh()
		else
			Overview.HideTooltipWithin(panel)
			Overview.ReleaseOrder()
			ns.Moments.Closed()
		end
	end
	BuildContent(panel)
	-- The guide opens from its tab or from any other caller, and the module reports each change with the panel
	-- already shown or hidden, so the content is read whenever it shows.
	panel:SetScript("OnSizeChanged", Refresh)
	Art.CoverFrame(panel, background, "QuestLog-main-background", 0, TOP_BAR)
	-- The footer's Stop follows Shortest Path ending our journey and the player clearing or moving the waypoint through
	-- Guidance.OnChange (below), on the frame after the super-tracking events.
	panel:RegisterEvent("QUEST_DATA_LOAD_RESULT")
	panel:RegisterEvent("UPDATE_BINDINGS")
	panel:SetScript("OnEvent", function(_, event, questID)
		if event == "UPDATE_BINDINGS" or ns.PanelSearch.Requested(questID) then
			Refresh()
		end
	end)
	-- The panel sets no show or hide script because it lives under the world map (shortest-path-forever#158).
	guideTab = ForeverCore.QuestLogTabs.Register("guide", {
		name = "AdventureGuideForeverTab",
		tooltip = ns.TITLE,
		panel = panel,
		order = 10,
		safeCall = ns.core.SafeCall,
		-- The tab module reports a tab switch; Sync reads the panel's own visibility, so its report and the map
		-- callbacks below make one change each.
		-- Queston Forever's page shares the side panel outside the registry, so the guide closes it on showing.
		shown = function(visible)
			if visible then
				ns.Queston.Close()
			end
			Sync()
		end,
	})
	---@cast guideTab -?
	---@cast guideTab ForeverQuestLogTab
	Art.Fit(guideTab.Icon, "islands-queue-prop-compass", 30, 30)
	tabPip = guideTab:CreateTexture(nil, "OVERLAY")
	Art.Fit(tabPip, TAB_PIP, 20, 20)
	tabPip:SetPoint("CENTER", guideTab, "TOPRIGHT", -8, -8)
	tabPip:SetShown(ns.Moments.Unseen())
	ns.Queston.Register(_G.ForeverQuestLogQuestsTab)

	-- The client shows the world map a frame after the ask: C_Map.OpenWorldMap posts WORLD_MAP_OPEN, whose handler
	-- calls OpenWorldMap, and ShowUIPanel hands the show to the panel manager's secure frame. Until then its quest
	-- sidebar is hidden because the map is, not because the player collapsed it, so an open the player asked for
	-- finishes on the state the client reports once the map has shown (#664).
	local function SelectGuide()
		-- A tab already selected is not reported visible again, so an open guide still re-reads the route.
		local wasShown = panel ~= nil and panel:IsShown()
		ForeverCore.QuestLogTabs.Select("guide")
		if wasShown then
			Refresh()
		end
	end

	-- A collapsed quest sidebar or a maximized map hides QuestMapFrame and so the panel inside it. Bringing the
	-- sidebar back from addon code taints the map, so the guide says which control shows it instead of opening
	-- nothing (#641, #664).
	local function FinishOpen()
		if not pendingOpen or not WorldMapFrame:IsShown() then
			return
		end
		pendingOpen = false
		if QuestMapFrame:IsShown() then
			SelectGuide()
		elseif WorldMapFrame:IsMaximized() then
			ns.Print(L.SIDEBAR_MAXIMIZED)
		else
			ns.Print(L.SIDEBAR_COLLAPSED)
		end
	end

	-- The map's OnShow has set the sidebar's display state. Finish a pending open and read visibility again when
	-- the client reuses the sidebar it kept (#664).
	EventRegistry:RegisterCallback("WorldMapOnShow", function()
		FinishOpen()
		Sync()
		if panel:IsVisible() then
			-- The map fires this inside its own OnShow. A sibling's OnShow can veil the guide after Sync.
			C_Timer.After(0, function()
				if panel:IsVisible() then
					RestoreSlotSurface(panel)
				end
			end)
		end
	end, panel)

	-- The client has shown or hidden the map: react after it, isolated from its own show or hide (#493).
	local function MapChanged(_, frame)
		if frame == WorldMapFrame then
			Sync()
		end
	end
	EventRegistry:RegisterCallback("UIParentPanelManager.ShowUIPanel", MapChanged, panel)
	EventRegistry:RegisterCallback("UIParentPanelManager.HideUIPanel", MapChanged, panel)
	EventRegistry:RegisterCallback("UIParentPanelManager.ForcePanelHide", MapChanged, panel)
	-- The client's own toggle, minimize and maximize show and hide the quest side panel, the guide's parent. ForeverCore's
	-- QuestLogTabs watches the map's size and those transitions, then reports the selected tab's final visibility on
	-- the next frame, so the guide never replaces a method on WorldMapFrame (WFA-38).

	ns.OnRouteChange(Refresh)
	ns.Guidance.OnChange(Refresh)
	ns.Integrations.OnTravelChange(Refresh)
	ns.Integrations.OnCardTravel(Refresh)
	ns.Asides.OnChange(Refresh)
	ns.Moments.OnChange(function()
		---@cast tabPip -?
		tabPip:SetShown(ns.Moments.Unseen())
		Refresh()
	end)

	function ns.PanelShown()
		return panel:IsVisible()
	end

	function ns.OpenPanel()
		pendingOpen = true
		local opened = ForeverCore.OpenMap()
		if not opened and not WorldMapFrame:IsShown() then
			-- The client refuses the map for now (combat, or a build without its secure opener), so nothing will show:
			-- the guide is still chosen, and the next map the player opens opens on it.
			pendingOpen = false
			SelectGuide()
			return
		end
		FinishOpen()
	end
end

EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", Attach)
