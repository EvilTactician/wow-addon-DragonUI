-- Licensed under the MIT License; see LICENSE.

-- Party roles: tank, healer or damage for the role icons in any party. The Dungeon Finder's own roles come
-- first; without one the role comes from the class or the talents (LibGroupTalents, one copy shared by every
-- addon that ships it, so members are inspected once for all of them). Party only: raids keep the client's roles.

local addon = select(2, ...)
if addon.compatibility.shadowUFRuns then return end -- Shadowed Unit Frames runs them (compatibility.lua)
local UF = addon.UF

local PR = {}
UF.PartyRoles = PR

local UnitClass, UnitGUID, UnitLevel, UnitName = UnitClass, UnitGUID, UnitLevel, UnitName
local UnitGroupRolesAssigned = UnitGroupRolesAssigned
local GetNumPartyMembers, GetNumRaidMembers = GetNumPartyMembers, GetNumRaidMembers

local Talents = LibStub("LibGroupTalents-1.0", true)

local PARTY_UNITS = { "party1", "party2", "party3", "party4" }
local ALWAYS_DAMAGE = { MAGE = true, WARLOCK = true, ROGUE = true, HUNTER = true }
local FIRST_TALENT_LEVEL = 10

-- The role of each talent tree; druids' second tree and death knights are told apart below.
local TREE_ROLES = {
    WARRIOR = { "DAMAGER", "DAMAGER", "TANK" },
    PALADIN = { "HEALER", "TANK", "DAMAGER" },
    PRIEST = { "HEALER", "HEALER", "DAMAGER" },
    SHAMAN = { "DAMAGER", "DAMAGER", "HEALER" },
    DRUID = { "DAMAGER", "DAMAGER", "HEALER" },
    DEATHKNIGHT = { "DAMAGER", "DAMAGER", "DAMAGER" },
}

-- Talents are looked up by their localized name.
local THICK_HIDE = GetSpellInfo(16929)
local THICK_HIDE_RANKS = 3
local BLADE_BARRIER = GetSpellInfo(49182)
local TOUGHNESS = GetSpellInfo(49042)
local ANTICIPATION = GetSpellInfo(55129)

-- A bot answers a talent command with one of these, in the chat it was asked in; only the asker sees it.
local BOT_RESPEC_REPLIES = { "^Picking ", "^Applying ", "^Active %a+ talent", "^Auto pick talents" }
-- MultiBot's bridge answers the asker's addon instead.
local BRIDGE_PREFIX = "MBOT"

-- Nothing tells the rest of the party that someone respecced beside them, so one member is looked at again
-- every RECHECK_INTERVAL seconds, out of combat.
local RECHECK_INTERVAL = 10

-- ============================================================================
-- ROLES
-- ============================================================================

local function InParty()
    return GetNumPartyMembers() > 0 and GetNumRaidMembers() == 0
end

local function IsOn()
    return Talents ~= nil and UF.GetConfig("party").role_icons ~= false
end

local function TalentRole(guid, class)
    local _, first, second, third = Talents:GetGUIDTalentSpec(guid)
    if not first or first + second + third == 0 then return nil end

    local tree, most = 1, first
    if second > most then tree, most = 2, second end
    if third > most then tree = 3 end

    if class == "DRUID" and tree == 2 then
        -- The talent playerbots tell a bear from a cat by, within reach long before the deep tanking ones.
        return (Talents:GUIDHasTalent(guid, THICK_HIDE) or 0) >= THICK_HIDE_RANKS and "TANK" or "DAMAGER"
    elseif class == "DEATHKNIGHT" then
        -- Any tree can tank: two of the three tanking talents, or Blood with its own.
        local barrier = Talents:GUIDHasTalent(guid, BLADE_BARRIER)
        local count = (barrier and 1 or 0) + (Talents:GUIDHasTalent(guid, TOUGHNESS) and 1 or 0)
            + (Talents:GUIDHasTalent(guid, ANTICIPATION) and 1 or 0)
        return (count >= 2 or (tree == 1 and barrier)) and "TANK" or "DAMAGER"
    end
    return TREE_ROLES[class] and TREE_ROLES[class][tree]
end

local function OwnRole(unit, guid)
    local _, class = UnitClass(unit)
    if ALWAYS_DAMAGE[class] then return "DAMAGER" end
    if not class or (UnitLevel(unit) or 0) < FIRST_TALENT_LEVEL then return nil end
    return TalentRole(guid, class)
end

-- guid -> { given = the Dungeon Finder's role, own = their own role when it was given }; saved per character,
-- so a respec before a reload still counts after it. nil until the saved settings are in: after a /reload in a
-- party the frames are already styled before that, and painted again once they are.
local function Assigned()
    local char = addon.db and addon.db.char
    if not char then return nil end
    char.party_roles = char.party_roles or {}
    return char.party_roles
end

-- "TANK", "HEALER", "DAMAGER" or nil for "player" and "party1-4".
function PR.Get(unit)
    local isTank, isHealer, isDamage = UnitGroupRolesAssigned(unit)
    local given = (isTank and "TANK") or (isHealer and "HEALER") or (isDamage and "DAMAGER") or nil
    if not InParty() or not IsOn() then return given end

    local guid = UnitGUID(unit)
    if not guid then return given end
    local own, assigned = OwnRole(unit, guid), Assigned()
    if not assigned then return given or own end
    if not given then
        assigned[guid] = nil
        return own
    end

    -- The server keeps the given roles until the party breaks up, long after the dungeon, so a respec to
    -- another role overrules them.
    local record = assigned[guid]
    if not record or record.given ~= given then
        record = { given = given }
        assigned[guid] = record
    end
    record.own = record.own or own
    return own and own ~= record.own and own or given
end

-- ============================================================================
-- FOR OTHER ADDONS (DragonUI.API, see modules/talents/api.lua)
-- ============================================================================

addon.API = addon.API or {}

-- "TANK", "HEALER", "DAMAGER" or nil for "player" and "party1-4": what the party frames show.
function addon.API.GetPartyRole(unit)
    return PR.Get(unit)
end

-- Dresses a texture as a role's icon, in the art the party frames use. True when it's done.
function addon.API.SetRoleIcon(texture, role)
    local icons = UF.STATUS_ICONS and UF.STATUS_ICONS.roles[UF.GetStatusIconStyle()]
    local coords = icons and icons[role]
    if not coords then return false end
    texture:SetTexture(UF.STATUS_ICONS.file)
    texture:SetTexCoord(unpack(coords))
    return true
end

-- ============================================================================
-- REPAINTING
-- ============================================================================

local painters = {}

-- The player and party frames each hand over the function that paints their role icons.
function PR.AddPainter(painter)
    painters[#painters + 1] = painter
end

local function Repaint()
    for i = 1, #painters do painters[i]() end
end

-- ============================================================================
-- RESPECS
-- ============================================================================

local function CanChangeRole(unit)
    local _, class = UnitClass(unit)
    return class and not ALWAYS_DAMAGE[class] and UnitLevel(unit) >= FIRST_TALENT_LEVEL
end

-- A member whose own addons run the library sends their talents whenever they change.
local function SendsTalents(unit)
    local entry = Talents.roster and Talents.roster[UnitGUID(unit)]
    return entry and entry.version ~= nil
end

local function InspectOpen()
    return InspectFrame and InspectFrame:IsShown()
end

local lastChecked = 0
local rechecking = false

local function RecheckNext()
    if not InParty() or not IsOn() then
        rechecking = false
        return
    end

    local anyone = false
    local busy = InCombatLockdown() or InspectOpen()
    for step = 1, #PARTY_UNITS do
        local index = (lastChecked + step - 1) % #PARTY_UNITS + 1
        local unit = PARTY_UNITS[index]
        if UnitExists(unit) and CanChangeRole(unit) and not SendsTalents(unit) then
            anyone = true
            if busy then break end
            if UnitIsConnected(unit) and UnitIsVisible(unit) and CheckInteractDistance(unit, 1) then
                lastChecked = index
                Talents:GetUnitTalents(unit, true)
                break
            end
        end
    end

    rechecking = anyone
    if anyone then addon:After(RECHECK_INTERVAL, RecheckNext) end
end

local function StartRechecking()
    if rechecking or not InParty() or not IsOn() then return end
    rechecking = true
    addon:After(RECHECK_INTERVAL, RecheckNext)
end

local function RecheckNow(name)
    if not IsOn() then return end
    for _, unit in ipairs(PARTY_UNITS) do
        if UnitExists(unit) and (not name or UnitName(unit) == name) and CanChangeRole(unit) then
            Talents:GetUnitTalents(unit, true)
        end
    end
end

-- ============================================================================
-- EVENTS
-- ============================================================================

-- After an options or profile change.
function PR.Refresh()
    Repaint()
    StartRechecking()
end

if not Talents then return end

local function OnTalents(_, guid)
    if not InParty() then return end
    if guid == UnitGUID("player") then
        Repaint()
        return
    end
    for _, unit in ipairs(PARTY_UNITS) do
        if UnitGUID(unit) == guid then
            PR.Refresh()
            return
        end
    end
end
Talents.RegisterCallback(PR, "LibGroupTalents_Update", OnTalents)
-- Someone who joined out of range has no class until their name arrives.
Talents.RegisterCallback(PR, "LibGroupTalents_Add", OnTalents)

local events = CreateFrame("Frame")
local PARTY_EVENTS = { "CHAT_MSG_WHISPER", "CHAT_MSG_PARTY", "CHAT_MSG_ADDON" }
local listening = false

local function OnRoster()
    local inParty = InParty()
    if inParty ~= listening then
        listening = inParty
        for _, event in ipairs(PARTY_EVENTS) do
            if inParty then events:RegisterEvent(event) else events:UnregisterEvent(event) end
        end
    end
    StartRechecking()
end

events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PARTY_MEMBERS_CHANGED")
events:RegisterEvent("RAID_ROSTER_UPDATE")
events:RegisterEvent("LFG_PROPOSAL_SUCCEEDED")
events:SetScript("OnEvent", function(_, event, first, second)
    if event == "CHAT_MSG_ADDON" then
        if first == BRIDGE_PREFIX and second and second:find("^TALENT_[%u_]*APPLY_RESULT") then RecheckNow() end
    elseif event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_PARTY" then
        for _, reply in ipairs(BOT_RESPEC_REPLIES) do
            if first:find(reply) then
                RecheckNow(second)
                return
            end
        end
    elseif event == "LFG_PROPOSAL_SUCCEEDED" then
        -- A new dungeon group: its roles count again, whatever was respecced before it.
        wipe(Assigned())
        Repaint()
    else
        -- Entering the world can come before the party does.
        if event == "PARTY_MEMBERS_CHANGED" and GetNumPartyMembers() == 0 then wipe(Assigned()) end
        OnRoster()
    end
end)
