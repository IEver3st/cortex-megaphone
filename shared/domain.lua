DeviceDomain = {}
local D = DeviceDomain
function D.finite(value) return type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge end
function D.integer(value, low, high) return D.finite(value) and value % 1 == 0 and value >= (low or 0) and value <= (high or 2147483647) end
function D.text(value, max) return type(value) == 'string' and #value > 0 and #value <= max and not value:find('[%z\1-\31\127]') end
function D.vector(value, bound) return type(value) == 'table' and D.finite(value.x) and D.finite(value.y) and D.finite(value.z) and math.abs(value.x) <= (bound or 10000) and math.abs(value.y) <= (bound or 10000) and math.abs(value.z) <= (bound or 10000) end
function D.distance(a, b) return math.sqrt((a.x-b.x)^2 + (a.y-b.y)^2 + (a.z-b.z)^2) end
function D.clamp(value, low, high) return math.max(low, math.min(high, value)) end
function D.elapsed(now, before) local value = now - before; return value < 0 and value + 4294967296 or value end
-- Model hashes come back signed on one side and unsigned on the other.
function D.hash(value) return type(value) == 'number' and math.tointeger(value) and (math.tointeger(value) & 0xFFFFFFFF) or nil end
function D.models(names)
    local result = {}
    for _, name in ipairs(names or {}) do result[D.hash(GetHashKey(name))] = true end
    return result
end
-- The metres for a reach step; an invalid step means the furthest.
function D.reach(ranges, level)
    if not D.integer(level, 1, #ranges) then level = #ranges end
    return ranges[level] + 0.0, level
end
function D.furthest(...)
    local most = 0
    for _, ranges in ipairs({ ... }) do for _, value in ipairs(ranges) do most = math.max(most, value) end end
    return most
end
function D.copy(value) if type(value) ~= 'table' then return value end; local result = {}; for key, entry in pairs(value) do result[key] = D.copy(entry) end; return result end
function D.announcement(id,definitions)
    local entry=type(id)=='string' and definitions[id]
    if not D.text(id,40) or type(entry)~='table' or not D.text(entry.file,64)
        or not entry.file:match('^[%w_%-]+%.ogg$') and not entry.file:match('^[%w_%-]+%.mp3$') and not entry.file:match('^[%w_%-]+%.wav$')
        or not D.integer(entry.durationMs,1000,30000) or not D.finite(entry.volume) or entry.volume<0 or entry.volume>1 then return nil end
    return {file=entry.file,durationMs=entry.durationMs,volume=entry.volume}
end

-- Ascending reach steps in metres. A broken list (empty, unordered, zero, NaN
-- or past the cap) would hand out no reach or far too much.
D.MAX_REACH = 200.0
function D.ranges(list)
    if type(list) ~= 'table' or #list == 0 then return false end
    local previous = 0
    for i = 1, #list do
        if not D.finite(list[i]) or list[i] <= previous or list[i] > D.MAX_REACH then return false end
        previous = list[i]
    end
    return true
end
