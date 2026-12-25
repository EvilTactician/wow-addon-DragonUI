-- Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local GU = addon.Guild
local L = GU.L

-- What the Raid Standings, Loot Log and Raid Progress panes share: the bridge to the PlayerbotEPGP
-- addon (mod-playerbot-epgp), a sortable table, a dropdown, and the officers' dialogs. The panes only
-- draw; every number comes from the server through that addon.

local HEADER_H = 22
local HIGHLIGHT = "Interface\\QuestFrame\\UI-QuestTitleHighlight"
local CLASS_SHEET = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"

local EP = {}
GU.EP = EP

-- The PlayerbotEPGP table, only once its server has answered with the module turned on.
function EP.Api()
    local api = _G.PlayerbotEPGP
    if type(api) == "table" and api.connected then return api end
end

function EP.Available()
    return EP.Api() ~= nil
end

EP.EXPANSIONS = {
    [0] = EXPANSION_NAME0 or "Classic", [1] = EXPANSION_NAME1 or "The Burning Crusade",
    [2] = EXPANSION_NAME2 or "Wrath of the Lich King",
}

-- The expansion the panes show: the player's own until another is picked, then that one until logout.
function EP.Expansion()
    local api = EP.Api()
    return EP.expansion or (api and api.expansion) or 0
end

-- "3 Dec" from a server time; the year only when it isn't this one.
function EP.Day(when)
    if not when or when == 0 then return "" end
    local day = tonumber(date("%d", when)) .. " " .. date("%b", when)
    if date("%Y", when) ~= date("%Y") then day = day .. " " .. date("%Y", when) end
    return day
end

-- ---------------------------------------------------------------------------------------------
-- Items
-- ---------------------------------------------------------------------------------------------

local probe, refreshQueued

-- Name, quality color and icon. An item this client hasn't seen is asked from the server, and the
-- window refreshed once it's there.
function EP.Item(id)
    local name, link, quality = GetItemInfo(id)
    if not name then
        if not probe then
            probe = CreateFrame("GameTooltip", "DragonUIGuildItemProbe", UIParent, "GameTooltipTemplate")
        end
        probe:SetOwner(UIParent, "ANCHOR_NONE")
        probe:SetHyperlink("item:" .. id)
        if not refreshQueued then
            refreshQueued = true
            addon:After(1, function()
                refreshQueued = nil
                if GU.IsShown() then GU.Refresh() end
            end)
        end
    end
    local r, g, b = GetItemQualityColor(quality or 4)
    return name or "...", r, g, b, GetItemIcon(id) or "Interface\\Icons\\INV_Misc_QuestionMark", link
end

function EP.ColoredItem(id)
    local name, r, g, b = EP.Item(id)
    return format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, name)
end

function EP.SetClassIcon(texture, class)
    local api = EP.Api()
    local file = api and api.CLASSES[class]
    local coords = file and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[file]
    texture:SetShownCompat(coords ~= nil)
    if coords then
        texture:SetTexture(CLASS_SHEET)
        texture:SetTexCoord(unpack(coords))
    end
end

function EP.ClassColor(class)
    local api = EP.Api()
    return GU.ClassColor(api and api.CLASSES[class])
end

-- ---------------------------------------------------------------------------------------------
-- Left column
-- ---------------------------------------------------------------------------------------------

-- The pane's name, large, over its own part of the guild card.
function EP.SideTitle(side, text)
    local title = side:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", side, "TOP", 0, 2)
    title:SetText(text)
    return title
end

-- A label on the left and a value on the right, `y` under the side's top. Returns the value.
function EP.SideLine(side, y, label)
    local left = side:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    left:SetPoint("TOPLEFT", side, "TOPLEFT", 12, y)
    left:SetText(label)
    local right = side:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    right:SetPoint("TOPRIGHT", side, "TOPRIGHT", -12, y)
    right:SetJustifyH("RIGHT")
    right.label = left
    return right
end

function EP.SideHeading(side, y, text)
    local heading = GU.Heading(side, text)
    heading:SetPoint("TOPLEFT", side, "TOPLEFT", 12, y)
    return heading
end

-- ---------------------------------------------------------------------------------------------
-- Dropdown: a button naming the choice, and the stock menu under it
-- ---------------------------------------------------------------------------------------------

local menuFrame
function EP.Menu(menu, anchor, x, y)
    menuFrame = menuFrame or CreateFrame("Frame", "DragonUIGuildEPGPMenu", UIParent, "UIDropDownMenuTemplate")
    EasyMenu(menu, menuFrame, anchor or "cursor", x or 0, y or 0, "MENU")
end

-- choices() returns the menu, each { text, func, checked }.
function EP.Dropdown(parent, width, choices)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 20)
    button:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    button:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
    button:SetBackdropBorderColor(0.45, 0.43, 0.4)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -3)
    hover:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
    hover:SetTexture(1, 1, 1, 0.08)
    button.arrow = button:CreateTexture(nil, "OVERLAY")
    button.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
    button.arrow:SetTexCoord(0, 0.5625, 0, 1)
    button.arrow:SetSize(9, 8)
    button.arrow:SetPoint("RIGHT", button, "RIGHT", -7, -1)
    button.arrow:SetVertexColor(1, 0.82, 0)
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.text:SetPoint("LEFT", button, "LEFT", 8, 0)
    button.text:SetPoint("RIGHT", button.arrow, "LEFT", -4, 0)
    button.text:SetHeight(12)
    button.text:SetJustifyH("LEFT")
    button:SetScript("OnClick", function(self)
        PlaySound("igMainMenuOptionCheckBoxOn")
        EP.Menu(choices(), self, 0, 0)
    end)
    return button
end

-- The expansion dropdown every pane starts with.
function EP.ExpansionDropdown(side, y, changed)
    local dropdown = EP.Dropdown(side, 188, function()
        local menu = {}
        for expansion = 0, 2 do
            menu[#menu + 1] = {
                text = EP.EXPANSIONS[expansion], checked = EP.Expansion() == expansion,
                func = function()
                    EP.expansion = expansion
                    changed()
                end,
            }
        end
        return menu
    end)
    dropdown:SetPoint("TOP", side, "TOP", 0, y)
    return dropdown
end

-- ---------------------------------------------------------------------------------------------
-- Table: column headers, rows, scroll bar
-- ---------------------------------------------------------------------------------------------

-- columns: { key, label, width, justify, sort } left to right. opts: name, rowHeight, fill(row, data),
-- enter(row), click(row, button), sorted() for the column and direction the arrow shows, sort(key),
-- bottom (list reached its end while scrolling).
function EP.Table(parent, columns, opts)
    local t = { rows = {}, data = {}, headers = {} }
    local rowH = opts.rowHeight or 20

    local x = 6
    for _, column in ipairs(columns) do
        column.x = x
        local header = CreateFrame("Button", nil, parent)
        header:SetSize(column.width - 1, HEADER_H)
        header:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -4)
        local bg = header:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(header)
        bg:SetTexture(0, 0, 0, 0.45)
        local rule = header:CreateTexture(nil, "BORDER")
        rule:SetTexture(1, 0.82, 0, 0.5)
        rule:SetHeight(1)
        rule:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
        rule:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -1, 0)
        header.text = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        header.text:SetPoint("LEFT", header, "LEFT", 6, 0)
        header.text:SetPoint("RIGHT", header, "RIGHT", column.sort and -14 or -6, 0)
        header.text:SetJustifyH(column.justify or "LEFT")
        header.text:SetText(column.label)
        if column.sort then
            local hover = header:CreateTexture(nil, "HIGHLIGHT")
            hover:SetAllPoints(header)
            hover:SetTexture(1, 1, 1, 0.06)
            header.arrow = header:CreateTexture(nil, "OVERLAY")
            header.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
            header.arrow:SetSize(9, 8)
            header.arrow:SetPoint("RIGHT", header, "RIGHT", -4, 0)
            header.arrow:SetVertexColor(1, 0.82, 0)
            header.arrow:Hide()
            header:SetScript("OnClick", function()
                PlaySound("igMainMenuOptionCheckBoxOn")
                opts.sort(column.key)
            end)
        end
        header.column = column
        t.headers[#t.headers + 1] = header
        x = x + column.width
    end

    local scroll = CreateFrame("ScrollFrame", "DragonUIGuild" .. opts.name .. "Scroll", parent, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(HEADER_H + 6))
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -24, 6)
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, rowH, function() t:Update() end)
    end)
    GU.SkinScroll(scroll, parent)
    t.scroll = scroll

    local function newRow(i)
        local row = CreateFrame("Button", nil, parent)
        row:SetHeight(rowH)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -(HEADER_H + 6) - (i - 1) * rowH)
        row:SetPoint("RIGHT", parent, "RIGHT", -20, 0)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.stripe = row:CreateTexture(nil, "BACKGROUND")
        row.stripe:SetAllPoints(row)
        row.stripe:SetTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0)
        row.selected = row:CreateTexture(nil, "BORDER")
        row.selected:SetAllPoints(row)
        row.selected:SetTexture(HIGHLIGHT)
        row.selected:SetBlendMode("ADD")
        row.selected:SetVertexColor(1, 0.82, 0, 0.5)
        row.selected:Hide()
        row:SetHighlightTexture(HIGHLIGHT)
        row:GetHighlightTexture():SetBlendMode("ADD")
        row:GetHighlightTexture():SetAlpha(0.35)
        row.cells = {}
        for _, column in ipairs(columns) do
            local cell = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cell:SetJustifyH(column.justify or "LEFT")
            cell:SetHeight(12)
            local indent = column.indent or 6
            cell:SetPoint("LEFT", row, "LEFT", column.x - 6 + indent, 0)
            cell:SetWidth(column.width - indent - (column.justify == "RIGHT" and 7 or 4))
            row.cells[column.key] = cell
        end
        if opts.build then opts.build(row) end
        row:SetScript("OnClick", function(self, button)
            if self.data and opts.click then opts.click(self, button) end
        end)
        row:SetScript("OnEnter", function(self)
            t.hovered = self
            if self.data and opts.enter then opts.enter(self) end
        end)
        row:SetScript("OnLeave", function()
            t.hovered = nil
            GameTooltip:Hide()
        end)
        t.rows[i] = row
        return row
    end

    function t:Set(data)
        self.data = data
        self:Update()
    end

    function t:Update()
        local count = math.max(1, math.floor((parent:GetHeight() - HEADER_H - 12) / rowH))
        FauxScrollFrame_Update(scroll, #self.data, count, rowH)
        local offset = FauxScrollFrame_GetOffset(scroll)
        for i = 1, count do
            local row, data = self.rows[i] or newRow(i), self.data[offset + i]
            row.data = data
            row:SetShownCompat(data ~= nil)
            if data then opts.fill(row, data) end
        end
        for i = count + 1, #self.rows do self.rows[i]:Hide() end

        if opts.sorted then
            local key, ascending = opts.sorted()
            for _, header in ipairs(self.headers) do
                if header.arrow then
                    header.arrow:SetShownCompat(header.column.key == key)
                    header.arrow:SetTexCoord(0, 0.5625, ascending and 1 or 0, ascending and 0 or 1)
                end
            end
        end
        if opts.bottom and #self.data > 0 and offset + count >= #self.data then opts.bottom() end
    end

    -- The tooltip under the cursor, once what it was waiting for has come in.
    function t:Rehover()
        if self.hovered and self.hovered:IsVisible() and self.hovered.data and opts.enter then opts.enter(self.hovered) end
    end

    return t
end

-- ---------------------------------------------------------------------------------------------
-- Officers' dialogs
-- ---------------------------------------------------------------------------------------------

local function asNumber(box)
    return tonumber((box:GetText():gsub("%s", "")))
end

StaticPopupDialogs["DRAGONUI_EPGP_AMOUNT"] = {
    text = "%s", button1 = ACCEPT, button2 = CANCEL,
    hasEditBox = 1, maxLetters = 7, timeout = 0, whileDead = 1, hideOnEscape = 1,
    OnShow = function(self) self.editBox:SetText(self.data and self.data.value or "") self.editBox:SetFocus() self.editBox:HighlightText() end,
    OnAccept = function(self, data)
        local amount = asNumber(self.editBox)
        if amount then data.accept(math.floor(amount)) end
    end,
    EditBoxOnEnterPressed = function(self)
        local dialog = self:GetParent()
        local amount = asNumber(self)
        if amount and dialog.data then dialog.data.accept(math.floor(amount)) end
        dialog:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
}

function EP.AskAmount(text, value, accept)
    local dialog = StaticPopup_Show("DRAGONUI_EPGP_AMOUNT", text, nil, { value = value, accept = accept })
    -- OnShow runs before the data is set.
    if dialog then
        dialog.data = { value = value, accept = accept }
        dialog.editBox:SetText(value or "")
        dialog.editBox:HighlightText()
    end
end

StaticPopupDialogs["DRAGONUI_EPGP_CONFIRM"] = {
    text = "%s", button1 = YES, button2 = NO, timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
    OnAccept = function(_, accept) accept() end,
}

function EP.Confirm(text, accept)
    local dialog = StaticPopup_Show("DRAGONUI_EPGP_CONFIRM", text)
    if dialog then dialog.data = accept end
end

-- ---------------------------------------------------------------------------------------------
-- News from the server
-- ---------------------------------------------------------------------------------------------

-- Panes add a function per kind of news they draw. Nothing runs while the window is closed.
EP.on = {}

local function listen()
    local api = _G.PlayerbotEPGP
    if EP.listening or type(api) ~= "table" then return end
    EP.listening = true
    api.listeners[#api.listeners + 1] = function(what)
        if not GU.IsShown() then return end
        if what == "STATE" then
            GU.Refresh()
            return
        end
        local handler = EP.on[GU.activePane]
        if handler then handler(what) end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", listen)
