-- Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local GU = addon.Guild
local L = GU.L
local EP = GU.EP

-- Raid Progress pane: the guild's raid bosses, in the order the raids open. The raids stand in the left
-- column; the pane has the picked raid's picture, its bosses and the picked boss.

local BANNER_H = 62
local INFO_W = 196
local MODEL_H = 168
local RAID_ROWS, RAID_H = 9, 21
local LOOT_ROWS = 5
local LFG_TEXTURE = 10      -- where the Dungeon Finder's table keeps the picture's name

local pane, list, banner, info, footer
local side = { rows = {} }
local size = 0              -- 0 = 10 players, 1 = 25; Wrath only
local picked = {}           -- [expansion] = "map:difficulty"
local bossKey

local COLUMNS = {
    { key = "name", label = L("Boss"), width = 171, indent = 22 },
    { key = "first", label = L("First kill"), width = 60 },
    { key = "kills", label = L("Kills"), width = 38, justify = "RIGHT" },
    { key = "attempts", label = L("Attempts"), width = 64, justify = "RIGHT" },
}

local function raids()
    local api = EP.Api()
    return api and api.raids[EP.Expansion() .. ":" .. size]
end

local function idOf(raid) return raid.map .. ":" .. raid.difficulty end

-- The picked raid, else the first one with bosses left that's open, else the first.
local function currentRaid()
    local all = raids()
    if not all then return end
    local open
    for _, raid in ipairs(all.rows) do
        if picked[EP.Expansion()] == idOf(raid) then return raid end
        if not open and raid.killed < raid.total and not raid.after then open = raid end
    end
    return open or all.rows[1]
end

local function bosses(raid)
    return raid and EP.Api().bosses[idOf(raid) .. ":" .. size]
end

local function askRaids()
    local api = EP.Api()
    if api then api.Ask("RAIDS", EP.Expansion(), size) end
end

local function askBosses()
    local raid = currentRaid()
    if raid then EP.Api().Ask("BOSSES", raid.map, raid.difficulty, size) end
end

-- "Opens after Blackwing Lair"
local function opens(raid)
    if not raid.after then return end
    if raid.after == "AQ" then return L("Opens with the gates of Ahn'Qiraj") end
    return format(L("Opens after %s"), raid.after)
end

-- ---------------------------------------------------------------------------------------------
-- Pictures and models
-- ---------------------------------------------------------------------------------------------

local finder

-- The raid's Dungeon Finder picture, as the Journal finds it: the client's own table, which FrameXML
-- only fills once the finder has been opened.
local function picture(raid)
    if not finder then
        finder = _G.LFGDungeonInfo
        if (type(finder) ~= "table" or not next(finder)) and GetLFDChoiceInfo then
            local ok, all = pcall(GetLFDChoiceInfo, {})
            finder = ok and type(all) == "table" and all or nil
        end
    end
    local entry = finder and finder[raid.finder]
    local texture = type(entry) == "table" and entry[LFG_TEXTURE]
    return type(texture) == "string" and texture ~= "" and texture or nil
end

local function setBanner(raid)
    local texture = picture(raid)
    if texture and banner.art:SetTexture("Interface\\LFGFrame\\UI-LFG-BACKGROUND-" .. texture) then
        banner.art:SetTexCoord(0.03, 0.62, 0.05, 0.3)
        banner.art:SetVertexColor(0.85, 0.85, 0.85)
    else
        banner.art:SetTexture("Interface\\LFGFrame\\UI-LFG-BACKGROUND-QUESTPAPER")
        banner.art:SetTexCoord(0, 0.6, 0, 0.3)
        banner.art:SetVertexColor(0.5, 0.45, 0.4)
    end
end

-- Bosses the client draws far too large for a frame: shown by the camera their portraits use.
local CLOSE_UP = {
    [10184] = true, [301000] = true,    -- Onyxia, and progression's level 60 one
    [11502] = true,                     -- Ragnaros
    [11583] = true,                     -- Nefarian
    [32930] = true,                     -- Kologarn
    [33288] = true,                     -- Yogg-Saron
}
local PORTRAIT_CAMERA = 0

-- In the model's place. nil or false takes it away.
local function showPicture(raid)
    local texture = raid and picture(raid)
    if raid then
        if not (texture and info.picture:SetTexture("Interface\\LFGFrame\\UI-LFG-BACKGROUND-" .. texture)) then
            info.picture:SetTexture("Interface\\LFGFrame\\UI-LFG-BACKGROUND-QUESTPAPER")
        end
        info.picture:SetTexCoord(0.17, 0.46, 0.03, 0.56)
    end
    info.picture:SetShownCompat(raid and true or false)
end

-- The client only shows a creature whose record it has: the server is asked to send it, and the model
-- tried until it's there. Until then the last boss's model would stay up, so that goes first; its file still
-- has to be told from the new one, as the client may go on naming it.
local function showModel(creature, raid)
    local model = info.model
    model.raid = raid
    if model.creature == creature and not model.stale and (creature ~= 0 or model.pictured == raid) then return end
    model.pictured = raid
    model.creature, model.stale = creature, nil
    model.tries, model.wait = 0, 0
    model.closeUp:Hide()
    local last = model:GetModel()
    model.last = type(last) == "string" and last ~= "" and last or nil
    model:ClearModel()
    showPicture(creature == 0 and raid)
    if creature == 0 then
        model.ticker:Hide()
        return
    end
    EP.Api().Ask("MODEL", creature)
    addon:ResetModelRotation(model, 0.4)
    model.ticker:Show()
end

local function buildModel(parent)
    -- A DressUpModel: this client draws a humanoid boss white in a PlayerModel.
    local model = CreateFrame("DressUpModel", "DragonUIGuildBossModel", parent)
    model:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -6)
    model:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -6, -6)
    model:SetHeight(MODEL_H)
    local back = parent:CreateTexture(nil, "BORDER")
    back:SetAllPoints(model)
    back:SetTexture(0, 0, 0, 0.35)
    info.picture = parent:CreateTexture(nil, "ARTWORK")
    info.picture:SetAllPoints(model)
    info.picture:Hide()
    model:SetScript("OnHide", function(self) self.stale = true end)
    addon:WireModelView(model, { facing = 0.4, pivot = addon.ModelPivot.creature })

    -- The model takes a few frames to swap in and brings its own camera, so the close-up is set until it stays.
    -- Zooming and moving would only lose the head: they're off.
    local closeUp = CreateFrame("Frame", nil, model)
    closeUp:Hide()
    closeUp:SetScript("OnUpdate", function(self, elapsed)
        self.left = self.left - elapsed
        model:SetCamera(PORTRAIT_CAMERA)
        if self.left <= 0 then self:Hide() end
    end)
    model.closeUp = closeUp
    local wheel, down = model:GetScript("OnMouseWheel"), model:GetScript("OnMouseDown")
    model:SetScript("OnMouseWheel", function(self, delta)
        if not CLOSE_UP[self.creature] then wheel(self, delta) end
    end)
    model:SetScript("OnMouseDown", function(self, button)
        if not CLOSE_UP[self.creature] or button == "LeftButton" then down(self, button) end
    end)

    local ticker = CreateFrame("Frame", nil, parent)
    ticker:Hide()
    ticker:SetScript("OnUpdate", function(self, elapsed)
        model.wait = model.wait - elapsed
        if model.wait > 0 then return end
        local file = model.tries > 0 and model:GetModel()
        local there = type(file) == "string" and file ~= ""
        -- The same file again: another boss with the same shape, or the old one. A few more tries settle it.
        if there and (file ~= model.last or model.tries >= 5) or model.tries >= 10 then
            self:Hide()
            if not there then showPicture(model.raid) end
            return
        end
        model.tries, model.wait = model.tries + 1, 0.3
        model:SetCreature(model.creature)
        if CLOSE_UP[model.creature] then
            model.closeUp.left = 1.5
            model.closeUp:Show()
        end
    end)
    model.ticker = ticker
    return model
end

-- ---------------------------------------------------------------------------------------------
-- The picked boss
-- ---------------------------------------------------------------------------------------------

local function currentBoss(all)
    local nextUp
    for _, boss in ipairs(all or {}) do
        if boss.key == bossKey then return boss end
        if not nextUp and boss.kills == 0 then nextUp = boss end
    end
    return nextUp or (all and all[1])
end

local function refreshBoss(raid, boss)
    info:SetShownCompat(boss ~= nil)
    if not boss then return end
    info.name:SetText(boss.name)
    info.first:SetText(boss.first > 0 and EP.Day(boss.first) or "-")
    info.kills:SetText(boss.kills)
    info.attempts:SetText(boss.attempts)
    showModel(boss.creature, raid)

    local loot = EP.Api().bossLoot[boss.key]
    if not loot and info.asked ~= boss.key then
        info.asked = boss.key
        EP.Api().Ask("BOSSLOOT", raid.map, raid.difficulty, boss.key)
    end
    info.none:SetShownCompat(loot ~= nil and #loot == 0)
    for i, row in ipairs(info.rows) do
        local data = loot and loot[i]
        row.data = data
        row:SetShownCompat(data ~= nil)
        if data then
            local name, r, g, b, texture = EP.Item(data.item)
            row.icon:SetTexture(texture)
            row.text:SetText(name)
            row.text:SetTextColor(r, g, b)
        end
    end
end

local function buildInfo()
    info = GU.BuildInset("DragonUIGuildProgressBossInset", pane)
    info:SetPoint("TOPRIGHT", banner, "BOTTOMRIGHT", 0, -GU.PANE_GAP)
    info:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, GU.BOTTOM_H + GU.PANE_GAP)
    info:SetWidth(INFO_W)
    info.model = buildModel(info)

    info.name = info:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    info.name:SetPoint("TOPLEFT", info, "TOPLEFT", 8, -(MODEL_H + 12))
    info.name:SetPoint("RIGHT", info, "RIGHT", -8, 0)
    info.name:SetHeight(14)
    local y = -(MODEL_H + 32)
    info.first = EP.SideLine(info, y, L("First kill"))
    info.kills = EP.SideLine(info, y - 15, L("Kills"))
    info.attempts = EP.SideLine(info, y - 30, L("Attempts"))
    EP.SideHeading(info, y - 50, L("Loot we won here"))
    info.none = info:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    info.none:SetPoint("TOPLEFT", info, "TOPLEFT", 12, y - 72)
    info.none:SetText(L("None yet"))
    info.rows = {}
    for i = 1, LOOT_ROWS do
        local row = CreateFrame("Button", nil, info)
        row:SetHeight(18)
        row:SetPoint("TOPLEFT", info, "TOPLEFT", 10, y - 69 - (i - 1) * 19)
        row:SetPoint("RIGHT", info, "RIGHT", -8, 0)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
        row.text:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.text:SetHeight(12)
        row.text:SetJustifyH("LEFT")
        row:SetScript("OnEnter", function(self)
            if not self.data then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetHyperlink("item:" .. self.data.item)
            GameTooltip:AddLine(format(L("Won by %s, %s"), EP.Api().ColoredName(self.data.winner, self.data.class), EP.Day(self.data.time)), 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        info.rows[i] = row
    end
end

-- ---------------------------------------------------------------------------------------------
-- Boss list
-- ---------------------------------------------------------------------------------------------

local shownBoss, nextBoss

local function buildRow(row)
    row.check = row:CreateTexture(nil, "ARTWORK")
    row.check:SetSize(16, 16)
    row.check:SetPoint("LEFT", row, "LEFT", 3, 0)
    row.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
end

local function fill(row, boss)
    local cells, dead = row.cells, boss.kills > 0
    row.check:SetShownCompat(dead)
    cells.name:SetText(boss.name)
    cells.name:SetTextColor(unpack(dead and { 1, 1, 1 } or boss == nextBoss and { 1, 0.82, 0 } or { 0.6, 0.6, 0.6 }))
    cells.first:SetText(dead and EP.Day(boss.first) or boss == nextBoss and "|cffffd100" .. L("Next") .. "|r" or "-")
    cells.kills:SetText(boss.kills)
    cells.attempts:SetText(boss.attempts)
    row.selected:SetShownCompat(boss == shownBoss)
end

local function enter(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.data.name)
    if row.data.kills > 0 then
        GameTooltip:AddLine(format(L("Last kill: %s"), EP.Day(row.data.last)), 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

-- ---------------------------------------------------------------------------------------------
-- Left column: the raids
-- ---------------------------------------------------------------------------------------------

local refresh

local function buildRaidRow(frame, i)
    local row = CreateFrame("Button", nil, frame)
    row:SetHeight(RAID_H - 1)
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -46 - (i - 1) * RAID_H)
    row:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    row:GetHighlightTexture():SetBlendMode("ADD")
    row:GetHighlightTexture():SetAlpha(0.35)
    row.selected = row:CreateTexture(nil, "BACKGROUND")
    row.selected:SetAllPoints(row)
    row.selected:SetTexture(1, 0.82, 0, 0.16)
    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.count:SetPoint("RIGHT", row, "RIGHT", -4, 2)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row, "LEFT", 4, 2)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
    row.name:SetHeight(12)
    row.name:SetJustifyH("LEFT")
    local track = row:CreateTexture(nil, "BORDER")
    track:SetTexture(1, 1, 1, 0.12)
    track:SetHeight(2)
    track:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 1)
    track:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 1)
    row.bar = row:CreateTexture(nil, "ARTWORK")
    row.bar:SetHeight(2)
    row.bar:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 0, 0)
    row:SetScript("OnClick", function(self)
        PlaySound("igMainMenuOptionCheckBoxOn")
        picked[EP.Expansion()], bossKey = idOf(self.raid), nil
        askBosses()
        refresh()
    end)
    row:SetScript("OnEnter", function(self)
        local note = opens(self.raid)
        if not note then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.raid.name)
        GameTooltip:AddLine(note, 1, 1, 1)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    side.rows[i] = row
    return row
end

refresh = function()
    local api = EP.Api()
    if not (api and pane and pane:IsShown()) then return end
    local all, raid = raids(), currentRaid()

    side.expansion.text:SetText(EP.EXPANSIONS[EP.Expansion()])
    for i, row in ipairs(side.rows) do
        local data = all and all.rows[i]
        row.raid = data
        row:SetShownCompat(data ~= nil)
        if data then
            local done = data.total > 0 and data.killed == data.total
            row.name:SetText(data.name)
            row.count:SetText(format("%d/%d", data.killed, data.total))
            local shade = data.after and data.killed == 0 and 0.5 or 1
            row.name:SetTextColor(shade, shade, shade)
            row.count:SetTextColor(shade, shade, shade)
            row.selected:SetShownCompat(data == raid)
            row.bar:SetShownCompat(data.killed > 0)
            row.bar:SetWidth(math.max(1, 188 * data.killed / math.max(1, data.total)))
            if done then row.bar:SetTexture(0.25, 0.85, 0.35) else row.bar:SetTexture(1, 0.82, 0) end
        end
    end

    banner:SetShownCompat(raid ~= nil)
    if not raid then
        list:Set({})
        refreshBoss(nil, nil)
        footer:SetText("")
        return
    end
    setBanner(raid)
    banner.name:SetText(raid.name)
    banner.note:SetText(opens(raid) or "")
    banner.count:SetText(format(L("%d of %d"), raid.killed, raid.total))
    banner.size:SetShownCompat(EP.Expansion() == 2)
    banner.size.text:SetText(size == 1 and L("25 players") or L("10 players"))
    footer:SetText(format(L("%d of %d %s bosses defeated"), all.killed, all.total, EP.EXPANSIONS[EP.Expansion()]))

    local fights = bosses(raid)
    nextBoss = nil
    for _, boss in ipairs(fights or {}) do
        if not nextBoss and boss.kills == 0 and not raid.after then nextBoss = boss end
    end
    shownBoss = currentBoss(fights)
    list:Set(fights or {})
    refreshBoss(raid, shownBoss)
end

local function buildSide(frame)
    EP.SideTitle(frame, L("Raid Progress"))
    side.expansion = EP.ExpansionDropdown(frame, -22, function()
        bossKey = nil
        if EP.Expansion() ~= 2 then size = 0 end
        askRaids()
        refresh()
    end)
    for i = 1, RAID_ROWS do buildRaidRow(frame, i) end
end

local function build(frame)
    pane = frame
    banner = GU.BuildInset("DragonUIGuildProgressBanner", pane)
    banner:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
    banner:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, 0)
    banner:SetHeight(BANNER_H)
    banner.art = banner:CreateTexture(nil, "BORDER")
    banner.art:SetPoint("TOPLEFT", banner, "TOPLEFT", 3, -3)
    banner.art:SetPoint("BOTTOMRIGHT", banner, "BOTTOMRIGHT", -3, 3)
    -- Dark behind the text on any picture.
    local shade = banner:CreateTexture(nil, "ARTWORK")
    shade:SetAllPoints(banner.art)
    shade:SetTexture(0, 0, 0, 0.35)
    banner.name = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    banner.name:SetPoint("TOPLEFT", banner, "TOPLEFT", 14, -14)
    banner.note = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    banner.note:SetPoint("TOPLEFT", banner.name, "BOTTOMLEFT", 0, -5)
    banner.count = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    banner.count:SetPoint("TOPRIGHT", banner, "TOPRIGHT", -14, -12)
    banner.size = EP.Dropdown(banner, 100, function()
        local menu = {}
        for value, text in pairs({ [0] = L("10 players"), [1] = L("25 players") }) do
            menu[value + 1] = { text = text, checked = size == value, func = function()
                size, bossKey = value, nil
                askRaids()
                refresh()
            end }
        end
        return menu
    end)
    banner.size:SetPoint("BOTTOMRIGHT", banner, "BOTTOMRIGHT", -10, 8)

    buildInfo()
    local inset = GU.BuildInset("DragonUIGuildProgressInset", pane)
    inset:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, -GU.PANE_GAP)
    inset:SetPoint("BOTTOMRIGHT", info, "BOTTOMLEFT", -GU.PANE_GAP, 0)
    list = EP.Table(inset, COLUMNS, {
        name = "Progress", fill = fill, build = buildRow, enter = enter,
        click = function(row)
            bossKey = row.data.key
            PlaySound("igMainMenuOptionCheckBoxOn")
            refresh()
        end,
    })
    footer = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footer:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 6, 5)
    local hint = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -6, 5)
    hint:SetText(L("Attempts are the tries before the first kill"))
end

EP.on.progress = function(what)
    if what == "CHANGED" then
        info.asked = nil
        askRaids()
    elseif what == "RAIDS" then
        askBosses()
        refresh()
    elseif what == "BOSSES" or what == "BOSSLOOT" then
        refresh()
    end
end

GU.RegisterPane({
    key = "progress", label = L("Raid Progress"), icon = "INV_Misc_Head_Dragon_01",
    build = build, side = buildSide, refresh = refresh, shown = askRaids, available = EP.Available,
})
