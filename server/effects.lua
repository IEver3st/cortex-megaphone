local C, D, T, S = Config, DeviceDomain, MegaphoneModels, MegaphoneServer
local FEMALE = D.hash(GetHashKey('mp_f_freemode_01'))
local sirens, lastSiren, lastCallout, serial = {}, {}, {}, 0

function S.features(src, player)
    return {
        callouts = C.callouts.enabled and S.allowed(src, C.callouts.access, player) or false,
        siren = C.siren.enabled and S.allowed(src, C.siren.access, player) or false,
    }
end

local function listed(id)
    for _, entry in ipairs(C.callouts.list) do if entry == id then return true end end
    return false
end

function S.sounding(src) return sirens[src] ~= nil end

function S.sirenOff(src)
    if not sirens[src] then return end
    sirens[src] = nil
    lastSiren[src] = GetGameTimer()
    Player(src).state:set('cxMegaphoneSiren', false, true)
end

S.callback('siren', function(src)
    if not C.siren.enabled then return S.fail('UNAVAILABLE') end
    if S.muted(src) then return S.fail('MUTED') end
    local ped, player = S.actor(src)
    if not ped or not S.held[src] or GetVehiclePedIsIn(ped, false) ~= 0 then return S.fail('NOT_HOLDING') end
    if not S.allowed(src, C.siren.access, player) then return S.fail('DENIED') end
    local family = T.parse(S.styles[src]) or 'patrol'
    if not T.families[family].siren then return S.fail('UNAVAILABLE') end
    local now = GetGameTimer()
    if sirens[src] or (lastSiren[src] and D.elapsed(now, lastSiren[src]) < C.siren.cooldown * 1000 - 250) then return S.fail('COOLDOWN') end
    serial = serial + 1
    local mine = serial
    sirens[src] = mine
    Player(src).state:set('cxMegaphoneSiren', true, true)
    SetTimeout(C.siren.maxSeconds * 1000, function() if sirens[src] == mine then S.sirenOff(src) end end)
    return S.ok()
end)

RegisterNetEvent('cortex-megaphone:sirenOff', function() S.sirenOff(source) end)

S.callback('callout', function(src, data)
    local callout = type(data.id) == 'string' and T.callouts[data.id]
    if not C.callouts.enabled or not callout or not listed(data.id) then return S.fail('UNAVAILABLE') end
    if S.muted(src) then return S.fail('MUTED') end
    local ped, player = S.actor(src)
    if not ped then return S.fail('UNAVAILABLE') end
    if not S.allowed(src, C.callouts.access, player) then return S.fail('DENIED') end
    if callout.mode and callout.mode ~= data.mode then return S.fail('UNAVAILABLE') end
    local context, code = S.context(src, data)
    if not context then return S.fail(code) end
    local now = GetGameTimer()
    if lastCallout[src] and D.elapsed(now, lastCallout[src]) < C.callouts.cooldown * 1000 then return S.fail('COOLDOWN') end
    lastCallout[src] = now
    local voices = D.hash(GetEntityModel(ped)) == FEMALE and T.voices.female or T.voices.male
    local message = { speaker = src, id = data.id, mode = context.mode, voice = voices[src % #voices + 1], crowd = callout.crowd }
    local origin, bucket = GetEntityCoords(ped), GetPlayerRoutingBucket(src)
    local reach = math.max(context.range, C.callouts.crowd.distance) + 20.0
    for _, raw in ipairs(GetPlayers()) do
        local peer = tonumber(raw)
        local other = peer and GetPlayerPed(peer)
        if other and other ~= 0 and GetPlayerRoutingBucket(peer) == bucket and #(GetEntityCoords(other) - origin) <= reach then
            TriggerClientEvent('cortex-megaphone:callout', peer, message)
        end
    end
    if MegaphoneAudit then
        MegaphoneAudit.log('callout', 'Callout played', { Player = MegaphoneAudit.actor(src), Callout = data.id,
            From = context.mode == 'vehicle' and 'vehicle PA' or 'megaphone' })
    end
    return S.ok()
end)

S.callback('features', function(src)
    local ped, player = S.actor(src)
    if not ped then return S.fail('UNAVAILABLE') end
    local features = S.features(src, player)
    features.families = S.families(src, player)
    return S.ok(features)
end)

AddEventHandler('playerDropped', function()
    local src = source
    sirens[src], lastSiren[src], lastCallout[src] = nil, nil, nil
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(sirens) do Player(src).state:set('cxMegaphoneSiren', false, true) end
end)
