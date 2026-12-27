-- Item use, access and the transmit lease. The voice itself is pma-voice on
-- each client; the server decides who may hold a megaphone or switch on a
-- vehicle PA, owns the filter flag listeners apply, and ends a lease that
-- outlives its permission. A lease lasts while the megaphone is out or the PA
-- is on, renewed every second.
local C, D, T = Config, DeviceDomain, MegaphoneModels
local RESOURCE = GetCurrentResourceName()
local FILTER = 'cortex_megaphone'
local LEASE_MS = 3000
local RATES = { hold = 500, begin = 250, heartbeat = 400, finish = 0, announce = 1000, stopAnnouncement = 250,
    style = 250, siren = 250, callout = 500, features = 250 }
local held, styles, leases, rates, bound, mutes = {}, {}, {}, {}, {}, {}
local lastPut, HANDOVER = 0, 0.3

local function handover()
    if not next(held) and os.time() - lastPut > 2 then return end
    TriggerClientEvent('cortex-megaphone:closing', -1)
    local from = os.clock()
    while os.clock() - from < HANDOVER do end
end
local models = D.models(C.vehicle.models)
local serial = 0

MegaphoneServer = { held = held, styles = styles, leases = leases }
local S = MegaphoneServer

local function ok(data) return { ok = true, data = data } end
local function fail(code) return { ok = false, error = { code = code } } end

-- Framework: qbx_core, then qb-core, otherwise standalone.
local qb
local function frameworkActive(name)
    local state = GetResourceState(name)
    return state == 'started' or state == 'starting' or state == 'stopping'
end

local function qbCore()
    if not qb and GetResourceState('qb-core') == 'started' then
        local success, core = pcall(function() return exports['qb-core']:GetCoreObject() end)
        qb = success and core or nil
    end
    return qb
end

local function framework()
    if GetResourceState('qbx_core') == 'started' then return 'qbx' end
    if GetResourceState('qb-core') == 'started' and qbCore() then return 'qb' end
end

local function playerObject(src)
    local kind = framework()
    if kind == 'qbx' then
        local success, value = pcall(function() return exports.qbx_core:GetPlayer(src) end)
        return success and value or nil
    elseif kind == 'qb' then
        local success, value = pcall(function() return qb.Functions.GetPlayer(src) end)
        return success and value or nil
    end
end

-- The ped and player data of someone able to act: alive, not downed or cuffed.
function S.actor(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) or GetEntityHealth(ped) <= 0 then return nil end
    local object = playerObject(src)
    local data = object and object.PlayerData or nil
    local meta = data and data.metadata or {}
    if meta.isdead or meta.inlaststand or meta.ishandcuffed then return nil end
    return ped, data
end

-- `rule` is false (anyone) or { ace?, jobs?, duty? }.
function S.allowed(src, rule, data)
    if not rule or (not rule.ace and not rule.jobs) then return true end
    if rule.ace and IsPlayerAceAllowed(src, rule.ace) then return true end
    -- Job/duty restrictions need a framework. An ACE-only rule still applies
    -- in standalone; missing player data on an active framework fails closed.
    if rule.jobs and not frameworkActive('qbx_core') and not frameworkActive('qb-core') then return true, 'standalone' end
    local job = rule.jobs and data and data.job
    if type(job) ~= 'table' then return false end
    local minimum = rule.jobs[job.name]
    local grade = type(job.grade) == 'table' and job.grade.level or job.grade or 0
    return minimum ~= nil and (tonumber(grade) or 0) >= minimum and (not rule.duty or job.onduty == true)
end

function S.may(src, family, data)
    return S.allowed(src, C.handheld.access, data) and S.allowed(src, T.access(family), data)
end

-- Item count; nil when no supported inventory answers (unknown, not zero).
function S.count(src, names)
    names = names or C.items
    if GetResourceState('ox_inventory') == 'started' then
        local total = 0
        for _, name in ipairs(names) do
            local success, amount = pcall(function() return exports.ox_inventory:GetItemCount(src, name) end)
            if not success then return nil end
            total = total + (tonumber(amount) or 0)
        end
        return total
    end
    if framework() == 'qb' then
        local object = playerObject(src)
        if not object then return nil end
        local total = 0
        for _, name in ipairs(names) do
            local success, item = pcall(function() return object.Functions.GetItemByName(name) end)
            if not success then return nil end
            total = total + (type(item) == 'table' and tonumber(item.amount) or 0)
        end
        return total
    end
end

-- pma-voice keeps a call member's filter when it is cleared, so the other end
-- of a phone call would go on hearing the megaphone. No broadcast during a call.
function S.inCall(src)
    local channel = tonumber(Player(src).state.callChannel)
    return channel ~= nil and channel ~= 0
end

-- Whether the item is still on the player. An inventory that does not answer
-- counts as no megaphone: access is never kept on an unknown answer.
local function carrying(src, family)
    if not C.requireItem then return true end
    local amount = S.count(src, T.items(family))
    if amount == nil then return false, 'UNAVAILABLE' end
    if amount <= 0 then return false, 'NO_ITEM' end
    return true
end

local function native()
    return GetConvar('voice_useNativeAudio', 'false') == 'true' and GetConvarInt('voice_enableSubmix', 1) == 1
end

local function familyOf(src) return (T.parse(styles[src])) or 'patrol' end

function S.families(src, player)
    local result = {}
    for _, family in ipairs(T.order) do
        if T.setting(family).enabled ~= false and S.may(src, family, player) and carrying(src, family) then result[family] = true end
    end
    return result
end

local function grant(src, player, data)
    local pick = type(data.pick) == 'string' and T.families[data.pick] and data.pick or nil
    local style = T.enabled(data.style) and data.style or C.defaultModel
    if pick and T.parse(style) ~= pick then style = T.first(pick) end
    local family = T.parse(style)
    if T.enabled(style) and S.may(src, family, player) and carrying(src, family) then return style end
    if pick then return nil, S.may(src, pick, player) and 'NO_ITEM' or 'DENIED' end
    local denied, missing = false, nil
    for _, name in ipairs(T.order) do
        if T.setting(name).enabled ~= false then
            if not S.may(src, name, player) then denied = true
            else
                local present, reason = carrying(src, name)
                if present then return T.first(name) end
                missing = missing == 'UNAVAILABLE' and missing or reason
            end
        end
    end
    return nil, missing or denied and 'DENIED' or 'UNAVAILABLE'
end

local function setHeld(src, on, style)
    held[src] = on or nil
    if style then styles[src] = style end
    if on ~= true and S.sirenOff then S.sirenOff(src) end
    if on == true and Player(src).state.cxMegaphoneStyle ~= styles[src] then Player(src).state:set('cxMegaphoneStyle', styles[src], true) end
    if not on then lastPut = os.time() end
    Player(src).state:set('cxMegaphone', on == true and C.othersSeeProp == true, true)
end

-- Ends a broadcast and restores the speaker's previous filter, unless another
-- resource has replaced it since.
function S.finish(src, reason, quiet)
    local lease = leases[src]
    leases[src] = nil
    if not lease then return end
    local state = Player(src).state
    if lease.filter and state.submix == lease.filter then state:set('submix', lease.previous ~= lease.filter and lease.previous or nil, true) end
    state:set('cxMegaphoneReach', nil, true)
    if not quiet then TriggerClientEvent('cortex-megaphone:interrupt', src, lease.id, reason) end
end

local function stop(src, reason)
    S.finish(src, reason)
    if S.stopAnnouncement then S.stopAnnouncement(src) end
    if held[src] then setHeld(src, false) end
    TriggerClientEvent('cortex-megaphone:stop', src, reason)
end
S.stop = stop

-- Staff mutes (megaphone_stop <id> <minutes>) follow the license, so a reconnect
-- doesn't lift them. They last until they run out or the resource restarts.
local function license(src)
    return GetPlayerIdentifierByType and GetPlayerIdentifierByType(tostring(src), 'license') or ('src:' .. src)
end
function S.mute(src, minutes)
    local key = license(src)
    if minutes and minutes > 0 then mutes[key] = os.time() + minutes * 60 else mutes[key] = nil end
end
-- Seconds of mute left, or nil.
function S.muted(src)
    local key = license(src)
    local until_ = mutes[key]
    if not until_ then return nil end
    local left = until_ - os.time()
    if left <= 0 then mutes[key] = nil; return nil end
    return left
end

-- Where the speaker may transmit from right now. A lease re-checks the vehicle
-- it started in; a new request names the vehicle by network ID.
function S.context(src, data, lease)
    local ped, player = S.actor(src)
    if not ped then return nil, 'UNAVAILABLE' end
    local vehicle = GetVehiclePedIsIn(ped, false)
    local mode = lease and lease.mode or data.mode
    if mode == 'handheld' then
        if vehicle ~= 0 or not held[src] then return nil, 'NOT_HOLDING' end
        local family = familyOf(src)
        if not S.may(src, family, player) then return nil, 'DENIED' end
        local present, missing = carrying(src, family)
        if not present then return nil, missing end
        local range, level = D.reach(T.ranges(family), lease and lease.level or data.level)
        return { mode = mode, range = range, level = level, family = family }
    elseif mode == 'vehicle' and C.vehicle.enabled then
        if vehicle == 0 or not DoesEntityExist(vehicle) then return nil, 'NO_VEHICLE' end
        if lease then
            if vehicle ~= lease.vehicle then return nil, 'NO_VEHICLE' end
        elseif not D.integer(data.netId, 1, 65535) or NetworkGetNetworkIdFromEntity(vehicle) ~= data.netId then
            return nil, 'NO_VEHICLE'
        end
        local seated = false
        for seat, allowed in pairs(C.vehicle.seats) do
            if allowed and GetPedInVehicleSeat(vehicle, seat) == ped then seated = true; break end
        end
        if not seated then return nil, 'SEAT' end
        local permitted, accessMode = S.allowed(src, C.vehicle.access, player)
        -- The server cannot verify a client's vehicle class. Open standalone
        -- access therefore needs a configured model; job/ACE access can still
        -- use the emergency-class fallback for add-on emergency vehicles.
        local listed = models[D.hash(GetEntityModel(vehicle))] == true
        local emergency = lease and lease.emergency or (not lease and data.emergency == true)
        if accessMode == 'standalone' then emergency = false end
        if not listed and not (C.vehicle.emergencyClass and emergency) then return nil, 'NO_PA' end
        if not permitted then return nil, 'DENIED' end
        local range, level = D.reach(C.vehicle.ranges, lease and lease.level or data.level)
        return { mode = mode, range = range, level = level, vehicle = vehicle, emergency = emergency == true }
    end
    return nil, 'INVALID_REQUEST'
end

local function callback(name, fn)
    local function run(src, data)
        local now, key = GetGameTimer(), src .. ':' .. name
        local last = rates[key]
        if last and D.elapsed(now, last) < (RATES[name] or 300) then return fail('RATE_LIMITED') end
        rates[key] = now
        if type(data) ~= 'table' then data = {} end
        local success, result = pcall(fn, src, data)
        if not success then print(('[%s] %s failed: %s'):format(RESOURCE, name, tostring(result))); return fail('UNAVAILABLE') end
        result = result or fail('UNAVAILABLE')
        if C.debug == true and name == 'begin' then
            local ped = GetPlayerPed(src)
            result.diagnostic = {
                revision = 'arm-diag-1', mode = type(data.mode) == 'string' and data.mode:sub(1, 24) or 'invalid',
                held = held[src] == true, vehicle = ped and ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0,
                handheldOpen = not C.handheld.access, qbx = GetResourceState('qbx_core'), qb = GetResourceState('qb-core'),
            }
        end
        return result
    end
    lib.callback.register(RESOURCE .. ':' .. name, run)
    return run
end
S.callback, S.ok, S.fail = callback, ok, fail

callback('hold', function(src, data)
    if S.muted(src) then return fail('MUTED') end
    local ped, player = S.actor(src)
    if not ped then return fail('UNAVAILABLE') end
    if GetVehiclePedIsIn(ped, false) ~= 0 then return fail('ON_FOOT') end
    local style, refusal = grant(src, player, data)
    if not style then return fail(refusal) end
    setHeld(src, true, style)
    return ok({ style = style, families = S.families(src, player), features = S.features and S.features(src, player) })
end)

callback('style', function(src, data)
    if not held[src] then return fail('NOT_HOLDING') end
    if not T.enabled(data.style) then return fail('INVALID_REQUEST') end
    local ped, player = S.actor(src)
    if not ped then return fail('UNAVAILABLE') end
    local family = T.parse(data.style)
    if not S.may(src, family, player) then return fail('DENIED') end
    local present, missing = carrying(src, family)
    if not present then return fail(missing) end
    if family ~= familyOf(src) then
        local lease = leases[src]
        if lease and lease.mode == 'handheld' then S.finish(src, 'model') end
        if S.stopAnnouncement then S.stopAnnouncement(src, 'handheld') end
        if S.sirenOff then S.sirenOff(src) end
    end
    setHeld(src, true, data.style)
    return ok()
end)

-- The megaphone leaves the hand: ends a handheld broadcast or recording only.
local function putDown(src, reason)
    local lease = leases[src]
    if lease and lease.mode == 'handheld' then S.finish(src, reason, true) end
    if S.stopAnnouncement then S.stopAnnouncement(src, 'handheld') end
    if held[src] then setHeld(src, false) end
end

RegisterNetEvent('cortex-megaphone:put', function() putDown(source, 'put_away') end)

callback('begin', function(src, data)
    if GetResourceState('pma-voice') ~= 'started' then return fail('VOICE_UNAVAILABLE') end
    if S.muted(src) then return fail('MUTED') end
    if leases[src] or (S.announcing and S.announcing(src)) then return fail('BUSY') end
    local state = Player(src).state
    if state.radioActive or state.disableProximity then return fail('BUSY') end
    if S.inCall(src) then return fail('IN_CALL') end
    local context, code = S.context(src, data)
    if not context then return fail(code) end
    serial = serial + 1
    local now = GetGameTimer()
    local lease = { id = ('%x-%x'):format(serial, math.random(0, 0x7fffffff)), mode = context.mode, range = context.range, level = context.level,
        vehicle = context.vehicle, emergency = context.emergency, bucket = GetPlayerRoutingBucket(src),
        started = now, renewed = now, previous = state.submix, filter = context.mode == 'vehicle' and FILTER or T.filterName(context.family) }
    lease.cap = (D.reach(context.mode == 'vehicle' and C.vehicle.ranges or T.ranges(context.family)))
    leases[src] = lease
    -- Older pma versions have no custom-submix registry. The client's flag is
    -- cosmetic capability only; context, access and reach remain server-owned.
    if data.filter == true and lease.filter and native() then state:set('submix', lease.filter, true) end
    -- Listeners set this speaker's volume while it is set (client/hearing.lua),
    -- never past the mode's furthest step, whatever step the speaker picks.
    state:set('cxMegaphoneReach', lease.cap, true)
    if C.audit.broadcasts and MegaphoneAudit then
        MegaphoneAudit.log('broadcast', context.mode == 'vehicle' and 'Vehicle PA broadcast' or 'Megaphone broadcast',
            { Player = MegaphoneAudit.actor(src), Reach = ('%d m'):format(math.floor(context.range)) })
    end
    return ok({ id = lease.id, range = lease.range, leaseMs = LEASE_MS })
end)

local function valid(src, lease)
    if GetResourceState('pma-voice') ~= 'started' or Player(src).state.radioActive or S.inCall(src) then return false end
    if GetPlayerRoutingBucket(src) ~= lease.bucket then return false end
    return S.context(src, nil, lease) ~= nil
end

local renew = callback('heartbeat', function(src, data)
    local lease = leases[src]
    if not lease or data.id ~= lease.id then return fail('ENDED') end
    local now = GetGameTimer()
    if D.elapsed(now, lease.renewed) > LEASE_MS or not valid(src, lease) then S.finish(src, 'ended', true); return fail('ENDED') end
    lease.renewed = now
    return ok()
end)

RegisterNetEvent('cortex-megaphone:renew', function(id)
    local src = source
    local lease = leases[src]
    if not lease or lease.id ~= id then return end
    local result = renew(src, { id = id })
    if result.ok then
        TriggerClientEvent('cortex-megaphone:renewed', src, id)
    elseif result.error.code ~= 'RATE_LIMITED' then
        TriggerClientEvent('cortex-megaphone:interrupt', src, id)
    end
end)

callback('finish', function(src, data)
    local lease = leases[src]
    if lease and lease.id == data.id then S.finish(src, 'released', true) end
    return ok()
end)

-- Inventory use: the inventory has already proved the item is there.
local function use(src, item)
    if S.muted(src) then TriggerClientEvent('cortex-megaphone:stop', src, 'muted'); return false end
    local ped, player = S.actor(src)
    if not ped then TriggerClientEvent('cortex-megaphone:stop', src, 'unavailable'); return false end
    local name = type(item) == 'table' and item.name or type(item) == 'string' and item or nil
    local pick = name and T.itemFamily(name) or nil
    if pick and not S.may(src, pick, player) then TriggerClientEvent('cortex-megaphone:stop', src, 'denied'); return false end
    if not pick and not S.allowed(src, C.handheld.access, player) then
        TriggerClientEvent('cortex-megaphone:stop', src, 'denied'); return false
    end
    TriggerClientEvent('cortex-megaphone:use', src, pick)
    return true
end

-- ox_inventory without a framework: give the item `consume = 0` and
-- `server = { export = 'cortex-megaphone.useItem' }`.
exports('useItem', function(event, item, inventory)
    if event == 'usingItem' and type(inventory) == 'table' and D.integer(inventory.id, 1, 65535) then use(inventory.id, item) end
end)

local function register()
    local kind = framework()
    if not kind then return end
    local canUse = kind == 'qbx' and function(name) return exports.qbx_core:CanUseItem(name) end
        or function(name) return qb.Functions.CanUseItem(name) end
    local create = kind == 'qbx' and function(name) exports.qbx_core:CreateUseableItem(name, use) end
        or function(name) qb.Functions.CreateUseableItem(name, use) end
    for _, name in ipairs(T.allItems()) do
        if not bound[name] then
            local success, owner = pcall(canUse, name)
            -- A registration we left behind (restart, crash) is ours to replace;
            -- qb-core cannot unregister, so ours survives our own restart.
            local ours = GetResourceKvpString('usable:' .. name) == '1'
            if success and owner and not ours then
                print(('[%s] %s is already usable through another resource; leaving it alone'):format(RESOURCE, name))
            elseif success and pcall(create, name) then
                SetResourceKvp('usable:' .. name, '1')
                bound[name] = kind
            end
        end
    end
end

-- Leases expire without a heartbeat; holders lose the megaphone with the item.
CreateThread(function()
    local sweep = 0
    while true do
        Wait(500)
        local now = GetGameTimer()
        for src, lease in pairs(leases) do
            if D.elapsed(now, lease.renewed) > LEASE_MS or not valid(src, lease) then S.finish(src, 'ended') end
        end
        sweep = sweep + 1
        if sweep >= 5 then
            sweep = 0
            for src in pairs(held) do
                local ped, player = S.actor(src)
                local present, missing = true, nil
                if ped then present, missing = carrying(src, familyOf(src)) end
                if not ped then stop(src, 'unavailable')
                elseif not S.allowed(src, T.access(familyOf(src)), player) then stop(src, 'denied')
                elseif not present then stop(src, missing == 'NO_ITEM' and 'no_item' or 'no_inventory')
                -- Nobody holds a megaphone in a seat; a lost put-away must not
                -- leave one in this hand for everyone else.
                elseif GetVehiclePedIsIn(ped, false) ~= 0 then putDown(src, 'interrupted') end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    leases[src], held[src], styles[src] = nil, nil, nil
    if S.stopAnnouncement then S.stopAnnouncement(src) end
    local prefix = src .. ':'
    for key in pairs(rates) do if key:sub(1, #prefix) == prefix then rates[key] = nil end end
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    if leases[src] or held[src] or (S.announcing and S.announcing(src)) then stop(src, 'unloaded') end
end)

AddEventHandler('onResourceStart', function(name)
    if name == 'qbx_core' or name == 'qb-core' then
        qb, bound = nil, {}
        register()
    end
    if name ~= RESOURCE and name ~= 'ox_inventory' and name ~= 'qb-inventory' then return end
    if not C.requireItem then return end
    local inventory = lib.framework.inventory()
    local file = inventory == 'ox' and 'install/ox_inventory_items.lua' or inventory == 'qb' and 'install/qb_items.lua'
    if not file then return end
    local missing = {}
    for _, item in ipairs(T.allItems()) do
        if not lib.framework.items.definition(item) then missing[#missing + 1] = item end
    end
    if #missing > 0 then
        print(('[%s] Missing inventory items: %s. See %s.'):format(RESOURCE, table.concat(missing, ', '), file))
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name == 'pma-voice' then
        for src in pairs(leases) do S.finish(src, 'voice_stopped') end
        return
    end
    if name ~= RESOURCE then return end
    S.stopping = true
    handover()
    for src in pairs(leases) do S.finish(src, 'stopped', true) end
    for src in pairs(held) do Player(src).state:set('cxMegaphone', false, true) end
    if GetResourceState('qbx_core') ~= 'started' then return end
    for item, owner in pairs(bound) do
        if owner == 'qbx' then
            pcall(function() exports.qbx_core:CreateUseableItem(item, nil) end)
            DeleteResourceKvp('usable:' .. item)
        end
    end
end)

local owned = {
    cxMegaphone = function(src) return held[src] == true and C.othersSeeProp == true or nil end,
    cxMegaphoneStyle = function(src) return styles[src] end,
    cxMegaphoneReach = function(src) return leases[src] and leases[src].cap end,
    cxMegaphoneSiren = function(src) return S.sounding and S.sounding(src) or nil end,
}
for key, expected in pairs(owned) do
    AddStateBagChangeHandler(key, '', function(bag, _, value)
        local src = tonumber((bag:gsub('^player:', '')), 10)
        if not src or S.stopping or (value or nil) == expected(src) then return end
        SetTimeout(0, function()
            if S.stopping or GetPlayerPed(src) == 0 then return end
            Player(src).state:set(key, expected(src), true)
        end)
    end)
end

CreateThread(function() Wait(0); register() end)
