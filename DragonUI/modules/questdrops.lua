-- Licensed under the MIT License; see LICENSE.
local addon = select(2, ...)

-- =============================================================================
-- QUEST DROP CHANCES ON CREATURE TOOLTIPS
-- With the Journal addon (Journal.API 4) on a realm whose mod-forever-journal works out quest
-- drops, a creature's tooltip shows the chance one kill drops each item your quests still need:
-- added to the realm's own "- Item: 7/12" line, or as a line of its own under the quest's title
-- for items the realm doesn't list there (ordinary drops such as Un'Goro Soil).
-- Journal asks the realm once per creature per session, and only while a quest in the log still
-- needs an item; nothing is asked while this is off. Setting: modules.questdrops.enabled (on).
-- =============================================================================

local format, floor = string.format, math.floor

local function IsEnabled()
    return addon:IsModuleEnabled("questdrops")
end

local function JournalReady()
    return Journal and (Journal.API or 0) >= 4 and Journal.CreatureQuestDrops
end

-- 3.3.5 creature GUIDs: "0xF130" (or F150 for vehicles), then the entry in 6 hex digits.
local function CreatureEntry(guid)
    if type(guid) ~= "string" then return nil end
    local high = guid:sub(3, 6):upper()
    if high ~= "F130" and high ~= "F150" then return nil end
    return tonumber(guid:sub(7, 12), 16)
end

-- Item objectives still open in the quest log: [item name] = { title, have, need }.
local needed, neededDirty = {}, true

local function RebuildNeeded()
    wipe(needed)
    for i = 1, GetNumQuestLogEntries() do
        local title, _, _, _, isHeader, _, isComplete = GetQuestLogTitle(i)
        if title and not isHeader and not isComplete then
            for o = 1, GetNumQuestLeaderBoards(i) do
                local desc, objType, finished = GetQuestLogLeaderBoard(o, i)
                if objType == "item" and not finished and desc then
                    local name, have, need = desc:match("^(.-):%s*(%d+)%s*/%s*(%d+)")
                    if name and name ~= "" and not needed[name] then
                        needed[name] = { title = title, have = have, need = need }
                    end
                end
            end
        end
    end
    neededDirty = false
end

local function ChanceText(drop)
    local c = drop.chance
    local text
    if c >= 99.5 then
        text = "100%"
    elseif c >= 10 then
        text = format("%d%%", floor(c + 0.5))
    elseif c >= 1 then
        text = format("%.1f%%", c)
    else
        text = format("%.2f%%", c)
    end
    -- Extra drop conditions: the chance only holds when they're met.
    if drop.conditional then text = text .. "?" end
    return "|cffb0b0b0(" .. text .. ")|r"
end

-- The tooltip line with this objective (the realm's "- Item: 7/12"), or nil.
local function FindObjectiveLine(tip, name)
    local tipName = tip:GetName()
    for i = 2, tip:NumLines() do
        local fs = _G[tipName .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if text and text:find(name .. ":", 1, true) and text:find("%d+%s*/%s*%d+") then
            return fs, text
        end
    end
end

local function HasLine(tip, wanted)
    local tipName = tip:GetName()
    for i = 2, tip:NumLines() do
        local fs = _G[tipName .. "TextLeft" .. i]
        if fs and fs:GetText() == wanted then return true end
    end
    return false
end

local waitingFor   -- the creature whose answer the shown tooltip waits for

local function AddChances(tip)
    if not IsEnabled() or not JournalReady() then return end
    local _, unit = tip:GetUnit()
    if not unit or UnitIsPlayer(unit) then return end
    local entry = CreatureEntry(UnitGUID(unit))
    if not entry then return end
    if neededDirty then RebuildNeeded() end
    if not next(needed) then return end

    local drops = Journal.CreatureQuestDrops(entry)
    if not drops then
        waitingFor = entry
        return
    end

    local changed = false
    for _, drop in ipairs(drops) do
        local objective = needed[drop.name]
        if objective then
            local fs, text = FindObjectiveLine(tip, drop.name)
            if fs then
                if not text:find("|cffb0b0b0(", 1, true) then
                    fs:SetText(text .. " " .. ChanceText(drop))
                    changed = true
                end
            else
                if not HasLine(tip, objective.title) then
                    tip:AddLine(objective.title, 1, 0.82, 0)
                end
                tip:AddLine(format(" - %s: %s/%s %s", drop.name, objective.have, objective.need, ChanceText(drop)), 1, 1, 1)
                changed = true
            end
        end
    end
    if changed then tip:Show() end
end

-- An answer for the creature still under the mouse: build its tooltip again with the chances.
local function OnAnswer(entry)
    if entry ~= waitingFor then return end
    waitingFor = nil
    if not GameTooltip:IsShown() then return end
    local _, unit = GameTooltip:GetUnit()
    if unit and CreatureEntry(UnitGUID(unit)) == entry then
        GameTooltip:SetUnit(unit)
    end
end

local registered = false
GameTooltip:HookScript("OnTooltipSetUnit", function(self)
    -- Journal loads after DragonUI (its OptionalDeps), so it's looked for on the first tooltip.
    if not registered and JournalReady() and Journal.OnCreatureQuestDrops then
        registered = true
        Journal.OnCreatureQuestDrops(OnAnswer)
    end
    AddChances(self)
end)

local events = CreateFrame("Frame")
events:RegisterEvent("QUEST_LOG_UPDATE")
events:SetScript("OnEvent", function()
    neededDirty = true
end)
