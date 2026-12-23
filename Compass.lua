--[[ The compass and the radar, at the top of the screen. The compass's needle points the way to the
waypoint (Nav.lua) and its card turns with you, so straight ahead is up. Where you search for what the
guide's step wants it becomes a radar, and what the step is after that shows up near you is listed under it
with its portrait. None of it takes the mouse. ]]--
local ADDON, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local Widget, Anim = QCG.UI.Widget, QCG.UI.Anim
local COLORS, SPACE = Widget.COLORS, Widget.SPACE

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local SIZE = 116 -- across
local FADE, SLIDE = 0.25, 12 -- seconds to come and go, and how far it slides down as it does
local SWEEP = 2.4 -- seconds for the radar to go round once
local LOOK, SCAN = 0.05, 0.25 -- seconds between looks at where you are, and at what is near you
local LINGER = 2 -- seconds something stays listed after it was last seen
local ROW, PORTRAIT, MOST = 40, 32, 5 -- the list under the radar: a row, its portrait, and how many rows
local pi = math.pi

local hud, face, compass, radar, list
local mode -- what it is, or is fading to: "compass", "radar" or nothing
local bearing, turned -- the way to go, from north; the needle's angle on the screen
local swept = 0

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

-- The middle of the face stays in the middle of the top third of the screen, with room for the list under it.
local function place(y)
    hud:ClearAllPoints()
    hud:SetPoint("TOP", UIParent, "TOP", 0, y or 0)
    face:ClearAllPoints()
    face:SetPoint("CENTER", hud, "TOP", 0, -math.max(SIZE / 2 + SPACE.s12, (UIParent:GetHeight() or 0) / 6))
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
    radar.hint:SetText("Turn on enemy nameplates to find mobs")
    radar.hint:Hide()
    local rim = part(2)
    rim:SetAlpha(1)
    rim:Show()
    Widget.SetAccentGradient(picture(rim, "CompassRim"), "VERTICAL")

    list = CreateFrame("Frame", nil, hud)
    list:SetPoint("TOP", face, "BOTTOM", 0, -SPACE.s8)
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
local events = CreateFrame("Frame")
events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
events:SetScript("OnEvent", function(_, event, unit) plates[unit] = event == "NAME_PLATE_UNIT_ADDED" or nil end)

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

local rows, spare = {}, {} -- on the screen, top first: { id, guid, name, seen, open = 0 to 1, leaving }; and to use again

-- Puts the rows under each other, as far open as each is, in the middle under the radar.
local function arrange()
    local y, wide = 0, 0
    for _, r in ipairs(rows) do wide = math.max(wide, PORTRAIT + SPACE.s10 + r.text:GetStringWidth()) end
    for _, r in ipairs(rows) do
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", list, "TOP", -wide / 2, -y)
        r:SetAlpha(r.open)
        y = y + ROW * r.open
    end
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
    r.open = r.from + ((r.leaving and 0 or 1) - r.from) * t
    arrange()
end

local function gone(r)
    for i, other in ipairs(rows) do
        if other == r then table.remove(rows, i); break end
    end
    r:Hide()
    spare[#spare + 1] = r
    arrange()
end

local function leave(r)
    if r.leaving then return end
    r.leaving, r.from = true, r.open
    Anim.Tween(r, "open", Anim.MOVE, opening, nil, gone)
end

-- `unit`: to draw its portrait from. Without one it has the guide's icon for what it is.
local function found(id, guid, unit)
    local r
    for _, other in ipairs(rows) do if other.id == id then r = other end end
    if not r then
        if #rows >= MOST then return end
        r = table.remove(spare) or newRow()
        r.id, r.guid, r.drawn, r.open, r.from, r.leaving = id, nil, nil, 0, 0, true
        local number = tonumber(id:sub(2))
        r.text:SetText(id:sub(1, 1) == "n" and QCG:NpcName(number) or QCG:ObjectName(number))
        r.portrait:Hide()
        QCG.SetGuideIcon(r.icon, id:sub(1, 1) == "n" and "kill" or "use")
        r.icon:Show()
        rows[#rows + 1] = r
        r:Show()
    end
    r.seen = GetTime()
    if unit and id:sub(1, 1) == "n" and not (r.drawn and r.guid == guid) then
        SetPortraitTexture(r.portrait, unit)
        r.portrait:Show()
        r.icon:Hide()
        r.guid, r.drawn = guid, true
    end
    if r.leaving then
        r.leaving, r.from = nil, r.open
        Anim.Tween(r, "open", Anim.MOVE, opening)
    end
end

-- Calls fn(id, guid, unit, dead) for everything near you that is in `wanted`. A mark has no unit.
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
        if id and wanted[id] and readable(info.onMinimap) then fn(id, guid, nil, readable(info.isDead) or false) end
    end
end

local function scan()
    local wanted = mode == "radar" and QCG:WantedNear() or nil
    if wanted then
        QCG:EachNear(wanted, function(id, guid, unit, dead) if not dead then found(id, guid, unit) end end)
    end
    radar.hint:SetShown(#rows == 0 and C_CVar and C_CVar.GetCVar("nameplateShowEnemies") == "0" or false)
    for i = #rows, 1, -1 do
        local r = rows[i]
        if not (wanted and wanted[r.id]) or GetTime() - r.seen > LINGER then leave(r) end
    end
end

---------------------------------------------------------------------- what it shows
-- Asks Nav.lua where to go, and shows that: the compass, the radar, or nothing.
local function look()
    local want, yards, way, words, name = QCG:Heading()
    -- A rare that turns up is worth a look wherever you are going: the radar shows it for a while.
    if QCG.db.arrow and QCG.NewRareNear and QCG:NewRareNear() then want = "radar" end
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
        scan()
    end
    if want ~= "compass" then return end
    bearing = way
    compass.needle:SetShown(way ~= nil)
    compass.words:SetText(words or string.format("%d yd", yards))
    compass.name:SetText(name or "")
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
    if not (hud and hud:IsShown()) then return end
    if sinceScan >= SCAN then
        sinceScan = 0
        scan()
    end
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
        swept = (swept + elapsed / SWEEP) % 1
        radar.sweep:SetRotation(-swept * 2 * pi)
    end
end)
QCG.CompassForTest = function() return mode, rows, hud, compass, radar end -- for tools/test
