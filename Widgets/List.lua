-- A copy of Quartermaster's Widgets/List.lua, made by tools/sync_widgets.py: change it there.
--[[
List: the one scrolling list in QM. Its rows are made once, with the list, and refilled as it scrolls. Table,
ItemList and TileList are built on it.

	local list = Widget.List:New(parent, {
		width = 400, height = 300,        -- or numRows instead of height: the list is as tall as that many rows
		rowHeight = 32,
		createRow = function(row, index) ... end,   -- once per row (a Button): add its parts
		updateRow = function(row, entry) ... end,   -- each refresh: fill it (row.entry); entry nil = the row is not used
		-- optional:
		card = true,              -- the whole list is one card (Card.lua): rows edge to edge inside its 1 px Rule
		cards = true,             -- every heading starts a card of its own (its section), 10 apart (CARD_GAP)
		headingStyle = "list",    -- "list" (36, the default with cards), "band" (a table's group band) or "section"
		inset = 1,                -- room inside the list's edges, round the rows (1 in a card, else 0)
		header = true,            -- room for a table header at the top (list.header)
		headings = true,          -- some entries are headings (below): headingHeight (rowHeight), headingInset
		                          -- (ROW_PAD: room before the heading's text), onHeadingMenu(heading, entry) (right-click)
		step = 3,                 -- entries one turn of the mouse wheel scrolls
		updateHeading = function(heading, entry) end, createHeading = function(heading) end,
	})
	list:SetEntries(entries, "Nothing here", "A hint")   list.offset = 0   list:Update()

An empty list shows the Empty State (EmptyState.lua): the title and the optional hint given to SetEntries, with no card.

Entries are plain tables, in order. A heading is { header = true, key = "bags", title = "Bags", note = "3/16", value = "64s" }:
clicking it folds the entries under it (list.collapsed[key], or the title when it has no key). Folding and opening
are animated (Anim.MOVE): the section's rows fade and the entries under it slide up or down. With cards, an entry with
outside = true (a row of buttons under a card) ends the card above it and stands outside any card, CARD_GAP from it;
folding its section leaves it showing.

A list and its card take the full width they are given; the scroll bar stands outside, in the padding at the right
(SCROLL_THUMB_X: 4 out from the card, 4 wide). A list inside a card its caller made passes thumbX = SCROLL_THUMB_X +
OUTLINE, so the bar stands the same 6 outside that card. Headings (UI-30) start CARD_GAP below the card above them
(cards), right under the table header (header), or HEADING_GAP down; rows follow on with no gap.
]]

local QM = select(2, ...).UI
local ipairs, floor, min, max, wipe = ipairs, math.floor, math.min, math.max, wipe
local Widget = QM.Widget
local Anim = QM.Anim
local List = Widget.Register("List")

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
	local carded = opts.card or opts.cards
	local inset = opts.inset or (carded and Widget.OUTLINE or 0)
	local top = (opts.header and Widget.TABLE_HEADER_HEIGHT or 0) + inset
	local rowHeight = opts.rowHeight
	local style = opts.headingStyle or (opts.cards and "list") or "section"
	local headingHeight = opts.headingHeight or (style == "list" and Widget.LIST_HEADING_HEIGHT)
		or (style == "band" and rowHeight) or rowHeight
	local height = opts.height or top + opts.numRows * rowHeight + inset
	self.inset, self.top, self.rowHeight = inset, top, rowHeight
	self.headingHeight = headingHeight
	self.room = height - top - inset -- where rows can go
	self:SetSize(opts.width - Widget.SCROLL_THUMB_ROOM, height)
	if opts.card then
		-- one card round the whole list; the scroll bar stands outside it
		self.cardBox = CreateFrame("Frame", nil, self)
		self.cardBox:SetPoint("TOPLEFT")
		self.cardBox:SetPoint("TOPRIGHT")
		self.cardBox:SetHeight(height) -- Update shrinks it to the rows when they all fit: no empty room inside
		self.cardBox:SetFrameLevel(self:GetFrameLevel())
		Widget.AddCard(self.cardBox)
	end
	self.cardPool = {}
	self.offset, self.entries, self.visible, self.collapsed = 0, {}, {}, {}
	if opts.header then
		self.header = Widget.CreateTableHeader(self, inset)
	end
	-- as many rows, and headings, as can show at once
	self.rows = {}
	for i = 1, floor(self.room / (opts.minRowHeight or rowHeight)) do
		local row = CreateFrame("Button", nil, self)
		row:SetHeight(rowHeight)
		row:SetPoint("RIGHT", self, "RIGHT", -inset, 0)
		opts.createRow(row, i)
		row:Hide()
		self.rows[i] = row
	end
	self.headings = {}
	if opts.headings then
		for i = 1, floor(self.room / min(self.headingHeight, rowHeight)) + 1 do
			local heading = Widget.Heading:New(self, OnHeadingClick, opts.headingInset, style)
			heading:SetHeight(self.headingHeight)
			heading:SetPoint("RIGHT", self, "RIGHT", -inset, 0)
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

-- The space above an entry (prev: the entry above it, nil for the top row): only a heading below another entry gets
-- one; rows follow on with no gap.
local function Gap(list, entry, prev)
	if not prev or not (entry.header or entry.outside) then
		return 0
	end
	return (list.opts.cards and Widget.CARD_GAP) or (list.opts.header and 0) or Widget.HEADING_GAP
end

local function Height(list, entry)
	if entry.header then
		return list.headingHeight
	end
	return list.opts.entryHeight and list.opts.entryHeight(entry) or list.rowHeight
end

-- The entries not hidden under a folded heading, in order.
local function Unfolded(list)
	local shown = wipe(list.visible)
	local folded = false
	for _, entry in ipairs(list.entries) do
		if entry.header then
			local key = FoldKey(entry)
			-- a section folding or opening keeps its rows until the animation ends
			folded = list.collapsed[key] and not (list.fold and list.fold.key == key)
			shown[#shown + 1] = entry
		elseif not folded or entry.outside then
			shown[#shown + 1] = entry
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

-- The section cards (cards = true): a card from each heading to its section's last row on show.
local function PlaceCard(list, index, top, bottom)
	local card = list.cardPool[index]
	if not card then
		card = CreateFrame("Frame", nil, list)
		card:SetFrameLevel(list:GetFrameLevel())
		Widget.AddCard(card)
		list.cardPool[index] = card
	end
	card:ClearAllPoints()
	card:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(top - list.inset))
	card:SetPoint("BOTTOMRIGHT", list, "TOPRIGHT", 0, -(bottom + list.inset))
	card:Show()
end

function List:Update()
	local opts, shown = self.opts, self.visible
	local y, bottom = self.top, self.top + self.room
	local rowCount, headingCount = 0, 0
	local cards, cardTop, cardBottom = 0, nil, nil
	-- a folding section (self.fold): its rows show only above the cut, which moves up as p goes from 0 (open) to 1
	local fold, foldKey, foldFull, foldStart, foldY = self.fold, nil, 0, nil, nil
	if fold then
		local current
		for _, entry in ipairs(shown) do
			if entry.header then
				current = FoldKey(entry)
			elseif current == fold.key and not entry.outside then
				foldFull = foldFull + Height(self, entry)
			end
		end
	end
	local function EndFold()
		if foldStart then
			y = foldStart + foldFull * (1 - fold.p)
			foldStart, foldY = nil, nil
		end
	end
	for i = self.offset + 1, #shown do
		local entry = shown[i]
		if entry.header then
			EndFold()
			foldKey = FoldKey(entry)
		end
		if entry.outside then
			EndFold()
		end
		local folding = fold and not entry.header and not entry.outside and foldKey == fold.key
		if folding and not foldStart then
			foldStart, foldY = y, y
		end
		local gap = i > self.offset + 1 and Gap(self, entry, shown[i - 1]) or 0
		local rowY = folding and foldY or y
		local hidden = folding and rowY + Height(self, entry) > foldStart + foldFull * (1 - fold.p) + 0.5
		if not hidden and rowY + gap + Height(self, entry) > bottom then
			break
		end
		if folding then
			foldY = foldY + Height(self, entry)
		end
		y = y + gap
		local frame
		if entry.header then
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
			frame:SetHeight(Height(self, entry))
			frame.entry = entry
			opts.updateRow(frame, entry)
		end
		if frame then
			frame:SetPoint("TOPLEFT", self.inset, -(folding and rowY or y))
			frame:SetAlpha(folding and 1 - fold.p or 1)
			frame:Show()
		end
		if opts.cards and entry.outside then
			if cardTop then
				cards = cards + 1
				PlaceCard(self, cards, cardTop, cardBottom)
				cardTop = nil
			end
		elseif opts.cards then
			if entry.header or not cardTop then
				if cardTop then
					cards = cards + 1
					PlaceCard(self, cards, cardTop, cardBottom)
				end
				cardTop = y
			end
		end
		if not folding then
			y = y + Height(self, entry)
		else
			y = foldStart + min(foldY - foldStart, foldFull * (1 - fold.p))
		end
		if not entry.outside then
			cardBottom = y
		end
	end
	EndFold()
	cardBottom = cardTop and max(cardBottom or 0, y) or cardBottom
	if cardTop then
		cards = cards + 1
		PlaceCard(self, cards, cardTop, cardBottom)
	end
	if self.cardBox then
		-- the card ends on its last row when every row fits; full height while it scrolls. An empty list has no card:
		-- its Empty State stands on the window alone (Brad: the same in every window)
		local height = self:GetHeight()
		if self:MaxOffset() == 0 then
			height = y + self.inset
		end
		self.cardBox:SetHeight(math.max(height, 1))
		self.cardBox:SetShown(#shown > 0)
	end
	for i = cards + 1, #self.cardPool do
		self.cardPool[i]:Hide()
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
		#shown, self.opts.thumbX or Widget.SCROLL_THUMB_X)
end
