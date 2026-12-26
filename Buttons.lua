-- The Quest One: what the guide can do for you with a click. A line that names an NPC or
-- mobs targets them, and a list at the bottom has the items to use for the step's quests.
local _, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local Widget = QCG.UI.Widget
local COLORS = Widget.COLORS

-- Targeting and using an item need the game's secure buttons, and a frame that holds one can't be
-- moved, resized or hidden in combat. So these are not part of the guide's window: they are laid
-- over it by screen position. The items stay as they are until a fight is over. The ones over the
-- lines are hidden by the game during one, as the lines under them may move.
local SIZE, GAP, MAX = 40, Widget.SPACE.s4, 10
local MACRO_LIMIT = 255 -- the game's, for a button's macro text

---------------------------------------------------------------------- the items
-- Whether an item does something when used, by the game's own data. Nil until it has loaded.
local function hasUse(id)
    local spell = C_Item and C_Item.GetItemSpell
    return spell and spell(id) and true or false
end

-- The items for a stop, that are in your bags: those its quests have you use, and those that start one.
function QCG:StopItems(stop)
    local out, seen = {}, {}
    local function item(id, x)
        if not seen[id] and #out < MAX and self:ItemCount(id) > 0 then
            seen[id] = true
            out[#out + 1] = { item = id, x = x }
        end
    end
    for _, x in ipairs(stop and stop.steps or {}) do
        if not self:StepDone(x) then
            if x.kind == "accept" then
                for _, id in ipairs(self:Get(x.qid, "st_item") or {}) do item(id, x) end
            elseif x.kind == "do" then
                for _, id in ipairs(self:Get(x.qid, "qitems") or {}) do
                    if hasUse(id) then item(id, x) end
                end
            end
        end
    end
    return out
end

local buttons, holder = {}, nil
local entries, height = {}, 0 -- what is laid out now
local at -- where: { left, bottom }

-- The outline: gold under the mouse, else the colour of the item's quality.
local function border(b, lit)
    Widget.PaintSlices(b.ring, lit and COLORS.primary or Widget.QUALITY_COLORS[b.quality or 1] or Widget.QUALITY_COLORS[1])
end

local function tooltip(b)
    local e, tt = b.entry, GameTooltip
    if not e then return end
    border(b, true)
    tt:SetOwner(b, "ANCHOR_BOTTOM")
    if tt.SetItemByID then tt:SetItemByID(e.item) else tt:AddLine(QCG:ItemName(e.item)) end
    if e.x then tt:AddLine("For " .. QCG:Name(e.x.qid), 1, 1, 1) end
    tt:AddLine("Click: use it", 0.6, 0.6, 0.6)
    tt:Show()
end

local function makeButton(i)
    if not holder then
        holder = CreateFrame("Frame", "TheQuestOneButtons", UIParent)
        holder:SetSize(1, 1)
        holder:SetFrameStrata("HIGH")
        holder:Show()
    end
    local b = CreateFrame("Button", nil, holder, "SecureActionButtonTemplate")
    Widget.PaintSlices(Widget.AddRound(b, "BACKGROUND", 0, Widget.RADIUS.menu), COLORS.surfaceContainerHighest)
    b:SetFrameStrata("HIGH")
    b:SetFrameLevel(50) -- above the guide
    -- Acts on release, whatever the game's "on key down" setting is.
    b:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type1", "item")
    b:SetSize(SIZE, SIZE)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    Widget.CropIcon(b.icon)
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints(b.icon)
    local over = CreateFrame("Frame", nil, b) -- over the cooldown: the outline, and the count in its box
    over:SetAllPoints()
    over:SetFrameLevel(b:GetFrameLevel() + 10)
    b.box = Widget.CreateTexture(over, "ARTWORK")
    b.box:SetPoint("BOTTOMRIGHT", -1, 1)
    b.box:SetHeight(16)
    Widget.SetColor(b.box, COLORS.surface)
    b.count = Widget.CreateText(over, "TheQuestOneFontMono", "RIGHT")
    b.count:SetPoint("RIGHT", b.box, -2, 0)
    b.ring = Widget.CreateOutline(over, "OVERLAY", 0, b, Widget.RADIUS.menu)
    b:SetScript("OnEnter", tooltip)
    b:SetScript("OnLeave", function(self)
        border(self)
        GameTooltip_Hide()
    end)
    buttons[i] = b
    return b
end

-- Counts and cooldowns: only pictures, so these go on in combat too.
local function refreshItems()
    for _, b in ipairs(buttons) do
        local id = b.entry and b.entry.item
        if id then
            local n = QCG:ItemCount(id)
            b.count:SetText(n > 1 and n or "")
            b.box:SetShown(n > 1)
            b.box:SetWidth(math.ceil(b.count:GetStringWidth()) + 4)
            b.icon:SetDesaturated(n == 0)
            local get = C_Item and C_Item.GetItemCooldown or C_Container and C_Container.GetItemCooldown
            if get then
                pcall(function() b.cooldown:SetCooldown(get(id)) end)
            end
        end
    end
end

local function same(a, b)
    if #a ~= #b then return false end
    for i, e in ipairs(a) do
        if e.item ~= b[i].item then return false end
    end
    return true
end

-- Puts these on the bar, in rows of `width`; none empties it. Returns the height it takes in the
-- window. In a fight nothing changes: the bar keeps what it has, and its height.
function QCG:SetButtons(list, width)
    if holder and #list > 0 then holder:SetAlpha(1) end
    if InCombatLockdown() then refreshItems(); return height end
    if not same(list, entries) then
        entries = list
        local x, y = 0, 0
        for i, e in ipairs(list) do
            local b = buttons[i] or makeButton(i)
            b:SetAttribute("item1", "item:" .. e.item)
            b.icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.item) or "Interface\\Icons\\INV_Misc_QuestionMark")
            b.quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(e.item)
            border(b)
            b.cooldown:Clear()
            if x > 0 and x + SIZE > width then x, y = 0, y + SIZE + GAP end
            b.x, b.y = x, y
            x = x + SIZE + GAP
        end
        height = #list > 0 and y + SIZE or 0
        for i = #list + 1, #buttons do
            buttons[i].entry = nil
            buttons[i]:Hide()
        end
        at = nil
    end
    for i, e in ipairs(list) do buttons[i].entry = e end
    refreshItems()
    return height
end

-- Lays the bar with its top left corner at a place on the screen, from the bottom left of it.
function QCG:PlaceButtons(left, top)
    if InCombatLockdown() or #entries == 0 or not (left and top) then return end
    if at and at[1] == left and at[2] == top then return end
    at = { left, top }
    for i = 1, #entries do
        local b = buttons[i]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left + b.x, top - b.y)
        b:Show()
    end
end

-- With the guide closed. In a fight they can only be made invisible until it ends.
function QCG:HideButtons()
    if holder then holder:SetAlpha(0) end
    self:SetButtons({}, 1)
    self:CoverRows({}, 0)
end

---------------------------------------------------------------------- targeting from the lines
-- "/targetexact" for the first of these names that is about and alive; before that the `unit`, when it is known.
local function targetMacro(names, unit)
    local text = "/cleartarget"
    if unit then text = text .. "\n/target [@" .. unit .. ",exists,nodead] " .. unit end
    for _, name in ipairs(names) do
        local more = text .. "\n/targetexact [noexists][dead] " .. name
        if #more > MACRO_LIMIT then break end
        text = more
    end
    return text
end

local covers, coverHolder = {}, nil

local function makeCover(i)
    if not coverHolder then
        coverHolder = CreateFrame("Frame", "TheQuestOneTargets", UIParent, "SecureHandlerStateTemplate")
        coverHolder:SetSize(1, 1)
        RegisterStateDriver(coverHolder, "visibility", "[combat] hide; show")
    end
    local b = CreateFrame("Button", nil, coverHolder, "SecureActionButtonTemplate")
    b:SetFrameStrata("HIGH")
    b:SetFrameLevel(40) -- above the guide's lines
    b:RegisterForClicks("LeftButtonUp", "LeftButtonDown", "RightButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type1", "macro")
    -- What the line under it does when the mouse is on it.
    b:SetScript("OnEnter", function(self)
        self.over = self.row
        if self.over then self.over:GetScript("OnEnter")(self.over) end
    end)
    local function leave(self)
        local row = self.over
        self.over = nil
        if row then row:GetScript("OnLeave")(row) end
    end
    b:SetScript("OnLeave", leave)
    b:SetScript("OnHide", leave)
    b:HookScript("PostClick", function(self, mouse, down)
        if down or not self.row then return end
        if mouse == "RightButton" then
            QCG.GuideRowClick(self.row, mouse)
        elseif not IsModifierKeyDown() and not UnitExists("target") then -- nobody near
            if not self.row.entry.section.current then
                QCG.GuideRowClick(self.row, "RightButton")
            elseif UIErrorsFrame then
                UIErrorsFrame:AddMessage(self.names[1] .. (#self.names > 1 and " and the others aren't near" or " isn't near"), 1, 0.3, 0.3)
            end
        end
    end)
    covers[i] = b
    return b
end

-- Lays a button over each of the guide's lines on show that names someone to target. `bottom`: where
-- the lines are cut off.
function QCG:CoverRows(rows, count, bottom)
    if InCombatLockdown() or not RegisterStateDriver then return end
    local n = 0
    for i = 1, count do
        local row = rows[i]
        local names = row.entry.line and row.entry.line.names
        local left, top = row:GetLeft(), row:GetTop()
        local height = top and math.min(row.cover or row:GetHeight(), top - bottom) or 0
        if names and left and height > 1 then
            n = n + 1
            local b = covers[n] or makeCover(n)
            b.row, b.names = row, names
            local macro = targetMacro(names)
            if b.macro ~= macro then
                b.macro = macro
                b:SetAttribute("macrotext1", macro)
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            b:SetSize(row:GetWidth(), height)
            b:Show()
        end
    end
    for i = n + 1, #covers do
        covers[i].row = nil
        covers[i]:Hide()
    end
end

---------------------------------------------------------------------- targeting from the radar
-- Buttons over the mobs the radar found (Compass.lua). These stay through a fight, as that is when you want
-- them, so the list keeps its places until it is over.
local marks, markHolder = {}, nil

local function makeMark(i)
    if not markHolder then
        markHolder = CreateFrame("Frame", "TheQuestOneRadarTargets", UIParent)
        markHolder:SetSize(1, 1)
    end
    local b = CreateFrame("Button", nil, markHolder, "SecureActionButtonTemplate")
    b:SetFrameStrata("LOW") -- as the radar: under every window
    b:SetFrameLevel(40)
    b:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type1", "macro")
    if b.SetPassThroughButtons then pcall(b.SetPassThroughButtons, b, "RightButton") end -- to turn the camera
    local light = Widget.AddRound(b, "HIGHLIGHT", 0, Widget.RADIUS.pill)
    Widget.PaintSlices(light, Widget.WithAlpha(COLORS.onSurface, Widget.OPACITY.hover))
    b:HookScript("PostClick", function(self, _, down)
        if down or not self.row or IsModifierKeyDown() or UnitExists("target") then return end
        if UIErrorsFrame then UIErrorsFrame:AddMessage(self.name .. " isn't near", 1, 0.3, 0.3) end
        QCG.RadarMissed(self.row)
    end)
    marks[i] = b
    return b
end

-- `over`: { row, name, unit = its nameplate if it has one, left, top, width, height } for each.
function QCG:CoverRadar(over)
    if InCombatLockdown() then return end
    for i, o in ipairs(over) do
        local b = marks[i] or makeMark(i)
        b.row, b.name = o.row, o.name
        local macro = targetMacro({ o.name }, o.unit)
        if b.macro ~= macro then
            b.macro = macro
            b:SetAttribute("macrotext1", macro)
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", o.left, o.top)
        b:SetSize(o.width, o.height)
        b:Show()
    end
    for i = #over + 1, #marks do
        marks[i].row = nil
        marks[i]:Hide()
    end
end

-- The radar itself: a click asks the game to target what the step is after by name, one after the other. That needs
-- no nameplate and no mouse on it, only one near enough for the game to know of. After each the macro stops at
-- SCAN_HIT, for the radar to note who it got. Not in a fight, where it would take your target away.
local SCAN_HIT = "/qcgf"
local scanner, scanFrom = nil, 0
SLASH_THEQUESTONEFOUND1 = SCAN_HIT
SlashCmdList.THEQUESTONEFOUND = function() if QCG.ScanHit then QCG.ScanHit() end end

-- As many of the names as fit, from the one after the last click's last; and how many that is.
local function scanMacro(names)
    local text, n = nil, 0
    for i = 1, #names do
        local line = "/targetexact " .. names[(scanFrom + i - 1) % #names + 1] .. "\n" .. SCAN_HIT
        local more = text and text .. "\n" .. line or line
        if #more > MACRO_LIMIT then break end
        text, n = more, i
    end
    return text, n
end

-- Lays the button over the radar, `size` across, to look for `names`; without any it goes.
function QCG:CoverScan(names, left, top, size)
    if InCombatLockdown() then return end
    if #names == 0 then
        if scanner then scanner:Hide() end
        return
    end
    if not scanner then
        scanner = CreateFrame("Button", "TheQuestOneScan", UIParent, "SecureActionButtonTemplate")
        scanner:SetFrameStrata("LOW")
        scanner:SetFrameLevel(40)
        scanner:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
        scanner:SetAttribute("useOnKeyDown", false)
        scanner:SetAttribute("type1", "macro")
        if scanner.SetPassThroughButtons then pcall(scanner.SetPassThroughButtons, scanner, "RightButton") end
        local light = Widget.CreateTexture(scanner, "HIGHLIGHT", 0, Widget.DISC)
        light:SetAllPoints(scanner)
        Widget.SetColor(light, Widget.WithAlpha(COLORS.onSurface, Widget.OPACITY.hover))
        scanner:HookScript("PostClick", function(self, _, down)
            if down then return end
            scanFrom = scanFrom + self.count
            QCG.RadarPressed()
        end)
    end
    local macro, count = scanMacro(names)
    if scanner.macro ~= macro then
        scanner.macro, scanner.count = macro, count
        scanner:SetAttribute("macrotext1", macro)
    end
    scanner:ClearAllPoints()
    scanner:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    scanner:SetSize(size, size)
    scanner:Show()
end

-- Whether the mouse is on one of them.
function QCG.OnRadarButton()
    for _, b in ipairs(marks) do if b:IsShown() and b:IsMouseOver() then return true end end
    return false
end

QCG.ButtonFrames, QCG.CoverFrames, QCG.RadarFrames = buttons, covers, marks -- for tools/test

local watch = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED" }) do pcall(watch.RegisterEvent, watch, e) end
watch:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        QCG:HoldGuide() -- a drag ends here, with the bar still in its place
    elseif event == "PLAYER_REGEN_ENABLED" then
        if QCG:GuideShown() then QCG:RefreshGuide() else QCG:HideButtons() end
    else
        refreshItems()
    end
end)
