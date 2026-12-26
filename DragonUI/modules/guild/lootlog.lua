-- Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local GU = addon.Guild
local L = GU.L
local EP = GU.EP

-- Loot Log pane: every item the guild won through EPGP, newest first, who bid on it and what it cost.
-- Officers correct an entry by right click.

local ROW_H = 34

local pane, list, empty, countText
local side = {}
local raid, raidName, member       -- the filters

local COLUMNS = {
    { key = "item", label = L("Item"), width = 266, indent = 38 },
    { key = "winner", label = L("Winner"), width = 96 },
    { key = "kind", label = L("Bid"), width = 78 },
    { key = "gp", label = L("GP"), width = 44, justify = "RIGHT" },
    { key = "pr", label = L("PR"), width = 44, justify = "RIGHT" },
}

local function ask(more)
    local api = EP.Api()
    if api then api.AskLog(EP.Expansion(), raid, member, more) end
end

local function askAll()
    local api = EP.Api()
    if not api then return end
    ask()
    api.AskSummary(EP.Expansion())
    api.Ask("RAIDS", EP.Expansion(), 0)     -- the raid filter's names
    if not api.standings[EP.Expansion()] then api.Ask("STAND", EP.Expansion()) end
end

-- ---------------------------------------------------------------------------------------------
-- Tooltip: who bid
-- ---------------------------------------------------------------------------------------------

local function enter(row)
    local api, data = EP.Api(), row.data
    if not api then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if data.item == 0 then
        GameTooltip:SetText(L("Officer change"))
        GameTooltip:AddLine(L("GP added or taken away by an officer, without an item."), 1, 1, 1, true)
        GameTooltip:Show()
        return
    end
    if IsShiftKeyDown() then
        GameTooltip:SetHyperlink("item:" .. data.item)
        GameTooltip:Show()
        return
    end
    local name, r, g, b = EP.Item(data.item)
    GameTooltip:SetText(name, r, g, b)
    GameTooltip:AddLine(format("%s, %s, %s", data.boss, data.raid, EP.Day(data.time)), 0.8, 0.8, 0.8)
    GameTooltip:AddDoubleLine(L("Who bid"), L("Priority"), 1, 0.82, 0, 1, 0.82, 0)
    local bids = api.bids[data.id]
    if not bids then
        api.Ask("BIDS", data.id)
        GameTooltip:AddLine("...", 0.6, 0.6, 0.6)
    else
        for i, bid in ipairs(bids) do
            if i > 12 then
                GameTooltip:AddLine(format(L("+%d more"), #bids - 12), 0.6, 0.6, 0.6)
                break
            end
            local note = ""
            if bid.kind == api.BIS then
                note = format(L("best in slot, %.2f + %d%%"), bid.pr, bid.pr > 0 and math.floor((bid.effective / bid.pr - 1) * 100 + 0.5) or api.bisBonus)
            elseif bid.kind == api.OFFSPEC then
                note = L("off-spec")
            elseif bid.guest then
                note = L("not in the guild")
            end
            GameTooltip:AddDoubleLine(api.ColoredName(bid.name, bid.class) .. (note ~= "" and "  |cff999999" .. note .. "|r" or ""),
                bid.guest and "-" or format("%.2f", bid.effective), 1, 1, 1, 1, 1, 1)
        end
    end
    GameTooltip:AddLine(L("Hold Shift for the item"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- ---------------------------------------------------------------------------------------------
-- Moving the points to another member
-- ---------------------------------------------------------------------------------------------

local move

local function moveLine(row, points)
    local gp = row.gp + points
    local api = EP.Api()
    return format("%s: %.2f > |cffffd100%.2f|r", api.ColoredName(row.name, row.class), row.pr, row.ep / math.max(1, gp))
end

local function updateMove()
    local typed = strlower(strtrim(move.to:GetText()))
    local gp = tonumber(move.gp:GetText())
    local from, to = EP.FindStanding(move.data.winner), nil
    local function capital(text) return text:sub(1, 1):upper() .. text:sub(2) end
    local guildMember = typed ~= "" and GU.FindMember(capital(typed))
    if typed ~= "" then to = EP.FindStanding(capital(typed)) end
    -- A member who hasn't raided yet starts from nothing.
    if not to and guildMember then
        to = { name = guildMember.name, class = guildMember.classFile, ep = 0, gp = EP.Api().start, pr = 0 }
    end
    move.target = to and to.name ~= move.data.winner and to.name or nil
    local lines = {}
    if gp and from then lines[#lines + 1] = moveLine(from, -move.data.gp) end
    if gp and move.target then lines[#lines + 1] = moveLine(to, gp) end
    if typed ~= "" and not to then lines[#lines + 1] = "|cffff4040" .. L("There's no one in the guild with that name.") .. "|r" end
    move.result:SetText(table.concat(lines, "\n"))
    if gp and gp >= 0 and move.target then move.accept:Enable() else move.accept:Disable() end
end

local function editBox(parent, width)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, 20)
    box:SetFontObject(ChatFontNormal)
    box:SetAutoFocus(false)
    box:SetTextInsets(6, 6, 0, 0)
    box:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    box:SetBackdropColor(0, 0, 0, 0.6)
    box:SetBackdropBorderColor(0.45, 0.43, 0.4)
    box:SetScript("OnTextChanged", updateMove)
    box:SetScript("OnEscapePressed", function() move:Hide() end)
    return box
end

local function buildMove()
    move = CreateFrame("Frame", "DragonUIGuildEPGPMove", GU.frame)
    move:SetSize(340, 236)
    move:SetPoint("CENTER", GU.frame, "CENTER", 0, 0)
    move:SetFrameLevel(GU.frame:GetFrameLevel() + 40)
    move:EnableMouse(true)
    move:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 24, insets = { left = 7, right = 7, top = 7, bottom = 7 },
    })
    local title = move:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", move, "TOP", 0, -16)
    title:SetText(L("Move to another member"))
    move.item = move:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    move.item:SetPoint("TOP", title, "BOTTOM", 0, -8)

    local toLabel = move:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    toLabel:SetPoint("TOPLEFT", move, "TOPLEFT", 22, -72)
    toLabel:SetText(L("Member"))
    move.to = editBox(move, 180)
    move.to:SetPoint("TOPLEFT", toLabel, "BOTTOMLEFT", -2, -4)
    local gpLabel = move:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    gpLabel:SetPoint("LEFT", toLabel, "LEFT", 200, 0)
    gpLabel:SetText(L("GP"))
    move.gp = editBox(move, 90)
    move.gp:SetPoint("TOPLEFT", gpLabel, "BOTTOMLEFT", -2, -4)
    move.to:SetScript("OnTabPressed", function() move.gp:SetFocus() end)
    move.gp:SetScript("OnTabPressed", function() move.to:SetFocus() end)

    move.result = move:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    move.result:SetPoint("TOPLEFT", move, "TOPLEFT", 22, -118)
    move.result:SetWidth(296)
    move.result:SetJustifyH("LEFT")
    move.result:SetSpacing(3)
    local note = move:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", move, "BOTTOMLEFT", 22, 48)
    note:SetWidth(296)
    note:SetJustifyH("LEFT")
    note:SetText(L("This moves the points only. The item itself can be traded only until it is equipped."))

    move.accept = GU.Button(move, L("Move"), 130)
    move.accept:SetPoint("BOTTOMLEFT", move, "BOTTOMLEFT", 26, 18)
    move.accept:SetScript("OnClick", function()
        EP.Api().Ask("MOVE", move.data.id, move.target, math.floor(tonumber(move.gp:GetText())))
        move:Hide()
    end)
    local cancel = GU.Button(move, CANCEL, 130)
    cancel:SetPoint("BOTTOMRIGHT", move, "BOTTOMRIGHT", -26, 18)
    cancel:SetScript("OnClick", function() move:Hide() end)
    move:Hide()
end

local function showMove(data)
    if not move then buildMove() end
    move.data = data
    move.item:SetText(format(L("%s, from %s"), EP.ColoredItem(data.item), data.winner))
    move:Show()
    move.to:SetText("")
    move.gp:SetText(data.gp)
    updateMove()
    move.to:SetFocus()
end

-- ---------------------------------------------------------------------------------------------
-- Menu
-- ---------------------------------------------------------------------------------------------

local function item(text, func, disabled)
    return { text = text, func = func, notCheckable = true, disabled = disabled }
end

local function click(row, button)
    local api, data = EP.Api(), row.data
    if not api then return end
    local link = data.item > 0 and select(2, GetItemInfo(data.item))
    if button == "LeftButton" then
        if link and IsModifiedClick() then HandleModifiedItemClick(link) end
        return
    end
    local menu = { { text = data.item > 0 and (EP.Item(data.item)) or L("Officer change"), isTitle = true, notCheckable = true } }
    if api.officer then
        if data.item > 0 then menu[#menu + 1] = item(L("Move to another member..."), function() showMove(data) end) end
        menu[#menu + 1] = item(L("Change GP cost..."), function()
            EP.AskAmount(format(L("What it cost %s, in GP:"), data.winner), data.gp, function(gp) api.Ask("COST", data.id, gp) end)
        end, data.item == 0)
        menu[#menu + 1] = item(format(L("Charge as off-spec (%d%%)"), api.offspec), function() api.Ask("OFFSPEC", data.id) end,
            data.item == 0 or data.kind == api.OFFSPEC)
        menu[#menu + 1] = item(L("Refund GP"), function() api.Ask("COST", data.id, 0) end, data.gp == 0)
    end
    if link then
        menu[#menu + 1] = item(L("Link in chat"), function()
            if not ChatEdit_InsertLink(link) then ChatFrame_OpenChat(link) end
        end)
    end
    menu[#menu + 1] = item(CANCEL, function() end)
    GameTooltip:Hide()
    EP.Menu(menu)
end

-- ---------------------------------------------------------------------------------------------
-- Rows and left column
-- ---------------------------------------------------------------------------------------------

local function buildRow(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(26, 26)
    row.icon:SetPoint("LEFT", row, "LEFT", 5, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.cells.item:ClearAllPoints()
    row.cells.item:SetPoint("TOPLEFT", row, "TOPLEFT", 38, -5)
    row.where = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.where:SetPoint("TOPLEFT", row.cells.item, "BOTTOMLEFT", 0, -1)
    row.where:SetWidth(COLUMNS[1].width - 42)
    row.where:SetHeight(11)
    row.where:SetJustifyH("LEFT")
end

local function fill(row, data)
    local api, cells = EP.Api(), row.cells
    if data.item > 0 then
        local name, r, g, b, texture = EP.Item(data.item)
        cells.item:SetText(name)
        cells.item:SetTextColor(r, g, b)
        row.icon:SetTexture(texture)
        row.where:SetText(format("%s%s \194\183 %s", data.boss ~= "" and data.boss .. ", " or "", data.raid, EP.Day(data.time)))
    else
        cells.item:SetText(L("Officer change"))
        cells.item:SetTextColor(1, 1, 1)
        row.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
        row.where:SetText(EP.Day(data.time))
    end
    cells.winner:SetText(data.winner)
    cells.winner:SetTextColor(EP.ClassColor(data.class))
    local text, r, g, b = api.KindText(data.kind)
    cells.kind:SetText(data.kind ~= api.ADJUSTMENT and L(text) or "-")
    cells.kind:SetTextColor(r, g, b)
    cells.gp:SetText(data.gp)
    cells.pr:SetText(format("%.2f", data.pr))
end

local function group(label, line, data)
    line:SetText(format("%s  |cff999999(%s)|r", data and data.items or 0,
        format(L("%.1f each"), data and data.people > 0 and data.items / data.people or 0)))
end

local function refresh()
    local api = EP.Api()
    if not (api and pane and pane:IsShown()) then return end
    local log = api.log
    local ours = log.expansion == EP.Expansion() and log.map == raid and log.name == member
    local data = ours and log.rows or {}
    list:Set(data)
    empty:SetShownCompat(ours and log.total == 0)
    countText:SetText(ours and log.total and format(L("%d of %d entries loaded"), #data, log.total) or "")

    side.expansion.text:SetText(EP.EXPANSIONS[EP.Expansion()])
    side.raid.text:SetText(raidName or L("All raids"))
    side.member.text:SetText(member or L("All members"))
    local summary = api.summary[EP.Expansion()]
    group(nil, side.players, summary and summary[api.PLAYER])
    group(nil, side.altbots, summary and summary[api.ALTBOT])
    group(nil, side.random, summary and summary[api.RANDOM])
    if summary and summary.raid then
        side.lastName:SetText(format("%s, %s", summary.raid, EP.Day(summary.time)))
        side.lastText:SetText(format(L("%d bosses, %d items"), summary.bosses, summary.items))
    else
        side.lastName:SetText(L("None yet"))
        side.lastText:SetText("")
    end
end

local function filter()
    list.scroll:SetVerticalScroll(0)
    if FauxScrollFrame_SetOffset then FauxScrollFrame_SetOffset(list.scroll, 0) end
    ask()
    refresh()
end

local function raidMenu()
    local menu = { { text = L("All raids"), checked = not raid, func = function() raid, raidName = nil, nil filter() end } }
    local raids = EP.Api().raids[EP.Expansion() .. ":0"]
    for _, row in ipairs(raids and raids.rows or {}) do
        menu[#menu + 1] = { text = row.name, checked = raid == row.map, func = function() raid, raidName = row.map, row.name filter() end }
    end
    return menu
end

-- Members by class: a raid guild's list is too long for one menu.
local function memberMenu()
    local api = EP.Api()
    local menu = { { text = L("All members"), checked = not member, func = function() member = nil filter() end } }
    local byClass = {}
    for _, row in ipairs(api.standings[EP.Expansion()] or {}) do
        byClass[row.class] = byClass[row.class] or {}
        local list = byClass[row.class]
        list[#list + 1] = row.name
    end
    for class = 1, 11 do
        local names, file = byClass[class], api.CLASSES[class]
        if names and file then
            table.sort(names)
            local children = {}
            for _, name in ipairs(names) do
                children[#children + 1] = { text = name, checked = member == name, func = function()
                    member = name
                    CloseDropDownMenus()
                    filter()
                end }
            end
            menu[#menu + 1] = { text = api.ColoredName((LOCALIZED_CLASS_NAMES_MALE or {})[file] or file, class), hasArrow = true,
                notCheckable = true, menuList = children }
        end
    end
    return menu
end

local function buildSide(frame)
    EP.SideTitle(frame, L("Loot Log"))
    side.expansion = EP.ExpansionDropdown(frame, -22, function()
        raid, raidName, member = nil, nil, nil
        askAll()
        refresh()
    end)
    side.raid = EP.Dropdown(frame, 188, raidMenu)
    side.raid:SetPoint("TOP", side.expansion, "BOTTOM", 0, -3)
    side.member = EP.Dropdown(frame, 188, memberMenu)
    side.member:SetPoint("TOP", side.raid, "BOTTOM", 0, -3)
    EP.SideHeading(frame, -98, L("Who got the loot"))
    side.players = EP.SideLine(frame, -120, L("Players"))
    side.altbots = EP.SideLine(frame, -136, L("Altbots"))
    side.random = EP.SideLine(frame, -152, L("Random bots"))
    EP.SideHeading(frame, -176, L("Last raid"))
    side.lastName = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    side.lastName:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -198)
    side.lastName:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    side.lastName:SetJustifyH("LEFT")
    side.lastText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    side.lastText:SetPoint("TOPLEFT", side.lastName, "BOTTOMLEFT", 0, -4)
    side.lastText:SetJustifyH("LEFT")
end

local function build(frame)
    pane = frame
    local inset = GU.BuildInset("DragonUIGuildLootLogInset", pane)
    inset:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
    inset:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, GU.BOTTOM_H + GU.PANE_GAP)
    list = EP.Table(inset, COLUMNS, {
        name = "LootLog", rowHeight = ROW_H, fill = fill, build = buildRow, enter = enter, click = click,
        bottom = function() ask(true) end,
    })
    empty = inset:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("CENTER", inset, "CENTER", 0, 0)
    empty:SetText(L("No loot yet."))
    empty:Hide()
    countText = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countText:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 6, 5)
    local hint = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -6, 5)
    hint:SetText(L("Right-click an item for more"))
    pane:HookScript("OnHide", function() if move then move:Hide() end end)
end

-- From the standings' menu.
function EP.ShowLootOf(name)
    raid, raidName, member = nil, nil, name
    GU.SelectPane("lootlog")
end

EP.on.lootlog = function(what)
    if what == "CHANGED" then
        askAll()
        EP.Api().Ask("STAND", EP.Expansion())
    elseif what == "BIDS" then
        list:Rehover()
    elseif what == "LOG" or what == "SUMMARY" or what == "RAIDS" then
        refresh()
    end
end

GU.RegisterPane({
    key = "lootlog", label = L("Loot Log"), icon = "INV_Misc_Book_09",
    build = build, side = buildSide, refresh = refresh, shown = askAll, available = EP.Available,
})
