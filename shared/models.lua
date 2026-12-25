MegaphoneModels = {}
local T = MegaphoneModels
local D = DeviceDomain

T.order = { 'patrol', 'compact', 'riot', 'hailer', 'cone' }

T.families = {
    patrol = {
        grip = 'pistol', code = 'PA-16', beam = 70.0, back = 0.55, siren = 'VEHICLES_HORNS_SIREN_1', level = 'handheld',
        finishes = { 'classic', 'cortex', 'police', 'sheriff', 'fire', 'medic', 'protest' },
    },
    compact = {
        grip = 'pistol', code = 'PA-6', beam = 90.0, back = 0.6, siren = 'VEHICLES_HORNS_SIREN_2', level = 'compact',
        ranges = { 10.0, 25.0, 50.0 }, filter = { low = 550.0, high = 3000.0, mix = 0.14 },
        finishes = { 'graphite', 'lifeguard', 'tour' },
    },
    riot = {
        grip = 'carry', code = 'PA-30', beam = 60.0, back = 0.5, siren = 'VEHICLES_HORNS_POLICE_WARNING', level = 'riot',
        ranges = { 20.0, 60.0, 120.0 }, filter = { low = 300.0, high = 4000.0, mix = 0.10 },
        socket = { x = -0.2060, y = 0.0, z = -0.127, out = -1.0,
            low = { turn = { -0.17, 0.81, -0.49 }, reach = 0.27, bend = { 0.1, 0.37, -0.32 } },
            high = { turn = { -0.35, 0.93, 0.49 }, reach = 0.12, bend = { -0.06, 0.31, -0.05 } } }, mic = true,
        finishes = { 'grey', 'police', 'tactical', 'fire' },
    },
    hailer = {
        grip = 'carry', code = 'PA-90', beam = 40.0, back = 0.3, siren = 'SIRENS_AIRHORN', level = 'hailer',
        ranges = { 30.0, 90.0, 180.0 }, filter = { low = 240.0, high = 5200.0, mix = 0.06 },
        access = { ace = 'cortex.megaphone.hailer', jobs = { police = 0, sheriff = 0, fire = 0 }, duty = true },
        socket = { x = 0.0700, y = 0.052, z = -0.068, out = 1.0,
            low = { turn = { -0.35, 0.01, -0.66 }, reach = 0.32, bend = { -0.3, 0.3, -0.32 } },
            high = { turn = { -0.73, -0.03, 0.43 }, reach = 0.3, bend = { -0.3, 0.13, 0.03 } } }, mic = true,
        finishes = { 'black', 'coyote', 'coast' },
    },
    cone = {
        grip = 'cone', code = 'NO. 1', beam = 60.0, back = 0.4, siren = false, level = 'cone',
        ranges = { 8.0, 15.0, 25.0 }, filter = false,
        finishes = { 'black', 'school', 'brass' },
    },
}

T.default = 'patrol:classic'
T.mic = 'cx_megaphone_mic'

function T.parse(style)
    if type(style) ~= 'string' or #style > 40 then return nil end
    local family, finish = style:match('^(%l+):(%l+)$')
    local entry = family and T.families[family]
    if not entry then return nil end
    for index, name in ipairs(entry.finishes) do
        if name == finish then return family, finish, index end
    end
end

function T.model(style)
    local family, finish = T.parse(style)
    if not family then return nil end
    if family == 'patrol' and finish == 'classic' then return 'cx_megaphone' end
    return ('cx_megaphone_%s_%s'):format(family, finish)
end

function T.setting(family) return (Config.models or {})[family] or {} end

function T.ranges(family)
    return T.setting(family).ranges or Config.handheld.ranges
end

function T.access(family)
    return T.setting(family).access or false
end

function T.filterName(family)
    local filter = T.setting(family).filter
    if filter == false then return nil end
    if filter == nil then return 'cortex_megaphone' end
    return 'cortex_megaphone_' .. family
end

function T.items(family)
    local item = family and T.setting(family).item
    return item and { item } or Config.items
end

function T.itemFamily(item)
    for _, family in ipairs(T.order) do
        if T.setting(family).item == item then return family end
    end
end

function T.allItems()
    local result, seen = {}, {}
    local function add(name) if name and not seen[name] then seen[name] = true; result[#result + 1] = name end end
    for _, name in ipairs(Config.items) do add(name) end
    for _, family in ipairs(T.order) do
        if T.setting(family).enabled ~= false then add(T.setting(family).item) end
    end
    return result
end

function T.enabled(style)
    local family = T.parse(style)
    return family ~= nil and T.setting(family).enabled ~= false
end

function T.first(family)
    return family .. ':' .. T.families[family].finishes[1]
end

function T.furthest()
    local most = D.furthest(Config.handheld.ranges, Config.vehicle.ranges)
    for _, family in ipairs(T.order) do most = math.max(most, D.furthest(T.ranges(family))) end
    return most
end

function T.beam(family)
    if family == 'vehicle' then return Config.vehicle.beam or 80.0, Config.vehicle.back or 0.5 end
    local entry = T.families[family] or T.families.patrol
    return T.setting(family).beam or entry.beam, T.setting(family).back or entry.back
end

function T.carry(distance, forward, from, to, family)
    if Config.directional == false or distance < 1.5 then return 1.0 end
    local beam, back = T.beam(family)
    local dx, dy = to.x - from.x, to.y - from.y
    local flat = math.sqrt(dx * dx + dy * dy)
    if flat < 0.5 then return 1.0 end
    local dot = D.clamp((dx * forward.x + dy * forward.y) / flat, -1.0, 1.0)
    local angle = math.deg(math.acos(dot))
    local half = beam * 0.5
    if angle <= half then return 1.0 end
    local t = D.clamp((angle - half) / (150.0 - half), 0.0, 1.0)
    return 1.0 - (1.0 - back) * (t * t * (3.0 - 2.0 * t))
end

T.callouts = {
    stop = { speech = 'STOP_ON_FOOT_MEGAPHONE', mode = 'handheld' },
    disperse = { speech = 'CLEAR_AREA_MEGAPHONE', crowd = 'walk' },
    evacuate = { speech = 'CLEAR_AREA_PANIC_MEGAPHONE', crowd = 'run' },
    loiter = { speech = 'NO_LOITERING_MEGAPHONE', crowd = 'walk' },
    pullover = { speech = 'STOP_VEHICLE_GENERIC_MEGAPHONE' },
    warning = { speech = 'STOP_VEHICLE_GENERIC_WARNING_MEGAPHONE' },
    chase = { speech = 'CHASE_VEHICLE_MEGAPHONE', mode = 'vehicle' },
}
T.calloutOrder = { 'stop', 'disperse', 'evacuate', 'loiter', 'pullover', 'warning', 'chase' }

T.voices = {
    male = { 'S_M_Y_COP_01_WHITE_FULL_01', 'S_M_Y_COP_01_WHITE_FULL_02', 'S_M_Y_COP_01_BLACK_FULL_01', 'S_M_Y_COP_01_BLACK_FULL_02' },
    female = { 'S_F_Y_COP_01_WHITE_FULL_01', 'S_F_Y_COP_01_WHITE_FULL_02', 'S_F_Y_COP_01_BLACK_FULL_01', 'S_F_Y_COP_01_BLACK_FULL_02' },
}
