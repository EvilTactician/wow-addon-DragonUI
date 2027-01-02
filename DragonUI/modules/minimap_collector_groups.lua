-- Copyright (c) 2026 EvilTactician. Licensed under the MIT License; see LICENSE.

-- ============================================================================
-- DragonUI - Minimap Collector Groups
-- The player's own groups and order for the collected minimap buttons, and the
-- arrange mode that sets them. minimap_collector.lua places the buttons.
--
-- Saved in the profile:
--   minimap.collector_groups = { { name = "..." or nil, items = { key, ... } }, ... }
--   minimap.collector_order  = { [key] = slot }, only for ungrouped buttons moved by hand
-- ============================================================================

local addon = select(2, ...)
local L = addon.L

local Groups = {}
addon.MinimapCollectorGroups = Groups

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local tinsert, tremove, tsort = table.insert, table.remove, table.sort
local ipairs, pairs, type = ipairs, pairs, type

local PER_ROW, PER_COL = 5, 3
local WHITE_TEX = "Interface\\Buttons\\WHITE8X8"
local GOLD_R, GOLD_G, GOLD_B = 1, 0.82, 0
local NAME_HEIGHT, DIVIDER_SPACE = 13, 7
local ZONE_HEADER, ZONE_GAP, NEW_ZONE_HEIGHT = 16, 4, 30
local MAX_NAME_LETTERS = 24

-- ----------------------------------------------------------------------------
-- Button identity
-- ----------------------------------------------------------------------------
local keyOwners = {}

-- A nameless button is known by the addon folder its art comes from, or else by its game icon.
local function KeyFromArt(button)
    local icon
    for _, region in ipairs({ button:GetRegions() }) do
        local path = region:GetObjectType() == "Texture" and region:GetTexture()
        if type(path) == "string" then
            path = path:gsub("/", "\\")
            local lower = path:lower()
            local start, stop = lower:find("^interface\\addons\\[^\\]+")
            if start then
                local folder = path:sub(#"interface\\addons\\" + 1, stop)
                if folder:lower() ~= "dragonui" then
                    return "addon:" .. folder:lower(), folder
                end
            elseif not icon and lower:find("^interface\\icons\\") then
                icon = lower
            end
        end
    end
    if icon then return "icon:" .. icon, icon:match("([^\\]+)$") end
end

-- Kept on the button, so a changing icon or a later twin cannot rename it mid-session.
function Groups.GetKey(button)
    if button.DragonUI_CollectorKey then return button.DragonUI_CollectorKey end
    local name = button:GetName()
    local base, label = name, name
    if not base then base, label = KeyFromArt(button) end
    if not base then return nil end

    local key, twin = base, 1
    while keyOwners[key] and keyOwners[key] ~= button do
        twin = twin + 1
        key = base .. "#" .. twin
    end
    keyOwners[key] = button
    button.DragonUI_CollectorKey = key
    button.DragonUI_CollectorLabel = label
    return key
end

local function LabelFor(button)
    local label = button.DragonUI_CollectorLabel or button:GetName()
    if not label then return L["Minimap Buttons"] end
    local plain = label:gsub("^LibDBIcon10_", ""):gsub("[Mm]ini[Mm]ap", ""):gsub("Button", ""):gsub("Frame", "")
        :gsub("_+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return plain ~= "" and plain or label
end

-- ----------------------------------------------------------------------------
-- Saved groups and order
-- ----------------------------------------------------------------------------
local function Store(cfg)
    if type(cfg.collector_groups) ~= "table" then cfg.collector_groups = {} end
    if type(cfg.collector_order) ~= "table" then cfg.collector_order = {} end
    return cfg.collector_groups, cfg.collector_order
end

-- entries come sorted by name. Blocks: the ungrouped one first, then each group with a button to show.
function Groups.Arrange(entries, cfg)
    local groups, order = Store(cfg)
    local byKey, grouped = {}, {}
    for _, entry in ipairs(entries) do
        if entry.key then byKey[entry.key] = entry end
    end

    local blocks = {}
    for _, group in ipairs(groups) do
        local items = {}
        for _, key in ipairs(group.items) do
            local entry = byKey[key]
            if entry and not grouped[key] then
                grouped[key] = true
                items[#items + 1] = entry
            end
        end
        if #items > 0 then blocks[#blocks + 1] = { group = group, items = items } end
    end

    -- Buttons never moved keep their alphabetical order around the ones put in a slot by hand.
    local loose, moved = {}, {}
    for _, entry in ipairs(entries) do
        if not (entry.key and grouped[entry.key]) then
            local slot = entry.key and order[entry.key]
            if slot then
                moved[#moved + 1] = { entry = entry, slot = slot, rank = #moved }
            else
                loose[#loose + 1] = entry
            end
        end
    end
    tsort(moved, function(a, b)
        if a.slot ~= b.slot then return a.slot < b.slot end
        return a.rank < b.rank
    end)
    for _, item in ipairs(moved) do
        tinsert(loose, min(item.slot, #loose + 1), item.entry)
    end
    tinsert(blocks, 1, { items = loose })
    return blocks
end

local function RemoveKey(groups, key)
    for index = #groups, 1, -1 do
        local items = groups[index].items
        for slot = #items, 1, -1 do
            if items[slot] == key then tremove(items, slot) end
        end
    end
end

local function DropEmptyGroups(groups)
    for index = #groups, 1, -1 do
        if #groups[index].items == 0 then tremove(groups, index) end
    end
end

-- Slots shift when a button joins or leaves the ungrouped block: note where the moved ones stand now.
local function SaveLooseSlots(order, loose)
    for slot, entry in ipairs(loose) do
        if entry.key and order[entry.key] then order[entry.key] = slot end
    end
end

-- target: a saved group, "new" or "loose". before: the key it goes in front of, nil for the end.
function Groups.Move(entries, cfg, key, target, before)
    local groups, order = Store(cfg)
    if before == key then return end

    if target == "new" then
        for _, group in ipairs(groups) do
            -- Alone in its group already: a new one would only lose the name.
            if #group.items == 1 and group.items[1] == key then return end
        end
    end

    local loose = {}
    for _, entry in ipairs(Groups.Arrange(entries, cfg)[1].items) do
        if entry.key ~= key then loose[#loose + 1] = entry end
    end
    RemoveKey(groups, key)
    order[key] = nil

    if target == "loose" then
        local at = #loose + 1
        for slot, entry in ipairs(loose) do
            if before and entry.key == before then at = slot end
        end
        tinsert(loose, at, { key = key })
        order[key] = at
    elseif target == "new" then
        groups[#groups + 1] = { items = { key } }
    else
        local items = target.items
        local at = #items + 1
        for slot, other in ipairs(items) do
            if other == before then at = slot end
        end
        tinsert(items, at, key)
    end
    SaveLooseSlots(order, loose)
    DropEmptyGroups(groups)
end

-- Back to the ungrouped block, in alphabetical order.
function Groups.Reset(entries, cfg, key)
    local groups, order = Store(cfg)
    RemoveKey(groups, key)
    order[key] = nil
    DropEmptyGroups(groups)
    SaveLooseSlots(order, Groups.Arrange(entries, cfg)[1].items)
end

function Groups.Rename(group, name)
    name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    group.name = name ~= "" and name or nil
end

-- ----------------------------------------------------------------------------
-- Layout: every x counts left from the box's right edge, every y down from its top
-- ----------------------------------------------------------------------------
local function PlaceItem(layout, entry, x, y, cell)
    layout.cells[#layout.cells + 1] = { entry = entry, x = x, y = y, cell = cell }
end

local function LayoutRows(blocks, skin, measure)
    local cell, pad = skin and 28 or 31, skin and 6 or 7
    local layout = { cells = {}, lines = {}, names = {} }
    local y, width = pad, 0
    for index, block in ipairs(blocks) do
        if index > 1 then
            layout.lines[#layout.lines + 1] = { y = y + floor(DIVIDER_SPACE / 2) }
            y = y + DIVIDER_SPACE
        end
        local name = block.group and block.group.name
        if name then
            layout.names[#layout.names + 1] = { text = name, x = pad + 2, y = y }
            width = max(width, measure(name) + 4)
            y = y + NAME_HEIGHT
        end
        for slot, entry in ipairs(block.items) do
            PlaceItem(layout, entry, pad + (slot - 1) % PER_ROW * cell, y + floor((slot - 1) / PER_ROW) * cell, cell)
        end
        width = max(width, min(#block.items, PER_ROW) * cell)
        y = y + ceil(#block.items / PER_ROW) * cell
    end
    layout.width, layout.height = width + pad * 2, y + pad
    return layout
end

-- The arrow style fills columns of three, so its groups stand side by side.
local function LayoutColumns(blocks, skin, measure)
    local cell = skin and 24 or 28
    local left, top = skin and 8 or 6, skin and 8 or 6
    local layout = { cells = {}, lines = {}, names = {} }
    local header, tallest = 0, 0
    for _, block in ipairs(blocks) do
        if block.group and block.group.name then header = NAME_HEIGHT end
        tallest = max(tallest, min(#block.items, PER_COL))
    end
    local x = 0
    for index, block in ipairs(blocks) do
        if index > 1 then
            layout.lines[#layout.lines + 1] = { x = left + x + floor(DIVIDER_SPACE / 2) }
            x = x + DIVIDER_SPACE
        end
        local width = ceil(#block.items / PER_COL) * cell
        local name = block.group and block.group.name
        if name then
            layout.names[#layout.names + 1] = { text = name, x = left + x, y = top - 2 }
            width = max(width, measure(name) + 4)
        end
        for slot, entry in ipairs(block.items) do
            PlaceItem(layout, entry, left + x + floor((slot - 1) / PER_COL) * cell, top + header + (slot - 1) % PER_COL * cell)
        end
        x = x + width
    end
    layout.width = (skin and 34 or 42) + x
    layout.height = max(skin and 28 or 30, (skin and 13 or 15) + tallest * cell) + header
    return layout
end

-- Arrange mode looks the same in both styles: a box per group, and one for a new group.
local function LayoutZones(blocks, skin)
    local cell, pad = skin and 28 or 31, 6
    local layout = { cells = {}, lines = {}, names = {}, zones = {}, cell = cell, pad = pad }
    layout.width = PER_ROW * cell + pad * 2
    local y = pad
    for _, block in ipairs(blocks) do
        local rows = max(1, ceil(#block.items / PER_ROW))
        local height = ZONE_HEADER + rows * cell + 2
        layout.zones[#layout.zones + 1] = { block = block, y = y, height = height, rows = rows }
        for slot, entry in ipairs(block.items) do
            PlaceItem(layout, entry, pad + (slot - 1) % PER_ROW * cell,
                y + ZONE_HEADER + floor((slot - 1) / PER_ROW) * cell, cell)
        end
        y = y + height + ZONE_GAP
    end
    layout.zones[#layout.zones + 1] = { y = y, height = NEW_ZONE_HEIGHT }
    layout.height = y + NEW_ZONE_HEIGHT + pad
    return layout
end

-- Under the cursor: the zone, the slot a drop goes to, and the grid edge to mark.
function Groups.HitTest(layout, x, y)
    if x < 0 or x > layout.width or y < 0 or y > layout.height then return nil end
    for _, zone in ipairs(layout.zones) do
        if y < zone.y + zone.height + ZONE_GAP / 2 then
            if not zone.block then return zone end
            local count = #zone.block.items
            local col = max(0, min(PER_ROW, floor((x - layout.pad) / layout.cell + 0.5)))
            local row = max(0, min(zone.rows - 1, floor((y - zone.y - ZONE_HEADER) / layout.cell)))
            local passed = row * PER_ROW + col
            if passed > count then
                passed = count
                row = max(0, ceil(count / PER_ROW) - 1)
                col = count - row * PER_ROW
            end
            return zone, passed + 1, col, row
        end
    end
    return layout.zones[#layout.zones]
end

-- ----------------------------------------------------------------------------
-- Arrange mode and group chrome
-- ----------------------------------------------------------------------------
local chrome, refresh, getConfig
local arranging = false
local drag
local current = {}

local function FillTexture(parent, layer, r, g, b, a)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetTexture(WHITE_TEX)
    texture:SetVertexColor(r, g, b, a)
    return texture
end

local function FromPool(pool, index, create)
    if not pool[index] then pool[index] = create() end
    pool[index]:Show()
    return pool[index]
end

local function HideFrom(pool, index)
    for i = index, #pool do pool[i]:Hide() end
end

local function MeasureName(text)
    chrome.measure:SetText(text)
    return ceil(chrome.measure:GetStringWidth() or 0)
end

local function EndDrag()
    drag = nil
    chrome.marker:Hide()
    chrome:SetScript("OnUpdate", nil)
end

-- The cursor in layout terms: left from the box's right edge, down from its top.
local function CursorInLayout()
    local right, top = chrome:GetRight(), chrome:GetTop()
    if not right or not top then return -1, -1 end
    local scale = chrome:GetEffectiveScale()
    local x, y = GetCursorPosition()
    return right - x / scale, top - y / scale
end

local function DropDragged()
    local moving = drag
    local zone, slot = Groups.HitTest(current.layout, CursorInLayout())
    EndDrag()
    local cfg = getConfig()
    if zone and cfg then
        if not zone.block then
            Groups.Move(current.entries, cfg, moving.key, "new")
        else
            local items = zone.block.items
            local before = items[slot]
            -- Let go where it was: nothing to save, and an unmoved button stays alphabetical.
            local stays = before and before.key == moving.key
                or slot > 1 and items[slot - 1] and items[slot - 1].key == moving.key
            if not stays then
                Groups.Move(current.entries, cfg, moving.key, zone.block.group or "loose", before and before.key)
            end
        end
    end
    refresh()
end

-- Polls the mouse button: a refresh mid-drag can hide the handle that would get OnDragStop.
local function DragUpdate()
    if not drag then return end
    if not IsMouseButtonDown("LeftButton") then
        DropDragged()
        return
    end
    local button, scale = drag.button, drag.button:GetEffectiveScale()
    local x, y = GetCursorPosition()
    button:SetFrameStrata("TOOLTIP")
    button:ClearAllPoints()
    button:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)

    local layout, marker = current.layout, chrome.marker
    local zone, _, col, row = Groups.HitTest(layout, CursorInLayout())
    marker:ClearAllPoints()
    if not zone then
        marker:Hide()
    elseif not zone.block then
        marker:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -layout.pad, -zone.y)
        marker:SetSize(layout.width - layout.pad * 2, 2)
        marker:Show()
    else
        marker:SetPoint("TOP", chrome, "TOPRIGHT", -(layout.pad + col * layout.cell),
            -(zone.y + ZONE_HEADER + row * layout.cell + 1))
        marker:SetSize(2, layout.cell - 2)
        marker:Show()
    end
end

local function StartDrag(handle)
    local entry = handle.entry
    if not entry or not entry.key then return end
    GameTooltip:Hide()
    drag = { key = entry.key, button = entry.button }
    chrome:SetScript("OnUpdate", DragUpdate)
end

local function HandleEnter(handle)
    if drag or not handle.entry then return end
    GameTooltip:SetOwner(handle, "ANCHOR_LEFT")
    GameTooltip:SetText(LabelFor(handle.entry.button))
    if handle.entry.key then
        GameTooltip:AddLine(L["Drag it to another spot or group."], GOLD_R, GOLD_G, GOLD_B, true)
        GameTooltip:AddLine(L["Right-click to put it back in its usual place."], GOLD_R, GOLD_G, GOLD_B, true)
    end
    GameTooltip:Show()
end

local function HideTooltip() GameTooltip:Hide() end

local function HandleClick(handle, mouseButton)
    local cfg = getConfig()
    if mouseButton ~= "RightButton" or drag or not cfg or not handle.entry or not handle.entry.key then return end
    GameTooltip:Hide()
    Groups.Reset(current.entries, cfg, handle.entry.key)
    refresh()
end

-- Sits over a collected button, so arranging never clicks the addon underneath.
local function CreateHandle()
    local handle = CreateFrame("Button", nil, chrome)
    handle:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", StartDrag)
    handle:SetScript("OnClick", HandleClick)
    handle:SetScript("OnEnter", HandleEnter)
    handle:SetScript("OnLeave", HideTooltip)
    local glow = FillTexture(handle, "HIGHLIGHT", GOLD_R, GOLD_G, GOLD_B, 0.25)
    glow:SetAllPoints(handle)
    return handle
end

local function FinishNaming(box, save)
    local group = box.group
    box.group = nil
    if group and save then Groups.Rename(group, box:GetText()) end
    box:Hide()
    if group then refresh() end
end

local function CreateNameBox()
    local box = CreateFrame("EditBox", nil, chrome)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetAutoFocus(false)
    box:SetMaxLetters(MAX_NAME_LETTERS)
    box:SetJustifyH("RIGHT")
    box:SetTextInsets(3, 3, 0, 0)
    local back = FillTexture(box, "BACKGROUND", 0, 0, 0, 1)
    back:SetAllPoints(box)
    box:SetScript("OnEnterPressed", function(self) FinishNaming(self, true) end)
    box:SetScript("OnEscapePressed", function(self) FinishNaming(self, false) end)
    box:SetScript("OnEditFocusLost", function(self) FinishNaming(self, true) end)
    box:Hide()
    return box
end

local function StartNaming(header)
    local group = header.group
    if not group or drag then return end
    local box = chrome.nameBox
    if box.group then FinishNaming(box, true) end
    box:ClearAllPoints()
    box:SetAllPoints(header)
    box:SetFrameLevel(chrome:GetFrameLevel() + 25)
    box:SetText(group.name or "")
    box.group = group
    box:Show()
    box:SetFocus()
    box:HighlightText()
end

local function CreateZone()
    local zone = CreateFrame("Frame", nil, chrome)
    zone:EnableMouse(true)
    zone:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
    zone:SetBackdropColor(0.14, 0.14, 0.16, 0.9)
    zone:SetBackdropBorderColor(0.45, 0.38, 0.2, 1)
    local header = CreateFrame("Button", nil, zone)
    header:SetPoint("TOPLEFT", zone, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", zone, "TOPRIGHT", -1, -1)
    header:SetHeight(ZONE_HEADER - 2)
    header:SetScript("OnClick", StartNaming)
    local glow = FillTexture(header, "HIGHLIGHT", GOLD_R, GOLD_G, GOLD_B, 0.15)
    glow:SetAllPoints(header)
    local text = zone:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    zone.header, zone.text = header, text
    return zone
end

local function DressZone(frame, zone, layout)
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -layout.pad + 2, -zone.y)
    frame:SetSize(layout.width - layout.pad * 2 + 4, zone.height)
    frame:SetFrameLevel(chrome:GetFrameLevel())
    frame.header:SetFrameLevel(chrome:GetFrameLevel() + 1)

    local text, group = frame.text, zone.block and zone.block.group
    frame.header.group = group
    text:ClearAllPoints()
    if not zone.block then
        text:SetAllPoints(frame)
        text:SetJustifyH("CENTER")
        text:SetText(L["Drop here for a new group"])
    else
        text:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -3)
        text:SetJustifyH("RIGHT")
        text:SetText(group and (group.name or L["Click to name"]) or L["Ungrouped"])
    end
    if group and group.name then
        text:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
    else
        text:SetTextColor(0.65, 0.65, 0.65)
    end
    if group then frame.header:Show() else frame.header:Hide() end
end

local function UpdateArrangeButton()
    local button = chrome.arrangeButton
    button.icon:SetTexture(arranging and "Interface\\Buttons\\UI-CheckBox-Check"
        or "Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
end

local function ArrangeButtonEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(arranging and L["Done"] or L["Arrange Buttons"])
    if not arranging then
        GameTooltip:AddLine(L["Drag the icons into your own order and groups."], GOLD_R, GOLD_G, GOLD_B, true)
    end
    GameTooltip:Show()
end

-- The box changes size, so the button leaves the cursor: no tooltip until it is pointed at again.
local function ToggleArranging()
    if drag then return end
    chrome.nameBox:ClearFocus()
    arranging = not arranging
    GameTooltip:Hide()
    refresh()
end

-- Chrome hangs on a plain frame: buttons right under the collector would pass for collected ones.
-- It stays below the collected buttons, as minimap.lua turns the mouse on for every child of the box.
function Groups.Attach(collector, refreshCollector, config)
    refresh, getConfig = refreshCollector, config
    if chrome then return end
    chrome = CreateFrame("Frame", nil, collector)
    chrome:SetAllPoints(collector)
    chrome:SetFrameLevel(collector:GetFrameLevel() + 1)
    chrome.lines, chrome.names, chrome.zones, chrome.handles = {}, {}, {}, {}

    chrome.measure = chrome:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    chrome.measure:Hide()

    local overlay = CreateFrame("Frame", nil, chrome)
    overlay:SetFrameLevel(chrome:GetFrameLevel() + 30)
    chrome.marker = FillTexture(overlay, "OVERLAY", GOLD_R, GOLD_G, GOLD_B, 1)
    chrome.marker:Hide()
    chrome.nameBox = CreateNameBox()

    -- Outside the box's faded left edge, where no row of icons ever reaches.
    local button = CreateFrame("Button", nil, chrome)
    button:SetSize(16, 16)
    button:SetPoint("BOTTOMRIGHT", collector, "BOTTOMLEFT", 0, 2)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints(button)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetScript("OnClick", ToggleArranging)
    button:SetScript("OnEnter", ArrangeButtonEnter)
    button:SetScript("OnLeave", HideTooltip)
    chrome.arrangeButton = button
    collector.arrangeButton = button
end

local function DrawDividers(layout)
    for index, line in ipairs(layout.lines) do
        local texture = FromPool(chrome.lines, index, function()
            return FillTexture(chrome, "ARTWORK", GOLD_R, GOLD_G, GOLD_B, 0.55)
        end)
        texture:ClearAllPoints()
        if line.y then
            texture:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -5, -line.y)
            texture:SetSize(layout.width - 10, 1)
        else
            texture:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -line.x, -5)
            texture:SetSize(1, layout.height - 10)
        end
    end
    HideFrom(chrome.lines, #layout.lines + 1)

    for index, name in ipairs(layout.names) do
        local text = FromPool(chrome.names, index, function()
            return chrome:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        end)
        text:ClearAllPoints()
        text:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -name.x, -name.y)
        text:SetText(name.text)
    end
    HideFrom(chrome.names, #layout.names + 1)
end

local function DrawArrangeMode(layout)
    local zones = layout.zones or {}
    for index, zone in ipairs(zones) do
        DressZone(FromPool(chrome.zones, index, CreateZone), zone, layout)
    end
    HideFrom(chrome.zones, #zones + 1)

    local count = layout.zones and #layout.cells or 0
    for index = 1, count do
        local cell = layout.cells[index]
        local handle = FromPool(chrome.handles, index, CreateHandle)
        handle.entry = cell.entry
        handle:SetFrameLevel(chrome:GetFrameLevel() + 20)
        handle:SetSize(cell.cell, cell.cell)
        handle:ClearAllPoints()
        handle:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -cell.x, -cell.y)
    end
    HideFrom(chrome.handles, count + 1)
    UpdateArrangeButton()
end

-- Returns the layout to place the buttons by: width, height and cells of entry, x, y and cell size.
function Groups.Refresh(entries, classic, skin, isOpen)
    if not isOpen then
        arranging = false
        if drag then EndDrag() end
        if chrome.nameBox.group then FinishNaming(chrome.nameBox, true) end
    end
    local blocks = Groups.Arrange(entries, getConfig() or {})
    local layout
    if arranging then
        layout = LayoutZones(blocks, skin)
    else
        if #blocks[1].items == 0 then tremove(blocks, 1) end
        layout = (classic and LayoutColumns or LayoutRows)(blocks, skin, MeasureName)
    end
    current.entries, current.layout = entries, layout
    DrawDividers(layout)
    DrawArrangeMode(layout)
    return layout
end
