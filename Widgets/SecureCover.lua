-- A copy of Quartermaster's Widgets/SecureCover.lua, made by tools/sync_widgets.py: change it there.
--[[
SecureCover: lets a plain button cast a spell, or run a macro, when clicked.

	Widget.SetSecureSpell(button, "Tailoring")   -- the button casts it when clicked out of combat
	Widget.SetSecureSpell(button, nil)           -- it casts nothing again
	Widget.SetSecureMacro(button, "/target Kaita Deepforge")   -- the same with a macro (nil: none)

A window holding a secure button can't be shown, hidden or moved in combat, so a button that must cast a spell stays
a plain button with an invisible secure button (its cover) laid over it. Out of combat the cover is the button's child
and fills it; it casts the spell, then runs the button's own OnClick (hover and drag too). When combat starts
(PLAYER_REGEN_DISABLED, just before the lockdown) every cover is taken off its button and parked hidden, so our
windows hold nothing secure in combat; when combat ends they go back.
]]

local QM = select(2, ...).UI
local pairs = pairs
local Widget = QM.Widget

local covers = {} -- button -> its cover, or false while it has never needed one
local parking -- the hidden frame covers wait on in combat

local function RunProxyScript(cover, name, ...)
	local script = cover.proxy:GetScript(name)
	if script then
		script(cover.proxy, ...)
	end
end

local function CreateCover(proxy)
	local cover = CreateFrame("Button", nil, proxy, "SecureActionButtonTemplate")
	cover.proxy = proxy
	-- Cast on release whatever the game's key-down setting: on press the click never reached the spell.
	cover:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	cover:SetAttribute("useOnKeyDown", false)
	cover:RegisterForDrag("LeftButton")
	cover:SetScript("OnEnter", function(self)
		proxy:LockHighlight()
		RunProxyScript(self, "OnEnter")
	end)
	cover:SetScript("OnLeave", function(self)
		proxy:UnlockHighlight()
		RunProxyScript(self, "OnLeave")
	end)
	cover:SetScript("PostClick", function(self, ...) RunProxyScript(self, "OnClick", ...) end)
	cover:SetScript("OnDragStart", function(self, ...) RunProxyScript(self, "OnDragStart", ...) end)
	return cover
end

-- Puts the cover on its button with its spell, or takes it away when the button casts nothing. Not in combat.
local function AttachCover(proxy)
	local spell, macro = proxy.secureSpell, proxy.secureMacro
	local cover = covers[proxy]
	if not spell and not macro then
		if cover then
			cover:Hide()
		end
		return
	end
	if not cover then
		cover = CreateCover(proxy)
		covers[proxy] = cover
	end
	cover:SetParent(proxy)
	cover:ClearAllPoints()
	cover:SetAllPoints(proxy)
	cover:SetFrameLevel(proxy:GetFrameLevel() + 2)
	cover:SetAttribute("type", spell and "spell" or "macro")
	cover:SetAttribute("spell", spell)
	cover:SetAttribute("macrotext", not spell and macro or nil)
	cover:Show()
end

local function ParkCovers()
	for _, cover in pairs(covers) do
		if cover then
			cover:Hide()
			cover:ClearAllPoints()
			cover:SetParent(parking)
		end
	end
end

local function AttachCovers()
	for proxy in pairs(covers) do
		AttachCover(proxy)
	end
end

function Widget.SetSecureSpell(button, spell)
	button.secureSpell = spell
	if covers[button] == nil then
		covers[button] = false
	end
	if not InCombatLockdown() then
		AttachCover(button)
	end
end

function Widget.SetSecureMacro(button, macro)
	if button.secureMacro == macro and (macro == nil or covers[button]) then
		return
	end
	button.secureMacro = macro
	if covers[button] == nil then
		if not macro then
			return -- never needed a cover
		end
		covers[button] = false
	end
	if not InCombatLockdown() then
		AttachCover(button)
	end
end

parking = CreateFrame("Frame")
parking:Hide()
QM.RegisterEvent("PLAYER_REGEN_DISABLED", ParkCovers)
QM.RegisterEvent("PLAYER_REGEN_ENABLED", AttachCovers)
