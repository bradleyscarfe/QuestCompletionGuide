-- Lays one of the windows out in plain Lua and writes it as HTML, to look at without the game: every
-- texture and text of it, where its anchors put it, in the fonts and pictures the addon ships.
--   python3 tools/test/preview.py <zone key> <out.png> [scenario.lua] [window]
local widths, key, out, scenario, window = arg[1], arg[2], arg[3], arg[4], arg[5]
local W = dofile(widths) -- by font file: character widths at size 1
local src = io.open("tools/test/run.lua"):read("*a")
local cut = src:find("-- Load in TOC order.", 1, true)
local login = select(2, src:find("runTimers%(%)", (src:find("\nlocal function fire%("))))
local layout = [==[
local made, fonts = {}, {}
local function child(self, kind, layer, sub)
    local o = newObj(kind); o.parent = self; o.layer = layer or "ARTWORK"; o.sub = sub or 0; o.points = {}; made[#made + 1] = o; return o
end
function Obj:CreateFontString(_, layer, font) local o = child(self, "FontString", layer); o.font = font; return o end
function Obj:CreateTexture(_, layer, _, sub) return child(self, "Texture", layer, sub) end
local realCreate = CreateFrame
function CreateFrame(kind, name, parent, template)
    local f = realCreate(kind, name, parent, template)
    f.shown, f.parent, f.points = true, parent, {}; made[#made + 1] = f
    return f
end
function CreateFont(name) local o = newObj("Font"); fonts[name] = o; return o end
function Obj:SetFont(file, size) self.file, self.size = file:match("[^\\]+$"), size end
function Obj:SetFontObject(name) self.font = name; self.tint = nil end
function Obj:SetPoint(p, a, b, c, d)
    if type(a) == "table" then
        if type(b) == "string" then self.points[p] = { a, b, c or 0, d or 0 } else self.points[p] = { a, p, b or 0, c or 0 } end
    else self.points[p] = { self.parent, p, a or 0, b or 0 } end
end
function Obj:ClearAllPoints() self.points = {} end
function Obj:SetParent(p) self.parent = p end
function Obj:SetFrameLevel(n) self._level = n end
function Obj:GetFrameLevel() return rawget(self, "_level") or (self.parent and self.parent ~= UIParent and self.parent:GetFrameLevel() or 0) + 1 end
function Obj:SetFrameStrata(s) self.strata = s end
function Obj:SetRotation(r) self.turn = r end
function Obj:SetAllPoints(o) self.points = {}; self:SetPoint("TOPLEFT", o or self.parent, "TOPLEFT"); self:SetPoint("BOTTOMRIGHT", o or self.parent, "BOTTOMRIGHT") end
function Obj:SetVertexColor(r, g, b, a) self.tint, self.fade = { r, g, b, a or 1 }, nil end
function Obj:SetGradient(way, a, b) self.fade = { way, a, b } end
function Obj:SetTextColor(r, g, b, a) self.tint = { r, g, b, a or 1 } end
function Obj:SetTexture(t) self.tex = t end
function Obj:SetTexCoord(...) self.coord = { ... } end
function Obj:SetClipsChildren() self.clips = self end
function Obj:SetAlpha(a) self.alpha = a end
function Obj:SetJustifyH(j) self.justify = j end
function Obj:SetWordWrap(on) self.nowrap = not on end
local function look(o)
    local font = fonts[o.font] or fonts.TheQuestOneFontBody
    return font.size, font.file, o.tint or font.tint
end
local function strip(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function textWidth(t, o)
    local size, file = look(o)
    local w = 0
    for ch in strip(t):gmatch(".") do w = w + (W[file][ch] or 0.25) * size end
    return w
end
function Obj:Wrapped()
    local lines, line, t = {}, "", self:GetText()
    if not self.w or self.nowrap then return { t } end
    for word in t:gmatch("%S+") do
        local try = line == "" and word or line .. " " .. word
        if line ~= "" and textWidth(try, self) > self.w then lines[#lines + 1] = line; line = word else line = try end
    end
    if line ~= "" then lines[#lines + 1] = line end
    return lines
end
function Obj:GetStringWidth() return textWidth(self:GetText(), self) end
Obj.GetUnboundedStringWidth = Obj.GetStringWidth
function Obj:SetSpacing(n) self.spacing = n end
function Obj:GetStringHeight() local n = #self:Wrapped(); return n * look(self) + (n - 1) * (self.spacing or 0) end
]==]
local dump = [==[
local QCG = ns
setfenv(assert(loadfile(scenario)), setmetatable({ QCG = QCG, vec = vec, fire = fire, runTimers = runTimers, FRAMES = FRAMES, frame = function() return TheQuestOneGuide end }, { __index = _G, __newindex = _G }))(key)
local F, MARGIN = _G[window], 24
F.points = {}
local rect
local function anchor(p) return p:find("LEFT") and 0 or p:find("RIGHT") and 1 or 0.5, p:find("TOP") and 0 or p:find("BOTTOM") and 1 or 0.5 end
function rect(o)
    if o == UIParent then return MARGIN - 100, MARGIN - 200, 1000, 800 end -- the window's corner is at 100, 600 from the bottom left
    if o == F or not o.parent then return MARGIN, MARGIN, o.w or 0, o.h or 0 end
    local w, h = o.w, o.h
    if o.kind == "FontString" then w = w and w > 0 and w or textWidth(o:GetText(), o) + 0.5; h = o:GetStringHeight() end
    local xs, ys = {}, {}
    for p, a in pairs(o.points) do
        local px, py, pw, ph = rect(a[1])
        local ax, ay = anchor(a[2]); local mx, my = anchor(p)
        xs[mx] = px + pw * ax + a[3]; ys[my] = py + ph * ay - a[4]
    end
    if xs[0] and xs[1] then w = xs[1] - xs[0] end
    if ys[0] and ys[1] then h = ys[1] - ys[0] end
    w, h = w or 0, h or 0
    return xs[0] or xs[1] and xs[1] - w or xs[0.5] and xs[0.5] - w / 2 or 0, ys[0] or ys[1] and ys[1] - h or ys[0.5] and ys[0.5] - h / 2 or 0, w, h
end
local function rgba(c) return ("rgba(%d,%d,%d,%.3f)"):format((c[1] or c.r) * 255, (c[2] or c.g) * 255, (c[3] or c.b) * 255, c[4] or c.a or 1) end
local Z = { BACKGROUND = 0, BORDER = 20, ARTWORK = 40, OVERLAY = 60 }
local STRATA = { DIALOG = 100000 }
local COLOURED = { Logo = true, Wordmark = true, RareDragon = true } -- pictures in colours of their own
local html = {}
local function esc(t) return (t:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub("|c%x%x(%x%x%x%x%x%x)", '<span style="color:#%1">'):gsub("|r", "</span>")) end
local items = TheQuestOneButtons
for _, o in ipairs(made) do
    local on, clip, strata, alpha, p = o.shown ~= false, nil, 0, o.alpha or 1, o.parent
    while p and p ~= F and p ~= items do
        on = on and p.shown ~= false
        clip, strata, alpha = clip or p.clips, strata ~= 0 and strata or STRATA[p.strata] or 0, alpha * (p.alpha or 1)
        p = p.parent
    end
    if on and p and (p == F or F == TheQuestOneGuide) and o.layer and o.layer ~= "HIGHLIGHT" then
        local x, y, w, h = rect(o)
        local holder = o.parent
        local z = strata + (p == items and 5000 or 0) + holder:GetFrameLevel() * 100 + (Z[o.layer] or 40) + o.sub + 10
        local style = ("position:absolute;z-index:%d;left:%.2fpx;top:%.2fpx;width:%.2fpx;height:%.2fpx;opacity:%.2f;"):format(z, x, y, w, h, alpha)
        if clip then
            local cx, cy, cw, ch = rect(clip)
            style = style .. ("clip-path:inset(%.2fpx %.2fpx %.2fpx %.2fpx);"):format(cy - y, x + w - cx - cw, y + h - cy - ch, cx - x)
        end
        if o.kind == "Texture" and o.tex and w > 0 and h > 0 then
            local paint = rgba(o.tint or { 1, 1, 1 })
            if o.fade then paint = ("linear-gradient(%s,%s,%s)"):format(o.fade[1] == "VERTICAL" and "to top" or "to right", rgba(o.fade[2]), rgba(o.fade[3])) end
            local name = tostring(o.tex):match("[^\\]+$")
            if not tostring(o.tex):find("TheQuestOne") then
                html[#html + 1] = ('<div style="%sbackground:linear-gradient(135deg,#7a5aa0,#3c2a55)"></div>'):format(style) -- an item's picture
            elseif name == "White" then
                html[#html + 1] = ('<div style="%sbackground:%s"></div>'):format(style, paint)
            else
                local c, turn, flip = o.coord or { 0, 1, 0, 1 }, -(o.turn or 0), ""
                if #c == 8 then -- a turned chevron
                    turn = c[1] == 1 and -math.pi / 2 or math.pi / 2
                    c = { 0, 1, 0, 1 }
                elseif c[1] > c[2] or c[3] > c[4] then -- mirrored
                    flip = (" scale(%d,%d)"):format(c[1] > c[2] and -1 or 1, c[3] > c[4] and -1 or 1)
                    c = { math.min(c[1], c[2]), math.max(c[1], c[2]), math.min(c[3], c[4]), math.max(c[3], c[4]) }
                end
                local sx, sy = w / (c[2] - c[1]), h / (c[4] - c[3])
                local pic = ("url(%s.png) %.2fpx %.2fpx / %.2fpx %.2fpx no-repeat"):format(name, -c[1] * sx, -c[3] * sy, sx, sy)
                html[#html + 1] = ('<div style="%stransform:rotate(%.3frad)%s;%s"></div>'):format(style, turn, flip,
                    COLOURED[name] and "background:" .. pic or (name:find("^Compass") or name:find("^Radar"))
                    and ("background:%s,linear-gradient(%s);background-blend-mode:multiply;-webkit-mask:%s"):format(pic, o.fade and paint:match("%((.*)%)$") or paint .. "," .. paint, pic) or "background:" .. paint .. ";-webkit-mask:" .. pic)
            end
        elseif o.kind == "FontString" and o:GetText() ~= "" then
            local size, file, tint = look(o)
            html[#html + 1] = ('<div style="%soverflow:hidden;text-overflow:ellipsis;white-space:nowrap;font:%dpx/%.1fpx \'%s\';margin:-3px 0;padding:3px 0;color:%s;text-align:%s">%s</div>'):format(
                style, size, h / #o:Wrapped(), file, rgba(tint), (o.justify or "center"):lower(), esc(table.concat(o:Wrapped(), "\n")):gsub("\n", "<br>"))
        end
    end
end
local faces = ""
for file in pairs(W) do faces = faces .. ("@font-face{font-family:'%s';src:url(%s)}"):format(file, file) end
io.open(out, "w"):write('<body style="margin:0;background:linear-gradient(#4a6a8c,#274a2a 55%,#4a3a1e);text-shadow:1px 1px 0 rgba(0,0,0,.3)"><style>' .. faces .. "</style>" .. table.concat(html, "\n"))
io.write("SIZE ", F.w + 2 * MARGIN, " ", F.h + 2 * MARGIN, "\n")
]==]
local chunk = "local W, key, out, scenario, window = ...\n" .. src:sub(1, cut - 1) .. layout .. src:sub(cut, login) .. "\n" .. dump
if os.getenv("CHUNK") then io.open(os.getenv("CHUNK"), "w"):write(chunk) end
assert(loadstring(chunk, "=preview"))(W, key, out, scenario, window)
