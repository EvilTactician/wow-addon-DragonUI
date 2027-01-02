-- Run from the repository root with Lua 5.1.
-- Loads the real minimap_collector_groups.lua: button identity, the saved groups and order, layout, and
-- arrange mode driven through faked frames.
local cursorX, cursorY, mouseDown = 0, 0, false
local function noop() end
local made = {}
local Widget = {}
Widget.__index = function(_, key) return Widget[key] or key:find('^%u') and not key:find('^DragonUI_') and noop or nil end
function Widget:SetScript(name, fn) self.scripts[name] = fn end
function Widget:Show() self.shown = true end
function Widget:Hide()
    local was = self.shown
    self.shown = false
    if was and self.focused then self:ClearFocus() end
end
function Widget:SetFocus() self.focused = true end
function Widget:ClearFocus()
    if not self.focused then return end
    self.focused = false
    if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
end
function Widget:SetText(text) self.text = text end
function Widget:GetText() return self.text end
function Widget:GetStringWidth() return #(self.text or '') * 6 end
function Widget:GetFrameLevel() return self.level or 1 end
function Widget:SetFrameLevel(level) self.level = level end
function Widget:GetEffectiveScale() return 1 end
function Widget:GetRight() return 1000 end
function Widget:GetTop() return 800 end
function Widget:GetRegions() return unpack(self.regions or {}) end
function Widget:GetName() return self.name end
function Widget:GetObjectType() return self.kind end
function Widget:GetTexture() return self.path end
local function widget(kind, parent)
    local w = setmetatable({ kind = kind, parent = parent, scripts = {}, shown = true }, Widget)
    made[#made + 1] = w
    return w
end
function Widget:CreateTexture() return widget('Texture', self) end
function Widget:CreateFontString() return widget('FontString', self) end
function CreateFrame(kind, _, parent) return widget(kind, parent) end
UIParent, GameTooltip = widget('Frame'), widget('GameTooltip')
function GetCursorPosition() return cursorX, cursorY end
function IsMouseButtonDown() return mouseDown end

local addon = { L = setmetatable({}, { __index = function(_, k) return k end }) }
assert(loadfile('DragonUI/modules/minimap_collector_groups.lua'))('DragonUI', addon)
local Groups = addon.MinimapCollectorGroups

local function button(name, ...)
    local b = widget('Button')
    b.name, b.regions = name, {}
    for i = 1, select('#', ...) do
        b.regions[i] = widget('Texture')
        b.regions[i].path = select(i, ...)
    end
    return b
end
local function same(got, want, what)
    assert(got == want, what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want))
end

-- Identity.
same(Groups.GetKey(button('LibDBIcon10_Foo')), 'LibDBIcon10_Foo', 'a name wins')
local ring, border = 'Interface\\AddOns\\DragonUI\\Textures\\Minimap\\border_buttons.tga', 'Interface\\Minimap\\MiniMap-TrackingBorder'
local nameless = button(nil, ring, border, 'Interface\\Icons\\INV_Misc_Bag_08', 'Interface/AddOns/SomeAddon/art/icon')
same(Groups.GetKey(nameless), 'addon:someaddon', 'nameless: its addon')
nameless.regions = {}
same(Groups.GetKey(nameless), 'addon:someaddon', 'kept once known')
same(Groups.GetKey(button(nil, 'Interface\\AddOns\\SomeAddon\\two')), 'addon:someaddon#2', 'a twin gets a number')
same(Groups.GetKey(button(nil, border, 'Interface\\Icons\\INV_Misc_Bag_08')), 'icon:interface\\icons\\inv_misc_bag_08', 'nameless: its game icon')
same(Groups.GetKey(button(nil, ring, border)), nil, 'nothing to go by')

-- Saved groups and order.
local function entriesFor(letters)
    local list = {}
    for letter in letters:gmatch('.') do list[#list + 1] = { title = letter, key = letter, button = button(letter) } end
    return list
end
local cfg, entries = {}, entriesFor('abcdefg')
local function view(list)
    local parts = {}
    for _, block in ipairs(Groups.Arrange(list or entries, cfg)) do
        local text = ''
        for _, entry in ipairs(block.items) do text = text .. entry.key end
        parts[#parts + 1] = text
    end
    return table.concat(parts, '|')
end
same(view(), 'abcdefg', 'no groups: as before')
Groups.Move(entries, cfg, 'c', 'new')
same(view(), 'abdefg|c', 'a new group')
Groups.Move(entries, cfg, 'f', cfg.collector_groups[1], 'c')
same(view(), 'abdeg|fc', 'in front of another')
Groups.Move(entries, cfg, 'g', 'loose', 'b')
same(view(), 'agbde|fc', 'moved by hand, the rest alphabetical')
Groups.Move(entries, cfg, 'a', cfg.collector_groups[1])
same(view(), 'gbde|fca', 'the moved one keeps its place when one in front leaves')
same(view(entriesFor('abcdeghz')), 'gbdehz|ca', 'new addons join alphabetically, a missing one leaves a gap')
same(view(), 'gbde|fca', 'and comes back where it was')
Groups.Rename(cfg.collector_groups[1], '  Playerbots ')
same(cfg.collector_groups[1].name, 'Playerbots', 'a name is trimmed')
Groups.Rename(cfg.collector_groups[1], '  ')
same(cfg.collector_groups[1].name, nil, 'a blank name is none')
Groups.Reset(entries, cfg, 'g')
Groups.Reset(entries, cfg, 'a')
same(view(), 'abdeg|fc', 'reset goes back to the alphabet')
Groups.Move(entries, cfg, 'f', 'new')
Groups.Rename(cfg.collector_groups[1], 'Solo')
Groups.Move(entries, cfg, 'c', 'new')
same(cfg.collector_groups[1].name, 'Solo', 'alone already: keeps its name')
Groups.Move(entries, cfg, 'c', 'loose')
Groups.Move(entries, cfg, 'f', 'loose', 'a')
same(#cfg.collector_groups, 0, 'empty groups are gone')
same(view(), 'fabdegc', 'all loose again')

-- Random moves: no button is ever lost or doubled, and the drop lands where it was aimed.
math.randomseed(7)
cfg = {}
for _ = 1, 3000 do
    local key = entries[math.random(#entries)].key
    local blocks = Groups.Arrange(entries, cfg)
    local pick = blocks[math.random(#blocks)]
    local before = pick.items[math.random(#pick.items + 1)]
    before = before and before.key
    local roll = math.random(10)
    if roll == 1 then
        Groups.Reset(entries, cfg, key)
    elseif roll == 2 then
        Groups.Move(entries, cfg, key, 'new')
    elseif before ~= key then
        Groups.Move(entries, cfg, key, pick.group or 'loose', before)
        if before then assert(view():find(key .. before, 1, true), 'aimed ' .. key .. before .. ' got ' .. view()) end
    end
    local letters = {}
    for letter in view():gmatch('%a') do letters[#letters + 1] = letter end
    table.sort(letters)
    same(table.concat(letters), 'abcdefg', 'every button once')
end

-- Without groups the box and every icon stand exactly where they did.
cfg = {}
local collector = widget('Frame')
local opened, classic, skin = true, false, true
local layout
local function refresh() layout = Groups.Refresh(entries, classic, skin, opened) end
Groups.Attach(collector, refresh, function() return cfg end)
for _, count in ipairs({ 1, 3, 5, 6, 11 }) do
    entries = entriesFor(('abcdefghijk'):sub(1, count))
    for _, isSkin in ipairs({ true, false }) do
        skin = isSkin
        classic = false
        refresh()
        local cell, pad = skin and 28 or 31, skin and 6 or 7
        same(layout.width, math.min(count, 5) * cell + pad * 2, 'circle width')
        same(layout.height, math.ceil(count / 5) * cell + pad * 2, 'circle height')
        same(layout.cells[count].x, pad + (count - 1) % 5 * cell, 'circle x')
        same(layout.cells[count].y, pad + math.floor((count - 1) / 5) * cell, 'circle y')
        classic = true
        refresh()
        local step = skin and 24 or 28
        same(layout.width, (skin and 34 or 42) + math.ceil(count / 3) * step, 'arrow width')
        same(layout.height, math.max(skin and 28 or 30, (skin and 13 or 15) + math.min(count, 3) * step), 'arrow height')
        same(layout.cells[count].x, (skin and 8 or 6) + math.floor((count - 1) / 3) * step, 'arrow x')
        same(layout.cells[count].y, (skin and 8 or 6) + (count - 1) % 3 * step, 'arrow y')
    end
end

-- A name takes space only when there is one.
entries, skin, classic = entriesFor('abcdefg'), true, false
Groups.Move(entries, cfg, 'c', 'new')
refresh()
local plain = layout.height
same(#layout.names, 0, 'no name, no text')
same(#layout.lines, 1, 'one dividing line')
Groups.Rename(cfg.collector_groups[1], 'Bots')
refresh()
same(#layout.names, 1, 'a name shows')
assert(layout.height > plain, 'and only then takes space')

-- Arrange mode through the widgets.
local function aim(x, y) cursorX, cursorY = 1000 - x, 800 - y end
local chrome
for _, w in ipairs(made) do if w.parent == collector then chrome = w end end
assert(chrome.level < 1 + 2, 'chrome stays below the collected buttons')
local function handle(key)
    for _, h in ipairs(chrome.handles) do
        if h.shown and h.entry.key == key then return h end
    end
end
local function dragTo(key, x, y)
    mouseDown = true
    local h = handle(key)
    h.scripts.OnDragStart(h)
    aim(x, y)
    chrome.scripts.OnUpdate(chrome)
    mouseDown = false
    chrome.scripts.OnUpdate(chrome)
    assert(not chrome.scripts.OnUpdate, 'nothing runs after a drag')
end
same(handle('a'), nil, 'no handles outside arrange mode')
Groups.ToggleArranging()
refresh()
assert(handle('a') and layout.zones, 'arrange mode is on')
local zones = layout.zones
dragTo('e', 20, zones[3].y + 10)
same(view(), 'abdfg|c|e', 'dropped for a new group')
zones = layout.zones
dragTo('g', 7, zones[2].y + 20)
same(view(), 'abdf|gc|e', 'dropped in front of c')
dragTo('b', -200, 50)
same(view(), 'abdf|gc|e', 'dropped outside: nothing happens')
dragTo('b', 6 + 28 + 14, layout.zones[1].y + 20)
same(view(), 'abdf|gc|e', 'dropped on itself: nothing happens')
same(cfg.collector_order.b, nil, 'and it stays alphabetical')
for _, entry in ipairs(Groups.Arrange(entries, cfg)[1].items) do
    dragTo(entry.key, 20, layout.zones[2].y + 20)
end
same(view(), '|' .. view():sub(2), 'the ungrouped block can be emptied')
local all = layout.zones[1]
assert(all.block and not all.block.group, 'and stays as a place to drop on')
dragTo('b', 20, all.y + 20)
assert(view():find('^b|'), 'a button can go back')
local h = handle('a')
h.scripts.OnClick(h, 'RightButton')
assert(view():find('^ab|') or view():find('^ba|'), 'right-click takes it out of its group')

local function header(index) return chrome.zones[index].header end
header(2).scripts.OnClick(header(2))
chrome.nameBox:SetText('One')
header(3).scripts.OnClick(header(3))
same(cfg.collector_groups[1].name, 'One', 'naming another group saves the first')
chrome.nameBox:SetText('Two')
chrome.nameBox.scripts.OnEscapePressed(chrome.nameBox)
same(cfg.collector_groups[2].name, nil, 'Escape leaves the name')

mouseDown = true
h = handle('a')
h.scripts.OnDragStart(h)
opened = false
refresh()
assert(not chrome.scripts.OnUpdate, 'closing the box ends a drag')
same(layout.zones, nil, 'and arrange mode')

-- The real collector places its buttons by this layout and leaves them clickable.
function hooksecurefunc() end
function Widget:SetParent(parent) self.parent = parent end
function Widget:GetParent() return self.parent end
function Widget:IsShown() return self.shown end
function Widget:SetSize(w, h) self.w, self.h = w, h end
function Widget:GetSize() return self.w or 31, self.h or 31 end
function Widget:GetWidth() return self.w or 31 end
function Widget:GetHeight() return self.h or 31 end
function Widget:SetWidth(w) self.w = w end
function Widget:GetScale() return 1 end
function Widget:GetAlpha() return 1 end
function Widget:GetNumPoints() return 0 end
function Widget:GetFrameStrata() return 'MEDIUM' end
function Widget:GetScript(name) return self.scripts[name] end
function Widget:ClearAllPoints() self.point = nil end
function Widget:SetPoint(...) self.point = { ... } end
function Widget:GetChildren()
    local list = {}
    for _, w in ipairs(made) do if w.parent == self and w.kind ~= 'Texture' and w.kind ~= 'FontString' then list[#list + 1] = w end end
    return unpack(list)
end
Minimap = widget('Frame')
assert(loadfile('DragonUI/modules/minimap_collector_groups.lua'))('DragonUI', addon)
assert(loadfile('DragonUI/modules/minimap_collector.lua'))('DragonUI', addon)
addon.db = { profile = { minimap = { addon_button_skin = false } } }
local launchers, clicked = {}, nil
for _, name in ipairs({ 'Alpha', 'Beta', 'Gamma' }) do
    local b = button(name)
    b.parent = Minimap
    b.scripts.OnClick = function() clicked = name end
    launchers[#launchers + 1] = b
end
local module = { applied = true, frames = {} }
addon.MinimapCollector:Configure({ addon = addon, L = addon.L, MinimapModule = module,
    GetAllMinimapButtons = function()
        local list = {}
        for _, b in ipairs(launchers) do if b.parent == Minimap then list[#list + 1] = b end end
        return list
    end })
addon.MinimapCollector:Toggle()
local box = module.frames.iconCollector
box.scripts.OnUpdate(box, 1) -- the opening animation
local function spot(b) return b.point[1] .. ' ' .. b.point[4] .. ' ' .. b.point[5] end
same(box.w .. 'x' .. box.h, '107x45', 'box size as before')
same(spot(launchers[3]), 'TOPRIGHT -69 -7', 'third icon as before')
for _, child in ipairs({ box:GetChildren() }) do
    if child.kind ~= 'Button' then
        assert(child.level < launchers[1].level, 'nothing of ours covers the icons')
    end
end
addon.db.profile.minimap.collector_groups = { { name = 'Mine', items = { 'Beta', 'Gone' } } }
addon.MinimapCollector:Refresh()
same(spot(launchers[3]), 'TOPRIGHT -38 -7', 'the gap closes')
same(spot(launchers[2]), 'TOPRIGHT -7 -58', 'its own block under the line and the name')
same(#addon.db.profile.minimap.collector_groups[1].items, 2, 'an addon that is off stays in its group')

-- Ctrl-click on the minimap button: on, off with the box left open, and opening a closed box.
local ctrl = false
function IsShiftKeyDown() return false end
function IsControlKeyDown() return ctrl end
addon.After = noop
addon.MinimapCollector:UpdateSettingsButton()
local gear = module.frames.settingsButton
local function click(withCtrl)
    ctrl = withCtrl
    gear.scripts.OnClick(gear, 'LeftButton')
    if box.scripts.OnUpdate then box.scripts.OnUpdate(box, 1) end
end
local function zonesShown()
    local _, _, frame = box:GetChildren()
    for _, w in ipairs(made) do if w.parent == box and w.zones then frame = w end end
    local count = 0
    for _, zone in ipairs(frame.zones) do if zone.shown then count = count + 1 end end
    return count
end
-- The button's tooltip says what each click does right now.
local lines
function GameTooltip:AddLine(text, r, g, b) lines[#lines + 1] = text .. ' ' .. r .. g .. b end
local function tooltip()
    lines = {}
    gear.scripts.OnEnter(gear)
    return table.concat(lines, '/')
end
assert(tooltip():find('|cff66ccffLeft-click:|r hide the buttons 111/', 1, true), 'open: left-click hides')
assert(tooltip():find('|cff66ccffCtrl-click:|r arrange the buttons 111', 1, true), 'blue click, white action')
click(true)
assert(tooltip():find('|r finish arranging', 1, true), 'arranging: Ctrl-click finishes')
same(zonesShown(), 3, 'Ctrl-click arranges')
click(true)
same(zonesShown(), 0, 'Ctrl-click again is done')
same(box.isOpen, true, 'and the box stays open')
click(true)
click(false)
same(box.isOpen, false, 'a plain click closes it')
click(false)
same(zonesShown(), 0, 'and it opens normally next time')
click(false)
click(true)
same(box.isOpen, true, 'Ctrl-click opens a closed box')
same(zonesShown(), 3, 'ready to arrange')
addon.MinimapCollector:Restore()
same(launchers[2].parent, Minimap, 'restored to the map')

print('minimap groups: ok')
