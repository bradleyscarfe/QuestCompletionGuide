--[[ Our own waypoint and arrow. The waypoint is a marker on the world map; the arrow, in the top of
the guide window, turns toward the waypoint and shows how far it is. The guide points both at its
next step; a click on a quest in the list or on a map pin points them there instead. ]]--
local ADDON, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local Widget = QCG.UI.Widget
local COLORS = Widget.COLORS

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local ARRIVED_YARDS = 10
local atan2, sqrt, pi = math.atan2, math.sqrt, math.pi

local target -- { map, x, y (percent), title, sub }

---------------------------------------------------------------------- positions
-- World position in yards (north, west) and the continent, from a map position in percent.
local worldCache = {}
function QCG:WorldPos(map, x, y)
    if not (map and x and y and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    local key = map .. ":" .. x .. ":" .. y
    local c = worldCache[key]
    if c == nil then
        local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
        if ok and cont and pos then
            local north, west = pos:GetXY()
            c = { cont, north, west }
        else
            c = false
        end
        worldCache[key] = c
    end
    if c then return c[1], c[2], c[3] end
end

-- The player's world position, or nil inside instances and where the map has no position.
function QCG:PlayerWorldPos()
    local map = C_Map.GetBestMapForUnit("player")
    if not map then return end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return end
    local px, py = pos:GetXY()
    if not px or (px == 0 and py == 0) then return end
    local ok, cont, w = pcall(C_Map.GetWorldPosFromMapPos, map, pos)
    if not (ok and cont and w) then return end
    local north, west = w:GetXY()
    return cont, north, west
end

-- Yards between two world positions; nil when they are on different continents.
function QCG:Yards(c1, n1, w1, c2, n2, w2)
    if not (c1 and c2) or c1 ~= c2 then return end
    local dn, dw = n2 - n1, w2 - w1
    return sqrt(dn * dn + dw * dw)
end

---------------------------------------------------------------------- the arrow
-- It sits in the top of the guide window. Only a waypoint you set yourself while the guide is
-- closed has it float on its own, with what it points at under it.
local arrow
local home -- the guide window, once it is made
local inArea = false -- inside the area of the guide's step

local function docked() return home and home:IsShown() end

local function placeArrow()
    arrow:ClearAllPoints()
    arrow.dist:ClearAllPoints()
    if docked() then
        arrow:SetParent(home)
        arrow:SetFrameLevel(home:GetFrameLevel() + 5)
        arrow:SetSize(32, 32)
        arrow:SetPoint("RIGHT", home.beside, "LEFT", -8, 0)
        arrow.dist:SetPoint("RIGHT", arrow, "LEFT", -4, 0)
    else
        arrow:SetParent(UIParent)
        arrow:SetSize(64, 64)
        local pos = QCG.db.arrowPos
        if pos then
            arrow:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3])
        else
            arrow:SetPoint("TOP", UIParent, "TOP", 0, -140)
        end
        arrow.dist:SetPoint("TOP", arrow.sub, "BOTTOM", 0, -2)
    end
    arrow.title:SetShown(not docked())
    arrow.sub:SetShown(not docked())
end

-- The guide window calls this when it is made, opened and closed.
function QCG:DockArrow(window)
    home = window
    if arrow then
        placeArrow()
        self:UpdateArrow()
    end
end

local function createArrow()
    arrow = CreateFrame("Button", "QuestCompletionGuideArrow", UIParent)
    arrow:SetMovable(true)
    arrow:EnableMouse(true)
    arrow:RegisterForDrag("LeftButton")
    arrow:RegisterForClicks("RightButtonUp")
    arrow:SetClampedToScreen(true)
    arrow:SetScript("OnDragStart", function(self) if not docked() then self:StartMoving() end end)
    arrow:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if docked() then return end
        local point, _, _, x, y = self:GetPoint()
        QCG.db.arrowPos = { point, x, y }
    end)
    arrow:SetScript("OnClick", function()
        -- Drops a waypoint you set yourself; the guide's own step comes straight back.
        QCG:ClearTarget()
        QCG:UpdateGuideTarget()
    end)
    arrow:SetScript("OnEnter", function(self)
        if not target then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(target.title, 1, 1, 1, true)
        if target.sub ~= "" then GameTooltip:AddLine(target.sub, 1, 0.82, 0, true) end
        if target.source ~= "guide" then
            GameTooltip:AddLine("Your own waypoint. Right-click to drop it.", 0.6, 0.6, 0.6, true)
        end
        GameTooltip:Show()
    end)
    arrow:SetScript("OnLeave", GameTooltip_Hide)

    arrow.icon = arrow:CreateTexture(nil, "ARTWORK")
    arrow.icon:SetAllPoints()
    arrow.icon:SetTexture(MEDIA .. "Arrow")
    arrow.title = Widget.CreateText(arrow, "QuestCompletionGuideFontH1", "CENTER")
    arrow.title:SetPoint("TOP", arrow, "BOTTOM", 0, -2)
    arrow.sub = Widget.CreateText(arrow, "QuestCompletionGuideFontSmall", "CENTER")
    arrow.sub:SetPoint("TOP", arrow.title, "BOTTOM", 0, -2)
    arrow.dist = Widget.CreateText(arrow, "QuestCompletionGuideFontBody", "CENTER")
    placeArrow()

    local elapsed, looked = 0, 0
    arrow:SetScript("OnUpdate", function(_, dt)
        elapsed, looked = elapsed + dt, looked + dt
        if elapsed < 0.05 then return end
        elapsed = 0
        if looked > 0.3 then
            looked = 0
            QCG:LookForArea()
        end
        QCG:UpdateArrow()
    end)
    arrow:Hide()
end

-- Whether you are where the guide's step is done (Guide.lua knows where its mobs are).
function QCG:LookForArea()
    inArea = target and target.source == "guide" and target.area and self:InStepArea(target.area, inArea) or false
end

-- Colour from green (straight ahead) through brass to red (behind).
local function headingColor(rel)
    local off = math.abs(rel) / pi * 2 -- 0 ahead, 1 to the side, 2 behind
    if off < 1 then return Widget.MixColors(COLORS.positive, COLORS.accent, off) end
    return Widget.MixColors(COLORS.accent, COLORS.danger, off - 1)
end

function QCG:UpdateArrow()
    if not (arrow and target) then return end
    local tc, tn, tw = self:WorldPos(target.map, target.x, target.y)
    local pc, pn, pw = self:PlayerWorldPos()
    local yards = self:Yards(pc, pn, pw, tc, tn, tw)
    local there = inArea or yards and yards <= ARRIVED_YARDS
    -- In the guide it is gone once you're there, and where the game gives no position to point from.
    local on = not (docked() and (there or not pc))
    arrow.icon:SetShown(on)
    arrow.dist:SetShown(on)
    arrow:EnableMouse(on)
    if not on then return end
    local icon = arrow.icon
    if not yards then
        icon:SetRotation(0)
        Widget.SetColor(icon, COLORS.textDisabled)
        arrow.dist:SetText(tc and pc and (docked() and "Far away" or "On another continent") or "No position here")
        return
    end
    if there then
        icon:SetRotation(0)
        Widget.SetColor(icon, COLORS.text)
        arrow.dist:SetText("You're there")
        return
    end
    -- Bearing and facing both count anticlockwise from north, as the texture's rotation does.
    local bearing = atan2(tw - pw, tn - pn)
    local rel = bearing - (GetPlayerFacing() or 0)
    rel = (rel + pi) % (2 * pi) - pi
    icon:SetRotation(rel)
    Widget.SetColor(icon, headingColor(rel))
    arrow.dist:SetText(string.format("%d yd", yards))
end

---------------------------------------------------------------------- the target
-- Points the arrow and the map marker at a place. source "guide" targets follow the guide;
-- any other target stays until the guide's next step changes or it is cleared. `area`: what is done
-- there (an objective of the guide), when it is spread over an area.
function QCG:SetTarget(map, x, y, title, sub, source, area)
    if not (map and x and y) then return false end
    target = { map = map, x = x, y = y, title = title or "", sub = sub or "", source = source, area = area }
    if not arrow then createArrow() end
    arrow.title:SetText(target.title)
    arrow.sub:SetText(target.sub)
    if self.db.arrow then arrow:Show() end
    self:LookForArea()
    self:UpdateArrow()
    self:RefreshTargetPin()
    return true
end

function QCG:ClearTarget()
    target = nil
    if arrow then arrow:Hide() end
    self:RefreshTargetPin()
end

function QCG:GetTarget() return target end

-- The list and the map pins used to set the game's own waypoint; they now set ours.
function QCG:SetWaypoint(map, x, y, title, sub)
    return self:SetTarget(map, x, y, title, sub, "manual")
end

function QCG:ToggleArrow()
    self.db.arrow = not self.db.arrow
    if arrow then
        if self.db.arrow and target then arrow:Show() else arrow:Hide() end
    end
    if self.db.arrow then self:UpdateGuideTarget() end
    print("|cffffd100QuestCompletionGuide|r arrow " .. (self.db.arrow and "on" or "off"))
end

---------------------------------------------------------------------- the map marker
QuestCompletionGuideTargetPinMixin = CreateFromMixins(MapCanvasPinMixin)
local TargetPin = QuestCompletionGuideTargetPinMixin

function TargetPin:CheckMouseButtonPassthrough(...)
    if InCombatLockdown() then return end
    MapCanvasPinMixin.CheckMouseButtonPassthrough(self, ...)
end

function TargetPin:OnAcquired(t)
    self.target = t
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI", 1)
    self:SetScalingLimits(1, 1.0, 1.2)
    self:SetSize(26, 26)
    self:SetPosition(t.x / 100, t.y / 100)
    self.Texture:SetTexture(MEDIA .. "Waypoint")
    Widget.SetColor(self.Texture, COLORS.accent)
end

function TargetPin:OnMouseEnter()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.target.title, 1, 1, 1)
    if self.target.sub ~= "" then GameTooltip:AddLine(self.target.sub, 1, 0.82, 0) end
    GameTooltip:AddLine("Right-click the arrow to clear it", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

function TargetPin:OnMouseLeave() GameTooltip:Hide() end

local TargetProvider = CreateFromMixins(MapCanvasDataProviderMixin)
local TARGET_TEMPLATE = "QuestCompletionGuideTargetPinTemplate"

function TargetProvider:RemoveAllData()
    if self:GetMap() then self:GetMap():RemoveAllPinsByTemplate(TARGET_TEMPLATE) end
end

function TargetProvider:RefreshAllData()
    if not self:GetMap() then return end
    self:RemoveAllData()
    if not target then return end
    local map = self:GetMap():GetMapID()
    if map == target.map then
        self:GetMap():AcquirePin(TARGET_TEMPLATE, target)
    end
end

if WorldMapFrame and WorldMapFrame.AddDataProvider then
    WorldMapFrame:AddDataProvider(TargetProvider)
end

function QCG:RefreshTargetPin()
    if WorldMapFrame and WorldMapFrame:IsShown() and TargetProvider:GetMap() then
        TargetProvider:RefreshAllData()
    end
end
