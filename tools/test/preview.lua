-- Lays the guide window out in plain Lua and writes it as HTML, to look at without the game. Text
-- wraps by the widths of a stand-in font, so lines break about where the game breaks them.
--   python3 tools/test/preview.py <zone key> <out.png> [scenario.lua]
local widths, key, out, scenario = arg[1], arg[2], arg[3], arg[4]
local W = dofile(widths) -- character widths for a 1-pixel font
local src = io.open("tools/test/run.lua"):read("*a")
local cut = src:find("-- Load in TOC order.", 1, true)
local login = select(2, src:find("runTimers%(%)", (src:find("\nlocal function fire%("))))
local layout = [==[
local made = {}
local SIZE = { GameFontNormalLarge = 16, GameFontNormal = 12, GameFontHighlight = 12, GameFontHighlightSmall = 10 }
local COLOR = { GameFontNormalLarge = "#ffd100", GameFontNormal = "#ffd100" }
local function child(self, kind, layer, font)
    local o = newObj(kind); o.parent = self; o.layer = layer; o.font = font; o.points = {}; made[#made + 1] = o; return o
end
function Obj:CreateFontString(_, layer, font) return child(self, "FontString", layer, font) end
function Obj:CreateTexture(_, layer) return child(self, "Texture", layer) end
local realCreate = CreateFrame
function CreateFrame(kind, name, parent, template)
    local f = realCreate(kind, name, parent, template)
    f.parent, f.points = parent, {}; made[#made + 1] = f
    return f
end
function Obj:SetPoint(p, a, b, c, d)
    if type(a) == "table" then
        if type(b) == "string" then self.points[p] = { a, b, c or 0, d or 0 } else self.points[p] = { a, p, b or 0, c or 0 } end
    else self.points[p] = { self.parent, p, a or 0, b or 0 } end
end
function Obj:ClearAllPoints() self.points = {} end
function Obj:SetParent(p) self.parent = p end
function Obj:SetRotation(r) self.turn = r end
function Obj:SetAllPoints() self.points = {}; self:SetPoint("TOPLEFT"); self:SetPoint("BOTTOMRIGHT") end
function Obj:SetColorTexture(r, g, b, a) self.color = { r, g, b, a or 1 } end
function Obj:SetBackdropColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
function Obj:SetBackdropBorderColor(r, g, b, a) self.border = { r, g, b, a or 1 } end
function Obj:SetVertexColor(r, g, b) self.vertex = { r, g, b } end
function Obj:SetTextColor(r, g, b) self.vertex = { r, g, b } end
function Obj:SetTexture(t) self.tex = t end
function Obj:SetTexCoord(...) self.coord = { ... } end
function Obj:SetClipsChildren() self.clips = self end
function Obj:SetAlpha(a) self.alpha = a end
function Obj:SetJustifyH(j) self.justify = j end
function Obj:SetThumbTexture(t) t.thumb = true end
local function strip(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function textWidth(t, size)
    local w = 0
    for ch in t:gmatch(".") do w = w + (W[ch] or 0.55) * size end
    return w
end
function Obj:Wrapped()
    local size, out, line = SIZE[self.font] or 12, {}, ""
    local t = self:GetText()
    if not self.w then return { t } end
    for word in t:gmatch("%S+") do
        local try = line == "" and word or line .. " " .. word
        if line ~= "" and textWidth(strip(try), size) > self.w then out[#out + 1] = line; line = word else line = try end
    end
    if line ~= "" then out[#out + 1] = line end
    return out
end
function Obj:GetStringWidth() return textWidth(strip(self:GetText()), SIZE[self.font] or 12) end
function Obj:GetStringHeight() return #self:Wrapped() * (SIZE[self.font] or 12) end
]==]
local dump = [==[
local QCG = ns
setfenv(assert(loadfile(scenario)), setmetatable({ QCG = QCG, vec = vec, fire = fire, runTimers = runTimers, frame = function() return QuestCompletionGuideGuide end }, { __index = _G, __newindex = _G }))(key)
local FX = { L = 0, R = 1 }
local rect
local function anchor(p) return p:find("LEFT") and 0 or p:find("RIGHT") and 1 or 0.5, p:find("TOP") and 0 or p:find("BOTTOM") and 1 or 0.5 end
function rect(o)
    if o == UIParent then return -100, -200, 1000, 800 end -- the window's corner is at 100, 600 from the bottom left
    if o == QuestCompletionGuideGuide or not o.parent then return 0, 0, o.w or 0, o.h or 0 end
    local w, h = o.w, o.h
    if o.kind == "FontString" then
        local size = SIZE[o.font] or 12
        w = w or textWidth(strip(o:GetText()), size); h = #o:Wrapped() * size
    end
    local xs, ys = {}, {}
    for p, a in pairs(o.points) do
        local px, py, pw, ph = rect(a[1])
        local ax, ay = anchor(a[2]); local mx, my = anchor(p)
        xs[mx] = px + pw * ax + a[3]; ys[my] = py + ph * ay - a[4]
    end
    if xs[0] and xs[1] then w = xs[1] - xs[0] end
    if ys[0] and ys[1] then h = ys[1] - ys[0] end
    w, h = w or 0, h or 0
    local x = xs[0] or xs[1] and xs[1] - w or xs[0.5] and xs[0.5] - w / 2 or 0
    local y = ys[0] or ys[1] and ys[1] - h or ys[0.5] and ys[0.5] - h / 2 or 0
    return x, y, w, h
end
local function rgba(c) return ("rgba(%d,%d,%d,%.3f)"):format(c[1] * 255, c[2] * 255, c[3] * 255, c[4] or 1) end
local function under(o) while o do if o == QuestCompletionGuideGuide or o == QuestCompletionGuideButtons then return true end o = o.parent end end
local function shown(o) while o do if o.shown == false then return false end if o == QuestCompletionGuideGuide or o == QuestCompletionGuideButtons then return true end o = o.parent end end
local Z = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }
local html, F = {}, QuestCompletionGuideGuide
local function esc(t) return (t:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub("|c%x%x(%x%x%x%x%x%x)", '<span style="color:#%1">'):gsub("|r", "</span>")) end
html[#html + 1] = ('<div style="position:absolute;left:0;top:0;width:%dpx;height:%dpx;box-sizing:border-box;background:%s;border:1px solid %s"></div>'):format(F.w, F.h, rgba(F.color), rgba(F.border))
for _, o in ipairs(made) do
    if o ~= F and under(o) and shown(o) and o.layer and o.layer ~= "HIGHLIGHT" and not o.thumb then
        local x, y, w, h = rect(o)
        local inPane = false -- what scrolls is cut off at the pane's lower edge
        do local p = o.parent while p do inPane = inPane or p.clips; p = p.parent end end
        local clip = inPane and select(2, rect(inPane)) + inPane.h or F.h
        local z, a = Z[o.layer] or 3, o.alpha or 1
        if o.parent.kind == "Button" and o.parent.border and not o.parent.framed then
            local b = o.parent
            b.framed = true
            local bx, by, bw, bh = rect(b)
            html[#html + 1] = ('<div style="position:absolute;z-index:2;left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;box-sizing:border-box;background:%s;border:1px solid %s"></div>'):format(bx, by, bw, bh, rgba(b.color), rgba(b.border))
        end
        if o.kind == "Texture" and type(o.tex) == "string" and o.tex:find("Arrow$") then
            html[#html + 1] = ('<div style="position:absolute;z-index:3;left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;transform:rotate(%.3frad);background:%s;-webkit-mask:url(arrow.png) 0 0 / 100%% 100%% no-repeat"></div>'):format(x, y, w, h, -(o.turn or 0), rgba(o.vertex))
        elseif o.kind == "Texture" and o.tex and not tostring(o.tex):find("GuideIcons") then -- an item's picture
            html[#html + 1] = ('<div style="position:absolute;z-index:3;left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;background:linear-gradient(135deg,#7a5aa0,#3c2a55)"></div>'):format(x, y, w, h)
        elseif o.kind == "Texture" and o.tex then
            if y + h <= clip + 8 then
            html[#html + 1] = ('<div style="position:absolute;z-index:%d;left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;opacity:%.2f;background:%s;-webkit-mask:url(icons.png) %.1fpx %.1fpx / %.1fpx %.1fpx no-repeat"></div>'):format(
                z, x, y, w, h, a, rgba(o.vertex or { 1, 1, 1 }), -o.coord[1] * 8 * w, -o.coord[3] * 4 * h, 8 * w, 4 * h) end
        elseif o.kind == "Texture" and o.color then
            html[#html + 1] = ('<div style="position:absolute;z-index:%d;left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;background:%s"></div>'):format(z, x, y, w, h, rgba(o.color))
        elseif o.kind == "FontString" and o:GetText() ~= "" and y < clip then
            local size = SIZE[o.font] or 12
            html[#html + 1] = ('<div style="position:absolute;z-index:5;left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;overflow:hidden;white-space:nowrap;font-size:%dpx;line-height:%dpx;opacity:%.2f;color:%s;text-align:%s">%s</div>'):format(
                x, y, w + 1, math.min(h, clip - y) + 2, size, size, a, o.vertex and rgba(o.vertex) or COLOR[o.font] or "#fff", (o.justify or "center"):lower(),
                esc(table.concat(o:Wrapped(), "\n")):gsub("\n", "<br>"))
        end
    end
end
io.open(out, "w"):write('<body style="margin:0;background:#3a4a38;font-family:Preview;text-shadow:1px 1px 0 #000"><style>@font-face{font-family:Preview;src:url(font)}</style>' .. table.concat(html, "\n"))
]==]
W.scenario = nil
local chunk = "local W, key, out, scenario = ...\n" .. src:sub(1, cut - 1) .. layout .. src:sub(cut, login) .. "\n" .. dump
assert(loadstring(chunk, "=preview"))(W, key, out, scenario or "tools/test/preview_scenario.lua")
