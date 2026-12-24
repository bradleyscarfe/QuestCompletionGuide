-- A copy of Quartermaster's Widgets/List.lua, made by tools/sync_widgets.py: change it there.
--[[
List: the one scrolling list in QM. Its rows are made once, with the list, and refilled as it scrolls. Table,
ItemList and TileList are built on it.

	local list = Widget.List:New(parent, {
		width = 400, height = 300,        -- or numRows instead of height: the list is as tall as that many rows
		rowHeight = 40,
		createRow = function(row, index) ... end,   -- once per row (a Button): add its parts
		updateRow = function(row, entry) ... end,   -- each refresh: fill it (row.entry); entry nil = the row is not used
		-- optional:
		card = true,              -- a box round the whole list (Card.lua), always as tall as the list: rows inside its outline
		cards = true,             -- no box: each row is a card of its own (the caller draws it), 8 apart (rowGap), and each
		                          -- heading a bar over its section
		boxes = true,             -- each heading a bar over its section, whose rows stand in a box of their own
		rowGap = 8,               -- between rows (0, or TILE_GAP with cards); entry.gap: another gap over that entry
		header = true,            -- room for a table header at the top (list.header)
		headings = true,          -- some entries are headings (below): bars, or a table's group rows when it has a header;
		                          -- onHeadingMenu(heading, entry) (right-click)
		entryHeight = function(entry) ... end,   -- an entry's own height; minRowHeight: the lowest of them
		step = 3,                 -- entries one turn of the mouse wheel scrolls
		updateHeading = function(heading, entry) end, createHeading = function(heading) end,
	})
	list:SetEntries(entries, "Nothing here", "A hint")   list.offset = 0   list:Update()

An empty list shows the Empty State (EmptyState.lua): the title and the optional hint given to SetEntries.

Entries are plain tables, in order. A heading is { header = true, key = "bags", title = "Bags", note = "3/16", value = "64s" }:
clicking it folds the entries under it (list.collapsed[key], or the title when it has no key). Folding and opening
are animated (Anim.MOVE): the section's rows fade and the entries under it slide up or down. An entry with
outside = true (a row of buttons under a section) belongs to no section, SECTION_GAP under it; folding the section leaves
it showing.

Rows go light and dark by turns (row.dark, Row.lua), starting light after each heading. A row with an UpdateColor
function is painted by it on each refresh.

A list takes the full width it is given; the scroll bar stands outside, in the padding at the right (SCROLL_THUMB_X:
6 free, then 4 wide).
]]

local QM = select(2, ...).UI
local ipairs, floor, min, max, wipe = ipairs, math.floor, math.min, math.max, wipe
local Widget = QM.Widget
local Anim = QM.Anim
local List = Widget.Register("List")

local LAST = 4 -- a row ending this close to its box's bottom gets the box's round corners

local function FoldKey(entry)
	return entry.key or entry.title
end

local function OnHeadingClick(heading, mouseButton)
	local list = heading:GetParent()
	local entry = heading.entry
	if mouseButton == "RightButton" then
		if list.opts.onHeadingMenu then
			list.opts.onHeadingMenu(heading, entry)
		end
		return
	end
	local key = FoldKey(entry)
	local closing = not list.collapsed[key]
	list.collapsed[key] = closing or nil
	-- the section folds (or opens) over Anim.MOVE: its rows fade and the entries under it slide up (or down)
	Anim.Stop(list, "fold")
	list.fold = { key = key, p = closing and 0 or 1 }
	list:SetEntries(list.entries)
	Anim.Tween(list, "fold", Anim.MOVE, function(_, t)
		list.fold.p = closing and t or 1 - t
		list:Update()
	end, nil, function()
		list.fold = nil
		list:SetEntries(list.entries)
	end)
end

function List:Init(opts)
	self.opts = opts
	local inset = (opts.card or opts.boxes) and Widget.OUTLINE or 0
	local top = (opts.header and Widget.TABLE_HEADER_HEIGHT or 0) + inset
	local rowHeight, headingHeight = opts.rowHeight, Widget.HEADING_HEIGHT
	local height = opts.height or top + opts.numRows * rowHeight + inset
	self.inset, self.top, self.rowHeight = inset, top, rowHeight
	self.rowGap = opts.rowGap or opts.cards and Widget.TILE_GAP or 0
	self.room = height - top - inset -- where rows can go
	self:SetSize(opts.width - Widget.SCROLL_THUMB_ROOM, height)
	if opts.card then
		local box = CreateFrame("Frame", nil, self)
		box:SetAllPoints()
		box:SetFrameLevel(self:GetFrameLevel())
		Widget.AddCard(box)
	end
	self.boxes = {} -- opts.boxes: the sections' boxes in use
	self.offset, self.entries, self.visible, self.dark, self.collapsed = 0, {}, {}, {}, {}
	if opts.header then
		self.header = Widget.CreateTableHeader(self, inset)
	end
	-- as many rows, and headings, as can show at once
	self.rows = {}
	for i = 1, floor((self.room + self.rowGap) / ((opts.minRowHeight or rowHeight) + self.rowGap)) do
		local row = CreateFrame("Button", nil, self)
		row:SetHeight(rowHeight)
		row:SetPoint("RIGHT", self, "RIGHT", -inset, 0)
		opts.createRow(row, i)
		row:Hide()
		self.rows[i] = row
	end
	self.headings = {}
	if opts.headings then
		for i = 1, floor(self.room / min(headingHeight, rowHeight)) + 1 do
			local heading = Widget.Heading:New(self, OnHeadingClick, opts.header and "band" or "bar")
			heading:SetPoint("RIGHT", self, "RIGHT", opts.boxes and 0 or -inset, 0)
			heading:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			heading:Hide()
			if opts.createHeading then
				opts.createHeading(heading, i)
			end
			self.headings[i] = heading
		end
	end
	self.empty = Widget.EmptyState:New(self)
	self.empty:ClearAllPoints()
	self.empty:SetPoint("TOP", 0, -(top + Widget.EmptyState.TOP))
	self.empty:SetWidth(max(min(opts.width - 48, 360), 120))
	self.thumb = Widget.CreateThumb(self)
	local step = opts.step or 3
	self:EnableMouseWheel(true)
	self:SetScript("OnMouseWheel", function(_, delta)
		self.offset = min(max(self.offset - delta * step, 0), self:MaxOffset())
		self:Update()
	end)
end

-- The space above an entry (prev: the entry above it, nil for the top one).
local function Gap(list, entry, prev)
	if not prev then
		return 0
	elseif list.opts.header then -- a table: its rows and group rows touch
		return 0
	elseif entry.header or entry.outside then
		return Widget.SECTION_GAP + (list.opts.boxes and not prev.header and Widget.OUTLINE or 0)
	elseif prev.header then
		return Widget.HEADING_SPACE + (list.opts.boxes and Widget.OUTLINE or 0)
	end
	return entry.gap or list.rowGap
end

local function Height(list, entry)
	if entry.header then
		return Widget.HEADING_HEIGHT
	end
	return list.opts.entryHeight and list.opts.entryHeight(entry) or list.rowHeight
end

-- The entries not hidden under a folded heading, in order, and which of them are dark rows.
local function Unfolded(list)
	local shown, dark = wipe(list.visible), wipe(list.dark)
	local folded, rows = false, 0
	for _, entry in ipairs(list.entries) do
		if entry.header then
			local key = FoldKey(entry)
			-- a section folding or opening keeps its rows until the animation ends
			folded = list.collapsed[key] and not (list.fold and list.fold.key == key)
			shown[#shown + 1] = entry
			rows = 0
		elseif not folded or entry.outside then
			shown[#shown + 1] = entry
			dark[#shown] = rows % 2 == 1
			rows = rows + 1
		end
	end
end

-- The first entry that still lets the last one show.
function List:MaxOffset()
	local shown, used = self.visible, 0
	for i = #shown, 1, -1 do
		used = used + Height(self, shown[i])
		if used > self.room then
			return i
		end
		used = used + Gap(self, shown[i], shown[i - 1])
	end
	return 0
end

function List:SetEntries(entries, emptyText, emptyNote)
	self.entries = entries
	Unfolded(self)
	self.offset = min(self.offset, self:MaxOffset())
	if emptyText then
		self.empty:SetText(emptyText, emptyNote)
	end
	self.empty:SetShown(#entries == 0)
	self:Update()
end

-- opts.boxes: the box round the rows from `first` to `last` (frames), between their top and bottom.
local function PlaceBox(list, index, first, last, top, bottom)
	local box = list.boxes[index]
	if not box then
		box = CreateFrame("Frame", nil, list)
		box:SetFrameLevel(list:GetFrameLevel())
		Widget.AddCard(box)
		list.boxes[index] = box
	end
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", 0, Widget.OUTLINE - top)
	box:SetPoint("BOTTOMRIGHT", list, "TOPRIGHT", 0, -bottom - Widget.OUTLINE)
	box:Show()
	if first == last then
		Widget.SetRowEnds(first, true, true)
	else
		Widget.SetRowEnds(first, true, false)
		Widget.SetRowEnds(last, false, true)
	end
end

function List:Update()
	local opts, shown = self.opts, self.visible
	local y, bottom = self.top, self.top + self.room
	local rowCount, headingCount = 0, 0
	if opts.boxes then -- the list's own edge is no outline: a heading starts right at it, a row the box's outline in
		y = shown[self.offset + 1] and shown[self.offset + 1].header and 0 or y
	end
	local boxCount, boxFirst, boxLast, boxTop, boxBottom = 0, nil, nil, 0, 0
	local function EndBox()
		if boxFirst then
			boxCount = boxCount + 1
			PlaceBox(self, boxCount, boxFirst, boxLast, boxTop, boxBottom)
			boxFirst = nil
		end
	end
	-- a folding section (self.fold): its rows show only above the cut, which moves up as p goes from 0 (open) to 1
	local fold, section, foldFull, foldStart, foldY = self.fold, nil, 0, nil, nil
	if fold then
		local current
		for i, entry in ipairs(shown) do
			if entry.header then
				current = FoldKey(entry)
			elseif current == fold.key and not entry.outside then
				foldFull = foldFull + Gap(self, entry, shown[i - 1]) + Height(self, entry)
			end
		end
	end
	for i = self.offset + 1, #shown do
		local entry = shown[i]
		if entry.header then
			section = FoldKey(entry)
		end
		local height = Height(self, entry)
		local gap = i > self.offset + 1 and Gap(self, entry, shown[i - 1]) or 0
		local folding = fold and not entry.header and not entry.outside and section == fold.key
		if folding then
			if not foldStart then
				foldStart, foldY = y, y
			end
		else
			foldStart = nil
		end
		local top = (folding and foldY or y) + gap
		local cut = folding and foldStart + foldFull * (1 - fold.p)
		local hidden = folding and top + height > cut + 0.5
		if not hidden and top + height > bottom then
			break
		end
		if folding then
			foldY = top + height
			y = cut -- the entries under the section slide with the cut
		else
			y = top + height
		end
		local frame
		if entry.header then
			EndBox()
			headingCount = headingCount + 1
			frame = self.headings[headingCount]
			frame:SetText(entry.title, entry.note, entry.value)
			frame:SetExpanded(not self.collapsed[FoldKey(entry)])
			frame.entry = entry
			if opts.updateHeading then
				opts.updateHeading(frame, entry)
			end
		elseif not hidden then
			rowCount = rowCount + 1
			frame = self.rows[rowCount]
			frame:SetHeight(height)
			if frame.entry ~= entry or frame.dark ~= self.dark[i] then
				-- another entry than it showed: its colours change at once, not in a fade
				frame.paintTarget, frame.paintedColors = nil, nil
			end
			frame.entry, frame.dark = entry, self.dark[i]
			opts.updateRow(frame, entry)
			if frame.UpdateColor then
				frame:UpdateColor()
			end
		end
		if frame then
			frame:SetPoint("TOPLEFT", opts.boxes and entry.header and 0 or self.inset, -top)
			frame:SetAlpha(folding and 1 - fold.p or 1)
			if opts.card and frame.endFill then
				Widget.SetRowEnds(frame, not opts.header and top == self.top, bottom - top - height < LAST)
			elseif opts.boxes and not entry.header then
				if not boxFirst then
					boxFirst, boxTop = frame, top
				end
				Widget.SetRowEnds(frame, false, false)
				boxLast, boxBottom = frame, top + height
			end
			frame:Show()
		end
	end
	EndBox()
	for i = boxCount + 1, #self.boxes do
		self.boxes[i]:Hide()
	end
	for i = rowCount + 1, #self.rows do
		local row = self.rows[i]
		row.entry = nil
		opts.updateRow(row, nil)
		row:Hide()
	end
	for i = headingCount + 1, #self.headings do
		self.headings[i].entry = nil
		self.headings[i]:Hide()
	end
	Widget.UpdateThumb(self.thumb, self, 0, self:GetHeight(), self.offset, self:MaxOffset(), rowCount + headingCount,
		#shown, opts.thumbX or Widget.SCROLL_THUMB_X)
end
