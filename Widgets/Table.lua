--[[
Table: a List with columns: their names on top, which sort it when clicked, and lines of 36.

	local list = Widget.Table:New(parent, {
		width = 888, height = 494,
		columns = {
			{ key = "level", title = "Level", width = 56, sort = true },
			{ key = "name", title = "Quest", sort = true },              -- no width: takes what is left
			{ key = "tag", width = 176, right = true },                  -- lined up on the right
		},
		onSort = function(key, down) ... end,      -- a column's name was clicked: sort the entries and set them again
		createRow = function(row) ... end,         -- row.cells[key] are its places, as wide as their columns
		onClick = function(row) ... end,
		...                                        -- and what a List takes: updateRow, headings, under
	})
	list:ShowSort("level", false)                -- which one it is sorted by, and whether from high to low
]]

local QM = select(2, ...).UI
local ipairs = ipairs
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Table = Widget.Register("Table", "List")

local HEADER, ROW, PAD, GAP = 32, 36, Widget.SPACE.s12, Widget.SPACE.s16

-- Puts a frame where each column is. The first and the last have the room at the side of the line in their width.
local function PlaceCells(parent, width, columns, create)
	local left = width - (#columns - 1) * GAP
	for _, column in ipairs(columns) do
		left = left - (column.width or 0)
	end
	local cells, x = {}, 0
	for i, column in ipairs(columns) do
		local cell, wide = create(parent, column), column.width or left
		local before, after = i == 1 and PAD or 0, i == #columns and PAD or 0
		cell:SetPoint("TOPLEFT", x + before, 0)
		cell:SetPoint("BOTTOMLEFT", x + before, 0)
		cell:SetWidth(wide - before - after)
		cells[column.key] = cell
		x = x + wide + GAP
	end
	return cells
end

local function PaintName(name)
	Widget.SetTextColor(name.text, name.sorted and COLORS.primary or name.hovered and COLORS.onSurface or COLORS.onSurfaceVariant)
	name.icon:SetShown(name.sorted)
end

function Table:Init(opts)
	local createRow = opts.createRow
	opts.top, opts.rowHeight = HEADER, ROW
	opts.createRow = function(row)
		row.cells = PlaceCells(row, opts.width, opts.columns, function(parent)
			return CreateFrame("Frame", nil, parent)
		end)
		createRow(row)
		Widget.MakeRow(row, opts.onClick)
	end
	Widget.List.Init(self, opts)
	local names = CreateFrame("Frame", nil, self)
	names:SetPoint("TOPLEFT")
	names:SetSize(opts.width, HEADER)
	self.names = PlaceCells(names, opts.width, opts.columns, function(parent, column)
		local name = CreateFrame("Button", nil, parent)
		name.text = Widget.CreateText(name, "TheQuestOneFontSmall")
		name.text:SetText(column.title or "")
		name.icon = Widget.CreateIcon(name, "up", nil, COLORS.primary)
		if column.right then
			name.icon:SetPoint("RIGHT")
		else
			name.text:SetPoint("LEFT")
			name.icon:SetPoint("LEFT", name.text, "RIGHT")
		end
		name.right, name.Paint = column.right, PaintName
		name:EnableMouse(column.sort or false)
		if column.sort then
			Widget.PaintOnStateChange(name)
			name:SetScript("OnClick", function()
				opts.onSort(column.key, name.sorted and not name.down or false)
			end)
		end
		return name
	end)
	self:ShowSort()
end

function Table:ShowSort(key, down)
	for own, name in pairs(self.names) do
		name.sorted, name.down = own == key, down or false
		Widget.SetIcon(name.icon, down and "down" or "up")
		if name.right then
			name.text:ClearAllPoints()
			name.text:SetPoint("RIGHT", name.sorted and -Widget.ICON_SIZE or 0, 0)
		end
		name:Paint()
	end
end
