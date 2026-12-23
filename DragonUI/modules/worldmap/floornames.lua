-- Copyright (c) 2026 EvilTactician. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local WM = addon.WorldMap

-- The floors of the dungeon maps a map patch adds (WDM, part of Project Reforged). It comes without
-- the DUNGEON_FLOOR_ texts the client has for Wrath's, which left them as "Area 1". English only.

-- Map file name, in capitals -> floor -> name; floor 0 is the terrain.
WM.FloorNames = {
    AHNQIRAJ = { [1] = "The Hive Undergrounds", [2] = "The Temple Gates", [3] = "Vault of C'Thun" },
    AUCHENAICRYPTS = { [1] = "Halls of the Hereafter", [2] = "Bridge of Souls" },
    BLACKFATHOMDEEPS = { [1] = "The Pool of Ask'Ar", [2] = "Moonshrine Sanctum", [3] = "The Forgotten Pool" },
    BLACKROCKDEPTHS = { [1] = "Detention Block", [2] = "Shadowforge City" },
    BLACKROCKSPIRE = {
        [1] = "Tazz'Alaor", [2] = "Skitterweb Tunnels", [3] = "Hordemar City", [4] = "Hall of Blackhand",
        [5] = "Dragonspire Hall", [6] = "The Rookery", [7] = "Blackrock Stadium",
    },
    BLACKTEMPLE = {
        [0] = "Illidari Training Grounds", [1] = "Karabor Sewers", [2] = "Sanctuary of Shadows",
        [3] = "Halls of Anguish", [4] = "Gorefiend's Vigil", [5] = "Den of Mortal Delights",
        [6] = "Chamber of Command", [7] = "Temple Summit",
    },
    BLACKWINGLAIR = {
        [1] = "Dragonmaw Garrison", [2] = "Halls of Strife", [3] = "Crimson Laboratories",
        [4] = "Nefarian's Lair",
    },
    DIREMAUL = {
        [1] = "Gordok Commons", [2] = "Capital Gardens", [3] = "Court of the Highborne",
        [4] = "Prison of Immol'Thar", [5] = "Warpwood Quarter", [6] = "The Shrine of Eldretharr",
    },
    GNOMEREGAN = {
        [1] = "The Hall of Gears", [2] = "The Dormitory", [3] = "Launch Bay", [4] = "Tinkers' Court",
    },
    KARAZHAN = {
        [1] = "Servant's Quarters", [2] = "Upper Livery Stables", [3] = "The Banquet Hall",
        [4] = "The Guest Chambers", [5] = "Opera Hall Balcony", [6] = "Master's Terrace",
        [7] = "Lower Broken Stair", [8] = "Upper Broken Stair", [9] = "The Menagerie",
        [10] = "Guardian's Library", [11] = "The Repository", [12] = "Upper Library",
        [13] = "The Celestial Watch", [14] = "Gamesman's Hall", [15] = "Medivh's Chambers",
        [16] = "The Power Station", [17] = "Netherspace",
    },
    MAGISTERSTERRACE = { [1] = "Grand Magister's Asylum", [2] = "Observation Grounds" },
    MARAUDON = { [1] = "Caverns of Maraudon", [2] = "Zaetar's Grave" },
    SCARLETMONASTERY = { [1] = "Graveyard", [2] = "Library", [3] = "Armory", [4] = "Cathedral" },
    SCHOLOMANCE = {
        [1] = "The Reliquary", [2] = "Chamber of Summoning", [3] = "The Headmaster's Study",
        [4] = "Barov Family Vault",
    },
    SETHEKKHALLS = { [1] = "Veil Sethekk", [2] = "Halls of Mourning" },
    SHADOWFANGKEEP = {
        [1] = "The Courtyard", [2] = "Dining Hall", [3] = "The Vacant Den", [4] = "Lower Observatory",
        [5] = "Upper Observatory", [6] = "Archmage Arugal's Chamber", [7] = "The Wall Walk",
    },
    STRATHOLME = { [1] = "Crusader's Square", [2] = "The Gauntlet" },
    SUNWELLPLATEAU = { [0] = "Sunwell Plateau", [1] = "Shrine of the Eclipse" },
    THEARCATRAZ = { [1] = "Stasis Block: Trion", [2] = "Stasis Block: Maximus", [3] = "Containment Core" },
    THEDEADMINES = { [1] = "The Deadmines", [2] = "Ironclad Cove" },
    THEMECHANAR = { [1] = "The Mechanar", [2] = "Calculation Chamber" },
    THESTEAMVAULT = { [1] = "The Steamvault", [2] = "The Cooling Pools" },
    THETEMPLEOFATALHAKKAR = {
        [1] = "The Temple of Atal'Hakkar", [2] = "Great Hall", [3] = "The Pit of Refuse",
    },
    ULDAMAN = { [1] = "Hall of the Keepers", [2] = "Khaz'Goroth's Seat" },
}
