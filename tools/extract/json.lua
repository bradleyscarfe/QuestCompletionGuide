-- Lua values as JSON, with the keys in order so that a rebuild gives the same file.
local function json(v)
    if type(v) == "string" then
        return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
    end
    if type(v) ~= "table" then return tostring(v) end
    local out = {}
    if #v > 0 then
        for i, e in ipairs(v) do out[i] = json(e) end
        return "[" .. table.concat(out, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys)
    for i, k in ipairs(keys) do out[i] = json(tostring(k)) .. ":" .. json(v[k]) end
    return "{" .. table.concat(out, ",") .. "}"
end
return json
