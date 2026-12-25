--[[
List: a long list that scrolls. Its lines are made once and filled again as it scrolls, so it can have thousands. Table.lua
builds on it.

	local list = Widget.List:New(parent, {
		width = 400, height = 300, rowHeight = 36,
		createRow = function(row) ... end,         -- once per line (a Button): add its parts
		updateRow = function(row, entry) ... end,  -- each time it shows another entry (row.entry)
		-- optional:
		rowGap = 2,         -- between lines
		top = 32,           -- room kept over them
		under = 16,         -- room under the last one, once scrolled to the end
		headings = true,    -- some entries are headings (below)
		step = 3,           -- entries one turn of the mouse wheel scrolls
	})
	list:SetEntries(entries, "Nothing here", "A hint")   list.offset = 0   list:Update()

With no entries it says so (the title and the hint given to SetEntries).

Entries are plain tables, in order. A heading is { header = true, key = "log", title = "In your quest log", note = "3" }: a
click folds the entries under it (list.collapsed[key], or the title when it has no key). They fade, and what is under them
slides up. Each group is a card: round at its top and its bottom, 8 from the next.
]]

local QM = select(2, ...).UI
local ipairs, ceil, min, max, wipe = ipairs, math.ceil, math.min, math.max, wipe
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Anim = QM.Anim
local List = Widget.Register("List")

local HEADING, HEADING_GAP, GROUP_GAP = 40, Widget.SPACE.s2, Widget.SPACE.s8
local PAD, WORD_GAP = Widget.SPACE.s12, Widget.SPACE.s8

local function FoldKey(entry)
	return entry.key or entry.title
end

---------------------------------------------------------------------------------------------------------------------
-- Headings
---------------------------------------------------------------------------------------------------------------------

local function ApplyHeading(heading, colors)
	Widget.PaintSlices(heading.fill, colors.fill)
end

local function PaintHeading(heading)
	Widget.FadeColors(heading, { fill = Widget.Lit(COLORS.surfaceContainerHighest, COLORS.onSurface, Widget.StateAmount(heading)) }, ApplyHeading)
end

local function OnHeadingClick(heading)
	local list, entry = heading.list, heading.entry
	local key = FoldKey(entry)
	local closing = not list.collapsed[key]
	list.collapsed[key] = closing or nil
	-- it folds (or opens) over Anim.MOVE: its lines fade and what is under them slides up (or down)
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

local function CreateHeading(list)
	local heading = CreateFrame("Button", nil, list.body)
	heading:SetHeight(HEADING)
	heading.list = list
	heading.fill = Widget.AddRound(heading, "BACKGROUND", 0, Widget.RADIUS.list)
	heading.icon = Widget.CreateIcon(heading, "down")
	heading.icon:SetPoint("LEFT", PAD, 0)
	heading.title = Widget.CreateText(heading, "TheQuestOneFontTitle")
	heading.title:SetPoint("LEFT", heading.icon, "RIGHT", WORD_GAP, 0)
	heading.note = Widget.CreateText(heading, "TheQuestOneFontSmall")
	heading.note:SetPoint("LEFT", heading.title, "RIGHT", WORD_GAP, 0)
	heading.Paint = PaintHeading
	Widget.PaintOnStateChange(heading)
	heading:SetScript("OnClick", OnHeadingClick)
	heading:Paint()
	return heading
end

---------------------------------------------------------------------------------------------------------------------

function List:Init(opts)
	self.opts = opts
	self.rowGap = opts.rowGap or HEADING_GAP
	self.room = opts.height - (opts.top or 0)
	self:SetSize(opts.width, opts.height)
	self.offset, self.entries, self.visible, self.collapsed = 0, {}, {}, {}
	-- the lines are cut off where the list ends
	self.body = CreateFrame("Frame", nil, self)
	self.body:SetPoint("TOPLEFT", 0, -(opts.top or 0))
	self.body:SetSize(opts.width, self.room)
	self.body:SetClipsChildren(true)
	-- as many lines, and headings, as can show at once
	self.rows, self.headings = {}, {}
	for i = 1, ceil(self.room / (opts.rowHeight + self.rowGap)) + 1 do
		local row = CreateFrame("Button", nil, self.body)
		row:SetHeight(opts.rowHeight)
		row:SetWidth(opts.width)
		opts.createRow(row, i)
		row:Hide()
		self.rows[i] = row
	end
	for i = 1, opts.headings and ceil(self.room / HEADING) + 1 or 0 do
		self.headings[i] = CreateHeading(self)
		self.headings[i]:SetWidth(opts.width)
		self.headings[i]:Hide()
	end
	self.empty = Widget.CreateEmpty(self, opts.width)
	self.empty:SetPoint("TOP", self.body, "TOP")
	self.bar = Widget.CreateScrollBar(self.body, nil, self)
	self:EnableMouseWheel(true)
	self:SetScript("OnMouseWheel", function(_, delta)
		self.offset = min(max(self.offset - delta * (opts.step or 3), 0), self:MaxOffset())
		self:Update()
	end)
end

-- The space above an entry (prev: the entry above it, nil for the top one).
local function Gap(list, entry, prev)
	return not prev and 0 or entry.header and GROUP_GAP or prev.header and HEADING_GAP or list.rowGap
end

local function Height(list, entry)
	return entry.header and HEADING or list.opts.rowHeight
end

-- The entries not hidden under a folded heading, in order.
local function Unfolded(list)
	local shown, folded = wipe(list.visible), false
	for _, entry in ipairs(list.entries) do
		if entry.header then
			local key = FoldKey(entry)
			-- a group folding or opening keeps its lines until the animation ends
			folded = list.collapsed[key] and not (list.fold and list.fold.key == key)
			shown[#shown + 1] = entry
		elseif not folded then
			shown[#shown + 1] = entry
		end
	end
end

-- The first entry that still lets the last one show.
function List:MaxOffset()
	local shown, used, room = self.visible, 0, self.room
	for i = #shown, 1, -1 do
		used = used + Height(self, shown[i])
		if used > room then
			return i
		end
		if i == #shown then -- there is something to scroll, or the room under the last one isn't needed
			local all = 0
			for at, entry in ipairs(shown) do
				all = all + Gap(self, entry, shown[at - 1]) + Height(self, entry)
			end
			if all <= room then
				return 0
			end
			used = used + (self.opts.under or 0)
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

function List:Update()
	local opts, shown, room = self.opts, self.visible, self.room
	local y, rowCount, headingCount = 0, 0, 0
	-- a folding group (self.fold): its lines show only above the cut, which moves up as p goes from 0 (open) to 1
	local fold, group, foldFull, foldStart, foldY = self.fold, nil, 0, nil, nil
	if fold then
		local current
		for i, entry in ipairs(shown) do
			if entry.header then
				current = FoldKey(entry)
			elseif current == fold.key then
				foldFull = foldFull + Gap(self, entry, shown[i - 1]) + Height(self, entry)
			end
		end
	end
	for i = self.offset + 1, #shown do
		local entry = shown[i]
		if entry.header then
			group = FoldKey(entry)
		end
		local height = Height(self, entry)
		local gap = i > self.offset + 1 and Gap(self, entry, shown[i - 1]) or 0
		local folding = fold and not entry.header and group == fold.key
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
		if not hidden and top >= room then
			break
		end
		if folding then
			foldY = top + height
			y = cut -- what is under the group slides with the cut
		else
			y = top + height
		end
		local alone = not shown[i + 1] or shown[i + 1].header -- the last of its group
		local frame
		if entry.header then
			headingCount = headingCount + 1
			frame = self.headings[headingCount]
			frame.entry = entry
			frame.title:SetText(entry.title)
			frame.note:SetText(entry.note or "")
			Widget.SetIcon(frame.icon, self.collapsed[FoldKey(entry)] and "right" or "down")
			Widget.SetRoundCorners(frame.fill, true, alone)
		elseif not hidden and self.rows[rowCount + 1] then
			rowCount = rowCount + 1
			frame = self.rows[rowCount]
			if frame.entry ~= entry then -- another than it showed: its colours change at once
				Widget.ForgetColors(frame)
			end
			frame.entry = entry
			opts.updateRow(frame, entry)
			if frame.SetEnds then
				frame:SetEnds(i == 1, alone)
				frame:Paint()
			end
		end
		if frame then
			frame:SetPoint("TOPLEFT", 0, -top)
			frame:SetAlpha(folding and 1 - fold.p or 1)
			frame:Show()
		end
	end
	for i = rowCount + 1, #self.rows do
		self.rows[i].entry = nil
		self.rows[i]:Hide()
	end
	for i = headingCount + 1, #self.headings do
		self.headings[i].entry = nil
		self.headings[i]:Hide()
	end
	self.bar:Update(self.offset, self:MaxOffset(), (rowCount + headingCount) / max(#shown, 1))
end

---------------------------------------------------------------------------------------------------------------------
-- What stands where there is nothing to list
---------------------------------------------------------------------------------------------------------------------

local EMPTY_HEIGHT, EMPTY_WIDTH, EMPTY_GAP = 240, 400, Widget.SPACE.s4

local function SetEmpty(empty, title, note)
	empty.title:SetText(title or "")
	empty.note:SetText(note or "")
	local words = 24 + EMPTY_GAP + Widget.TextHeight(empty.note)
	empty.title:ClearAllPoints()
	empty.title:SetPoint("TOP", 0, -((EMPTY_HEIGHT - words) / 2 + 4))
end

function Widget.CreateEmpty(parent, width)
	local empty = CreateFrame("Frame", nil, parent)
	empty:SetSize(width, EMPTY_HEIGHT)
	empty.title = Widget.CreateText(empty, "TheQuestOneFontTitle", "CENTER")
	empty.note = Widget.Wrap(Widget.CreateText(empty, "TheQuestOneFontBody", "CENTER", COLORS.onSurfaceVariant), "TheQuestOneFontBody")
	empty.note:SetWidth(min(width - 2 * Widget.PAD, EMPTY_WIDTH))
	empty.note:SetPoint("TOP", empty.title, "BOTTOM", 0, -(4 + EMPTY_GAP + 3))
	empty.SetText = SetEmpty
	empty:Hide()
	return empty
end
