-- Reads ExplorersMap's Data.lua and Spots.lua (the map pieces are OpenMap's, MIT) into JSON for
-- tools/build_db.py: for each map, the pieces that exploring uncovers, with the middle of each.
-- Usage: lua5.1 tools/extract/explorersmap.lua <ExplorersMap folder> > explorersmap.json
local json = dofile((arg[0]:match("^(.*/)") or "") .. "json.lua")
local ns = {}
for _, file in ipairs({ "Data.lua", "Spots.lua" }) do assert(loadfile(arg[1] .. "/" .. file))("ExplorersMap", ns) end
local WIDTH, HEIGHT = 1002, 668 -- of the map art, in pixels
local out = {}
for _, zone in ipairs(ns.Data.zones) do
    local places, moved = {}, ns.Data.spots[zone.m[1]] or {}
    for piece in zone.p:gmatch("[^;]+") do
        local ox, oy, w, h, name = piece:match("^(%d+),(%d+),(%d+),(%d+),(%d+)")
        name = ns.Data.names[tonumber(name)]:match("^[^|]+")
        local at = moved[name]
        places[#places + 1] = { name = name, ox = tonumber(ox), oy = tonumber(oy), w = w / WIDTH * 100, h = h / HEIGHT * 100,
            x = at and at[1] or (ox + w / 2) / WIDTH * 100, y = at and at[2] or (oy + h / 2) / HEIGHT * 100, exact = at and true or nil }
    end
    out[tostring(zone.m[1])] = { maps = zone.m, places = places }
end
io.write(json(out), "\n")
