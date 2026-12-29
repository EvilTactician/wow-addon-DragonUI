-- Run from the repository root with Lua 5.1: the loot roll list, with two or more of the same item.
-- The game's side works as the 3.3.5a client does: four rolls at a time, the fifth is only announced
-- once one closes, in the same moment.
local W, frames, now = {}, {}, 100
local meta
local function widget(name)
    local w = setmetatable({ name = name, shown = true, scripts = {}, events = {} }, meta)
    if name then _G[name] = w end
    frames[#frames + 1] = w
    return w
end
meta = { __index = function(_, k) return W[k] or (type(k) == "string" and k:match("^%u") and function() end) or nil end }
function W:HookScript(n, fn)
    local old = self.scripts[n]
    self.scripts[n] = function(...) if old then old(...) end fn(...) end
end
function W:SetScript(n, fn) self.scripts[n] = fn end
function W:RegisterEvent(e) self.events[e] = true end
function W:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function W:Hide() local was = self.shown; self.shown = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
function W:IsShown() return self.shown end
function W:GetParent() return self.parent end
function W:GetHeight() return 700 end
function W:GetWidth() return 1000 end
function W:GetLeft() return 0 end
function W:GetBottom() return 0 end
function W:GetStringHeight() return 10 end
function W:SetText(t) self.text = t end
function W:SetMinMaxValues(_, most) self.most = most end
function W:CreateTexture() return setmetatable({ scripts = {} }, meta) end
W.CreateFontString = W.CreateTexture
function CreateFrame(_, name, parent) local w = widget(name); w.parent = parent; return w end
function hooksecurefunc(name, fn)
    local old = _G[name]
    _G[name] = function(...) old(...); fn(...) end
end
UIParent = widget()
local tip = widget("GameTooltip")
function tip:SetText(t) self.lines = { t } end
function tip:AddLine(t) self.lines[#self.lines + 1] = t end

local function fire(event, ...)
    for i = 1, #frames do
        local f = frames[i]
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end
local function pass(seconds)
    for _ = 1, seconds * 10 do
        now = now + 0.1
        for i = 1, #frames do
            local f = frames[i]
            if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.1) end
        end
    end
end

-- The game's side: its windows, and the server's rolls.
local live, sent = {}, {}
local function link(item) return "|cffa335ee|Hitem:" .. item .. ":0:0:0:0:0:0:0:60|h[Item" .. item .. "]|h|r" end
function GetTime() return now end
function GetLootRollItemInfo(id) if live[id] then return "tex", "Item" .. live[id], 1, 4, 1, 1, 1, 1 end end
function GetLootRollItemLink(id) return live[id] and link(live[id]) end
function RollOnLoot(id, choice) sent[#sent + 1] = { id, choice } end
NUM_GROUP_LOOT_FRAMES = 4
for i = 1, 4 do
    local f = widget("GroupLootFrame" .. i)
    f.shown = false
    f:SetScript("OnShow", function(self) if not GetLootRollItemInfo(self.rollID) then self:Hide() end end)
    f:RegisterEvent("CANCEL_LOOT_ROLL")
    f:SetScript("OnEvent", function(self, _, id) if id == self.rollID then self:Hide() end end)
    widget("GroupLootFrame" .. i .. "Timer")
    for _, b in ipairs({ "RollButton", "GreedButton", "DisenchantButton", "PassButton" }) do widget("GroupLootFrame" .. i .. b) end
end
function GroupLootFrame_OpenNewFrame(id, time)
    for i = 1, 4 do
        local f = _G["GroupLootFrame" .. i]
        if not f:IsShown() then
            f.rollID, f.rollTime = id, time
            _G["GroupLootFrame" .. i .. "Timer"]:SetMinMaxValues(0, time)
            f:Show()
            return
        end
    end
end
local waiting, open = {}, 0
local function announce(id, seconds)
    open = open + 1
    GroupLootFrame_OpenNewFrame(id, seconds * 1000)
    fire("START_LOOT_ROLL", id, seconds * 1000)
end
local function start(id, item, seconds)
    live[id] = item
    if open < 4 then announce(id, seconds) else waiting[#waiting + 1] = { id, now + seconds } end
end
local function close(id)
    open = open - 1
    fire("CANCEL_LOOT_ROLL", id)
    local nxt = table.remove(waiting, 1)
    if nxt then announce(nxt[1], nxt[2] - now) end
end
local function window(id)
    for i = 1, 4 do
        local f = _G["GroupLootFrame" .. i]
        if f:IsShown() and f.rollID == id then return i end
    end
end
-- You choose: the game closes the roll, and the chat line follows.
local function choose(id, choice)
    RollOnLoot(id, choice)
    close(id)
    fire("CHAT_MSG_LOOT", "You passed on: " .. link(live[id]))
end

LOOT_ROLL_PASSED_SELF, LOOT_ROLL_ALL_PASSED = "You passed on: %s", "Everyone passed on: %s"
YOU, NEED, GREED, PASS, ROLL_DISENCHANT = "You", "Need", "Greed", "Pass", "Disenchant"
function UnitName() return "Me" end
function UnitClass() return "Rogue", "ROGUE" end
function GetItemQualityColor() return 1, 1, 1, "|cffffffff" end
function GetItemInfo(item) return "Item" .. item, link(item), 4, 60, 60, "Armor", "Cloth", 1, "INVTYPE_HEAD", "tex" end
function GetNumRaidMembers() return 0 end
function GetNumPartyMembers() return 0 end
function GetNumLootItems() return 0 end
function GetRaidRosterInfo() end
GameTooltip_Hide = function() end
SlashCmdList, RAID_CLASS_COLORS = {}, {}

local profile = { lootroll = {} }
local addon = { L = {}, db = { profile = profile } }
assert(loadfile("DragonUI/modules/lootroll_votes.lua"))("DragonUI", addon)

local function row(id)
    for _, f in ipairs(frames) do
        if f.parent == DragonUI_LootRollTracker and f.shown and f.roll and f.roll.id == id then return f.text.text end
    end
end
local function asks(id) return (row(id) or ""):find("choose here", 1, true) ~= nil end
local function passed(id) return (row(id) or ""):find("Pass|r: |cffffd100You", 1, true) ~= nil end
local function clear()
    for i = 1, 4 do _G["GroupLootFrame" .. i]:Hide() end
    waiting, open = {}, 0
    pass(200)
end

-- A result is for the roll you're done with, not for the one still open.
start(1, 102, 120)
start(2, 102, 120)
choose(2, 0)
assert(passed(2) and not passed(1), "your choice is for the roll you made it on")
fire("CHAT_MSG_LOOT", "Everyone passed on: " .. link(102))
assert(row(2):find("Everyone passed", 1, true) and not row(1):find("Everyone passed", 1, true), "and so is the result")

-- Every order of choosing for six rolls, three of them the same item.
local base, tried = 100, 0
local ITEMS = { 1, 2, 3, 2, 5, 2 }
local function play(done, order)
    if #order == 6 then tried = tried + 1; return done(order) end
    -- only what has a window can be chosen: found by playing it again up to here
    clear()
    base = base + 10
    for n, item in ipairs(ITEMS) do start(base + n, 300 + item, 120) end
    local left = { true, true, true, true, true, true }
    local function check(at)
        for k = 1, 6 do
            assert(passed(base + k) == not left[k], at .. ": whose choice " .. k)
            assert(not asks(base + k), at .. ": asking in the list " .. k)
        end
    end
    for _, n in ipairs(order) do
        choose(base + n, 0)
        left[n] = nil
        check(table.concat(order, ","))
    end
    local can = {}
    for k = 1, 6 do if left[k] and window(base + k) then can[#can + 1] = k end end
    assert(#can == math.min(4, 6 - #order), "windows for what's left")
    for _, k in ipairs(can) do
        local more = { unpack(order) }
        more[#more + 1] = k
        play(done, more)
    end
end
play(function(order)
    clear()
    base = base + 10
    for n, item in ipairs(ITEMS) do start(base + n, 300 + item, 120) end
    for _, n in ipairs(order) do choose(base + n, 0) end
    for k = 1, 6 do assert(passed(base + k) and not asks(base + k), table.concat(order, ",") .. ": all chosen, " .. k) end
end, {})
print("lootroll_test: ok, " .. tried .. " orders")
