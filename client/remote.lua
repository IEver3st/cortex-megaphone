-- Other players' megaphones: a local prop on their hand while their server
-- state says they hold one. The animation replicates on its own; no networked
-- entities are created.
local C, T, R = Config, MegaphoneModels, MegaphoneRig
local replicas = {}
local MAX = 16
local closing = false

local function remove(id)
    local replica = replicas[id]
    replicas[id] = nil
    if replica then R.remove(replica) end
end

local function spawn(id, ped, style)
    local model = R.load(style, 3000)
    if not model then return end
    if closing or not DoesEntityExist(ped) then R.free(model); return end
    local rig = R.attach(ped, model)
    R.free(model)
    if not rig then return end
    rig.wanted = style
    replicas[id] = rig
    R.seat(ped, rig)
end

CreateThread(function()
    if not C.othersSeeProp then return end
    while not closing do
        local me, seen, count = PlayerId(), {}, 0
        local origin = GetEntityCoords(PlayerPedId())
        for _, player in ipairs(GetActivePlayers()) do
            if player ~= me and count < MAX then
                local id, ped = GetPlayerServerId(player), GetPlayerPed(player)
                if Player(id).state.cxMegaphone == true and ped ~= 0 and DoesEntityExist(ped)
                    and #(GetEntityCoords(ped) - origin) <= C.remoteDistance then
                    seen[id], count = true, count + 1
                    local replica, style = replicas[id], Player(id).state.cxMegaphoneStyle
                    if not T.parse(style) then style = C.defaultModel end
                    if not replica or replica.wanted ~= style or not R.held(replica, ped) then
                        remove(id)
                        spawn(id, ped, style)
                    end
                end
            end
        end
        for id in pairs(replicas) do if not seen[id] then remove(id) end end
        Wait(next(replicas) and 400 or 1000)
    end
end)

local function shut()
    closing = true
    for id in pairs(replicas) do remove(id) end
end

RegisterNetEvent('cortex-megaphone:closing', shut)

AddEventHandler('onClientResourceStop', function(name)
    if name == GetCurrentResourceName() then shut() end
end)
