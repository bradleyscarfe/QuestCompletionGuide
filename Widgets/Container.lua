-- A copy of Quartermaster's Widgets/Container.lua, made by tools/sync_widgets.py: change it there.
--[[
Container: a plain frame with nothing drawn, to hold and place other widgets together (a footer, a row of fields).

	local footer = Widget.Container:New(window, width, height)   -- size optional
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local Container = Widget.Register("Container")

function Container:Init(width, height)
	if width then
		self:SetSize(width, height)
	end
end
