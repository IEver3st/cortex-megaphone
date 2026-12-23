-- Listener side of prerecorded announcements: the NUI plays the clip and this
-- scales its volume by distance to the speaker four times a second.
local C, D, T, M = Config, DeviceDomain, MegaphoneModels, Megaphone
local playing = {}
local me = GetPlayerServerId(PlayerId())

local function stop(id)
    local clip = playing[id]
    if not clip then return end
    playing[id] = nil
    SendNUIMessage({ action = 'device:audio', kind = 'stop', id = id })
    if clip.speaker == me then
        M.announcing = nil
        if not M.stopped then M.render() end
    end
end

local function stopAll() for id in pairs(playing) do stop(id) end end

RegisterNetEvent('cortex-megaphone:clipStart', function(data)
    if type(data) ~= 'table' or not D.text(data.id, 80) or not D.integer(data.speaker, 1, 65535)
        or not D.finite(data.range) or data.range < 1 or data.range > T.furthest()
        or not D.integer(data.remainingMs, 1, 30000) or not D.integer(data.elapsedMs, 0, 29999) then return end
    local definition = D.announcement(data.definition, C.announcements)
    if not definition or playing[data.id] then return end
    local count = 0
    for _ in pairs(playing) do count = count + 1 end
    if count >= 16 then return end
    playing[data.id] = { speaker = data.speaker, range = data.range, started = GetGameTimer(), remainingMs = data.remainingMs, volume = definition.volume, mode = data.mode }
    SendNUIMessage({ action = 'device:audio', kind = 'start', id = data.id, file = definition.file, offsetMs = data.elapsedMs, volume = 0, filter = C.filter })
    if data.speaker == me then
        M.announcing = data.mode == 'vehicle' and 'vehicle' or 'handheld'
        M.render()
    end
end)

RegisterNetEvent('cortex-megaphone:clipStop', function(id)
    if D.text(id, 80) then stop(id) end
end)

CreateThread(function()
    while true do
        if next(playing) == nil then Wait(500) else
            local origin = GetEntityCoords(PlayerPedId())
            for id, clip in pairs(playing) do
                local player = GetPlayerFromServerId(clip.speaker)
                local ped = player ~= -1 and GetPlayerPed(player) or 0
                if ped == 0 or not DoesEntityExist(ped) or D.elapsed(GetGameTimer(), clip.started) >= clip.remainingMs then stop(id)
                else
                    local at = GetEntityCoords(ped)
                    local distance = #(at - origin)
                    local source = clip.mode == 'vehicle' and 'vehicle' or T.parse(Player(clip.speaker).state.cxMegaphoneStyle) or 'patrol'
                    distance = distance / T.carry(distance, GetEntityForwardVector(ped), at, origin, source)
                    SendNUIMessage({ action = 'device:audio', kind = 'volume', id = id, volume = clip.volume * D.clamp(1 - distance / clip.range, 0, 1) ^ 2 })
                end
            end
            Wait(250)
        end
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload')
AddEventHandler('QBCore:Client:OnPlayerUnload', stopAll)
AddEventHandler('mumbleDisconnected', stopAll)
AddEventHandler('onClientResourceStop', function(name) if name == GetCurrentResourceName() then stopAll() end end)
