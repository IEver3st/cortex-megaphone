-- Config check at start. Every bad value prints one line naming the key, what it
-- should be and what happens instead, then falls back so a typo can't hand out
-- unlimited reach or open access:
--   config.lua: Config.handheld.ranges expected ascending metres up to 200, got "far"; using 15, 40, 80
-- Access rules that don't parse fail closed to an ACE rather than open to everyone.
MegaphoneValidate = {}
local V = MegaphoneValidate
local D, T = DeviceDomain, MegaphoneModels

local function show(value)
    if type(value) == 'string' then return ('%q'):format(value:sub(1, 40)) end
    if type(value) == 'table' then return 'a table' end
    return tostring(value)
end

local DEFAULT_KEYS = {
    pa = 'LBRACKET', paPad = 'LRIGHT_INDEX', putAway = 'BACK', putAwayPad = 'RRIGHT_INDEX',
    reachUp = 'IOM_WHEEL_UP', reachDown = 'IOM_WHEEL_DOWN', reachUpPad = 'LUP_INDEX', reachDownPad = 'LDOWN_INDEX',
    menu = 'RBRACKET', menuPad = 'LLEFT_INDEX',
}
V.DEFAULT_KEYS = DEFAULT_KEYS

local function name(value, max) return type(value) == 'string' and value:match('^[%w_%-%.]+$') ~= nil and #value <= (max or 64) end
local function bool(value) return type(value) == 'boolean' end
local function number(value, low, high) return D.finite(value) and value >= low and value <= high end
-- A plain { x, y, z } table or a vector3.
local function vector(value, bound)
    if type(value) ~= 'vector3' then return D.vector(value, bound) end
    return D.vector({ x = value.x, y = value.y, z = value.z }, bound)
end

-- false, or { ace?, jobs = { name = minimum grade }?, duty? } with an ace or
-- jobs. A misspelt key or an empty table would read as open, so neither passes.
local function rule(value)
    if value == false then return true end
    if type(value) ~= 'table' or (value.ace == nil and value.jobs == nil) then return false end
    for key in pairs(value) do if key ~= 'ace' and key ~= 'jobs' and key ~= 'duty' then return false end end
    if value.ace ~= nil and not name(value.ace, 128) then return false end
    if value.duty ~= nil and not bool(value.duty) then return false end
    if value.jobs ~= nil then
        if type(value.jobs) ~= 'table' then return false end
        for job, grade in pairs(value.jobs) do
            if not name(job, 64) or not D.integer(grade, 0, 100) then return false end
        end
    end
    return true
end

-- Checks and repairs `config` in place. Returns the problem lines; prints them
-- unless `quiet`.
function V.run(config, quiet)
    local problems = {}
    local function problem(path, expected, got, action)
        problems[#problems + 1] = ('config.lua: Config.%s expected %s, got %s; %s'):format(path, expected, show(got), action)
    end

    if config.Locale ~= nil and not (type(config.Locale) == 'string' and config.Locale:match('^[%a%-]+$')) then
        problem('Locale', 'a language code like "en"', config.Locale, 'using en'); config.Locale = 'en'
    end

    local items = config.items
    local okItems = type(items) == 'table' and #items > 0 and #items <= 16
    if okItems then for _, item in ipairs(items) do if not name(item) then okItems = false end end end
    if not okItems then problem('items', 'a list of item names', items, 'using { "megaphone" }'); config.items = { 'megaphone' } end

    if config.command ~= false and not (type(config.command) == 'string' and config.command:match('^[%w_]+$') and #config.command <= 32) then
        problem('command', 'a command name or false', config.command, 'using megaphone'); config.command = 'megaphone'
    end
    if not bool(config.requireItem) then problem('requireItem', 'true or false', config.requireItem, 'using true'); config.requireItem = true end
    if config.debug ~= nil and not bool(config.debug) then problem('debug', 'true or false', config.debug, 'using false'); config.debug = false end

    if type(config.keys) ~= 'table' then
        if config.keys ~= nil then problem('keys', 'a table', config.keys, 'using the default keys') end
        config.keys = {}
    end
    for key, default in pairs(DEFAULT_KEYS) do
        local value = config.keys[key]
        if value == nil then config.keys[key] = default
        elseif not (type(value) == 'string' and (value == '' or value:match('^[%w_]+$')) and #value <= 32) then
            problem('keys.' .. key, 'a key name', value, 'using ' .. default); config.keys[key] = default
        end
    end

    local defaults = {
        handheld = { ranges = { 15.0, 40.0, 80.0 }, access = { ace = 'cortex.megaphone.use' } },
        vehicle = { ranges = { 30.0, 80.0, 160.0 }, access = { ace = 'cortex.megaphone.pa' } },
    }
    for kind, fallback in pairs(defaults) do
        if type(config[kind]) ~= 'table' then
            problem(kind, 'a table', config[kind], 'using the shipped ' .. kind .. ' settings')
            config[kind] = { ranges = fallback.ranges, access = fallback.access }
        end
        local section = config[kind]
        if not D.ranges(section.ranges) then
            problem(kind .. '.ranges', ('ascending metres up to %d'):format(D.MAX_REACH), section.ranges,
                'using ' .. table.concat(fallback.ranges, ', '):gsub('%.0', ''))
            section.ranges = fallback.ranges
        end
        if not rule(section.access) then
            problem(kind .. '.access', 'false or { ace, jobs, duty }', section.access, ('only ACE %s allowed until fixed'):format(fallback.access.ace))
            section.access = fallback.access
        end
    end
    for _, key in ipairs({ 'modelMenu', 'cord', 'directional' }) do
        if not bool(config[key]) then
            if config[key] ~= nil then problem(key, 'true or false', config[key], 'using true') end
            config[key] = true
        end
    end
    if config.raise ~= 'talk' and config.raise ~= 'always' then
        if config.raise ~= nil then problem('raise', '"talk" or "always"', config.raise, 'using talk') end
        config.raise = 'talk'
    end
    local configured = type(config.models) == 'table'
    if not configured then
        if config.models ~= nil then problem('models', 'a table', config.models, 'using the shipped models') end
        config.models = {}
    end
    for family in pairs(config.models) do
        if not T.families[family] then problem('models.' .. tostring(family), 'patrol, compact, riot, hailer or cone', family, 'ignored'); config.models[family] = nil end
    end
    local usable, cap = false, not configured and D.furthest(config.handheld.ranges) or nil
    local function shippedRanges(list)
        if not list or not cap then return D.copy(list) end
        local result = {}
        for _, value in ipairs(list) do if value < cap then result[#result + 1] = value end end
        if #result < #list then result[#result + 1] = cap end
        return result
    end
    for _, family in ipairs(T.order) do
        local shipped, path = T.families[family], 'models.' .. family
        local entry = config.models[family]
        if type(entry) ~= 'table' then
            if entry ~= nil and entry ~= false then problem(path, 'a table or false', entry, 'using the shipped settings') end
            entry = { enabled = entry ~= false }
            config.models[family] = entry
        end
        if not bool(entry.enabled) then
            if entry.enabled ~= nil then problem(path .. '.enabled', 'true or false', entry.enabled, 'using true') end
            entry.enabled = true
        end
        if entry.ranges == nil then entry.ranges = shippedRanges(shipped.ranges)
        elseif not D.ranges(entry.ranges) then
            problem(path .. '.ranges', ('ascending metres up to %d'):format(D.MAX_REACH), entry.ranges, 'using the shipped reach')
            entry.ranges = D.copy(shipped.ranges)
        end
        if entry.access == nil then entry.access = D.copy(shipped.access)
        elseif not rule(entry.access) then
            problem(path .. '.access', 'false or { ace, jobs, duty }', entry.access, 'only ACE cortex.megaphone.' .. family .. ' allowed until fixed')
            entry.access = { ace = 'cortex.megaphone.' .. family }
        end
        if entry.item ~= nil and not name(entry.item) then problem(path .. '.item', 'an item name', entry.item, 'using Config.items'); entry.item = nil end
        if entry.beam ~= nil and not number(entry.beam, 10, 300) then problem(path .. '.beam', 'degrees 10 to 300', entry.beam, 'using the shipped beam'); entry.beam = nil end
        if entry.back ~= nil and not number(entry.back, 0.1, 1) then problem(path .. '.back', '0.1 to 1', entry.back, 'using the shipped value'); entry.back = nil end
        local filter = entry.filter
        if filter == nil then entry.filter = D.copy(shipped.filter)
        elseif filter ~= false and (type(filter) ~= 'table' or not D.finite(filter.low) or not D.finite(filter.high) or filter.low <= 0
            or filter.high <= filter.low or not number(filter.mix, 0, 1)) then
            problem(path .. '.filter', 'false or { low > 0, high > low, mix 0 to 1 }', filter, 'using the shipped filter')
            entry.filter = D.copy(shipped.filter)
        end
        usable = usable or entry.enabled
    end
    if not usable then problem('models', 'at least one enabled model', config.models, 'patrol switched on'); config.models.patrol.enabled = true end
    local chosen = T.parse(config.defaultModel)
    if not chosen or not config.models[chosen].enabled then
        local first = 'patrol:classic'
        for _, family in ipairs(T.order) do if config.models[family].enabled then first = T.first(family); break end end
        if config.defaultModel ~= nil then problem('defaultModel', 'an enabled model such as "patrol:classic"', config.defaultModel, 'using ' .. first) end
        config.defaultModel = first
    end

    local siren = config.siren
    if siren == nil or siren == false then siren = { enabled = siren == nil }; config.siren = siren end
    if type(siren) ~= 'table' or (siren.enabled ~= nil and not bool(siren.enabled)) or (siren.maxSeconds ~= nil and not number(siren.maxSeconds, 1, 30))
        or (siren.cooldown ~= nil and not number(siren.cooldown, 0, 60)) then
        problem('siren', '{ enabled, access, maxSeconds = 1 to 30, cooldown = 0 to 60 }', siren, 'using the shipped siren')
        siren = { access = type(siren) == 'table' and siren.access or nil }
        config.siren = siren
    end
    if siren.enabled == nil then siren.enabled = true end
    siren.maxSeconds, siren.cooldown = siren.maxSeconds or 6, siren.cooldown or 2
    if siren.access == nil then siren.access = false
    elseif not rule(siren.access) then
        problem('siren.access', 'false or { ace, jobs, duty }', siren.access, 'only ACE cortex.megaphone.siren allowed until fixed')
        siren.access = { ace = 'cortex.megaphone.siren' }
    end

    local callouts = config.callouts
    if callouts == false then callouts = { enabled = false } end
    if type(callouts) ~= 'table' then
        if callouts ~= nil then problem('callouts', 'a table or false', callouts, 'using the shipped callouts') end
        callouts = {}
    end
    config.callouts = callouts
    if not bool(callouts.enabled) then
        if callouts.enabled ~= nil then problem('callouts.enabled', 'true or false', callouts.enabled, 'using true') end
        callouts.enabled = true
    end
    if callouts.access == nil then callouts.access = { ace = 'cortex.megaphone.callouts', jobs = { police = 0, sheriff = 0 }, duty = true }
    elseif not rule(callouts.access) then
        problem('callouts.access', 'false or { ace, jobs, duty }', callouts.access, 'only ACE cortex.megaphone.callouts allowed until fixed')
        callouts.access = { ace = 'cortex.megaphone.callouts' }
    end
    if not number(callouts.cooldown, 1, 120) then
        if callouts.cooldown ~= nil then problem('callouts.cooldown', 'seconds 1 to 120', callouts.cooldown, 'using 4') end
        callouts.cooldown = 4
    end
    if type(callouts.list) ~= 'table' then
        if callouts.list ~= nil then problem('callouts.list', 'a list of callout names', callouts.list, 'using every callout') end
        callouts.list = D.copy(T.calloutOrder)
    end
    local known = {}
    for _, id in ipairs(callouts.list) do
        if T.callouts[id] then known[#known + 1] = id
        else problem('callouts.list', 'names from ' .. table.concat(T.calloutOrder, ', '), id, 'ignored') end
    end
    callouts.list = known
    local crowd = callouts.crowd
    if crowd == false then crowd = { enabled = false } end
    if crowd ~= nil and (type(crowd) ~= 'table' or (crowd.enabled ~= nil and not bool(crowd.enabled)) or (crowd.distance ~= nil and not number(crowd.distance, 5, 100))
        or (crowd.limit ~= nil and not D.integer(crowd.limit, 1, 64))) then
        problem('callouts.crowd', '{ enabled, distance = 5 to 100, limit = 1 to 64 }', crowd, 'using 35 m and 24 people')
        crowd = nil
    end
    crowd = crowd or {}
    if crowd.enabled == nil then crowd.enabled = true end
    crowd.distance, crowd.limit = crowd.distance or 35.0, crowd.limit or 24
    callouts.crowd = crowd

    local vehicle = config.vehicle
    if vehicle.beam ~= nil and not number(vehicle.beam, 10, 300) then problem('vehicle.beam', 'degrees 10 to 300', vehicle.beam, 'using 80'); vehicle.beam = nil end
    if vehicle.back ~= nil and not number(vehicle.back, 0.1, 1) then problem('vehicle.back', '0.1 to 1', vehicle.back, 'using 0.5'); vehicle.back = nil end
    if not bool(vehicle.enabled) then
        if vehicle.enabled ~= nil then problem('vehicle.enabled', 'true or false', vehicle.enabled, 'using true') end
        vehicle.enabled = true
    end
    if not bool(vehicle.emergencyClass) then
        if vehicle.emergencyClass ~= nil then problem('vehicle.emergencyClass', 'true or false', vehicle.emergencyClass, 'using true') end
        vehicle.emergencyClass = true
    end
    local models = type(vehicle.models) == 'table' and vehicle.models or nil
    if models then for _, model in ipairs(models) do if not name(model) then models = nil; break end end end
    if not models then
        if vehicle.models ~= nil then problem('vehicle.models', 'a list of model names', vehicle.models, 'emergency-class vehicles only') end
        vehicle.models = {}
    end
    local seats = type(vehicle.seats) == 'table' and vehicle.seats or nil
    if seats then for seat, on in pairs(seats) do if not (type(seat) == 'number' and D.integer(seat + 1, 0, 16)) or not bool(on) then seats = nil; break end end end
    if not seats then
        problem('vehicle.seats', 'a table like { [-1] = true, [0] = true }', vehicle.seats, 'driver and front passenger')
        vehicle.seats = { [-1] = true, [0] = true }
    end

    local legend = config.legend
    if legend == false then config.legend = { mode = false, seconds = 7 }
    elseif type(legend) ~= 'table' or not (legend.mode == 'equip' or legend.mode == 'always' or legend.mode == false)
        or not D.integer(legend.seconds, 1, 120) then
        problem('legend', "{ mode = 'equip' | 'always' | false, seconds = 1 to 120 }", legend, "using { mode = 'equip', seconds = 7 }")
        config.legend = { mode = 'equip', seconds = 7 }
    end

    local f = config.filter
    if type(f) ~= 'table' or not D.finite(f.low) or not D.finite(f.high) or f.low <= 0 or f.high <= f.low
        or not D.finite(f.mix) or f.mix < 0 or f.mix > 1 then
        problem('filter', '{ low > 0, high > low, mix 0 to 1 }', f, 'using low 380, high 3600, mix 0.10')
        config.filter = { low = 380.0, high = 3600.0, mix = 0.10 }
    end
    local loud = config.loudness
    if type(loud) ~= 'table' or not number(loud.volume, 0.1, 1) or not number(loud.full, 0, 0.95) or not number(loud.edge, 0, 1) then
        problem('loudness', '{ volume = 0.1 to 1, full = 0 to 0.95, edge = 0 to 1 }', loud, 'using volume 1.0, full 0.5, edge 0.25')
        config.loudness = { volume = 1.0, full = 0.5, edge = 0.25 }
    end

    local prop = config.prop
    if type(prop) ~= 'table' or not name(prop.model) or not D.integer(prop.bone, 0, 65535)
        or not vector(prop.offset, 2) or not vector(prop.rotation, 360) then
        problem('prop', '{ model, bone, offset, rotation }', prop, 'using the shipped megaphone prop')
        config.prop = { model = 'cx_megaphone', fallback = 'prop_megaphone_01', bone = 28422, offset = { x = 0.0, y = 0.0, z = 0.0 }, rotation = { x = 0.0, y = 0.0, z = 80.0 } }
    elseif prop.fallback ~= nil and prop.fallback ~= false and not name(prop.fallback) then
        problem('prop.fallback', 'a model name or false', prop.fallback, 'using prop_megaphone_01')
        prop.fallback = 'prop_megaphone_01'
    end
    local anim = config.anim
    local function animName(value) return type(value) == 'string' and #value <= 128 and value:match('^[%w_%-%.@/]+$') ~= nil end
    if type(anim) ~= 'table' or not animName(anim.dict) or not animName(anim.clip) or not D.integer(anim.flag, 0, 65535) then
        problem('anim', '{ dict, clip, flag }', anim, 'using the shipped hold animation')
        config.anim = { dict = 'amb@world_human_mobile_film_shocking@female@base', clip = 'base', flag = 49 }
    end
    if not bool(config.othersSeeProp) then
        problem('othersSeeProp', 'true or false', config.othersSeeProp, 'using true'); config.othersSeeProp = true
    end
    if not number(config.remoteDistance, 5, 300) then
        problem('remoteDistance', 'metres 5 to 300', config.remoteDistance, 'using 60'); config.remoteDistance = 60.0
    end

    if type(config.announcements) ~= 'table' then
        if config.announcements ~= nil then problem('announcements', 'a table', config.announcements, 'no recordings') end
        config.announcements = {}
    end
    for id, entry in pairs(config.announcements) do
        if not D.announcement(id, config.announcements) then
            problem('announcements.' .. tostring(id), '{ file = "name.ogg|mp3|wav", durationMs = 1000 to 30000, volume = 0 to 1 }', entry, 'recording removed')
            config.announcements[id] = nil
        end
    end

    if not name(config.adminAce, 128) then
        if config.adminAce ~= nil then problem('adminAce', 'an ACE name', config.adminAce, 'using cortex.megaphone.admin') end
        config.adminAce = 'cortex.megaphone.admin'
    end
    local audit = config.audit
    if type(audit) ~= 'table' or (audit.console ~= nil and not bool(audit.console)) or (audit.broadcasts ~= nil and not bool(audit.broadcasts)) then
        if audit ~= nil then problem('audit', '{ console = true|false, broadcasts = true|false }', audit, 'console log only') end
        config.audit = { console = true, broadcasts = false }
    end

    if not quiet then
        local resource = GetCurrentResourceName and GetCurrentResourceName() or 'cortex-megaphone'
        for _, line in ipairs(problems) do print(('^3[%s] %s^7'):format(resource, line)) end
    end
    return problems
end

-- Reported once, on the server console; the client repairs silently.
V.run(Config, IsDuplicityVersion and not IsDuplicityVersion())
