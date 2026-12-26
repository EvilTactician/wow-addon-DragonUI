-- Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local GU = addon.Guild
local L = GU.L
local EP = GU.EP

-- Raid Standings pane: who gets the next item. EP earned, GP spent and the priority they make, highest
-- first; hovering a member shows where the points came from, and officers change them by right click.

local pane, list, empty, countText
local side = {}
local sortKey, ascending = "pr", false

local COLUMNS = {
    { key = "place", label = "#", width = 32, justify = "RIGHT" },
    { key = "name", label = NAME, width = 128, indent = 22, sort = true },
    { key = "raids", label = L("Raids"), width = 58, justify = "RIGHT", sort = true },
    { key = "ep", label = L("EP"), width = 64, justify = "RIGHT", sort = true },
    { key = "gp", label = L("GP"), width = 60, justify = "RIGHT", sort = true },
    { key = "pr", label = L("PR"), width = 60, justify = "RIGHT", sort = true },
    { key = "item", label = L("Last item"), width = 126 },
}

-- Off, Legendary, Epic, in the colors of what they cover.
local APPROVAL = {
    [0] = { text = L("Off"), color = "|cff9d9d9d" },
    [1] = { text = L("Legendary or better"), color = "|cffff8000" },
    [2] = { text = L("Epic or better"), color = "|cffa335ee" },
}

local function me() return UnitName("player") end

local function rows()
    local api = EP.Api()
    return api and api.standings[EP.Expansion()]
end

function EP.FindStanding(name)
    for _, row in ipairs(rows() or {}) do
        if row.name == name then return row end
    end
end

local function sorted()
    local data = {}
    for i, row in ipairs(rows() or {}) do data[i] = row end
    if sortKey ~= "pr" or ascending then
        table.sort(data, function(a, b)
            local x, y = a[sortKey], b[sortKey]
            if sortKey == "pr" then x, y = b.place, a.place end
            if x == y then return a.place < b.place end
            if ascending then return x < y end
            return x > y
        end)
    end
    return data
end

-- ---------------------------------------------------------------------------------------------
-- Tooltips: where a member's points came from
-- ---------------------------------------------------------------------------------------------

local function plural(n, one, many)
    return format("%d %s", n, n == 1 and one or many)
end

-- "6 bosses 600, 4 first kills 400, 10 attempts 100"
local function sources(raid)
    local parts = {}
    if raid.bosses > 0 then parts[#parts + 1] = plural(raid.bosses, L("boss"), L("bosses")) .. " " .. GU.Number(raid.boss) end
    if raid.firsts > 0 then parts[#parts + 1] = plural(raid.firsts, L("first kill"), L("first kills")) .. " " .. GU.Number(raid.first) end
    if raid.attempts > 0 then parts[#parts + 1] = plural(raid.attempts, L("attempt"), L("attempts")) .. " " .. GU.Number(raid.attempt) end
    if raid.timed > 0 then parts[#parts + 1] = L("time") .. " " .. GU.Number(raid.timed) end
    if raid.officer ~= 0 then parts[#parts + 1] = L("officer award") .. " " .. raid.officer end
    return table.concat(parts, ", ")
end

local function effortLines(name)
    local effort = EP.Api().effort[name]
    GameTooltip:AddLine(L("Effort points"), 1, 0.82, 0)
    if not effort then
        EP.Api().AskEffort(EP.Expansion(), name)
        GameTooltip:AddLine("...", 0.6, 0.6, 0.6)
        return
    end
    for _, raid in ipairs(effort.rows) do
        local total = raid.boss + raid.first + raid.attempt + raid.timed + raid.officer
        GameTooltip:AddDoubleLine((raid.raid ~= "" and raid.raid or L("Officer award")) .. ", " .. EP.Day(raid.time), GU.Number(total), 1, 1, 1, 1, 1, 1)
        if raid.raid ~= "" then GameTooltip:AddLine("  " .. sources(raid), 0.6, 0.6, 0.6) end
    end
    if effort.earlierRaids > 0 or effort.earlier ~= 0 then
        GameTooltip:AddDoubleLine(format(L("Earlier raids (%d)"), effort.earlierRaids), GU.Number(effort.earlier), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
    end
    GameTooltip:AddDoubleLine(L("Total"), GU.Number(math.max(0, effort.total)), 1, 0.82, 0, 1, 0.82, 0)
end

local function gearLines(name)
    local gear = EP.Api().gear[name]
    GameTooltip:AddLine(L("Gear points"), 1, 0.82, 0)
    if not gear then
        EP.Api().AskGear(EP.Expansion(), name)
        GameTooltip:AddLine("...", 0.6, 0.6, 0.6)
        return
    end
    GameTooltip:AddDoubleLine(L("Everyone starts with"), gear.start, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
    for _, line in ipairs(gear.rows) do
        local text = line.item > 0 and EP.ColoredItem(line.item) or L("Officer change")
        if line.kind == EP.Api().OFFSPEC then text = text .. " |cff999999" .. L("(off-spec)") .. "|r" end
        GameTooltip:AddDoubleLine(text .. ", " .. EP.Day(line.time), line.gp, 1, 1, 1, 1, 1, 1)
    end
    if gear.earlierItems > 0 or gear.earlier ~= 0 then
        GameTooltip:AddDoubleLine(format(L("Previous items (%d)"), gear.earlierItems), GU.Number(gear.earlier), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
    end
    GameTooltip:AddDoubleLine(L("Total"), GU.Number(gear.total), 1, 0.82, 0, 1, 0.82, 0)
end

-- The part of the row under the cursor decides: EP, GP, the last item, or a summary.
local function hoverPart(row)
    local scale = row:GetEffectiveScale()
    local x = GetCursorPosition() / (scale > 0 and scale or 1) - (row:GetLeft() or 0) + 6
    for _, column in ipairs(COLUMNS) do
        if x >= column.x and x < column.x + column.width then return column.key end
    end
end

local function enter(row)
    local api, data = EP.Api(), row.data
    if not api then return end
    local part = hoverPart(row)
    row.part = part
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    if part == "item" and data.item > 0 then
        GameTooltip:SetHyperlink("item:" .. data.item)
        GameTooltip:AddLine(format(L("Won %s"), EP.Day(data.itemTime)), 0.8, 0.8, 0.8)
        GameTooltip:Show()
        return
    end
    GameTooltip:SetText(data.name, EP.ClassColor(data.class))
    if part == "ep" then
        effortLines(data.name)
    elseif part == "gp" then
        gearLines(data.name)
    else
        local kind = data.category == api.PLAYER and L("Player") or data.category == api.ALTBOT and L("Altbot") or L("Random bot")
        GameTooltip:AddLine(kind, 0.8, 0.8, 0.8)
        GameTooltip:AddDoubleLine(L("Priority (EP / GP)"), format("%.2f", data.pr), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddLine(L("Hover EP or GP to see where the points came from."), 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

-- ---------------------------------------------------------------------------------------------
-- Officers' menu
-- ---------------------------------------------------------------------------------------------

local function item(text, func, disabled)
    return { text = text, func = func, notCheckable = true, disabled = disabled }
end

local function click(row, button)
    if button ~= "RightButton" then return end
    local api, data = EP.Api(), row.data
    if not api then return end
    local name, expansion = data.name, EP.Expansion()
    local menu = {
        { text = name, isTitle = true, notCheckable = true },
        item(L("View loot history"), function() EP.ShowLootOf(name) end),
    }
    if api.officer then
        menu[#menu + 1] = item(L("Award or remove EP..."), function()
            EP.AskAmount(format(L("EP to award %s. A minus takes EP away."), name), "", function(n) api.Ask("EP", expansion, name, n) end)
        end)
        menu[#menu + 1] = item(L("Add or remove GP..."), function()
            EP.AskAmount(format(L("GP to add to %s. A minus takes GP away."), name), "", function(n) api.Ask("GP", expansion, name, n) end)
        end)
        menu[#menu + 1] = item(L("Undo last change"), function() api.Ask("UNDO", expansion, name) end)
        menu[#menu + 1] = item("|cffff4040" .. L("Reset this member...") .. "|r", function()
            EP.Confirm(format(L("Reset %s's EP and GP for %s? This can't be undone."), name, EP.EXPANSIONS[expansion]), function()
                api.Ask("RESET", expansion, name)
            end)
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
    row.classIcon = row:CreateTexture(nil, "ARTWORK")
    row.classIcon:SetSize(14, 14)
    row.classIcon:SetPoint("LEFT", row, "LEFT", COLUMNS[2].x - 2, 0)
    -- The tooltip follows the cursor from one column to the next.
    row:SetScript("OnUpdate", function(self)
        if list.hovered == self and self.data and hoverPart(self) ~= self.part then enter(self) end
    end)
end

local function fill(row, data)
    local cells = row.cells
    cells.place:SetText(data.place)
    cells.name:SetText(data.name)
    cells.name:SetTextColor(EP.ClassColor(data.class))
    cells.raids:SetText(data.raids)
    cells.ep:SetText(GU.Number(data.ep))
    cells.gp:SetText(GU.Number(data.gp))
    cells.pr:SetText(format("%.2f", data.pr))
    cells.pr:SetTextColor(1, 0.82, 0)
    if data.item > 0 then
        local name, r, g, b = EP.Item(data.item)
        cells.item:SetText(name)
        cells.item:SetTextColor(r, g, b)
    else
        cells.item:SetText("-")
        cells.item:SetTextColor(0.5, 0.5, 0.5)
    end
    EP.SetClassIcon(row.classIcon, data.class)
    row.selected:SetShownCompat(data.name == me())
end

local function ask()
    local api = EP.Api()
    if api then api.Ask("STAND", EP.Expansion()) end
end

local function refresh()
    local api = EP.Api()
    if not (api and pane and pane:IsShown()) then return end
    local all = rows()
    list:Set(sorted())
    empty:SetShownCompat(all ~= nil and #all == 0)
    countText:SetText(all and format(L("%d raiders"), #all) or "")

    side.expansion.text:SetText(EP.EXPANSIONS[EP.Expansion()])
    local mine = EP.FindStanding(me())
    side.place:SetText(mine and format(L("%d of %d"), mine.place, #all) or "-")
    side.ep:SetText(mine and GU.Number(mine.ep) or 0)
    side.gp:SetText(mine and GU.Number(mine.gp) or api.start)
    side.pr:SetText(format("%.2f", mine and mine.pr or 0))
    side.bis:SetText(format(L("+%d%% priority"), api.bisBonus))
    side.offspec:SetText(format(L("%d%% GP"), api.offspec))
    local approval = APPROVAL[api.approval] or APPROVAL[1]
    side.approval.text:SetText(approval.color .. approval.text .. "|r")
    if api.officer then side.approval:Enable() else side.approval:Disable() end
    side.approval.arrow:SetShownCompat(api.officer)
end

local function buildSide(frame)
    EP.SideTitle(frame, L("Raid Standings"))
    side.expansion = EP.ExpansionDropdown(frame, -22, function() ask() refresh() end)
    EP.SideHeading(frame, -52, L("Your standing"))
    side.place = EP.SideLine(frame, -74, L("Place"))
    side.ep = EP.SideLine(frame, -90, L("Effort points (EP)"))
    side.gp = EP.SideLine(frame, -106, L("Gear points (GP)"))
    side.pr = EP.SideLine(frame, -122, L("Priority (EP / GP)"))
    local rules = EP.SideHeading(frame, -146, L("Loot rules"))
    local hover = CreateFrame("Frame", nil, frame)
    hover:SetPoint("TOPLEFT", rules, "TOPLEFT", 0, 2)
    hover:SetPoint("BOTTOMRIGHT", rules.rule, "BOTTOMRIGHT", 0, 0)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter", function(self)
        local shares = EP.Api().shares
        if not shares then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("EP from raids"))
        for _, line in ipairs({ { "PLAYER", L("Player") }, { "ALTBOT", L("Altbot") }, { "RANDOM", L("Random bot") } }) do
            GameTooltip:AddDoubleLine(line[2], shares[EP.Api()[line[1]]] .. "%", 1, 0.82, 0, 1, 1, 1)
        end
        GameTooltip:AddLine(L("What each kind of raider earns of the EP for bosses and attempts. EP awarded by an officer is always given in full."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    hover:SetScript("OnLeave", GameTooltip_Hide)
    side.bis = EP.SideLine(frame, -168, L("Best in slot"))
    side.offspec = EP.SideLine(frame, -184, L("Off-spec"))
    local label = EP.SideLine(frame, -200, L("Raid leader approves"))
    label:Hide()
    side.approval = EP.Dropdown(frame, 188, function()
        local menu = {}
        for _, value in ipairs({ 0, 1, 2 }) do
            menu[#menu + 1] = {
                text = APPROVAL[value].color .. APPROVAL[value].text .. "|r", checked = EP.Api().approval == value,
                func = function() EP.Api().Ask("APPROVAL", value) end,
            }
        end
        return menu
    end)
    side.approval:SetPoint("TOP", frame, "TOP", 0, -215)
    side.approval:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("Raid leader approves"))
        GameTooltip:AddLine(L("Items the raid leader hands out by hand, after seeing everyone's priority. Without an answer the item goes to the highest priority. Officers can change this."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    side.approval:SetScript("OnLeave", GameTooltip_Hide)
end

local function build(frame)
    pane = frame
    local inset = GU.BuildInset("DragonUIGuildStandingsInset", pane)
    inset:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
    inset:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, GU.BOTTOM_H + GU.PANE_GAP)
    list = EP.Table(inset, COLUMNS, {
        name = "Standings", fill = fill, build = buildRow, enter = enter, click = click,
        sorted = function() return sortKey, ascending end,
        sort = function(key)
            if sortKey == key then ascending = not ascending else sortKey, ascending = key, key == "name" end
            refresh()
        end,
    })
    empty = inset:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("CENTER", inset, "CENTER", 0, 0)
    empty:SetWidth(340)
    empty:SetText(L("No raids yet. Everyone in the raid earns EP when the guild kills a raid boss."))
    empty:Hide()

    countText = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countText:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 6, 5)
    local hint = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -6, 5)
    hint:SetText(L("Right-click a member for more"))
end

EP.on.standings = function(what)
    if what == "CHANGED" then
        ask()
        list:Rehover()
    elseif what == "STANDINGS" then
        refresh()
    elseif what == "EFFORT" or what == "GEAR" then
        list:Rehover()
    end
end

GU.RegisterPane({
    key = "standings", label = L("Raid Standings"), icon = "INV_Crown_02",
    build = build, side = buildSide, refresh = refresh, shown = ask, available = EP.Available,
})
