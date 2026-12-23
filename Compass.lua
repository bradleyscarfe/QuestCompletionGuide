--[[ The compass and the radar, at the top of the screen. The compass's needle points the way to the
waypoint (Nav.lua) and its card turns with you, so straight ahead is up. Where you search for what the
guide's step wants it becomes a radar, and what the step is after that shows up near you is listed under it
with its portrait. A rare is listed whatever the step is, under the compass too. Only the mobs in that list take the mouse, where a click targets them, and the radar, where a
click looks for them by name. ]]--
local ADDON, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local Widget, Anim = QCG.UI.Widget, QCG.UI.Anim
local COLORS, SPACE = Widget.COLORS, Widget.SPACE

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local SIZE = 116 -- across
local FADE, SLIDE = 0.25, 12 -- seconds to come and go, and how far it slides down as it does
local SWEEP = 2.4 -- seconds for the radar to go round once
local RUSH, TOLD = 0.6, 2.5 -- seconds it goes round four times as fast after a click, and says that nobody is near
local LOOK, SCAN = 0.05, 0.25 -- seconds between looks at where you are, and at what is near you
local RANGE = 40 -- yards you go from where you last saw a mob before it is out of range
local LINGER = 2 -- seconds a thing to use stays listed after it was last seen, or a mob where the game gives no position
local ROW, PORTRAIT, MOST = 40, 32, 5 -- the list under the radar: a row, its portrait, and how many rows
local pi = math.pi

local hud, face, compass, radar, list
local mode -- what it is, or is fading to: "compass", "radar" or nothing
local fight = false -- in one, with mobs in the list: they keep their places, as their buttons can't move
local bearing, turned -- the way to go, from north; the needle's angle on the screen
local swept = 0
local rushUntil, noneUntil = 0, 0 -- after a click on the radar: it goes round faster, and says that it found nobody

---------------------------------------------------------------------- the frame
local function picture(parent, name, color, layer)
    local tex = Widget.CreateTexture(parent, layer or "ARTWORK", 0, MEDIA .. name)
    tex:SetAllPoints(face)
    if color then Widget.SetColor(tex, color) end
    return tex
end

local function part(level)
    local f = CreateFrame("Frame", nil, face)
    f:SetAllPoints(face)
    f:SetFrameLevel(face:GetFrameLevel() + level)
    f:EnableMouse(false)
    f:SetAlpha(0)
    f:Hide()
    return f
end

-- The face is right under the top edge of the screen, with the list under it.
local function place(y)
    hud:ClearAllPoints()
    hud:SetPoint("TOP", UIParent, "TOP", 0, y or 0)
    face:ClearAllPoints()
    face:SetPoint("TOP", hud, "TOP", 0, -SPACE.s12)
end

local function create()
    hud = CreateFrame("Frame", "QuestCompletionGuideCompass", UIParent)
    hud:SetFrameStrata("LOW")
    hud:SetSize(1, 1)
    hud:EnableMouse(false)
    hud:SetAlpha(0)
    hud:Hide()
    face = CreateFrame("Frame", nil, hud)
    face:SetSize(SIZE, SIZE)
    face:EnableMouse(false)
    place(SLIDE)

    local shadow = Widget.CreateTexture(face, "BACKGROUND", -2, Widget.MEDIA .. "Glow")
    shadow:SetPoint("TOPLEFT", -SPACE.s28, SPACE.s28 - 4)
    shadow:SetPoint("BOTTOMRIGHT", SPACE.s28, -SPACE.s28 - 4)
    Widget.SetColor(shadow, { 0, 0, 0, 0.45 })
    local disc = Widget.CreateTexture(face, "BACKGROUND", -1, Widget.MEDIA .. "Disc")
    disc:SetPoint("TOPLEFT", 4, -4)
    disc:SetPoint("BOTTOMRIGHT", -4, 4)
    Widget.SetGradient(disc, COLORS.fill, COLORS.fillDeep)

    compass, radar = part(1), part(1)
    compass.card = picture(compass, "CompassCard", COLORS.accent)
    compass.needle = picture(compass, "CompassNeedle", COLORS.accent, "OVERLAY")
    compass.words = Widget.CreateText(compass, "QuestCompletionGuideFontBodyMedium", "CENTER")
    compass.words:SetPoint("TOP", face, "BOTTOM", 0, -SPACE.s8)
    compass.name = Widget.CreateText(compass, "QuestCompletionGuideFontSmall", "CENTER")
    compass.name:SetPoint("TOP", compass.words, "BOTTOM", 0, -2)
    radar.rings = picture(radar, "RadarRings", COLORS.accent)
    radar.sweep = picture(radar, "RadarSweep", COLORS.accent, "OVERLAY")
    radar.hint = Widget.CreateText(radar, "QuestCompletionGuideFontSmall", "CENTER")
    radar.hint:SetPoint("TOP", face, "BOTTOM", 0, -SPACE.s8)
    radar.hint:Hide()
    local rim = part(2)
    rim:SetAlpha(1)
    rim:Show()
    Widget.SetAccentGradient(picture(rim, "CompassRim"), "VERTICAL")

    list = CreateFrame("Frame", nil, hud)
    list:SetSize(1, 1)
    list:EnableMouse(false)
    for _, event in ipairs({ "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED" }) do hud:RegisterEvent(event) end
    hud:SetScript("OnEvent", function() place(mode and 0 or SLIDE) end)
end

local function fade(frame, to, seconds)
    if to > 0 then frame:Show() end
    Anim.Fade(frame, to, seconds or FADE, to == 0 and function(f) f:Hide() end or nil)
end

---------------------------------------------------------------------- what is near you
-- The game names what is near you in three ways: nameplates, the units you look at yourself, and (for rares
-- and treasure only) the marks it puts on the minimap. The radar looks at all of them.
local plates = {} -- the units with a nameplate now
local LOOKED_AT = { "target", "mouseover", "focus", "softenemy", "softfriend", "softinteract",
    "party1target", "party2target", "party3target", "party4target" }
-- The game can keep what it says about a unit from addons (in some fights). Then it is as if it wasn't there.
local function readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- What the game's id for one mob or object says it is, as WantedNear has it: "n" or "o" and its number.
local KINDS = { Creature = "n", Vehicle = "n", GameObject = "o" }
local function whatIs(guid)
    guid = readable(guid)
    if type(guid) ~= "string" then return end
    local kind, _, _, _, _, id = strsplit("-", guid)
    return KINDS[kind] and id and KINDS[kind] .. id, guid
end

-- The game doesn't tell an addon how far a mob is, only whether it is in range of an item, whether you have that
-- item or not. So these, each with the yards it reaches, say between which two of them it is.
local REACHES = { { 5, 8149 }, { 10, 17626, 10699 }, { 20, 10645, 21519 }, { 25, 13289 }, { 30, 17202, 835, 7734 }, { 35, 18904 }, { 40, 18640 } }
local BEYOND = 60 -- counts as this far when it is out of range of them all
local function yardsTo(unit)
    -- In a fight the game refuses the question for what you can't attack.
    if not (C_Item and C_Item.IsItemInRange) or readable(UnitCanAttack("player", unit)) ~= true then return end
    local answered = false
    for _, reach in ipairs(REACHES) do
        for i = 2, #reach do
            local is = readable(C_Item.IsItemInRange(reach[i], unit))
            if is then return reach[1] end
            answered = answered or is == false
        end
    end
    return answered and BEYOND or nil
end

-- A mark on the minimap has a place.
local function yardsToMark(mark)
    local map = C_Map.GetBestMapForUnit("player")
    local at = map and C_VignetteInfo.GetVignettePosition and readable(C_VignetteInfo.GetVignettePosition(mark, map))
    local x, y = nil, nil
    if at then x, y = readable(at.x), readable(at.y) end
    local pc, pn, pw = QCG:PlayerWorldPos()
    if not (x and y and pc) then return end
    local cont, north, west = QCG:WorldPos(map, x * 100, y * 100)
    return cont and QCG:Yards(pc, pn, pw, cont, north, west)
end

-- What is about: [guid] = { id, guid, where, when and how far off you last saw it, plate = its nameplate now }.
local known, seen = {}, 0 -- and how many there have been
-- On the screen, nearest first: { id, guid, strength = 0 to 1, open = 0 to 1 of its height, leaving, fixed = in the
-- list since the fight began, slide = yet to go to its new place }; and the ones to use again.
local rows, spare = {}, {}
local function isMob(u) return u.id:sub(1, 1) == "n" end
local function isRare(u) return isMob(u) and QCG.Rares ~= nil and QCG.Rares[tonumber(u.id:sub(2))] ~= nil end
local width = 0 -- of the widest

-- How far under the face the list starts: under what the compass says, when it is that.
local function dropGoal()
    if mode ~= "compass" then return SPACE.s8 end
    local name = compass.name:GetText()
    return SPACE.s8 + (compass.words:GetStringHeight() or 0) + (name and name ~= "" and 2 + (compass.name:GetStringHeight() or 0) or 0) + SPACE.s10
end
local function dropTo(y)
    list.drop = y
    list:ClearAllPoints()
    list:SetPoint("TOP", face, "BOTTOM", 0, -y)
end
local function dropping(l, t) dropTo(l.dropFrom + (l.goal - l.dropFrom) * t) end
local function hang()
    local goal = dropGoal()
    if fight or goal == list.goal then return end
    list.goal, list.dropFrom = goal, list.drop or goal
    if #rows == 0 then
        Anim.Stop(list, "drop")
        dropTo(goal)
    else
        Anim.Tween(list, "drop", Anim.MOVE, dropping)
    end
end

-- Puts the rows under each other, as far open as each is, in the middle under the radar.
local function arrange()
    local y = 0
    if not fight then
        width = 0
        for _, r in ipairs(rows) do width = math.max(width, PORTRAIT + SPACE.s10 + r.text:GetStringWidth()) end
    end
    for _, r in ipairs(rows) do
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", list, "TOP", -width / 2, -y - r.slide)
        r:SetAlpha(r.strength)
        y = y + ROW * r.open
    end
end

-- The silver dragon the game puts around a rare elite's portrait on the target frame, in the same place on ours:
-- there the portrait is 58 across, its middle 55 left of and 48 under the corner the dragon is 11 and 8 from.
local DRAGON, WHOLE, INNER = "ui-hud-unitframe-target-portraiton-boss-rare-silver", 58, PORTRAIT - 4
local SILVER = { 0.75, 0.78, 0.82, 1 }
local function setRare(r, rare)
    if rare and not r.dragon then
        r.dragon = r:CreateTexture(nil, "OVERLAY")
        local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(DRAGON)
        if info then
            local scale = INNER / WHOLE
            r.dragon:SetAtlas(DRAGON)
            r.dragon:SetSize(info.width * scale, info.height * scale)
            r.dragon:SetPoint("CENTER", r.ring, "CENTER", (44 - info.width / 2) * scale, (40 - info.height / 2) * scale)
        end
    end
    if r.dragon then r.dragon:SetShown(rare) end
    if rare then Widget.SetColor(r.ring, SILVER) else Widget.SetAccentGradient(r.ring, "VERTICAL") end
end

local function newRow()
    local r = CreateFrame("Frame", nil, list)
    r:SetSize(1, ROW)
    r:EnableMouse(false)
    r.ring = Widget.CreateTexture(r, "BACKGROUND", 0, Widget.MEDIA .. "Disc")
    r.ring:SetSize(PORTRAIT, PORTRAIT)
    r.ring:SetPoint("TOPLEFT")
    Widget.SetAccentGradient(r.ring, "VERTICAL")
    r.portrait = r:CreateTexture(nil, "ARTWORK") -- the game draws portraits round
    r.portrait:SetPoint("TOPLEFT", r.ring, 2, -2)
    r.portrait:SetPoint("BOTTOMRIGHT", r.ring, -2, 2)
    local mask = r.CreateMaskTexture and r:CreateMaskTexture()
    if mask then -- where it doesn't
        mask:SetTexture(Widget.MEDIA .. "Disc", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(r.portrait)
        r.portrait:AddMaskTexture(mask)
    end
    r.back = Widget.CreateTexture(r, "BORDER", 0, Widget.MEDIA .. "Disc")
    r.back:SetPoint("TOPLEFT", r.ring, 2, -2)
    r.back:SetPoint("BOTTOMRIGHT", r.ring, -2, 2)
    Widget.SetColor(r.back, COLORS.fill)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.icon:SetPoint("CENTER", r.ring)
    Widget.SetColor(r.icon, COLORS.accent)
    r.text = Widget.CreateText(r, "QuestCompletionGuideFontBodyMedium")
    r.text:SetPoint("LEFT", r.ring, "RIGHT", SPACE.s10, 0)
    return r
end

local function opening(r, t)
    r.strength = r.from + ((r.leaving and 0 or 1) - r.from) * t
    r.open = r.fixed and 1 or r.strength
    arrange()
end

local function sliding(r, t)
    r.slide = r.slideFrom * (1 - t)
    arrange()
end

-- Whether the rows have to stay as they are: in a fight the buttons can't move along, and under the mouse you would
-- click another one than you meant to.
local function held() return fight or QCG.OnRadarButton and QCG.OnRadarButton() or false end

-- Puts the nearest first. `place`: [guid] = its place among what is about.
local function sort(place)
    if held() then return end
    local was, y = {}, 0
    for i, r in ipairs(rows) do
        -- One on its way out stays where it is: behind the one before it.
        r.place = r.leaving and (i > 1 and rows[i - 1].place or 0) or place[r.guid]
        r.order, was[r] = i, y + r.slide
        y = y + ROW * r.open
    end
    table.sort(rows, function(a, b)
        if a.place ~= b.place then return a.place < b.place end
        return a.order < b.order
    end)
    y = 0
    for i, r in ipairs(rows) do
        if r.order ~= i then
            r.slideFrom = was[r] - y
            r.slide = r.slideFrom
            Anim.Tween(r, "slide", Anim.MOVE, sliding)
        end
        y = y + ROW * r.open
    end
end

local function gone(r)
    if r.fixed then return end -- its place stays empty until the fight is over
    for i, other in ipairs(rows) do
        if other == r then table.remove(rows, i); break end
    end
    r:Hide()
    spare[#spare + 1] = r
    arrange()
end

local function leave(r)
    if r.leaving then return end
    r.leaving, r.from = true, r.strength
    Anim.Tween(r, "open", Anim.MOVE, opening, nil, gone)
end

-- `unit`: to tell how far it is by, or a `mark` on the minimap.
local function found(id, guid, unit, mark)
    local u = known[guid]
    if not u then
        seen = seen + 1
        u = { id = id, guid = guid, order = seen }
        u.rare = isRare(u)
        known[guid] = u
    end
    u.mark = mark or u.mark
    u.cont, u.north, u.west = QCG:PlayerWorldPos()
    u.at, u.moved, u.unit = GetTime(), 0, unit or u.unit
    u.yards = unit and yardsTo(unit) or mark and yardsToMark(mark) or u.yards
    if unit and plates[unit] then u.plate = unit end
end

-- Its row: the one it has, or a new one. Its portrait needs a unit; until there is one it has the guide's icon.
local function enlist(u)
    local r
    for _, other in ipairs(rows) do if other.guid == u.guid then r = other end end
    if not r and fight then -- in the place, and under the button, of one of its kind that died
        for _, other in ipairs(rows) do if not r and other.fixed and other.leaving and other.id == u.id then r = other end end
    end
    if not r then
        r = table.remove(spare) or newRow()
        r.strength, r.open, r.from, r.leaving, r.fixed, r.slide = 0, 0, 0, true, nil, 0
        rows[#rows + 1] = r
        r:Show()
    end
    if r.guid ~= u.guid then
        r.id, r.guid, r.drawn = u.id, u.guid, nil
        local number = tonumber(u.id:sub(2))
        r.text:SetText(isMob(u) and QCG:NpcName(number) or QCG:ObjectName(number))
        r.portrait:Hide()
        QCG.SetGuideIcon(r.icon, u.rare and "rare" or isMob(u) and "kill" or "use")
        setRare(r, u.rare)
        r.icon:Show()
    end
    if u.unit and isMob(u) and not r.drawn then
        SetPortraitTexture(r.portrait, u.unit)
        r.portrait:Show()
        r.icon:Hide()
        r.drawn = true
    end
    if r.leaving then
        r.leaving, r.from = nil, r.strength
        Anim.Tween(r, "open", Anim.MOVE, opening)
    end
end

-- Calls fn(id, guid, unit, dead, mark) for everything near you that is in `wanted`. A mark has no unit.
function QCG:EachNear(wanted, fn)
    local function look(unit)
        local id, guid = whatIs(UnitGUID(unit))
        if id and wanted[id] then fn(id, guid, unit, readable(UnitIsDead(unit)) or false) end
    end
    for unit in pairs(plates) do look(unit) end
    for _, unit in ipairs(LOOKED_AT) do look(unit) end
    for _, mark in ipairs(C_VignetteInfo and readable(C_VignetteInfo.GetVignettes()) or {}) do
        local info = readable(C_VignetteInfo.GetVignetteInfo(mark))
        local id, guid = whatIs(info and info.objectGUID)
        if id and wanted[id] and readable(info.onMinimap) then fn(id, guid, nil, readable(info.isDead) or false, mark) end
    end
end

-- Whether one is still about. The game doesn't say when a mob you only looked at walks off or goes out of sight, so
-- it counts as there until it is dead or you have gone some way from where you saw it.
local function about(u)
    local cont, north, west = QCG:PlayerWorldPos()
    if not (isMob(u) and cont and u.cont) then return GetTime() - u.at <= LINGER end
    local yards = QCG:Yards(cont, north, west, u.cont, u.north, u.west)
    u.moved = yards or 0 -- at least about as far off as you have gone since
    return yards ~= nil and yards <= RANGE
end

-- Lays the buttons (Buttons.lua) over the mobs in the list, once they are in their places, to target them, and over
-- the radar, to look for more. That one goes when a fight is `starting`.
local function cover(starting)
    if fight or not QCG.CoverRadar then return end
    local over = {}
    for _, r in ipairs(mode and list.drop == list.goal and rows or {}) do
        local left, top = r:GetLeft(), r:GetTop()
        if left and top and not r.leaving and r.open == 1 and r.slide == 0 and isMob(r) then
            over[#over + 1] = { row = r, unit = known[r.guid] and known[r.guid].plate, name = QCG:NpcName(tonumber(r.id:sub(2))), left = left - SPACE.s8, top = top + (ROW - PORTRAIT) / 2,
                width = PORTRAIT + SPACE.s10 + r.text:GetStringWidth() + 2 * SPACE.s8, height = ROW }
        end
    end
    QCG:CoverRadar(over)
    local names, had = {}, {}
    for id in pairs(mode == "radar" and not starting and QCG:WantedNear() or {}) do
        local name = id:sub(1, 1) == "n" and QCG:NpcName(tonumber(id:sub(2)))
        if name and not had[name] then had[name] = true; names[#names + 1] = name end
    end
    table.sort(names)
    local left, top = face:GetLeft(), face:GetTop()
    if left and top then QCG:CoverScan(names, left, top, SIZE) end
end

-- A click that found nobody: it is not there any more, or not near enough to target. One the game still marks on
-- the minimap stays.
function QCG.RadarMissed(r)
    if known[r.guid] and known[r.guid].mark then return end
    known[r.guid] = nil
    leave(r)
end

-- Everything about, rares before the rest and then nearest first, those as near as each other in the order they came.
local function nearest()
    local out = {}
    for _, u in pairs(known) do
        u.far = math.max(u.yards or BEYOND, u.moved)
        out[#out + 1] = u
    end
    table.sort(out, function(a, b)
        if a.rare ~= b.rare then return a.rare end
        if a.far ~= b.far then return a.far < b.far end
        return a.order < b.order
    end)
    return out
end

-- What to list: what the step is after under the radar, and any rare.
local function wantedNow()
    local wanted = mode == "radar" and QCG:WantedNear() or {}
    return setmetatable(wanted, { __index = QCG.db.radarRares and QCG.RarePrey and QCG:RarePrey() or nil })
end

-- `keep`: leave the buttons as they are.
local function scan(keep)
    local wanted = mode and wantedNow() or nil
    for _, u in pairs(known) do u.unit, u.plate, u.mark = nil, nil, nil end -- a unit can be another one by now
    if wanted then
        QCG:EachNear(wanted, function(id, guid, unit, dead, mark) if dead then known[guid] = nil else found(id, guid, unit, mark) end end)
    end
    for guid, u in pairs(known) do
        if not (wanted and wanted[u.id] and about(u)) then known[guid] = nil end
    end
    -- The nearest few are listed; the ones that are, stay while the rows have to.
    local near, place, listed, n = nearest(), {}, {}, 0
    for i, u in ipairs(near) do place[u.guid] = i end
    for _, r in ipairs(held() and rows or {}) do
        if known[r.guid] and not r.leaving then listed[r.guid], n = true, n + 1 end
    end
    for _, u in ipairs(near) do
        if n < MOST and not listed[u.guid] then listed[u.guid], n = true, n + 1 end
    end
    for i = #rows, 1, -1 do
        if not listed[rows[i].guid] then leave(rows[i]) end
    end
    for _, u in ipairs(near) do if listed[u.guid] then enlist(u) end end
    sort(place)
    local off = C_CVar and (C_CVar.GetCVar("nameplateShowEnemies") == "0" or C_CVar.GetCVar("nameplateShowAll") == "0")
    local none = GetTime() < noneUntil
    radar.hint:SetText(none and "None near" or "Turn on enemy nameplates to find mobs")
    radar.hint:SetShown(#rows == 0 and (none or off) or false)
    if not keep then cover() end
end

-- The click on the radar has targeted one, or nobody new: into the list with it, before it looks for the next.
function QCG.ScanHit()
    if mode == "radar" then scan(true) end
end

function QCG.RadarPressed()
    rushUntil = GetTime() + RUSH
    C_Timer.After(0.3, function()
        if mode == "radar" and #rows == 0 then noneUntil = GetTime() + TOLD end
    end)
end

---------------------------------------------------------------------- nameplates
-- A mob without a nameplate is only there for an addon once you point at it, and the game may be set to give
-- them one only in a fight, or never. So while the radar is up, and where a rare can be, they are on, and as you had them again after. Not in
-- a fight, when the game doesn't let an addon set this.
local PLATES = { nameplateShowEnemies = 1, nameplateShowAll = 1, nameplateMaxDistance = 41 } -- at least this
local PLATES_STAY = 5 -- seconds after the radar, so walking along the edge of an area doesn't make them blink
local radarAt -- when it was last up
local ASK, askedAt, canBeNear = 1, 0, false -- seconds between looks at whether a rare can be near
local platesAsked = false -- set since the radar came up, or since the last fight: what you change after that stays

local function giveBackPlates()
    local were = QCG.db and QCG.db.platesWere
    if not were or InCombatLockdown() then return end
    for name, was in pairs(were) do
        if tonumber(C_CVar.GetCVar(name)) == PLATES[name] then C_CVar.SetCVar(name, was) end
    end
    QCG.db.platesWere = nil
end

local function tendPlates()
    if not (C_CVar and C_CVar.SetCVar and QCG.db) or InCombatLockdown() then return end
    if QCG.db.radarPlates and QCG.db.arrow and QCG.RareCanBeNear and GetTime() - askedAt >= ASK then
        askedAt, canBeNear = GetTime(), QCG:RareCanBeNear()
    end
    if (mode == "radar" or canBeNear and QCG.db.arrow) and QCG.db.radarPlates then
        radarAt = GetTime()
        if platesAsked then return end
        platesAsked = true
        local were = QCG.db.platesWere or {}
        for name, want in pairs(PLATES) do
            local now = C_CVar.GetCVar(name)
            if tonumber(now) and tonumber(now) < want then
                were[name] = were[name] or now
                C_CVar.SetCVar(name, tostring(want))
            end
        end
        QCG.db.platesWere = next(were) and were or nil -- kept with the settings: you may leave the game with them on
    elseif not (radarAt and GetTime() - radarAt < PLATES_STAY and QCG.db.radarPlates) then
        platesAsked = false
        giveBackPlates()
    end
end

-- A fight: whatever is moving is put where it was going, and the buttons over it.
local function fightStarts()
    if not mode then return end
    Anim.Stop(hud, "move")
    place(0)
    Anim.Stop(list, "drop")
    dropTo(list.goal)
    for i = #rows, 1, -1 do
        local r = rows[i]
        Anim.Stop(r, "open")
        Anim.Stop(r, "slide")
        r.strength, r.open, r.slide = 1, 1, 0
        if r.leaving then gone(r) end
    end
    arrange()
    cover(true)
    fight = #rows > 0
    for _, r in ipairs(rows) do r.fixed = true end
end
local function closing(r, t)
    r.open = 1 - t
    arrange()
end
local function fightEnds()
    fight = false
    for _, r in ipairs(rows) do
        r.fixed = nil
        if r.leaving then
            r.strength = 0
            Anim.Tween(r, "open", Anim.MOVE, closing, nil, gone)
        end
    end
end

local events = CreateFrame("Frame")
local on = {
    NAME_PLATE_UNIT_ADDED = function(unit) plates[unit] = true end,
    NAME_PLATE_UNIT_REMOVED = function(unit)
        plates[unit] = nil
        local id, guid = whatIs(UnitGUID(unit))
        if id and readable(UnitIsDead(unit)) then known[guid] = nil end
    end,
    PLAYER_REGEN_DISABLED = fightStarts,
    PLAYER_REGEN_ENABLED = function()
        platesAsked = false -- other addons change nameplates after a fight
        fightEnds()
    end,
    PLAYER_LOGOUT = giveBackPlates,
}
for event in pairs(on) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, ...) on[event](...) end)

---------------------------------------------------------------------- what it shows
-- Asks Nav.lua where to go, and shows that: the compass, the radar, or nothing.
local function look()
    local want, yards, way, words, name = QCG:Heading()
    if fight then
        want = mode -- the buttons over the list can't be moved or taken away in one
    elseif want ~= "radar" and QCG.db.arrow then
        -- The radar stays for the mobs in its list, until they are dead or out of range. The compass has room for a
        -- rare, but without anywhere to go it takes the radar to show one.
        local listed = not want and QCG.RareAbout and QCG:RareAbout()
        for _, r in ipairs(mode == "radar" and rows or {}) do
            if not r.leaving and isMob(r) then listed = listed or isRare(r) ~= (want ~= nil) end
        end
        if listed then want = "radar" end
    end
    if want ~= mode then
        if want and not hud then create() end
        if want then
            local on, off = want == "radar" and radar or compass, want == "radar" and compass or radar
            if mode then
                fade(on, 1)
                fade(off, 0)
            else -- it comes with the right one in it
                for f, alpha in pairs({ [on] = 1, [off] = 0 }) do
                    Anim.Stop(f, "fade")
                    f:SetAlpha(alpha)
                    f:SetShown(alpha == 1)
                end
                fade(hud, 1)
                Anim.Move(hud, 0, 0, FADE)
            end
            if want == "compass" and mode ~= "compass" then turned = nil end
        else
            fade(hud, 0)
            Anim.Move(hud, 0, SLIDE, FADE)
        end
        mode = want
        if want ~= "compass" then hang() end
        scan()
    end
    if want ~= "compass" or not (yards or words) then return end
    bearing = way
    compass.needle:SetShown(way ~= nil)
    compass.words:SetText(words or string.format("%d yd", yards))
    compass.name:SetText(name or "")
    hang()
end
function QCG:UpdateCompass() look() end

-- The angle from `a` to `b` the short way round.
local function apart(a, b) return (b - a + pi) % (2 * pi) - pi end

local sinceLook, sinceScan = 0, 0
events:SetScript("OnUpdate", function(_, elapsed)
    sinceLook, sinceScan = sinceLook + elapsed, sinceScan + elapsed
    if sinceLook >= LOOK then
        sinceLook = 0
        look()
    end
    local due = sinceScan >= SCAN
    if due then
        sinceScan = 0
        tendPlates()
    end
    if not (hud and hud:IsShown()) then return end
    if due then scan() end
    -- Bearing and facing both count anticlockwise from north, as a texture's rotation does.
    local facing = GetPlayerFacing() or 0
    if compass:IsShown() then
        compass.card:SetRotation(-facing)
        if bearing then
            local goal = bearing - facing
            turned = turned and turned + apart(turned, goal) * math.min(1, elapsed * 10) or goal
            compass.needle:SetRotation(turned)
        end
    end
    if radar:IsShown() then
        swept = (swept + elapsed / SWEEP * (GetTime() < rushUntil and 4 or 1)) % 1
        radar.sweep:SetRotation(-swept * 2 * pi)
    end
end)
QCG.CompassForTest = function() return mode, rows, hud, compass, radar end -- for tools/test
