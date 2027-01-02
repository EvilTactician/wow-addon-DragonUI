-- LibServerHealModifier-1.0
-- Copyright (c) 2027 EvilTactician. Licensed under the MIT License.
--
-- Some servers lower heals at the moment they land (mod-individual-progression's healing adjustments), which the
-- client knows nothing about, so LibHealComm-4.0 predicts the full heal. The server module
-- mod-playerbot-heal-tracker tells this library the adjustment, and LibHealComm-4.0 asks it for the share of your
-- own heals that is left. Everyone corrects their own heals before sending them, and the module corrects the
-- playerbots', so no heal is corrected twice.
--
-- Shipped by DragonUI and Improved Raid Frames; LibStub keeps one copy, so the server is asked once.
--
-- Addon messages, prefix IRFBH, whispered to yourself so the server sees them:
--   client -> server   MODIFIER:1
--   server -> client   MOD:1:<factor>:<1 if it grows with level, 0 if flat>     (again whenever it changes)
-- Without the module there is no answer, and heals are predicted in full.

local MAJOR, MINOR = "LibServerHealModifier-1.0", 1
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local PREFIX, REQUEST = "IRFBH", "MODIFIER:1"

-- The adjustment that grows with level starts above level 10 and is complete at 60.
local FIRST_LEVEL, LEVEL_SPAN = 10, 50

local UNITS = { "player", "target", "focus", "mouseover", "targettarget", "pet" }

lib.factor = lib.factor or 1
lib.grows = lib.grows or false

local function UnitByGUID(guid)
	if not guid then return nil end
	for _, unit in ipairs(UNITS) do
		if UnitGUID(unit) == guid then return unit end
	end
end

local function ForLevel(level)
	if lib.factor == 1 then return 1 end
	if not lib.grows then return lib.factor end
	if level <= FIRST_LEVEL then return 1 end
	return math.max(0, 1 - (1 - lib.factor) * (level - FIRST_LEVEL) / LEVEL_SPAN)
end

--- The share of your direct heal (or channel tick) on someone that is left. The server goes by the target here.
-- @param guid The target's GUID
-- @param unit A unit for the target, if known
function lib:GetDirectModifier(guid, unit)
	if self.factor == 1 then return 1 end
	if not unit or UnitGUID(unit) ~= guid then unit = UnitByGUID(guid) end
	if unit and not UnitIsPlayer(unit) then
		-- Pets go by their owner, whose level is close to yours; other creatures get the full heal.
		if not UnitPlayerControlled(unit) then return 1 end
		unit = nil
	end
	local level = unit and UnitLevel(unit) or 0
	return ForLevel(level > 0 and level or UnitLevel("player"))
end

--- The share of your heal over time that is left. The server goes by the healer here.
function lib:GetPeriodicModifier()
	return ForLevel(UnitLevel("player"))
end

lib.frame = lib.frame or CreateFrame("Frame")
lib.frame:UnregisterAllEvents()
lib.frame:RegisterEvent("PLAYER_ENTERING_WORLD")
lib.frame:RegisterEvent("CHAT_MSG_ADDON")
lib.frame:SetScript("OnEvent", function(self, event, prefix, message, _, sender)
	if event == "PLAYER_ENTERING_WORLD" then
		-- Once per login or /reload: the server remembers, and sends every change by itself.
		self:UnregisterEvent("PLAYER_ENTERING_WORLD")
		SendAddonMessage(PREFIX, REQUEST, "WHISPER", UnitName("player"))
		return
	end
	-- The server answers in your own name; anyone else's message is not from it.
	if prefix ~= PREFIX or sender ~= UnitName("player") then return end
	local factor, grows = message:match("^MOD:1:([%d%.]+):([01])$")
	factor = tonumber(factor)
	if not factor then return end
	lib.factor, lib.grows = factor, grows == "1"
end)
