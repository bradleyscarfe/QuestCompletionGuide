-- Reads Forever Explorer's Data.lua (from OpenMap, MIT) into JSON for tools/build_db.py: for each map, the
-- places that uncover it, and what the game has for each once you have been there.
-- Usage: lua5.1 tools/extract/foreverexplorer.lua <ForeverExplorer folder> > explore.json
local json = dofile((arg[0]:match("^(.*/)") or "") .. "json.lua")
local ns = {}
assert(loadfile(arg[1] .. "/Data.lua"))("ForeverExplorer", ns)
local out = {}
for map, zone in pairs(ns.zones) do
    local places = {}
    for i, a in ipairs(zone) do
        places[i] = { name = a.name, x = a.x * 100, y = a.y * 100, areas = a.areas, files = a.files,
            ox = a.ox, oy = a.oy, criterion = a.criterion, approximate = a.approximate }
    end
    out[tostring(map)] = { achievement = zone.achievement, places = places }
end
io.write(json(out), "\n")
