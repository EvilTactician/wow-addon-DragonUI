-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)

local P = addon.Professions
local L = addon.L
local Art = P.Art
local Prof = P.Professions
local Catchers = Prof.Catchers
local Tabs = { buttons = {}, list = {}, pendingBind = false }
P.Tabs = Tabs

-- Forever sizes the tab to the art minus its 5 transparent rows (55 x 55) and centres the 55 x 60 art on it.
local TAB_SIZE, TAB_GAP, FIRST_Y = 55, 2, -60
-- Ten tabs fit at the default scale; servers allowing every profession need up to fourteen, and
-- another addon's tabs (P.Host) come on top.
local FIT_TABS, MAX_TABS = 10, 18
-- What Forever's 50 x 50 icon (4 left, texcoords 1/32 in) shows through common-sidetab-mask: a 45 x 44 hole at (2, 5.5).
local ICON_X, ICON_Y, ICON_W, ICON_H = 2, -5.5, 45, 44
local ICON_L, ICON_R, ICON_T, ICON_B = 0.096875, 0.940625, 0.0875, 0.9125
-- One texel of that 50-texel icon: pressing moves the art under the mask, the hole stays.
local ICON_PRESS = 0.9375 / 50

local function isCurrent(prof)
    return prof and not P.currentLinked and Prof.EntryForLine(P.currentLine) == prof.entry
end

local function showTooltip(tab)
    GameTooltip:SetOwner(tab, "ANCHOR_RIGHT", -4, -4)
    GameTooltip:SetText(tab.label or "", 1, 1, 1)
    if tab.prof and not isCurrent(tab.prof) and InCombatLockdown() then
        GameTooltip:AddLine(L["Not available in combat"], 1, 0.125, 0.125)
    end
    GameTooltip:Show()
end

local function hideTooltip(tab)
    if GameTooltip:IsOwned(tab) then GameTooltip:Hide() end
end

local function setHover(tab, on)
    tab.hoverLock:SetShownCompat(on)
    if on then showTooltip(tab) else hideTooltip(tab) end
end

local function pressIcon(tab, down)
    local d = down and ICON_PRESS or 0
    tab.icon:SetTexCoord(ICON_L - d, ICON_R - d, ICON_T - d, ICON_B - d)
end

local function onClick(tab)
    -- The release that ends a drag is no click.
    if Tabs.droppedAt and GetTime() - Tabs.droppedAt < 0.2 then return end
    if tab.host then
        P.Host.ClickTab(tab.host)
    elseif not tab.prof then
        P.Frame.ShowPage("overview")
    elseif isCurrent(tab.prof) then
        P.Host.Notify("onCraftingTab", tab.prof)
        P.Frame.ShowPage("crafting")
    elseif InCombatLockdown() then
        UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1, 1)
    else
        Catchers.ArmFor(tab)
    end
end

local function centred(tab, layer, piece)
    local t = tab:CreateTexture(nil, layer)
    Art.Set(t, piece, true)
    t:SetPoint("CENTER", tab, "CENTER", 0, 0)
    return t
end

local function tabScale()
    local cfg = addon:GetModuleConfig("professions")
    local scale = cfg and tonumber(cfg.tabScale) or 0.9
    local n = Tabs.count or 0
    if n > FIT_TABS then
        scale = math.min(scale, (P.Frame.HEIGHT + FIRST_Y - 10) / (n * TAB_SIZE + (n - 1) * TAB_GAP))
    end
    return scale
end

-- A scaled frame reads its own offsets in its own units, so the first tab's drop is divided back out.
function Tabs.ApplyScale()
    local scale = tabScale()
    for _, tab in ipairs(Tabs.buttons) do tab:SetScale(scale) end
    local first = Tabs.buttons[1]
    if not first then return end
    first:ClearAllPoints()
    first:SetPoint("TOPLEFT", P.Frame.win, "TOPRIGHT", 0, FIRST_Y / scale)
end
addon.RefreshProfessionsTabScale = Tabs.ApplyScale

-- Order and lock -----------------------------------------------------------------------------------
-- The player's order of the tabs, per character, by key: "overview", "prof:<catalog key>" or
-- "host:<tab key>". Tabs it doesn't name (a profession learned since) keep their usual place.
-- Dragging a tab moves it, while the lock beside the link button is open (it starts shut).

local function saved()
    local char = addon.db and addon.db.char
    if not char then return nil end
    char.professionTabs = char.professionTabs or {}
    return char.professionTabs
end

local function keyOf(e)
    if e.host then return "host:" .. tostring(e.host.key) end
    if e.prof then return "prof:" .. tostring(e.prof.key) end
    return "overview"
end

local function applyOrder(entries)
    local store = saved()
    local order = store and store.order
    if not order or #order == 0 then return entries end
    local rank = {}
    for i, key in ipairs(order) do rank[key] = i end
    local placed, rest = {}, {}
    for i, e in ipairs(entries) do
        if rank[e.key] then placed[#placed + 1] = e else rest[#rest + 1] = { e = e, at = i } end
    end
    table.sort(placed, function(a, b) return rank[a.key] < rank[b.key] end)
    for _, r in ipairs(rest) do table.insert(placed, math.min(r.at, #placed + 1), r.e) end
    return placed
end

-- The shown keys in their new order, with the saved keys of tabs not showing now (a refine tab
-- of a profession not open) kept after the key they followed.
local function saveOrder(keys)
    local store = saved()
    if not store then return end
    local old, out, has = store.order or {}, {}, {}
    for _, key in ipairs(keys) do has[key] = true end
    for _, key in ipairs(keys) do out[#out + 1] = key end
    for i, key in ipairs(old) do
        if not has[key] then
            local at = 0
            for j = i - 1, 1, -1 do
                for k, placed in ipairs(out) do
                    if placed == old[j] then at = k break end
                end
                if at > 0 then break end
            end
            table.insert(out, at + 1, key)
            has[key] = true
        end
    end
    store.order = out
end

function Tabs.Unlocked()
    local store = saved()
    return store and store.unlocked and true or false
end

local drag = CreateFrame("Frame")
drag:Hide()

local function dropSlot()
    local _, y = GetCursorPosition()
    local slot = 1
    for i = 1, Tabs.count or 0 do
        local tab = Tabs.buttons[i]
        local top, bottom = tab:GetTop(), tab:GetBottom()
        if top and bottom and y / tab:GetEffectiveScale() < (top + bottom) / 2 then slot = i + 1 end
    end
    return slot
end

local function endDrag(drop)
    local tab = Tabs.dragging
    Tabs.dragging = nil
    drag:Hide()
    if Tabs.marker then Tabs.marker:Hide() end
    if not tab then return end
    tab:SetAlpha(1)
    Tabs.droppedAt = GetTime()
    if not drop or InCombatLockdown() then return end
    local from, to = tab:GetID(), dropSlot()
    if to == from or to == from + 1 then return end
    local keys = {}
    for i = 1, Tabs.count or 0 do keys[i] = Tabs.buttons[i].key end
    local key = table.remove(keys, from)
    table.insert(keys, to > from and to - 1 or to, key)
    saveOrder(keys)
    Tabs.Rebuild()
end

drag:SetScript("OnUpdate", function()
    if InCombatLockdown() then return endDrag(false) end
    if not IsMouseButtonDown("LeftButton") then return endDrag(true) end
    local n, slot = Tabs.count or 0, dropSlot()
    local marker = Tabs.marker
    marker:ClearAllPoints()
    if slot <= n then
        marker:SetPoint("CENTER", Tabs.buttons[slot], "TOP", 0, TAB_GAP / 2)
    else
        marker:SetPoint("CENTER", Tabs.buttons[n], "BOTTOM", 0, -TAB_GAP / 2)
    end
    marker:Show()
end)

function Tabs.StartDrag(tab)
    if not Tabs.Unlocked() or InCombatLockdown() or Tabs.dragging then return end
    if not Tabs.marker then
        Tabs.marker = CreateFrame("Frame", nil, P.Frame.scaler)
        Tabs.marker:SetSize(TAB_SIZE, 3)
        local line = Tabs.marker:CreateTexture(nil, "OVERLAY")
        line:SetAllPoints()
        line:SetTexture(1, 0.82, 0, 1)
    end
    Tabs.marker:SetScale(tabScale())
    Tabs.marker:SetFrameLevel(P.Frame.TopLevel() + 2)
    Tabs.dragging = tab
    Catchers.HideAll()
    tab:SetAlpha(0.5)
    drag:Show()
end

local LOCK_ICON = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK"

local function refreshLock()
    local lock = Tabs.lock
    if not lock then return end
    local open = Tabs.Unlocked()
    lock.icon:SetDesaturated(open)
    lock.icon:SetAlpha(open and 0.5 or 1)
    -- Locked, the padlock is lit: the icon alone is too dark to tell the two apart.
    lock.glow:SetShownCompat(not open)
end

local function lockTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(Tabs.Unlocked() and L["Side tabs unlocked"] or L["Side tabs locked"])
    GameTooltip:AddLine(Tabs.Unlocked() and L["Drag a side tab to move it. Click to lock them."]
        or L["Click to unlock the side tabs, to drag them into the order you like."], 1, 1, 1, true)
    GameTooltip:AddLine(L["Right-click: reset their order."], 1, 1, 1, true)
    GameTooltip:Show()
end

-- At the end of the row of buttons after the link button.
local function placeLock()
    local lock = Tabs.lock
    if not lock then
        if not (P.Frame.built and P.Details.SkinSquareButton and TradeSkillLinkButton) then return end
        lock = CreateFrame("Button", nil, P.Frame.craft)
        lock.icon = P.Details.SkinSquareButton(lock)
        lock.icon:SetTexture(LOCK_ICON)
        lock.icon:SetSize(16, 16)
        -- The padlock is drawn left of the texture's middle.
        lock.icon:ClearAllPoints()
        lock.icon:SetPoint("CENTER", lock, "CENTER", 2.25, -0.5)
        lock.glow = lock:CreateTexture(nil, "OVERLAY")
        lock.glow:SetTexture(LOCK_ICON)
        lock.glow:SetBlendMode("ADD")
        lock.glow:SetAlpha(0.7)
        lock.glow:SetAllPoints(lock.icon)
        lock:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        lock:SetScript("OnClick", function(self, button)
            local store = saved()
            if not store then return end
            if button == "RightButton" then
                store.order = nil
                Tabs.Rebuild()
            else
                store.unlocked = not store.unlocked or nil
                refreshLock()
            end
            lockTooltip(self)
        end)
        lock:SetScript("OnEnter", lockTooltip)
        lock:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
        Tabs.lock = lock
    end
    local header = P.Host and P.Host.regions.header
    lock:ClearAllPoints()
    if header and header:IsShown() then
        lock:SetPoint("LEFT", header, "RIGHT", 3, 0)
    else
        lock:SetPoint("LEFT", TradeSkillLinkButton, "RIGHT", 3, 0)
    end
    lock:SetFrameLevel(TradeSkillLinkButton:GetFrameLevel())
    refreshLock()
end

-- Layers as in LargeSideTabButtonTemplate; the border copy over the icon stands in for its mask.
local function newTab(i)
    local tab = CreateFrame("Button", nil, P.Frame.scaler)
    tab:SetSize(TAB_SIZE, TAB_SIZE)
    tab:SetID(i)
    tab:SetScale(tabScale())
    if i == 1 then
        tab:SetPoint("TOPLEFT", P.Frame.win, "TOPRIGHT", 0, FIRST_Y / tabScale())
    else
        tab:SetPoint("TOPLEFT", Tabs.buttons[i - 1], "BOTTOMLEFT", 0, -TAB_GAP)
    end
    centred(tab, "BACKGROUND", "sidetab")
    tab.icon = tab:CreateTexture(nil, "BORDER")
    tab.icon:SetSize(ICON_W, ICON_H)
    tab.icon:SetPoint("TOPLEFT", tab, "TOPLEFT", ICON_X, ICON_Y)
    pressIcon(tab, false)
    centred(tab, "ARTWORK", "sidetab-border")
    tab.selected = centred(tab, "OVERLAY", "sidetab-selected")
    tab.selected:Hide()
    centred(tab, "HIGHLIGHT", "sidetab-hover")
    -- The secure catcher above a tab takes the mouse, so it lights the tab through this copy.
    tab.hoverLock = centred(tab, "OVERLAY", "sidetab-hover")
    tab.hoverLock:Hide()
    tab:SetScript("OnClick", onClick)
    tab:SetScript("OnMouseDown", function(self, button) if button == "LeftButton" then pressIcon(self, true) end end)
    tab:SetScript("OnMouseUp", function(self) pressIcon(self, false) end)
    tab:RegisterForDrag("LeftButton")
    tab:SetScript("OnDragStart", function(self) Tabs.StartDrag(self) end)
    tab:SetScript("OnEnter", function(self)
        showTooltip(self)
        Catchers.ArmFor(self)
    end)
    tab:SetScript("OnLeave", hideTooltip)
    Tabs.buttons[i] = tab
    return tab
end

function Tabs.RefreshSelection()
    local page, Host = P.Frame.page, P.Host
    -- A selected tab of another addon (its view of the open profession) stands in for the profession's.
    local hostSelected = false
    for _, tab in ipairs(Tabs.buttons) do
        if tab:IsShown() and tab.host and Host.TabSelected(tab.host, page) then hostSelected = true end
    end
    for _, tab in ipairs(Tabs.buttons) do
        local selected = false
        if tab:IsShown() then
            if tab.host then
                selected = Host.TabSelected(tab.host, page)
            elseif not tab.prof then
                selected = page == "overview"
            else
                selected = page == "crafting" and not hostSelected and isCurrent(tab.prof)
            end
        end
        tab.selected:SetShownCompat(selected and true or false)
    end
end

-- Catchers cast the profession spell; the open profession's tab keeps its own click (back to its page).
function Tabs.Bind()
    if InCombatLockdown() then
        Tabs.pendingBind = true
        return
    end
    Tabs.pendingBind = false
    for i, tab in ipairs(Tabs.buttons) do
        local spell
        if tab:IsShown() then
            if tab.host then
                spell = P.Host.TabSpell(tab.host)
            elseif tab.prof and not isCurrent(tab.prof) then
                spell = tab.prof.craftSpell
            end
        end
        if spell then
            local host = tab.host
            Catchers.Bind(i, tab, spell, {
                onEnter = function() setHover(tab, true) end,
                onLeave = function() setHover(tab, false) end,
                onDown = function(_, button)
                    if button ~= "LeftButton" then return end
                    pressIcon(tab, true)
                    -- Before the cast, so what it opens can know why.
                    if host and host.onDown then pcall(host.onDown) end
                end,
                onUp = function() pressIcon(tab, false) end,
                onDrag = function()
                    pressIcon(tab, false)
                    Tabs.StartDrag(tab)
                end,
            })
        else
            Catchers.Unbind(i)
        end
    end
end

function Tabs.Rebuild()
    local list = Prof.Tabs(Prof.Discover())
    Tabs.list = list
    local Host = P.Host
    -- No Overview tab while another addon's page stands in for it.
    local entries = {}
    if Host.OverviewPage() == "overview" then
        entries[1] = { label = TRADE_SKILLS, icon = P.Frame.OVERVIEW_ICON }
    end
    local function addHostTabs(where)
        for _, spec in ipairs(Host.TabsAt(where)) do
            if #entries >= MAX_TABS then break end
            entries[#entries + 1] = { label = Host.TabLabel(spec), icon = Host.TabIcon(spec), host = spec }
        end
    end
    addHostTabs("overview")
    for _, prof in ipairs(list) do
        if #entries >= MAX_TABS then break end
        entries[#entries + 1] = { label = prof.craftSpell, icon = prof.craftIcon or prof.icon or Prof.IconFor(prof.entry), prof = prof }
    end
    addHostTabs("professions")
    for _, e in ipairs(entries) do e.key = keyOf(e) end
    entries = applyOrder(entries)
    if Tabs.dragging then endDrag(false) end
    Tabs.count = #entries
    for i, e in ipairs(entries) do
        local tab = Tabs.buttons[i] or newTab(i)
        tab.label, tab.prof, tab.host, tab.key = e.label, e.prof, e.host, e.key
        tab.icon:SetTexture(e.icon)
        tab:SetFrameLevel(P.Frame.TopLevel())
        tab:Show()
    end
    for i = #entries + 1, #Tabs.buttons do
        Tabs.buttons[i]:Hide()
        Tabs.buttons[i].prof, Tabs.buttons[i].host = nil, nil
        if not InCombatLockdown() then Catchers.Unbind(i) end
    end
    Tabs.ApplyScale()
    Tabs.RefreshSelection()
    Tabs.Bind()
    placeLock()
end

P.On("Show", function()
    if not P.Frame.built then return end
    Tabs.Rebuild()
end)

P.On("Hide", function()
    if not InCombatLockdown() then Catchers.HideAll() end
end)

P.On("ProfessionChanged", function()
    if not P.Frame.built or not TradeSkillFrame:IsShown() then return end
    Tabs.RefreshSelection()
    Tabs.Bind()
end)

P.On("Page", function()
    if Tabs.buttons[1] then Tabs.RefreshSelection() end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function()
    if Tabs.pendingBind and P.active and TradeSkillFrame and TradeSkillFrame:IsShown() then Tabs.Bind() end
end)
