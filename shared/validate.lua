-- Config check at start. Every bad value prints one line naming the key, what it
-- should be and what happens instead, then falls back so a typo can't hand out
-- unlimited reach or open access:
--   config.lua: Config.handheld.ranges expected ascending metres up to 200, got "far"; using 15, 40, 80
-- Access rules that don't parse fail closed to an ACE rather than open to everyone.
MegaphoneValidate = {}
local V = MegaphoneValidate
local D = DeviceDomain

local function show(value)
    if type(value) == 'string' then return ('%q'):format(value:sub(1, 40)) end
    if type(value) == 'table' then return 'a table' end
    return tostring(value)
end

local DEFAULT_KEYS = {
    pa = 'LBRACKET', paPad = 'LRIGHT_INDEX', putAway = 'BACK', putAwayPad = 'RRIGHT_INDEX',
    reachUp = 'IOM_WHEEL_UP', reachDown = 'IOM_WHEEL_DOWN', reachUpPad = 'LUP_INDEX', reachDownPad = 'LDOWN_INDEX',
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
    local vehicle = config.vehicle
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
