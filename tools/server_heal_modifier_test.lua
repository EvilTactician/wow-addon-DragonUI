-- Run from the repository root with Lua 5.1:  lua5.1 tools/server_heal_modifier_test.lua [path to another LibHealComm-4.0.lua]
-- Loads the real LibServerHealModifier-1.0 and LibHealComm-4.0 as a healer, casts heals and compares what is
-- predicted and sent with and without the server's healing adjustment.
local HEALCOMM = arg and arg[1] or 'DragonUI/libs/LibHealComm-4.0/LibHealComm-4.0.lua'
local function noop() end

strsplit = function(sep, s, limit)
    local out, from = {}, 1
    while true do
        local at = (not limit or #out < limit - 1) and s:find(sep, from, true)
        if not at then out[#out + 1] = s:sub(from) break end
        out[#out + 1] = s:sub(from, at - 1)
        from = at + 1
    end
    return unpack(out)
end
string.split = strsplit
format, strmatch, strsub, gsub, strlen, strlower, strfind, strtrim = string.format, string.match, string.sub, string.gsub, string.len,
    string.lower, string.find, function(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end
tinsert, tremove, tconcat, floor, ceil, max, min = table.insert, table.remove, table.concat, math.floor, math.ceil, math.max, math.min
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
table.wipe = wipe
bit = {}
local function bitop(f) return function(a, b) a, b = a or 0, b or 0 local r, p = 0, 1 while a > 0 or b > 0 do if f(a % 2, b % 2) then r = r + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2 end return r end end
bit.band, bit.bor = bitop(function(a, b) return a + b == 2 end), bitop(function(a, b) return a + b > 0 end)
function geterrorhandler() return error end

local function run(class, level, answer)
    for _, name in ipairs({ 'LibStub', 'ChatThrottleLib' }) do _G[name] = nil end
    local frames, sent = {}, {}
    local units = { player = { '0x0000000000000001', level, true }, target = { '0x0000000000000002', 40, true }, focus = { '0xF130000000000009', 60, false } }
    function CreateFrame()
        local f = setmetatable({ events = {}, scripts = {} }, { __index = function(_, k) return k:find('^%u') and noop or nil end })
        function f:RegisterEvent(e) self.events[e] = true end
        function f:UnregisterEvent(e) self.events[e] = nil end
        function f:UnregisterAllEvents() self.events = {} end
        function f:SetScript(k, fn) self.scripts[k] = fn end
        function f:GetScript(k) return self.scripts[k] end
        function f:GetSpell() return 'Flash Heal', 'Rank 1', 2061 end -- the library reads its spellbook through a tooltip
        frames[#frames + 1] = f
        return f
    end
    local function fire(event, ...)
        for i = 1, #frames do
            local f = frames[i]
            if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
        end
    end
    local names = { [2061] = 'Flash Heal', [139] = 'Renew', [774] = 'Rejuvenation', [5185] = 'Healing Touch', [746] = 'First Aid',
        [33763] = 'Lifebloom', [48438] = 'Wild Growth' }
    function GetSpellInfo(id)
        if type(id) ~= 'number' then return id end
        return names[id] or 'Spell ' .. id, 'Rank 1', 'icon', 0, false, 0, 1500, 0, 40
    end
    function UnitGUID(u) u = u == 'Friend' and 'target' or u return units[u] and units[u][1] end
    function UnitLevel(u) return units[u] and units[u][2] or 0 end
    function UnitIsPlayer(u) return units[u] and units[u][3] end
    function UnitPlayerControlled(u) return units[u] and units[u][3] end
    function UnitExists(u) return units[u] ~= nil end
    function UnitName(u) return u == 'player' and 'Me' or u == 'target' and 'Friend' or u == 'focus' and 'Guard' or nil end
    function UnitClass() return class, class end
    UnitIsUnit = function(a, b) return a == b end
    UnitIsCharmed, UnitAura, UnitBuff, UnitDebuff, UnitIsVisible, UnitCanAssist, UnitIsFriend, UnitCreatureFamily = noop, noop, noop, noop,
        function() return true end, function() return true end, function() return true end, noop
    UnitInRange = function() return true end
    UnitHasVehicleUI = noop
    UnitFactionGroup = function() return 'Horde' end
    UnitIsPVP = noop
    UnitCastingInfo = function() return 'x', '', '', '', 0, 1500 end
    UnitChannelInfo = UnitCastingInfo
    GetNumRaidMembers, GetNumPartyMembers = function() return 0 end, function() return 1 end
    GetNumTalentTabs, GetNumTalents, GetTalentInfo = function() return 0 end, function() return 0 end, noop
    GetNumGlyphSockets, GetGlyphSocketInfo = function() return 0 end, noop
    GetSpellBonusHealing, GetInventoryItemLink, GetInventoryItemID, IsEquippedItem = function() return 100 end, noop, noop, noop
    GetTime, GetLocale, GetZonePVPInfo = function() return 1 end, function() return 'enUS' end, noop
    IsInInstance, IsLoggedIn, hooksecurefunc = function() return false, 'none' end, noop, noop
    GetBuildInfo, GetRealmName = function() return '3.3.5', '12340', '', 30300 end, function() return 'x' end
    GetFramerate, GetRaidRosterInfo, GetSpellLink, IsSpellKnown, GetItemInfo = function() return 60 end, noop, noop, noop, noop
    GetNumSpellTabs, GetSpellTabInfo, GetSpellName = function() return 1 end, function() return '', '', 0, 1 end,
        function() return 'Flash Heal', 'Rank 1' end
    IsInRaid, IsInGroup, GetUnitName = function() return false end, function() return true end, UnitName
    MAX_RAID_MEMBERS, MAX_PARTY_MEMBERS, COMBATLOG_OBJECT_AFFILIATION_MINE = 40, 4, 1
    ERR_NOT_IN_RAID = 'x'
    SlashCmdList, GetAddOnMetadata = {}, noop
    GetAccountExpansionLevel, MAX_PLAYER_LEVEL, BOOKTYPE_SPELL = function() return 2 end, 80, 'spell'
    GetSpellCritChance, GetInventorySlotInfo, CheckInteractDistance = function() return 0 end, function() return 1 end, noop
    InCombatLockdown, SpellIsTargeting, UnitInRaid, UnitInParty = noop, noop, noop, noop
    function SendAddonMessage(prefix, message, channel)
        sent[#sent + 1] = { prefix, message, channel }
        if answer and message == 'MODIFIER:1' then
            fire('CHAT_MSG_ADDON', 'IRFBH', 'MOD:1:0.1000:0', 'WHISPER', 'Stranger')
            fire('CHAT_MSG_ADDON', 'IRFBH', answer, 'WHISPER', 'Me')
        end
    end
    ChatThrottleLib = { SendAddonMessage = function(_, _, prefix, message) sent[#sent + 1] = { prefix, message } end }
    assert(loadfile('DragonUI/libs/LibStub/LibStub.lua'))()
    assert(loadfile('DragonUI/libs/CallbackHandler-1.0/CallbackHandler-1.0.lua'))()
    assert(loadfile('DragonUI/libs/LibServerHealModifier-1.0/LibServerHealModifier-1.0.lua'))()
    assert(loadfile(HEALCOMM))()
    fire('PLAYER_LOGIN')
    fire('PLAYER_ENTERING_WORLD')
    return { lib = LibStub('LibHealComm-4.0'), mod = LibStub('LibServerHealModifier-1.0'), fire = fire, sent = sent, frames = frames, units = units, names = names }
end

local function same(got, want, what)
    assert(got == want, what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want))
end

-- The adjustment itself.
local v = run('PRIEST', 45, 'MOD:1:0.5000:1')
local asked = 0
for _, m in ipairs(v.sent) do if m[2] == 'MODIFIER:1' then asked = asked + 1 end end
same(asked, 1, 'asks once')
v.fire('PLAYER_ENTERING_WORLD')
same(v.mod.factor, 0.5, 'takes the server\'s answer, not a stranger\'s')
same(v.mod:GetPeriodicModifier(), 0.65, 'level 45 heals at 65%')
same(v.mod:GetDirectModifier('0x0000000000000002'), 0.7, 'a direct heal goes by the target: level 40 is 70%')
same(v.mod:GetDirectModifier('0xF130000000000009'), 1, 'creatures get the full heal')
same(v.mod:GetDirectModifier('0x0000000000000007'), 0.65, 'someone out of sight counts as your level')
v.units.player[2] = 10
same(v.mod:GetPeriodicModifier(), 1, 'nothing up to level 10')
v.units.player[2] = 60
same(v.mod:GetPeriodicModifier(), 0.5, 'all of it at 60')
v.fire('CHAT_MSG_ADDON', 'IRFBH', 'MOD:1:0.6000:0', 'WHISPER', 'Me')
v.units.player[2] = 61
same(v.mod:GetPeriodicModifier(), 0.6, 'flat once the Dark Portal is open')
v.fire('CHAT_MSG_ADDON', 'IRFBH', 'MOD:1:1.0000:0', 'WHISPER', 'Me')
same(v.mod:GetDirectModifier('0x0000000000000002'), 1, 'full heals again after TBC')
same(run('PRIEST', 45).mod:GetPeriodicModifier(), 1, 'no module, no change')

-- Real casts through LibHealComm: what your own frames show, and what the others are sent.
local function amountSent(session, kind)
    for i = #session.sent, 1, -1 do
        local prefix, message = unpack(session.sent[i])
        if prefix == 'LHC40' and message:sub(1, #kind + 1) == kind .. ':' then
            return (select(4, strsplit(':', message)))
        end
    end
end
local function grouped(class, answer)
    local session = run(class, 45, answer)
    session.fire('PARTY_MEMBERS_CHANGED')
    session.fire('PLAYER_TARGET_CHANGED')
    session.lib.guidToUnit['0x0000000000000002'] = 'target'
    return session
end
local function flashHeal(answer)
    local s = grouped('PRIEST', answer)
    s.fire('UNIT_SPELLCAST_SENT', 'player', 'Flash Heal', 'Rank 1', 'Friend')
    s.fire('UNIT_SPELLCAST_START', 'player', 'Flash Heal', 'Rank 1', 7)
    local shown = s.lib:GetHealAmount('0x0000000000000002', s.lib.DIRECT_HEALS)
    return tonumber(amountSent(s, 'D')), shown
end
local function hot(class, id, kind, answer)
    local s = grouped(class, answer)
    s.fire('COMBAT_LOG_EVENT_UNFILTERED', 1, 'SPELL_AURA_APPLIED', '0x0000000000000001', 'Me', 1, '0x0000000000000002', 'Friend', 1,
        id, s.names[id], 2, 'BUFF')
    -- Older versions collect a multi-target heal for a moment before sending it.
    for i = 1, #s.frames do
        local update = s.frames[i].scripts.OnUpdate
        if update then update(s.frames[i], 10) end
    end
    return amountSent(s, kind)
end
local function near(got, want, what)
    assert(got and math.abs(got - want) <= 1, what .. ': got ' .. tostring(got) .. ', want about ' .. want)
end

local full, fullShown = flashHeal()
assert(full and full > 50, 'a Flash Heal was predicted: ' .. tostring(full))
local sentCut, shownCut = flashHeal('MOD:1:0.5000:1')
near(sentCut, full * 0.7, 'the others are sent the cut Flash Heal')
near(shownCut, fullShown * 0.7, 'your own frames show it')

near(tonumber(hot('PRIEST', 139, 'H', 'MOD:1:0.5000:1')), tonumber(hot('PRIEST', 139, 'H')) * 0.65, 'Renew goes by your own level')

local wildFull, wildCut = { strsplit('@', hot('DRUID', 48438, 'VH')) }, { strsplit('@', hot('DRUID', 48438, 'VH', 'MOD:1:0.5000:1')) }
assert(#wildFull == 7 and #wildCut == 7, 'Wild Growth has seven ticks')
for i = 1, 7 do near(tonumber(wildCut[i]), tonumber(wildFull[i]) * 0.65, 'Wild Growth tick ' .. i) end

local session = grouped('PRIEST', 'MOD:1:0.5000:1')
session.fire('CHAT_MSG_ADDON', 'LHC40', 'D:1.500:2061:300:\255\255\255\255\255\255\255\1', 'PARTY', 'Friend')
local others = session.lib:GetHealAmount('0x0000000000000001', session.lib.DIRECT_HEALS)
if others then same(others, 300, 'heals from others arrive corrected and are not cut again') end

print('server heal modifier: ok (Flash Heal ' .. full .. ' -> ' .. sentCut .. (others and ', received 300 stays 300' or '') .. ')')
