local C, D, T, M = Config, DeviceDomain, MegaphoneModels, Megaphone
local RESOURCE = GetCurrentResourceName()
local me = GetPlayerServerId(PlayerId())
local sounds, watching = {}, false
local pressed, press, nextSiren = false, 0, 0
local calloutUntil = 0

local function pedOf(id)
    local player = GetPlayerFromServerId(id)
    local ped = player ~= -1 and GetPlayerPed(player) or 0
    return ped ~= 0 and DoesEntityExist(ped) and ped or nil
end

local function familyOf(id)
    local style = id == me and M.style or Player(id).state.cxMegaphoneStyle
    return T.parse(style) or 'patrol'
end

local function silence(id)
    local sound = sounds[id]
    sounds[id] = nil
    if sound and sound.handle then
        StopSound(sound.handle)
        ReleaseSoundId(sound.handle)
    end
end

local function sounding(id)
    if id == me then return M.siren end
    return Player(id).state.cxMegaphoneSiren == true
end

local function watch()
    if watching then return end
    watching = true
    CreateThread(function()
        while next(sounds) do
            local now = GetGameTimer()
            for id, sound in pairs(sounds) do
                local ped = pedOf(id)
                if now - sound.at > (C.siren.maxSeconds + 1) * 1000 or (now - sound.at > 400 and not sounding(id)) then silence(id)
                elseif ped and not sound.handle then
                    local name = T.families[familyOf(id)].siren
                    if name then
                        sound.handle = GetSoundId()
                        PlaySoundFromEntity(sound.handle, name, ped, 0, false, 0)
                    end
                elseif not ped and sound.handle then
                    StopSound(sound.handle)
                    ReleaseSoundId(sound.handle)
                    sound.handle = nil
                end
            end
            Wait(100)
        end
        watching = false
    end)
end

local function sound(id)
    if sounds[id] then return end
    sounds[id] = { at = GetGameTimer() }
    watch()
end

AddStateBagChangeHandler('cxMegaphoneSiren', '', function(bag, _, value)
    local id = tonumber((bag:gsub('^player:', '')), 10)
    if not id or id == me then return end
    if value == true then sound(id) else silence(id) end
end)

function M.sirenReady()
    return C.siren.enabled and M.holding and T.families[(T.parse(M.style))].siren ~= false and M.features and M.features.siren ~= false
end

local function sirenOff()
    if not pressed then return end
    pressed = false
    nextSiren = GetGameTimer() + C.siren.cooldown * 1000
    TriggerServerEvent('cortex-megaphone:sirenOff')
    if M.siren then
        M.siren = false
        silence(me)
        if not M.stopped then M.render() end
    end
end
M.sirenOff = sirenOff

function M.sirenInput(now)
    local down = IsDisabledControlPressed(0, 24)
    if pressed and (not down or now >= nextSiren) then sirenOff(); return end
    if pressed or not down or now < nextSiren or M.menuOpen or not M.sirenReady() or IsPauseMenuActive() or IsNuiFocused() then return end
    if not IsDisabledControlJustPressed(0, 24) then return end
    pressed, press = true, press + 1
    local mine = press
    nextSiren = now + C.siren.maxSeconds * 1000
    CreateThread(function()
        local result = M.request('siren')
        if mine ~= press then return end
        if not result.ok then
            pressed = false
            nextSiren = GetGameTimer() + 500
            return
        end
        if not pressed or not M.holding then
            TriggerServerEvent('cortex-megaphone:sirenOff')
            return
        end
        M.siren = true
        sound(me)
        M.render()
    end)
end

local function away(ped, from, crowd)
    if crowd == 'run' then
        TaskSmartFleeCoord(ped, from.x, from.y, from.z, 60.0, 12000, false, false)
        return
    end
    local at = GetEntityCoords(ped)
    local dx, dy = at.x - from.x, at.y - from.y
    local length = math.max(1.0, math.sqrt(dx * dx + dy * dy))
    local reach = C.callouts.crowd.distance + 15.0
    TaskFollowNavMeshToCoord(ped, from.x + dx / length * reach, from.y + dy / length * reach, at.z, 1.3, 25000, 2.0, 0, 0.0)
end

local function clearCrowd(speaker, crowd, beam)
    local from, forward = GetEntityCoords(speaker), GetEntityForwardVector(speaker)
    local limit, count = C.callouts.crowd.limit, 0
    for _, ped in ipairs(GetGamePool('CPed')) do
        if count >= limit then break end
        if ped ~= speaker and not IsPedAPlayer(ped) and IsPedHuman(ped) and not IsEntityAMissionEntity(ped) and not IsEntityDead(ped)
            and not IsPedInAnyVehicle(ped, true) and not IsPedInCombat(ped, 0) and not IsPedInMeleeCombat(ped)
            and (not NetworkGetEntityIsNetworked(ped) or NetworkHasControlOfEntity(ped)) then
            local at = GetEntityCoords(ped)
            local distance = D.distance(at, from)
            if distance <= C.callouts.crowd.distance and T.carry(distance, forward, from, at, beam) > 0.75 then
                count = count + 1
                away(ped, from, crowd)
            end
        end
    end
end

RegisterNetEvent('cortex-megaphone:callout', function(data)
    if type(data) ~= 'table' or not D.integer(data.speaker, 1, 65535) or not T.callouts[data.id] or not D.text(data.voice, 64) then return end
    local speaker = pedOf(data.speaker)
    if not speaker then return end
    PlayPedAmbientSpeechWithVoiceNative(speaker, T.callouts[data.id].speech, data.voice, 'SPEECH_PARAMS_FORCE_MEGAPHONE', false)
    if data.speaker == me then
        calloutUntil = GetGameTimer() + 2600
        M.callout = data.id
        M.raise(2600)
        M.render()
        SetTimeout(2650, function()
            if GetGameTimer() < calloutUntil then return end
            M.callout = nil
            if not M.stopped then M.render() end
        end)
    end
    if data.crowd and C.callouts.crowd.enabled then
        local beam = data.mode == 'vehicle' and 'vehicle' or familyOf(data.speaker)
        SetTimeout(900, function()
            if not M.stopped and DoesEntityExist(speaker) then clearCrowd(speaker, data.crowd, beam) end
        end)
    end
end)

function M.shout(id)
    local payload = M.context()
    if not payload then M.notify('no_context'); return false end
    payload.id = id
    local result = M.request('callout', payload)
    if result.ok then return true end
    local failure = type(result.error) == 'table' and result.error.code
    if failure == 'DENIED' then M.notify('callout_denied')
    elseif failure == 'MUTED' then M.notify('muted')
    elseif failure == 'COOLDOWN' or failure == 'RATE_LIMITED' then M.notify('cooldown', 'inform')
    else M.notify('unavailable') end
    return false
end

exports('callout', function(id)
    if not T.callouts[id] then return false end
    return M.shout(id)
end)

AddEventHandler('onClientResourceStop', function(name)
    if name ~= RESOURCE then return end
    for id in pairs(sounds) do silence(id) end
end)
