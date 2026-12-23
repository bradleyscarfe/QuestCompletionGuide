-- Reads RareScanner's tables (which NPCs are rare, where they were seen, what they drop, how long they
-- take to come back) into JSON for tools/build_db.py.
-- Usage: lua5.1 tools/extract/rarescanner.lua <RareScanner folder> > rares.json
local json = dofile((arg[0]:match("^(.*/)") or "") .. "json.lua")
local dir = arg[1] .. "/Tables/"
local t = {}
for _, file in ipairs({ "NpcInfoTables", "NpcLootTables", "NpcLootChanceTables", "NpcSpawnInfoTables" }) do
    assert(loadfile(dir .. file .. ".lua"))("RareScanner", t)
end

-- The names are only in the comments behind each entry: "}; --Mokwa <Title>".
local names, id = {}, nil
for line in io.lines(dir .. "NpcInfoTables.lua") do
    id = tonumber(line:match("^\t%[(%d+)%]")) or id
    local name = line:match("}; %-%-(.*)$")
    if name and id then names[id] = name:gsub("%s*<.*$", ""):gsub("%s+$", "") end
end

-- Seen at "5820-2620" is 58.2, 26.2.
local function places(e, out, map)
    local list = {}
    for _, p in ipairs(e.overlay or {}) do
        local x, y = p:match("^(%d+)%-(%d+)$")
        list[#list + 1] = { tonumber(x) / 100, tonumber(y) / 100 }
    end
    if #list == 0 and e.x then list[1] = { e.x / 100, e.y / 100 } end
    if #list > 0 then out[tostring(map)] = list end
end

local out = {}
for npc, e in pairs(t.NPC_INFO) do
    local seen, side = {}, ""
    if type(e.zoneID) == "table" then
        for map, z in pairs(e.zoneID) do places(z, seen, map) end
    elseif e.zoneID ~= 0 then
        places(e, seen, e.zoneID)
    end
    for _, s in ipairs(e.friendly or {}) do side = side .. s end
    local loot = {}
    for _, item in ipairs(t.NPC_LOOT[npc] or {}) do loot[tostring(item)] = 0 end
    for item, chance in pairs(t.NPC_LOOT_CHANCE[npc] or {}) do loot[tostring(item)] = chance end
    local back = t.NPC_SPAWN_INFO[npc] or {}
    out[tostring(npc)] = { name = names[npc], level = e.level, friendly = side, seen = seen, loot = loot,
        event = back.event, min = back.min or back.exact, max = back.max or back.exact }
end
io.write(json(out), "\n")
