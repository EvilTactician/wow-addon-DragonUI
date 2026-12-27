-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local GU = addon.Guild
local L = GU.L

-- The window shell, after retail's Guild & Communities frame (minus its portrait): the guild's
-- card on the left, the active pane on the right, and the panes' tabs standing on the right edge.
-- The guild's level and XP bar run along the top. roster.lua, info.lua and benefits.lua fill it.

local FRAME_NAME = "DragonUIGuildFrame"
local FRAME_W, FRAME_H = 800, 520

-- The card, the panes and their bottom rows keep the window seat's gap inside the bronze rails
-- (nineslice.lua); a pane's own list ends that gap above its button row.
local SEAT = addon.WindowSeat
local PAD_LEFT, PAD_RIGHT = SEAT.buttonLeft, -SEAT.buttonRight
local LEFT_W = 212
local INSET_GAP = 12
local TITLE_H = 24
local TOP_H = 40
local BOTTOM_H = 22

-- The character panel's band geometry, so the rock and streak strip line up with it.
local STREAK_Y, STREAK_H = 21, 43
local ROCK = GU.DIR .. "UI\\ui-background-rock"
local MARBLE = GU.DIR .. "UI\\ui-background-marble"
local SIDETAB = GU.DIR .. "UI\\sidetab"
local TABARD_ICON = "Interface\\Icons\\INV_Shirt_GuildTabard_01"
-- The guild's own tabard, drawn as the stock guild bank does: GetGuildTabardFileNames gives upper and
-- lower files for the background, emblem and border. Only the right half of each file is the front
-- (the left half is another copy), shown as the left quarter and mirrored as the right one; lower
-- quarters are half as tall as upper ones. The guild bank draws it 4:3; here it fills the square
-- spot, a third taller, closer to how the tabard looks worn. Background, border, emblem on top.
local TABARD_LAYERS = { "BACKGROUND", "ARTWORK", "BORDER" }  -- in file order: background, emblem, border
local TABARD_W = 32                     -- one quarter's width
local TABARD_UPPER_H = 64 * 2 / 3       -- upper and lower quarters fill the 64 x 64 spot, 2:1
local TABARD_QUARTERS = {
    -- point, x, y, height, mirrored
    { "TOPLEFT", 0, 0, TABARD_UPPER_H, false },
    { "TOPLEFT", TABARD_W, 0, TABARD_UPPER_H, true },
    { "TOPLEFT", 0, -TABARD_UPPER_H, TABARD_UPPER_H / 2, false },
    { "TOPLEFT", TABARD_W, -TABARD_UPPER_H, TABARD_UPPER_H / 2, true },
}

local REFRESH_ROSTER_EVERY = 20
-- Panels beside the window start past the side tabs, whose plates reach 61px out.
GU.FLYOUT_X = 64

local frame, title
local panes, paneOrder, tabs = {}, {}, {}
GU.activePane = nil

local function CP()
    return addon.CharacterPanel
end

-- SetAtlasTexture raises on a name the atlas table doesn't have; a missing piece of art should
-- only cost that piece.
local function atlas(texture, name)
    return addon:SafeSetAtlas(texture, name)
end

-- ---------------------------------------------------------------------------------------------
-- Panes
-- ---------------------------------------------------------------------------------------------

-- A pane: key, label (text, or a function returning it), icon, build(pane) once, refresh(pane)
-- on every update, and shown(pane) each time it is selected. Optional: available(), false hides the
-- tab; side(frame) once, for a pane with its own left column under the guild's name and rank.
function GU.RegisterPane(info)
    panes[info.key] = info
    paneOrder[#paneOrder + 1] = info
end

-- ---------------------------------------------------------------------------------------------
-- Chrome
-- ---------------------------------------------------------------------------------------------

local function buildChrome()
    -- No portrait: the window's title already names the guild.
    local layout = DragonUI_NineSlice and DragonUI_NineSlice.GetLayout("NoPortraitFrameTemplate")
    if layout then DragonUI_NineSlice.ApplyLayout(frame, layout) end

    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    bg:SetTexture(ROCK, "REPEAT", "REPEAT")
    bg:SetHorizTile(true)
    bg:SetVertTile(true)
    bg:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -STREAK_Y)
    bg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)

    local streaks = frame:CreateTexture(nil, "BORDER")
    atlas(streaks, "_UI-Frame-TopTileStreaks")
    streaks:SetHorizTile(true)
    streaks:SetHeight(STREAK_H)
    streaks:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -STREAK_Y)
    streaks:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -STREAK_Y)

    title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", frame, "TOP", 0, -5)

    local close = CreateFrame("Button", FRAME_NAME .. "CloseButton", frame, "UIPanelCloseButton")
    addon.SeatCloseButton(close, frame)
    if CP() and CP().ModernizeCloseButton then CP().ModernizeCloseButton(close, frame) end
end

function GU.BuildInset(name, parent)
    local inset = CreateFrame("Frame", name, parent or frame)
    inset:SetFrameLevel((parent or frame):GetFrameLevel() + 2)
    local bg = inset:CreateTexture(nil, "BACKGROUND", nil, -5)
    bg:SetTexture(MARBLE, "REPEAT", "REPEAT")
    bg:SetHorizTile(true)
    bg:SetVertTile(true)
    bg:SetAllPoints(inset)
    if CP() and CP().DrawPaneBorder then CP().DrawPaneBorder(inset, inset) end
    return inset
end

-- A section heading: gold text over a thin gold rule, the way retail heads the info panes.
function GU.Heading(parent, text)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetJustifyH("LEFT")
    label:SetText(text)
    local rule = parent:CreateTexture(nil, "ARTWORK")
    rule:SetTexture(1, 0.82, 0, 0.35)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
    rule:SetPoint("RIGHT", parent, "RIGHT", -10, 0)
    label.rule = rule
    return label
end

function GU.Button(parent, text, width)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width or 110, 22)
    button:SetText(text)
    if addon.SkinRedButton then addon.SkinRedButton(button) end
    return button
end

-- The scroll bar of a UIPanelScrollFrameTemplate or FauxScrollFrameTemplate, retail-thin.
function GU.SkinScroll(scroll, host)
    if CP() and CP().ReskinScrollBar then CP().ReskinScrollBar(scroll, host, 0, -2, 0, true) end
end

-- ---------------------------------------------------------------------------------------------
-- Top band: guild level and XP
-- ---------------------------------------------------------------------------------------------

local band = {}

local function buildTopBand()
    local top = CreateFrame("Frame", FRAME_NAME .. "TopBand", frame)
    top:SetFrameLevel(frame:GetFrameLevel() + 3)
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD_LEFT, -(TITLE_H + 4))
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD_RIGHT, -(TITLE_H + 4))
    top:SetHeight(TOP_H)
    band.frame = top

    band.level = top:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    band.level:SetPoint("LEFT", top, "LEFT", 6, 0)

    -- The main bar's experience bar art (mainbars.lua): its background and border atlas around
    -- the stock fill, tinted guild green.
    local bar = CreateFrame("StatusBar", nil, top)
    bar:SetPoint("LEFT", top, "LEFT", 170, -1)
    bar:SetPoint("RIGHT", top, "RIGHT", -170, -1)
    bar:SetHeight(10)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(0.25, 0.85, 0.35)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 0)
    back:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 2, 0)
    if not atlas(back, "ExperienceBar-Background") then back:SetTexture(0, 0, 0, 0.6) end
    local border = bar:CreateTexture(nil, "OVERLAY")
    border:SetPoint("TOPLEFT", bar, "TOPLEFT", -3, 3)
    border:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 3, -6)
    atlas(border, "ExperienceBar-Border")
    band.bar = bar

    local text = bar:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
    text:SetPoint("CENTER", bar, "CENTER", 0, 1)
    band.barText = text

    band.right = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    band.right:SetPoint("RIGHT", top, "RIGHT", -6, 0)
    band.right:SetJustifyH("RIGHT")

    -- Without guild levels the band is the guild's head count.
    band.plain = top:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    band.plain:SetPoint("LEFT", top, "LEFT", 6, 0)

    bar:EnableMouse(true)
    bar:SetScript("OnEnter", function(self)
        local gl = GU.Levels()
        if not gl then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(format(L("Guild Level %d"), gl.level), 1, 1, 1)
        if gl.level < gl.MAX_LEVEL then
            GameTooltip:AddLine(format(L("%s / %s guild XP to level %d"), GU.Number(gl.xp), GU.Number(gl.needed), gl.level + 1), 1, 0.82, 0)
        end
        if (gl.cap or 0) > 0 then
            GameTooltip:AddLine(format(L("Today: %s / %s"), GU.Number(gl.today), GU.Number(gl.cap)), 0.8, 0.8, 0.8)
        end
        GameTooltip:AddLine(format(L("Total guild XP: %s"), GU.Number(gl.total)), 0.8, 0.8, 0.8)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L("Guild XP comes from members' quests and from dungeon and raid bosses killed in a guild group."), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", GameTooltip_Hide)
end

local function refreshTopBand()
    local gl = GU.Levels()
    local levels = gl ~= nil
    band.level:SetShownCompat(levels)
    band.bar:SetShownCompat(levels)
    band.right:SetShownCompat(levels)
    band.plain:SetShownCompat(not levels)

    if not levels then
        band.plain:SetText(format(L("%d Members  |cff808080·|r  %d Online"), GU.numMembers or 0, GU.numOnline or 0))
        return
    end

    band.level:SetText(format(L("Guild Level %d"), gl.level))
    if gl.level >= gl.MAX_LEVEL then
        band.bar:SetMinMaxValues(0, 1)
        band.bar:SetValue(1)
        band.barText:SetText(L("Max Level"))
    else
        band.bar:SetMinMaxValues(0, math.max(1, gl.needed))
        band.bar:SetValue(gl.xp)
        band.barText:SetText(format("%s / %s", GU.Number(gl.xp), GU.Number(gl.needed)))
    end
    if (gl.cap or 0) > 0 then
        band.right:SetText(format(L("Today: %s / %s"), GU.Number(gl.today), GU.Number(gl.cap)))
    else
        band.right:SetText(format(L("%d Online"), GU.numOnline or 0))
    end
end

-- ---------------------------------------------------------------------------------------------
-- Left: the guild card
-- ---------------------------------------------------------------------------------------------

local card = {}

local function cardLine(parent, anchor, gap)
    local line = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gap or 6))
    line:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
    line:SetJustifyH("LEFT")
    return line
end

-- The guild-bank perk's name (GuildLevels.cashLabel; this realm: Guild Tithe), "Cash Flow" otherwise.
local function cashLabel(gl)
    if type(gl.cashLabel) == "string" and gl.cashLabel ~= "" then return gl.cashLabel end
    return L("Cash Flow")
end

local function cashMoney(gl, copper)
    return gl.Money and gl.Money(copper or 0) or GU.Number(copper)
end

-- One line per member from the GuildLevels roster whose `field` is above 0, most first, name
-- class-coloured from the guild roster. Rows from an older GuildLevels without the field count as 0;
-- when no row has it at all there's no tooltip.
local function showMemberTooltip(owner, title, field, formatValue, emptyText)
    local gl = GU.Levels()
    if not gl then return end
    local rows, hasField = {}, false
    for _, row in ipairs(gl.roster or {}) do
        if row[field] ~= nil then hasField = true end
        if (row[field] or 0) > 0 then rows[#rows + 1] = row end
    end
    if not hasField then return end
    table.sort(rows, function(a, b)
        if a[field] ~= b[field] then return a[field] > b[field] end
        return a.name < b.name
    end)

    local classByName = {}
    for _, member in ipairs(GU.roster) do classByName[member.name] = member.classFile end

    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 0.82, 0)
    if #rows == 0 then
        GameTooltip:AddLine(emptyText, 0.8, 0.8, 0.8)
    end
    for _, row in ipairs(rows) do
        local r, g, b = GU.ClassColor(classByName[row.name])
        GameTooltip:AddDoubleLine(row.name, formatValue(gl, row[field]), r, g, b, 1, 1, 1)
    end
    GameTooltip:Show()
end

local function xpValue(_, xp) return GU.Number(xp) end

-- An invisible frame over a card line that shows `onEnter`'s tooltip.
local function lineHover(parent, line, onEnter)
    local hover = CreateFrame("Frame", nil, parent)
    hover:SetAllPoints(line)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter", onEnter)
    hover:SetScript("OnLeave", GameTooltip_Hide)
    return hover
end

local function buildCard(inset)
    card.inset = inset

    local emblem = inset:CreateTexture(nil, "ARTWORK")
    emblem:SetSize(64, 64)
    emblem:SetPoint("TOP", inset, "TOP", 0, -16)
    emblem:SetTexture(TABARD_ICON)
    emblem:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    card.emblem = emblem

    -- The guild's tabard sits on the same spot, on its own frame so its three layers can stack;
    -- the icon above stays underneath as the fallback.
    local tabard = CreateFrame("Frame", nil, inset)
    tabard:SetAllPoints(emblem)
    local art = CreateFrame("Frame", nil, tabard)    -- the full 64 x 64 spot
    art:SetSize(TABARD_W * 2, TABARD_UPPER_H * 1.5)
    art:SetPoint("CENTER", tabard, "CENTER", 0, 0)
    card.tabard = {}
    for layer, drawLayer in ipairs(TABARD_LAYERS) do
        local quarters = {}
        for q, def in ipairs(TABARD_QUARTERS) do
            local tex = tabard:CreateTexture(nil, drawLayer)
            tex:SetSize(TABARD_W, def[4])
            tex:SetPoint(def[1], art, def[1], def[2], def[3])
            if def[5] then tex:SetTexCoord(1, 0.5, 0, 1) else tex:SetTexCoord(0.5, 1, 0, 1) end
            tex:Hide()
            quarters[q] = tex
        end
        card.tabard[layer] = quarters
    end

    -- The Collections journal's gold frame, opening on the tabard; its flourishes hang about 27px
    -- below the emblem, so the name starts under them. On the tabard's frame, so it stays on top.
    local ring = tabard:CreateTexture(nil, "OVERLAY")
    addon.LayoutGoldIconFrame(ring, emblem, 64)

    card.name = inset:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    card.name:SetPoint("TOP", emblem, "BOTTOM", 0, -30)
    card.name:SetWidth(LEFT_W - 20)

    card.levelText = inset:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    card.levelText:SetPoint("TOP", card.name, "BOTTOM", 0, -4)

    card.rank = inset:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    card.rank:SetPoint("TOP", card.levelText, "BOTTOM", 0, -4)

    local stats = GU.Heading(inset, L("Guild"))
    stats:SetPoint("TOPLEFT", inset, "TOPLEFT", 12, -186)
    card.stats = stats
    card.members = cardLine(inset, stats, 10)
    card.online = cardLine(inset, card.members)

    -- The guild's XP this week and in all, the player's own tithe, then the guild's tithe this week
    -- and to date. Hovering the guild XP lines and the week's tithe lists each member's share.
    local mine = GU.Heading(inset, L("Guild Contribution"))
    mine:SetPoint("TOPLEFT", card.online, "BOTTOMLEFT", 0, -16)
    card.mineHeading = mine
    card.week = cardLine(inset, mine, 10)
    card.total = cardLine(inset, card.week)
    card.cash = cardLine(inset, card.total)
    card.cashWeek = cardLine(inset, card.cash)
    card.cashTotal = cardLine(inset, card.cashWeek)
    card.weekHover = lineHover(inset, card.week, function(self)
        showMemberTooltip(self, L("Guild XP this week"), "week", xpValue, L("Nothing yet this week."))
    end)
    card.totalHover = lineHover(inset, card.total, function(self)
        showMemberTooltip(self, L("Total Guild XP"), "total", xpValue, L("Nothing yet."))
    end)
    card.cashHover = lineHover(inset, card.cashWeek, function(self)
        local gl = GU.Levels()
        if not gl then return end
        showMemberTooltip(self, format(L("%s this week"), cashLabel(gl)), "cash", cashMoney, L("Nothing yet this week."))
    end)

    local nextHeading = GU.Heading(inset, L("Next Perk"))
    nextHeading:SetPoint("TOPLEFT", card.cashTotal, "BOTTOMLEFT", 0, -16)
    card.nextHeading = nextHeading
    card.nextIcon = inset:CreateTexture(nil, "ARTWORK")
    card.nextIcon:SetSize(28, 28)
    card.nextIcon:SetPoint("TOPLEFT", nextHeading, "BOTTOMLEFT", 0, -10)
    card.nextName = inset:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    card.nextName:SetPoint("TOPLEFT", card.nextIcon, "TOPRIGHT", 6, -1)
    card.nextName:SetPoint("RIGHT", inset, "RIGHT", -10, 0)
    card.nextName:SetJustifyH("LEFT")
    card.nextLevel = inset:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    card.nextLevel:SetPoint("TOPLEFT", card.nextName, "BOTTOMLEFT", 0, -2)

    -- Hovering the perk shows the same tooltip as its row on the Perks & Rewards tab.
    local hover = CreateFrame("Frame", nil, inset)
    hover:SetPoint("TOPLEFT", card.nextIcon, "TOPLEFT", 0, 0)
    hover:SetPoint("BOTTOMLEFT", card.nextIcon, "BOTTOMLEFT", 0, 0)
    hover:SetPoint("RIGHT", inset, "RIGHT", -10, 0)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter", function(self)
        local perk = card.nextPerk
        if not perk then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(perk.name, 1, 0.82, 0)
        if perk.description then GameTooltip:AddLine(perk.description, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    hover:SetScript("OnLeave", GameTooltip_Hide)
    card.nextHover = hover
end

-- Shows the guild's tabard, or the plain tabard icon when there's no design (or no guild info yet).
-- Runs with every card refresh: window opening, roster and guild updates (a Tabard Vendor change).
local function refreshTabard()
    local f1, f2, f3, f4, f5, f6 = GetGuildTabardFileNames()
    local key = (f1 and f2 and f3 and f4 and f5 and f6) and (f1 .. f2 .. f3 .. f4 .. f5 .. f6) or ""
    if key == card.tabardKey then return end
    card.tabardKey = key

    local files = key ~= "" and { f1, f2, f3, f4, f5, f6 } or nil
    for layer, quarters in ipairs(card.tabard) do
        for q, tex in ipairs(quarters) do
            if files then
                tex:SetTexture(files[layer * 2 - (q <= 2 and 1 or 0)])
                tex:Show()
            else
                tex:Hide()
            end
        end
    end
    if files then card.emblem:Hide() else card.emblem:Show() end
end

local function refreshCard()
    refreshTabard()
    local guildName, rankName = GetGuildInfo("player")
    card.name:SetText(guildName or "")
    card.rank:SetText(rankName or "")
    card.members:SetText(format(L("Members: |cffffffff%d|r"), GU.numMembers or 0))
    card.online:SetText(format(L("Online: |cff40ff40%d|r"), GU.numOnline or 0))

    -- A pane with a left column of its own takes everything from the "Guild" heading down.
    local active = GU.activePane and panes[GU.activePane]
    local own = active ~= nil and active.sideFrame ~= nil
    for _, info in ipairs(paneOrder) do
        if info.sideFrame then info.sideFrame:SetShownCompat(info == active) end
    end
    for _, region in ipairs({ card.stats, card.stats.rule, card.members, card.online }) do
        region:SetShownCompat(not own)
    end

    local gl = GU.Levels()
    local levels = gl ~= nil and not own
    card.levelText:SetShownCompat(gl ~= nil)
    if gl then card.levelText:SetText(format(L("Level %d Guild"), gl.level)) end
    for _, region in ipairs({ card.mineHeading, card.mineHeading.rule, card.week, card.total, card.cash,
                              card.cashWeek, card.cashTotal, card.weekHover, card.totalHover, card.cashHover }) do
        region:SetShownCompat(levels)
    end
    local nextPerk = levels and gl.NextPerk and gl.NextPerk()
    card.nextPerk = nextPerk or nil
    for _, region in ipairs({ card.nextHeading, card.nextHeading.rule, card.nextIcon, card.nextName, card.nextLevel,
                              card.nextHover }) do
        region:SetShownCompat(card.nextPerk ~= nil)
    end
    if not levels then return end

    -- GuildLevels sends no guild-wide weekly XP: the current members' weeks add up to it (XP from
    -- anyone who has left this week isn't in the roster any more).
    local guildWeek = 0
    for _, row in ipairs(gl.roster or {}) do guildWeek = guildWeek + (row.week or 0) end
    card.week:SetText(format(L("Guild XP this week: |cffffffff%s|r"), GU.Number(guildWeek)))
    card.total:SetText(format(L("Total Guild XP: |cffffffff%s|r"), GU.Number(gl.total)))
    -- "Your Tithe" from "Guild Tithe"; other labels ("Cash Flow") as they are.
    local label = cashLabel(gl)
    local yours = label:gsub("^Guild ", "")
    card.cash:SetText(format(L("Your %s this week: %s"), yours, cashMoney(gl, gl.myCashWeek)))
    card.cashWeek:SetText(format(L("%s this week: %s"), label, cashMoney(gl, gl.cashWeek)))
    card.cashTotal:SetText(format(L("%s to date: %s"), label, cashMoney(gl, gl.cashTotal)))
    if nextPerk then
        card.nextIcon:SetTexture("Interface\\Icons\\" .. ((gl.ICONS and gl.ICONS[nextPerk.level]) or "INV_Misc_QuestionMark"))
        card.nextName:SetText(nextPerk.name)
        card.nextLevel:SetText(format(L("Guild level %d"), nextPerk.level))
    end
end

-- ---------------------------------------------------------------------------------------------
-- Side tabs
-- ---------------------------------------------------------------------------------------------

-- Retail's spellbook side tab art, the tab's icon inside it.
local function buildSideTab(index, info)
    local tab = CreateFrame("CheckButton", FRAME_NAME .. "SideTab" .. index, frame)
    tab:SetSize(32, 32)
    local plate = tab:CreateTexture(nil, "BACKGROUND")
    plate:SetTexture(SIDETAB)
    plate:SetSize(64, 64)
    plate:SetPoint("TOPLEFT", tab, "TOPLEFT", -3, 11)
    tab:SetNormalTexture("Interface\\Icons\\" .. info.icon)
    tab:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    tab:GetHighlightTexture():SetBlendMode("ADD")
    tab:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight")
    tab:GetCheckedTexture():SetBlendMode("ADD")
    tab:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(type(info.label) == "function" and info.label() or info.label)
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", GameTooltip_Hide)
    tab:SetScript("OnClick", function()
        PlaySound("igCharacterInfoTab")
        GU.SelectPane(info.key)
    end)
    tab.key = info.key
    tab.info = info
    tabs[index] = tab
end

local function available(info)
    return not info.available or info.available()
end

-- The tabs of the panes there are, one under the other.
local function layoutSideTabs(inGuild)
    local previous
    for _, tab in ipairs(tabs) do
        local shown = inGuild and available(tab.info)
        tab:SetShownCompat(shown)
        if shown then
            tab:ClearAllPoints()
            if previous then
                tab:SetPoint("TOP", previous, "BOTTOM", 0, -22)
            else
                tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, -48)
            end
            previous = tab
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Build, show, refresh
-- ---------------------------------------------------------------------------------------------

local function build()
    if frame then return frame end

    frame = CreateFrame("Frame", FRAME_NAME, UIParent)
    frame:SetSize(FRAME_W, FRAME_H)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    frame:Hide()
    GU.frame = frame

    buildChrome()
    buildTopBand()

    local top = -(TITLE_H + TOP_H + 8)
    local left = GU.BuildInset(FRAME_NAME .. "LeftInset")
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD_LEFT, top)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD_LEFT, SEAT.buttonBottom)
    left:SetWidth(LEFT_W)
    buildCard(left)

    local right = CreateFrame("Frame", FRAME_NAME .. "Right", frame)
    right:SetFrameLevel(frame:GetFrameLevel() + 2)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", INSET_GAP, 0)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD_RIGHT, SEAT.buttonBottom)
    GU.Right = right
    -- Panes leave this much room under them for their own buttons, which stand on the pane's bottom.
    GU.BOTTOM_H = BOTTOM_H
    GU.PANE_GAP = SEAT.gap

    -- Not in a guild: retail's empty state.
    local empty = right:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
    empty:SetPoint("CENTER", right, "CENTER", 0, 20)
    empty:SetText(L("You are not in a guild."))
    GU.emptyText = empty

    for index, info in ipairs(paneOrder) do
        local pane = CreateFrame("Frame", FRAME_NAME .. "Pane" .. info.key, right)
        pane:SetAllPoints(right)
        pane:Hide()
        info.frame = pane
        if info.build then info.build(pane) end
        if info.side then
            local side = CreateFrame("Frame", nil, left)
            side:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -186)
            side:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", 0, 0)
            side:Hide()
            info.sideFrame = side
            info.side(side)
        end
        buildSideTab(index, info)
    end

    local elapsed = 0
    frame:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= REFRESH_ROSTER_EVERY then
            elapsed = 0
            GuildRoster()
        end
    end)

    frame:SetScript("OnShow", function()
        PlaySound("igCharacterInfoOpen")
        elapsed = 0
        GuildRoster()
        QueryGuildEventLog()
        GU.RequestLevels()
        GU.SelectPane(GU.activePane or (paneOrder[1] and paneOrder[1].key))
        GU.Refresh()
        -- The lists have no measurable height until the next layout pass.
        addon:After(0, GU.Refresh)
        if UpdateMicroButtons then UpdateMicroButtons() end
    end)
    frame:SetScript("OnHide", function()
        PlaySound("igCharacterInfoClose")
        if GU.OnHidePanes then GU.OnHidePanes() end
        if UpdateMicroButtons then UpdateMicroButtons() end
    end)

    addon.WindowPositions:Register(frame, FRAME_NAME)
    tinsert(UISpecialFrames, FRAME_NAME)
    return frame
end

function GU.SelectPane(key)
    if not frame or not panes[key] then return end
    if not available(panes[key]) then key = paneOrder[1].key end
    GU.activePane = key
    if card.name and IsInGuild() then refreshCard() end
    for _, info in ipairs(paneOrder) do
        info.frame:SetShownCompat(info.key == key and IsInGuild())
    end
    for _, tab in ipairs(tabs) do
        tab:SetChecked(tab.key == key)
    end
    local info = panes[key]
    if info.shown and IsInGuild() then info.shown(info.frame) end
    if info.refresh and IsInGuild() then info.refresh(info.frame) end
    -- The member detail belongs to the roster.
    if GU.RefreshDetail then GU.RefreshDetail() end
end

function GU.Refresh()
    if not (frame and frame:IsShown()) then return end
    local inGuild = IsInGuild()
    GU.BuildRoster()

    local guildName = GetGuildInfo("player")
    title:SetText(guildName or GUILD)
    GU.emptyText:SetShownCompat(not inGuild)
    card.inset:SetShownCompat(inGuild)
    band.frame:SetShownCompat(inGuild)
    layoutSideTabs(inGuild)
    if not inGuild then
        for _, info in ipairs(paneOrder) do info.frame:Hide() end
        return
    end
    -- The server module behind the open pane is gone.
    if GU.activePane and panes[GU.activePane] and not available(panes[GU.activePane]) then
        GU.SelectPane(paneOrder[1].key)
    end

    refreshTopBand()
    refreshCard()
    local info = GU.activePane and panes[GU.activePane]
    if info then
        if not info.frame:IsShown() then info.frame:Show() end
        if info.refresh then info.refresh(info.frame) end
    end
end

function GU.Open(key)
    if not GU:Enabled() then return end
    build()
    if key then GU.activePane = key end
    if frame:IsShown() then
        if key then GU.SelectPane(key) end
        return
    end
    frame:Show()
end

function GU.Close()
    if frame then frame:Hide() end
end

function GU.IsShown()
    return frame ~= nil and frame:IsShown()
end

function GU.Toggle(key)
    if frame and frame:IsShown() and (not key or key == GU.activePane) then
        GU.Close()
        return
    end
    GU.Open(key)
end
