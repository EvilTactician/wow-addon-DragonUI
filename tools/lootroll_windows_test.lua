-- Run from the repository root with Lua 5.1: rolls beyond the game's four windows get one once it's free.
-- With mod-playerbot-epgp's addon folder as an argument, its bid list and button tooltips are checked too.
local EPGP_DIR = arg[1]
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
local function start(id, item, seconds)
    live[id] = item
    GroupLootFrame_OpenNewFrame(id, seconds * 1000)
    fire("START_LOOT_ROLL", id, seconds * 1000)
end
local function window(id)
    for i = 1, 4 do
        local f = _G["GroupLootFrame" .. i]
        if f:IsShown() and f.rollID == id then return i end
    end
end
-- You choose: the game closes the roll, and the chat line follows.
local function choose(id, choice, silent)
    RollOnLoot(id, choice)
    fire("CANCEL_LOOT_ROLL", id)
    if not silent then fire("CHAT_MSG_LOOT", "You passed on: " .. link(live[id])) end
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
if EPGP_DIR then
    PlayerbotEPGPDB = {}
    PlayerbotEPGP = { handlers = {}, connected = true, OFFSPEC = 2, Ask = function() end, ColoredName = function(n) return n end }
    function strsplit(sep, s) local out = {} for part in (s .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = part end return unpack(out) end
    function strtrim(s) return s end
    assert(loadfile(EPGP_DIR .. "/Rolls.lua"))("PlayerbotEPGP", {})
end

-- Six at once: four windows, two waiting.
for id = 1, 6 do start(id, 100 + id, 120) end
assert(window(4) and not window(5) and not window(6), "the game has four windows")
pass(10)
assert(not window(5), "nothing opens while the four are in use")

-- One frees up: the oldest waiting roll takes its place, after the pause, with the time it started with.
choose(1, 0)
pass(0.8)
assert(not window(5), "a second click must not land on the next item")
pass(0.4)
assert(window(5) == 1, "the oldest waiting roll takes the free window")
assert(GroupLootFrame1Timer.most == 120000, "the time bar runs from the roll's own time")
assert(not window(6), "one window, one roll")
assert(#sent == 1, "opening a window chooses nothing")

-- Clicking through several: the pause starts again with each.
choose(2, 0) pass(0.6)
choose(3, 0) pass(0.6)
assert(not window(6), "still clicking")
pass(0.6)
assert(window(6), "then it opens")

-- Chosen from the list's own buttons, before the chat line is in: no window.
start(7, 107, 120)
start(8, 108, 120)
assert(window(7) and not window(8), "full again")
RollOnLoot(8, 1)
choose(4, 0)
pass(2)
assert(not window(8), "a roll you chose for gets no window")

-- A roll that ended meanwhile, and one that ran out: no window.
start(9, 109, 120)
start(10, 110, 120)
start(11, 111, 5)
assert(window(9) and not window(10) and not window(11), "full again")
pass(6)
live[10] = nil
choose(9, 0)
pass(2)
for i = 1, 4 do assert(_G["GroupLootFrame" .. i].rollID ~= 10 and _G["GroupLootFrame" .. i].rollID ~= 11, "a roll that's over") end

-- A new roll may take the free window first; the waiting one then waits for the next.
start(12, 112, 120)
start(13, 113, 120)
choose(12, 0)
start(14, 114, 120)
pass(2)
assert(window(14) and not window(13), "the game's own comes first")
choose(14, 0)
pass(2)
assert(window(13), "then the one that waited")

-- The list switched off: as the game does it.
start(15, 115, 120)
profile.lootroll.voteTracker = false
choose(13, 0)
pass(2)
assert(not window(15), "off")
profile.lootroll.voteTracker = nil

-- Two of the same item: your choice counts for the roll you made it on, whichever closes first.
local function clear()
    for id in pairs(live) do live[id] = nil end
    for i = 1, 4 do _G["GroupLootFrame" .. i]:Hide() end
    pass(200)
end
local function row(id)
    for _, f in ipairs(frames) do
        if f.parent == DragonUI_LootRollTracker and f.shown and f.roll and f.roll.id == id then return f.text.text end
    end
end
local function asks(id) return (row(id) or ""):find("choose here", 1, true) ~= nil end
local function passed(id) return (row(id) or ""):find("Pass|r: |cffffd100You", 1, true) ~= nil end
clear()
for n, item in ipairs({ 1, 2, 3, 2, 5, 2 }) do start(30 + n, 300 + item, 120) end
assert(asks(35) and asks(36) and not asks(34), "the two without a window ask in the list at once")
choose(34, 0)
assert(passed(34) and not passed(32) and not asks(34), "the newer of the pair in a window")
pass(1.5)
assert(window(35) and not asks(35), "a roll given a window no longer asks in the list")
choose(36, 0)
assert(passed(36) and not passed(32) and not asks(36), "one of them from the list")
fire("CHAT_MSG_LOOT", "Everyone passed on: " .. link(302))
assert(row(34):find("Everyone passed", 1, true) and not row(32):find("Everyone passed", 1, true), "a result is for the one you're done with")
choose(32, 0)
assert(passed(32), "and the last one")
pass(5)
for id = 31, 36 do assert(not asks(id), "nothing left asking: " .. id) end
-- Every order of closing six rolls, three of them the same item.
local function orders(list, at, done)
    if at > #list then return done(list) end
    for i = at, #list do
        list[at], list[i] = list[i], list[at]
        orders(list, at + 1, done)
        list[at], list[i] = list[i], list[at]
    end
end
local base, tried = 100, 0
orders({ 1, 2, 3, 4, 5, 6 }, 1, function(order)
    clear()
    base, tried = base + 10, tried + 1
    for n, item in ipairs({ 1, 2, 3, 2, 5, 2 }) do start(base + n, 300 + item, 120) end
    local left = { true, true, true, true, true, true }
    for step, n in ipairs(order) do
        choose(base + n, 0)
        left[n] = nil
        if step % 2 == 0 then pass(1.5) end
        for k = 1, 6 do
            local id = base + k
            assert(passed(id) == not left[k], table.concat(order, ",") .. ": whose choice " .. k)
            assert(asks(id) == (left[k] and not window(id) or false), table.concat(order, ",") .. ": asking " .. k)
        end
    end
end)
assert(tried == 720)

if EPGP_DIR then
    clear()
    local E = PlayerbotEPGP.handlers
    for id = 21, 26 do
        start(id, 200 + id, 180)
        E.ROLL((id .. ":%d:0:O:180:69:17:1:1:Me::0:4.45:4.45"):format(200 + id))
        E.BEND(id .. ":0")
    end
    assert(window(24) and not window(25), "EPGP: four windows")
    choose(21, 0)
    pass(1.5)
    local at = window(25)
    assert(at, "EPGP: the fifth gets a window")
    assert(PlayerbotEPGP.rolls[21] and PlayerbotEPGP.rolls[25] and not PlayerbotEPGP.rolls[25].chosen, "EPGP: both stay on its list, nothing chosen for the fifth")
    _G["GroupLootFrame" .. at .. "RollButton"].scripts.OnEnter(_G["GroupLootFrame" .. at .. "RollButton"])
    assert(tip.lines[1] == "Need: main spec" and tip.lines[3]:find("Your priority: 4.45", 1, true), "EPGP: its button explains the bid")
    print("lootroll_windows_test with EPGP: ok")
end
print("lootroll_windows_test: ok")
