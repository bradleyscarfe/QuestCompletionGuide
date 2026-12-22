-- QuestCompletionGuide: the action bar along the bottom of the guide. A button for each item the
-- step's quests let you use (or that starts one), and one for each NPC or mob to target.
local _, QCG = ...

-- Targeting and using an item need the game's secure buttons, and a frame that holds one can't be
-- moved, resized or hidden in combat. So these are not part of the guide's window: they are laid
-- over the strip it keeps free, by screen position, and stay as they are until a fight is over.
local SIZE, GAP, MAX, CHIP_MAX = 30, 5, 10, 168
local NAMES = 4 -- mobs one button looks for
local MACRO_LIMIT = 255 -- the game's, for a button's macro text

---------------------------------------------------------------------- what goes on the bar
-- Whether an item does something when used, by the game's own data. Nil until it has loaded.
local function hasUse(id)
    local spell = C_Item and C_Item.GetItemSpell
    return spell and spell(id) and true or false
end

-- "/targetexact" for the first of these names that is about and alive.
local function targetMacro(names)
    local text = "/cleartarget"
    for _, name in ipairs(names) do
        local more = text .. "\n/targetexact [noexists][dead] " .. name
        if #more > MACRO_LIMIT then break end
        text = more
    end
    return text
end

-- The bar for a stop, or for the first ride there: { item = id } and { names, foe, macro }, items first.
function QCG:StopButtons(stop, legs)
    local items, targets, seen = {}, {}, {}
    local function item(id, x)
        if not seen[id] and self:ItemCount(id) > 0 then
            seen[id] = true
            items[#items + 1] = { item = id, x = x }
        end
    end
    local function target(names, foe, x)
        if #names == 0 or not names[1] or names[1] == "?" then return end
        local macro = targetMacro(names)
        if seen[macro] then return end
        seen[macro] = true
        targets[#targets + 1] = { names = names, foe = foe, macro = macro, x = x }
    end
    local leg = legs and legs[1]
    if leg and leg.how == "Fly" and leg.from.npc then target({ leg.from.npc }) end
    for _, x in ipairs(stop and stop.steps or {}) do
        if not self:StepDone(x) then
            local starts = x.kind == "accept" and self:Get(x.qid, "st_item")
            for _, id in ipairs(starts or {}) do item(id, x) end
            local farm = x.kind == "do" and x.target or x.kind == "accept" and x.starter
            if x.kind == "do" then
                for _, id in ipairs(self:Get(x.qid, "qitems") or {}) do
                    if hasUse(id) then item(id, x) end
                end
            end
            -- On the way to a ride there is nobody else to talk to yet.
            if farm and not (starts and self:ItemCount(farm.item or 0) > 0) then
                local names, foe = self:TargetNames(x, farm, NAMES)
                target(names, foe, x)
            elseif x.kind ~= "do" and not x.starter and not leg then
                local kind = x.kind == "accept" and (x.giver or (self:StarterOf(x.qid))) or x.kind == "turnin" and select(6, self:EnderOf(x.qid))
                if kind == "npc" and x.spot and x.spot.label then target({ x.spot.label }, false, x) end
            end
        end
    end
    local out = {}
    for _, list in ipairs({ items, targets }) do
        for _, e in ipairs(list) do if #out < MAX then out[#out + 1] = e end end
    end
    return out
end

---------------------------------------------------------------------- the buttons
local buttons, holder = {}, nil
local entries, height = {}, 0 -- what is laid out now
local at -- where: { left, bottom }

local function border(b, r, g, bl, a)
    b:SetBackdropBorderColor(r, g, bl, a or 1)
end

local function tooltip(b)
    local e, tt = b.entry, GameTooltip
    if not e then return end
    border(b, 1, 0.82, 0)
    tt:SetOwner(b, "ANCHOR_BOTTOM")
    if e.item then
        if tt.SetItemByID then tt:SetItemByID(e.item) else tt:AddLine(QCG:ItemName(e.item)) end
        tt:AddLine("Click to use", 0.6, 0.6, 0.6)
    else
        tt:AddLine(table.concat(e.names, ", "), 1, 1, 1, true)
        tt:AddLine(#e.names > 1 and "Click to target whichever of these is near" or "Click to target", 0.6, 0.6, 0.6)
    end
    if e.x then tt:AddLine(QCG:Name(e.x.qid), 1, 0.82, 0) end
    tt:Show()
end

local function makeButton(i)
    if not holder then
        holder = CreateFrame("Frame", "QuestCompletionGuideButtons", UIParent)
        holder:SetSize(1, 1)
        holder:SetFrameStrata("HIGH")
        holder:Show()
    end
    local b = CreateFrame("Button", nil, holder, "SecureActionButtonTemplate,BackdropTemplate")
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(0.16, 0.13, 0.09, 1)
    border(b, 0.42, 0.32, 0.19)
    b:SetFrameStrata("HIGH")
    b:SetFrameLevel(50) -- above the guide
    -- Acts on release, whatever the game's "on key down" setting is.
    b:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    b:SetAttribute("useOnKeyDown", false)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 26, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints(b.icon)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.82, 0, 0.10)
    b:SetScript("OnEnter", tooltip)
    b:SetScript("OnLeave", function(self)
        border(self, 0.42, 0.32, 0.19)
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
            b.icon:SetDesaturated(n == 0)
            local get = C_Item and C_Item.GetItemCooldown or C_Container and C_Container.GetItemCooldown
            if get then
                pcall(function() b.cooldown:SetCooldown(get(id)) end)
            end
        end
    end
end

local function dress(b, e)
    b.entry = e
    b.icon:ClearAllPoints()
    if e.item then
        b:SetAttribute("type1", "item")
        b:SetAttribute("item1", "item:" .. e.item)
        b:SetAttribute("macrotext1", nil)
        b.icon:SetPoint("TOPLEFT", 1, -1)
        b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.item)
        b.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.icon:SetVertexColor(1, 1, 1)
        b.text:SetText("")
        b:SetSize(SIZE, SIZE)
        return SIZE
    end
    b:SetAttribute("type1", "macro")
    b:SetAttribute("macrotext1", e.macro)
    b:SetAttribute("item1", nil)
    b.icon:SetPoint("LEFT", 6, 0)
    b.icon:SetSize(16, 16)
    b.icon:SetDesaturated(false)
    QCG.SetGuideIcon(b.icon, e.foe and "kill" or "talk")
    b.count:SetText("")
    b.cooldown:Clear()
    b.text:SetWidth(0)
    local color = e.foe and "|cffff9070" or "|cff7fd97f"
    b.text:SetText(color .. e.names[1] .. "|r" .. (#e.names > 1 and " +" .. #e.names - 1 or ""))
    local width = math.min(math.ceil((b.text:GetStringWidth() or 0)) + 36, CHIP_MAX)
    b.text:SetWidth(width - 32)
    b:SetSize(width, SIZE)
    return width
end

local function same(a, b)
    if #a ~= #b then return false end
    for i, e in ipairs(a) do
        if e.item ~= b[i].item or e.macro ~= b[i].macro then return false end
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
            local w = dress(b, e)
            if x > 0 and x + w > width then x, y = 0, y + SIZE + GAP end
            b.x, b.y = x, y
            x = x + w + GAP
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
end

QCG.ButtonFrames = buttons -- for tools/test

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
