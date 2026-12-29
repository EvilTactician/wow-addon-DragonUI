-- Run from the repository root with Lua 5.1.
-- Loads the real LibGroupTalents-1.0 and LibTalentQuery-1.0 against a faked party and inspect reply.
local frames, now = {}, 100
local function noop() end
function CreateFrame()
    local frame = { events = {}, scripts = {}, shown = true }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:UnregisterAllEvents() self.events = {} end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    frames[#frames + 1] = frame
    return frame
end
local function fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end

local hooks = {}
function hooksecurefunc(name, fn) hooks[name] = fn end
function GetTime() return now end
function GetLocale() return 'enUS' end
function GetFramerate() return 60 end
function geterrorhandler() return error end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
table.wipe = wipe
tinsert, tremove, format, strmatch, strsub = table.insert, table.remove, string.format, string.match, string.sub
function strsplit(sep, text)
    local out = {}
    for part in (text .. sep):gmatch('(.-)%' .. sep) do out[#out + 1] = part end
    return unpack(out)
end
UNKNOWN, TALENT_ACTIVATION_SPELLS = 'Unknown', { 63645, 63644 }
local SPELLS = { [63645] = 'Activate Primary Spec', [63644] = 'Activate Secondary Spec', [16929] = 'Thick Hide',
    [49182] = 'Blade Barrier', [49042] = 'Toughness', [55129] = 'Anticipation' }
function GetSpellInfo(id) return SPELLS[id] or 'Spell' .. id end
function LoadAddOn() end
function IsLoggedIn() return true end
function IsInInstance() return nil, 'none' end
function GetNumGlyphSockets() return 0 end
function GetUnspentTalentPoints() return 0 end
function GetNumTalentGroups() return 1 end
function GetActiveTalentGroup() return 1 end
local sent = 0
function SendAddonMessage() sent = sent + 1 end

-- The party: tree points as { first, second, third }, named talents on top.
local units, raid, combat, given = {}, 0, false, {}
local TREE1 = { DRUID = 'Balance', PRIEST = 'Discipline', ROGUE = 'Assassination', HUNTER = 'Beast Mastery',
    WARLOCK = 'Affliction', WARRIOR = 'Arms', DEATHKNIGHT = 'Blood', PALADIN = 'Holy', SHAMAN = 'Elemental', MAGE = 'Arcane' }
local NAMED = { DRUID = { { 2, 'Thick Hide' } },
    DEATHKNIGHT = { { 1, 'Blade Barrier' }, { 2, 'Toughness' }, { 3, 'Anticipation' } } }
local function resolve(unit)
    if units[unit] then return units[unit], unit end
    for token, info in pairs(units) do if info.name == unit then return info, token end end
end
local function info(unit) return (resolve(unit)) end
function UnitExists(unit) return info(unit) ~= nil end
function UnitGUID(unit) local u = unit and info(unit) return u and u.guid end
function UnitName(unit) local u = info(unit) return u and u.name end
function UnitClass(unit) local u = info(unit) if u then return u.class, u.class end end
function UnitLevel(unit) local u = info(unit) return u and u.level or 0 end
function UnitIsUnit(a, b) return UnitGUID(a) ~= nil and UnitGUID(a) == UnitGUID(b) end
function UnitIsPlayer() return true end
function UnitIsConnected(unit) return UnitExists(unit) end
function UnitIsVisible(unit) local u = info(unit) return u and not u.far end
function CheckInteractDistance(unit) return UnitIsVisible(unit) end
function CanInspect(unit) return UnitIsVisible(unit) end
function UnitCanAttack() return false end
function UnitInRaid() return nil end
function UnitInParty(unit) return UnitExists(unit) end
function GetNumRaidMembers() return raid end
function GetNumPartyMembers() local n = 0 for i = 1, 4 do if units['party' .. i] then n = n + 1 end end return n end
function InCombatLockdown() return combat end
function UnitGroupRolesAssigned(unit)
    local role = given[unit]
    return role == 'TANK', role == 'HEALER', role == 'DAMAGER'
end

-- What the client holds: the player's own talents, and the last inspect reply.
local reply, inspects, pending = nil, 0, false
local function subject(inspect) if inspect then return reply end return units.player end
function GetNumTalentTabs() return 3 end
function GetTalentTabInfo(tab, inspect)
    local u = subject(inspect)
    if not u then return nil end
    return tab == 1 and TREE1[u.class] or u.class .. tab, 'icon', u.points[tab], 'art'
end
function GetNumTalents() return 2 end
-- Talent 1 of a tree is the named one if it has one, talent 2 holds the rest (as a digit, like a rank).
function GetTalentInfo(tab, index, inspect)
    local u = subject(inspect)
    local name
    for _, entry in ipairs(NAMED[u.class] or {}) do if entry[1] == tab then name = entry[2] end end
    if index == 1 then return name or u.class .. tab .. 'a', 'i', 1, 1, u.talents and u.talents[name] or 0, 5 end
    return u.class .. tab .. 'b', 'i', 1, 2, u.points[tab], 9
end
function NotifyInspect(unit)
    inspects, pending = inspects + 1, true
    reply = info(unit)
    hooks.NotifyInspect(unit)
end

for _, file in ipairs({ 'LibStub/LibStub', 'CallbackHandler-1.0/CallbackHandler-1.0',
    'LibGroupTalents-1.0/LibTalentQuery-1.0', 'LibGroupTalents-1.0/LibGroupTalents-1.0' }) do
    assert(loadfile('DragonUI/libs/' .. file .. '.lua'))()
end

local config, timers = {}, {}
local addon = { compatibility = {}, db = { char = {} }, UF = { GetConfig = function() return config end } }
function addon:After(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end
assert(loadfile('DragonUI/modules/unitframes/party_roles.lua'))('DragonUI', addon)
local PR = addon.UF.PartyRoles
local painted = 0
PR.AddPainter(function() painted = painted + 1 end)

local function run(seconds)
    for _ = 1, seconds * 2 do
        now = now + 0.5
        for _, frame in ipairs(frames) do
            if frame.shown and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, 0.5) end
        end
        if pending then pending = false fire('INSPECT_TALENT_READY') end
        local due = timers
        timers = {}
        for _, timer in ipairs(due) do
            if timer.at <= now then timer.fn() else timers[#timers + 1] = timer end
        end
    end
end
local nextGuid = 0
local function member(class, points, level, talents)
    nextGuid = nextGuid + 1
    return { guid = 'G' .. nextGuid, name = 'Bot' .. nextGuid, class = class, points = points, level = level or 40, talents = talents }
end
local function party(...)
    for i = 1, 4 do units['party' .. i] = (select(i, ...)) end
    fire('PARTY_MEMBERS_CHANGED')
end
local function is(unit, want, why)
    local got = PR.Get(unit)
    assert(got == want, why .. ': expected ' .. tostring(want) .. ', got ' .. tostring(got))
end

units.player = member('ROGUE', { 0, 9, 0 })
units.player.name = 'Me'
fire('PLAYER_LOGIN')
fire('PLAYER_ENTERING_WORLD')
is('player', nil, 'no role alone')
run(60)
assert(inspects == 0, 'inspected while alone')

-- Damage-only classes never cost an inspect of ours, and there is nothing to look at again.
party(member('MAGE', { 5, 0, 0 }), member('HUNTER', { 5, 0, 0 }))
is('player', 'DAMAGER', 'rogue in a party')
is('party1', 'DAMAGER', 'mage at once')
is('party2', 'DAMAGER', 'hunter at once')
run(30)
local before = inspects
run(120)
assert(inspects == before, 'kept inspecting damage-only classes')
party()
is('player', nil, 'role gone with the party')

-- Every tree of the other classes.
local WANT = {
    WARRIOR = { 'DAMAGER', 'DAMAGER', 'TANK' }, PALADIN = { 'HEALER', 'TANK', 'DAMAGER' },
    PRIEST = { 'HEALER', 'HEALER', 'DAMAGER' }, SHAMAN = { 'DAMAGER', 'DAMAGER', 'HEALER' },
    DRUID = { 'DAMAGER', 'DAMAGER', 'HEALER' }, DEATHKNIGHT = { 'DAMAGER', 'DAMAGER', 'DAMAGER' },
}
for class, roles in pairs(WANT) do
    local list = {}
    for tree = 1, 3 do
        local points = { 1, 1, 1 }
        points[tree] = 9
        list[tree] = member(class, points, 60)
    end
    party(unpack(list))
    is('party1', nil, class .. ' before the inspect')
    run(12)
    for tree = 1, 3 do is('party' .. tree, roles[tree], class .. ' tree ' .. tree) end
    party()
end
party(member('DRUID', { 0, 9, 0 }, 40, { ['Thick Hide'] = 3 }), member('DEATHKNIGHT', { 0, 9, 0 }, 80, { Toughness = 5, Anticipation = 5 }),
    member('DEATHKNIGHT', { 9, 0, 0 }, 58, { ['Blade Barrier'] = 5 }), member('PALADIN', { 0, 0, 0 }, 9))
run(12)
is('party1', 'TANK', 'bear')
is('party2', 'TANK', 'frost tank')
is('party3', 'TANK', 'blood tank')
is('party4', nil, 'under level 10')
party()

-- A respec beside you: noticed by the slow re-check, not in combat.
local priest, warrior = member('PRIEST', { 0, 9, 0 }), member('WARRIOR', { 0, 0, 9 })
party(priest, warrior)
run(12)
is('party1', 'HEALER', 'holy priest')
before = inspects
run(60)
assert(inspects - before <= 7, 'more than one look every ten seconds: ' .. inspects - before)
combat = true
run(11)
before = inspects
priest.points = { 0, 0, 9 }
run(60)
assert(inspects == before, 'inspected in combat')
combat = false
painted = 0
run(32)
is('party1', 'DAMAGER', 'respecced to shadow')
is('party2', 'TANK', 'the other member kept theirs')
assert(painted > 0, 'the icons were not repainted')

-- The bot's own reply, or the bridge's, brings it forward.
priest.points = { 9, 0, 0 }
fire('CHAT_MSG_WHISPER', 'Picking disc pve', priest.name)
run(3)
is('party1', 'HEALER', 'after the whisper')
warrior.points = { 9, 0, 0 }
fire('CHAT_MSG_ADDON', 'MBOT', 'TALENT_SPEC_APPLY_RESULT~Bot', 'WHISPER', 'Me')
run(4)
is('party2', 'DAMAGER', 'after the bridge')
before = inspects
fire('CHAT_MSG_WHISPER', 'hello there', priest.name)
run(2)
assert(inspects - before <= 1, 'ordinary whispers cause inspects')

-- Dungeon Finder: its role first, a respec after it wins, and survives a reload; a new group resets it.
given.party1 = 'DAMAGER'
is('party1', 'DAMAGER', 'queued as damage in a healing spec')
run(40)
is('party1', 'DAMAGER', 'still the given role')
given.party2 = 'DAMAGER'
is('party2', 'DAMAGER', 'given role that matches')
warrior.points = { 0, 0, 9 }
run(40)
is('party2', 'TANK', 'respec overrules the given role')
fire('PLAYER_ENTERING_WORLD')
is('party2', 'TANK', 'and after a loading screen')
fire('LFG_PROPOSAL_SUCCEEDED')
is('party2', 'DAMAGER', 'a new dungeon group: given role again')
given = {}
is('party2', 'TANK', 'no given role: talents')

-- Option off and raids: the client's roles only, and no re-checks.
config.role_icons = false
is('party1', nil, 'off')
given.party1 = 'TANK'
is('party1', 'TANK', 'off, Dungeon Finder role kept')
given = {}
run(15)
before = inspects
run(60)
assert(inspects == before, 'inspected with the option off')
config.role_icons = true
PR.Refresh()
is('party1', 'HEALER', 'on again')
raid = 10
is('party1', nil, 'raid')
raid = 0

-- A /reload in a party styles the frames before the saved settings are in: no error, and nothing remembered.
local saved = addon.db
addon.db = { profile = {} }
assert(addon.UF.PartyRoles.Get('party1') == 'HEALER', 'role before the saved settings')
addon.db = saved
assert(addon.UF.PartyRoles.Get('party1') == 'HEALER', 'and after them')

-- The same roles and art for other addons.
assert(addon.API.GetPartyRole('party1') == 'HEALER', 'shared role')
UF_ICONS = { file = 'sheet', roles = { dragonui = { TANK = { 1, 2, 3, 4 } } } }
addon.UF.STATUS_ICONS = UF_ICONS
addon.UF.GetStatusIconStyle = function() return 'dragonui' end
local painted = {}
function painted:SetTexture(file) self.file = file end
function painted:SetTexCoord(...) self.coords = { ... } end
assert(addon.API.SetRoleIcon(painted, 'TANK') and painted.file == 'sheet' and painted.coords[4] == 4, 'shared role icon')
assert(not addon.API.SetRoleIcon(painted, nil), 'no role, no icon')

-- Members whose own library sends their talents are not looked at again.
for _, entry in pairs(LibStub('LibGroupTalents-1.0').roster) do entry.version = 65 end
run(15)
before = inspects
run(60)
assert(inspects == before, 'looked at members who send their talents')
party()
assert(next(addon.db.char.party_roles) == nil, 'roles kept after the party')

print('party roles: ok')
