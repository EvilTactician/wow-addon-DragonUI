-- Copyright (c) 2026 EvilTactician. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local WM = addon.WorldMap

-- Dungeon maps opened from outside, which this client has no menu for. Wrath's are in every client,
-- the older dungeons' in a map patch (WDM, part of Project Reforged).

-- The map SetMapByID takes for each Dungeon Finder id in entrancedata.lua.
local MAPS = {
    [1]=749, [2]=763, [4]=680, [6]=756, [8]=764, [10]=688, [12]=690, [14]=691,
    [16]=761, [18]=762, [20]=760, [22]=692, [24]=686, [26]=750, [28]=687, [30]=704,
    [32]=721, [34]=699, [40]=765, [42]=697, [46]=718, [48]=696, [50]=755, [136]=797,
    [137]=725, [138]=710, [140]=728, [146]=726, [147]=727, [148]=732, [149]=722, [150]=723,
    [151]=724, [159]=535, [160]=717, [161]=766, [170]=734, [171]=733, [172]=730, [173]=729,
    [174]=731, [175]=799, [176]=779, [177]=776, [193]=782, [194]=780, [195]=775, [196]=796,
    [197]=781, [198]=798, [199]=789, [202]=523, [203]=524, [204]=533, [206]=528, [207]=525,
    [208]=526, [209]=521, [214]=534, [216]=530, [218]=522, [220]=536, [223]=527, [224]=531,
    [225]=520, [239]=532, [243]=529, [245]=542, [246]=543, [251]=601, [253]=602, [255]=603,
    [279]=604, [293]=609,
}

-- Maps this client turned out not to have.
local missing = {}
-- area -> its entrance's name, Dungeon Finder id and zone; built when first asked for.
local byArea

function WM.DungeonMapFor(entry)
    local area = entry.lfg and MAPS[entry.lfg]
    return area and not missing[area] and area or nil
end

-- Shows a dungeon's map; false, with the map on screen left as it was, when the client lacks it.
-- Only for a world map that is already open: showing it is protected in combat, moving it is not.
function WM.ShowDungeonMap(area)
    local restore = WM.SaveMapView()
    SetMapByID(area)
    if (GetCurrentMapAreaID() or 0) - 1 == area then return true end
    missing[area] = true
    restore()
    return false
end

-- The name of a dungeon by its map, and the id of the zone its entrance is in.
function WM.DungeonOfMap(area)
    if not byArea then
        byArea = {}
        for zone, list in pairs(WM.Entrances or {}) do
            for _, entry in ipairs(list) do
                local id = entry.lfg and MAPS[entry.lfg]
                if id and not byArea[id] then
                    byArea[id] = { lfg = entry.lfg, name = entry.header or entry.name,
                        zone = WM.EntranceZone and WM.EntranceZone[zone] }
                end
            end
        end
    end
    local found = byArea[area]
    if not found then return end
    -- The client names wings ("Scarlet Monastery - Graveyard"), but they share the one map.
    local name = GetLFGDungeonInfo(found.lfg) or found.name
    return string.match(name, "^(.-) %- ") or name, found.zone
end
