-- Run from the repository root with Lua 5.1.
-- Dungeon maps opened from their entrances: every id known, missing maps given up, names and zones.
local addon = { WorldMap = {} }
local WM = addon.WorldMap
local current, has = 11, { [11] = true, [749] = true }
function GetCurrentMapAreaID() return current + 1 end
function SetMapByID(area) if has[area] then current = area end end
function WM.SaveMapView()
    local before = current
    return function() SetMapByID(before) end
end
local localized = { [18] = "Scarlet Monastery - Graveyard", [1] = "Die H\195\182hlen des Wehklagens" }
function GetLFGDungeonInfo(id) return localized[id] end

assert(loadfile("DragonUI/modules/worldmap/entrancedata.lua"))("DragonUI", addon)
assert(loadfile("DragonUI/modules/worldmap/dungeonmaps.lua"))("DragonUI", addon)

local entries, wailing, kraul = 0, nil, nil
for zone, list in pairs(WM.Entrances) do
    for _, entry in ipairs(list) do
        entries = entries + 1
        local area = WM.DungeonMapFor(entry)
        assert(area, "no map for " .. entry.name)
        local name, home = WM.DungeonOfMap(area)
        assert(name and home, "no name or zone for " .. entry.name)
        if entry.lfg == 1 then wailing = entry elseif entry.lfg == 16 then kraul = entry end
    end
end
print("ok - all " .. entries .. " entrances have a map, a name and a zone")

assert(WM.ShowDungeonMap(WM.DungeonMapFor(wailing)) and current == 749)
local name, zone = WM.DungeonOfMap(749)
assert(name == localized[1] and zone == 11, "Wailing Caverns not in the Barrens")
assert(WM.DungeonOfMap(762) == "Scarlet Monastery", "a wing's name on the shared map")
assert(WM.DungeonOfMap(11) == nil, "a zone taken for a dungeon")
print("ok - opened by its entrance, named by the client, back to its zone")

current = 11
assert(not WM.ShowDungeonMap(WM.DungeonMapFor(kraul)) and current == 11, "the map moved")
assert(WM.DungeonMapFor(kraul) == nil, "a missing map still offered")
print("ok - a map the client lacks: map left alone, no longer offered")

assert(loadfile("DragonUI/modules/worldmap/floornames.lua"))("DragonUI", addon)
for map, floors in pairs(WM.FloorNames) do
    local first, last, count = math.huge, 0, 0
    for floor, name in pairs(floors) do
        assert(type(name) == "string" and name ~= "", map)
        first, last, count = math.min(first, floor), math.max(last, floor), count + 1
    end
    assert(map == string.upper(map) and first <= 1 and count == last - first + 1, "a floor missing in " .. map)
end
assert(WM.FloorNames.KARAZHAN[6] == "Master's Terrace")
print("ok - every floor of a patched dungeon has a name")
