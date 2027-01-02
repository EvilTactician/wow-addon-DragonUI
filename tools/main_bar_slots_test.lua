-- Run from the repository root with Lua 5.1.
-- Loads the real buttons.lua over stock-like action buttons: which empty main bar slots show.
local hooks, cvars, actions, inCombat = {}, { alwaysShowActionBars = '0' }, { [1] = true, [5] = true }, false
local function noop() end
function CreateFrame()
    return setmetatable({}, { __index = function() return noop end })
end
function hooksecurefunc(name, fn) hooks[name] = fn end
function GetCVar(name) return cvars[name] end
function HasAction(slot) return actions[slot] end
function InCombatLockdown() return inCombat end
NUM_ACTIONBAR_BUTTONS = 12
NUM_PET_ACTION_SLOTS, NUM_SHAPESHIFT_SLOTS, NUM_POSSESS_SLOTS, VEHICLE_MAX_ACTIONBUTTONS = 10, 10, 2, 6

for slot = 1, 12 do
    local button = { action = slot, shown = true, attributes = {} }
    function button:GetName() return 'ActionButton' .. slot end
    function button:GetAttribute(key) return self.attributes[key] end
    function button:SetAttribute(key, value) self.attributes[key] = value end
    function button:Show() self.shown = true end
    function button:Hide() self.shown = false end
    _G['ActionButton' .. slot] = button
end
-- Called from addon code the stock functions leave the showgrid count alone.
function ActionButton_ShowGrid(button) button:Show() end

local settings = { hide_main_bar_background = false }
local addon = {
    config = setmetatable({ assets = {} }, { __index = function() return {} end }),
    L = setmetatable({}, { __index = function(_, k) return k end }),
    db = { profile = { buttons = settings } },
    package = { Subscribe = noop },
    IsModuleEnabled = function() return true end,
}
assert(loadfile('DragonUI/modules/buttons.lua'))('DragonUI', addon)

local function shown()
    local list = {}
    for slot = 1, 12 do
        if _G['ActionButton' .. slot].shown then list[#list + 1] = slot end
    end
    return table.concat(list, ' ')
end
local function expect(want, what)
    assert(shown() == want, what .. ': ' .. shown())
end
local ALL = '1 2 3 4 5 6 7 8 9 10 11 12'

addon.RefreshButtonGrid()
expect(ALL, 'art shown keeps every slot')

settings.hide_main_bar_background = true
addon.RefreshButtonGrid()
expect('1 5', 'art hidden leaves only the filled slots')
addon.RefreshButtonGrid()
expect('1 5', 'a second pass changes nothing')

-- A drag in progress (the game's own share of showgrid) keeps the empty slots up.
for slot = 1, 12 do
    local button = _G['ActionButton' .. slot]
    button:SetAttribute('showgrid', 1)
    button:Show()
end
addon.RefreshButtonGrid()
expect(ALL, 'a drag keeps its slots')
for slot = 1, 12 do _G['ActionButton' .. slot]:SetAttribute('showgrid', 0) end
addon.RefreshButtonGrid()
expect('1 5', 'the drag ended')

cvars.alwaysShowActionBars = '1'
hooks.SetCVar('alwaysShowActionBars', '1')
expect(ALL, 'Always Show ActionBars keeps every slot')
cvars.alwaysShowActionBars = '0'
hooks.SetCVar('alwaysShowActionBars', '0')
expect('1 5', 'Always Show ActionBars off again')

inCombat = true
settings.hide_main_bar_background = false
addon.RefreshButtonGrid()
expect('1 5', 'nothing moves in combat')
inCombat = false
addon.RefreshButtonGrid()
expect(ALL, 'every slot returns with the art')

print('main bar slots: ok')
