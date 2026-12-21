-- Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local TM = addon.TalentModule
local ns = TM.ns
local L = addon.L

local format, max = string.format, math.max
local ResetGroupPreviewTalentPoints = _G.ResetGroupPreviewTalentPoints

-- Pet talent builds: saved per pet tree (Ferocity, Tenacity, Cunning) and keyed by talent id, not
-- by index, since families of one tree differ in a few talents (Dash or Dive, for one). Loaded onto
-- the pet as staged preview points, like a character's build. No editor: a pet build comes from
-- the pet's own talents or from another addon (DragonUI.API.SavePetTalentBuild).

local STAGE_ATTEMPTS = 200

ns.PET_TREES = { Ferocity = true, Tenacity = true, Cunning = true }

function ns.PetBuildBucket(kind)
    local global = addon.db and addon.db.global
    if not global or not ns.PET_TREES[kind or ""] then return {} end
    global.petTalentBuilds = global.petTalentBuilds or {}
    local bucket = global.petTalentBuilds[kind]
    if type(bucket) ~= "table" then
        bucket = {}
        global.petTalentBuilds[kind] = bucket
    end
    return bucket
end

local function petGroup()
    return GetActiveTalentGroup(false, true) or 1
end

-- The current pet's tree, from its background art ("HunterPetFerocity").
function ns.PetTreeKind()
    if not ns.PetHasTalents() then return nil end
    local _, _, _, background = GetTalentTabInfo(1, false, true, petGroup())
    local kind = type(background) == "string" and background:match("^HunterPet(%a+)$")
    return kind and ns.PET_TREES[kind] and kind or nil
end

-- The pet's live tree: talent id -> index, learned rank, maximum rank.
local function liveTalents(group)
    local talents = {}
    for index = 1, GetNumTalents(1, false, true) or 0 do
        local link = GetTalentLink(1, index, false, true, group)
        local id = link and tonumber(link:match("Htalent:(%d+)"))
        local name, _, _, _, rank, maxRank = GetTalentInfo(1, index, false, true, group)
        if id and name then
            talents[id] = { index = index, rank = rank or 0, maxRank = maxRank or 1 }
        end
    end
    return talents
end

local function learnedTalents()
    local learned = {}
    for id, talent in pairs(liveTalents(petGroup())) do
        if talent.rank > 0 then learned[id] = talent.rank end
    end
    return learned
end

function ns.PetBuildPoints(build)
    local sum = 0
    for _, rank in pairs(type(build.talents) == "table" and build.talents or {}) do
        sum = sum + max(0, tonumber(rank) or 0)
    end
    return sum
end

-- Loading onto the pet --------------------------------------------------------------------------------

local function previewRank(index, group)
    local _, _, _, _, _, _, _, _, rank = GetTalentInfo(1, index, false, true, group)
    return rank or 0
end

-- Blizzard refuses points whose tier or prerequisite isn't staged yet, so sweep until stuck.
local function stagePoints(build, live, group)
    local attempts, moved = 0, true
    while moved and attempts < STAGE_ATTEMPTS do
        moved = false
        for id, want in pairs(build.talents) do
            local index = live[id].index
            local have = previewRank(index, group)
            while have < want and attempts < STAGE_ATTEMPTS do
                attempts = attempts + 1
                AddPreviewTalentPoints(1, index, 1, true, group)
                local now = previewRank(index, group)
                if now <= have then break end
                have, moved = now, true
            end
        end
    end
    local unstaged = 0
    for id, want in pairs(build.talents) do
        unstaged = unstaged + max(0, want - previewRank(live[id].index, group))
    end
    return unstaged
end

function ns.LoadOntoPet(build)
    if InCombatLockdown() then
        ns.Notify(ERR_NOT_IN_COMBAT, "error")
        return
    end
    if not (build and type(build.talents) == "table" and ns.PetHasTalents()) then return end
    local group = petGroup()
    local live = liveTalents(group)
    for id, want in pairs(build.talents) do
        local talent = live[id]
        if not talent or want > talent.maxRank then
            ns.Notify(L["that build doesn't fit your talent trees"], "error")
            return
        end
    end
    local needed = 0
    for id, talent in pairs(live) do
        local want = build.talents[id] or 0
        if want < talent.rank then
            StaticPopup_Show("DUI_PET_BUILD_NEEDS_RESET")
            return
        end
        needed = needed + (want - talent.rank)
    end
    if needed == 0 then
        ns.Notify(L["Pet already matches this build."], "match")
        return
    end
    local unspent = GetUnspentTalentPoints(false, true, group) or 0
    if unspent < needed then
        ns.Notify(format(L["This build needs %d points; you have %d unspent."], needed, unspent), "error")
        return
    end

    ns.wantPet = true
    SetCVar("previewTalents", "1")
    ResetGroupPreviewTalentPoints(true, group)
    wipe(ns.undo)
    local unstaged = stagePoints(build, live, group)
    ns.Refresh()
    if unstaged > 0 then
        ns.Notify(format(L["Only %d of %d points could be staged — check the trees before applying."],
            needed - unstaged, needed), "error")
    else
        ns.Notify(L["Build staged — click Apply Changes to learn it."], "ok")
    end
end

-- Menu --------------------------------------------------------------------------------------------

local function perBuildEntries(build, kind)
    return {
        { text = L["Load onto pet"], func = function() ns.LoadOntoPet(build) end },
        { text = L["Rename"], func = function() ns.RenameBuild(build) end },
        {
            text = DELETE,
            func = function()
                StaticPopup_Show("DUI_PET_BUILD_DELETE", build.name or "?", nil, { build = build, kind = kind })
            end,
        },
    }
end

function ns.PetMenuEntries()
    local kind = ns.PetTreeKind()
    local menu = { { text = L["Pet Builds"], isTitle = true } }
    local learned = kind and learnedTalents() or {}
    menu[#menu + 1] = {
        text = L["New build from current pet talents"],
        disabled = next(learned) == nil,
        func = function()
            StaticPopup_Show("DUI_TALENT_BUILD_NAME", nil, nil,
                { build = { talents = learned }, storing = true, bucket = ns.PetBuildBucket(kind) })
        end,
    }
    local stored = ns.PetBuildBucket(kind)
    if #stored > 0 then
        menu[#menu + 1] = { isDivider = true }
        for _, build in ipairs(stored) do
            menu[#menu + 1] = {
                text = build.name or "?",
                detail = tostring(ns.PetBuildPoints(build)),
                menu = function() return perBuildEntries(build, kind) end,
            }
        end
    end
    return menu
end

-- Popups ------------------------------------------------------------------------------------------

ns.DefinePopup("DUI_PET_BUILD_DELETE", L["Delete loadout '%s'? This cannot be undone."], DELETE, CANCEL, {
    OnAccept = function(_, job)
        if not job then return end
        local bucket = ns.PetBuildBucket(job.kind)
        for index = #bucket, 1, -1 do
            if bucket[index] == job.build then table.remove(bucket, index) end
        end
    end,
}, "dead")

ns.DefinePopup("DUI_PET_BUILD_NEEDS_RESET",
    L["This build conflicts with talents your pet has already learned.\n\nUntrain your pet's talents at a pet trainer, then load the build again."],
    OKAY, nil, nil, "dead")
