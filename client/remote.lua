-- Other players' megaphones: a local prop on their hand while their server
-- state says they hold one. The animation replicates on its own; no networked
-- entities are created.
local C = Config
local replicas = {}
local MAX = 16

local function remove(id)
    local replica = replicas[id]
    replicas[id] = nil
    if replica and replica.prop and DoesEntityExist(replica.prop) then
        DetachEntity(replica.prop, false, true)
        DeleteEntity(replica.prop)
    end
end

local function spawn(id, ped)
    local model = Megaphone.loadProp(3000) -- ours, or the fallback
    if not model then return end
    if not DoesEntityExist(ped) then SetModelAsNoLongerNeeded(model); return end
    local at = GetEntityCoords(ped)
    local prop = CreateObject(model, at.x, at.y, at.z + 0.2, false, false, false)
    SetModelAsNoLongerNeeded(model)
    SetEntityCollision(prop, false, false)
    local o, r = C.prop.offset, C.prop.rotation
    AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, C.prop.bone), o.x + 0.0, o.y + 0.0, o.z + 0.0,
        r.x + 0.0, r.y + 0.0, r.z + 0.0, true, true, false, false, 1, true)
    replicas[id] = { ped = ped, prop = prop }
end

CreateThread(function()
    if not C.othersSeeProp then return end
    while true do
        local me, seen, count = PlayerId(), {}, 0
        local origin = GetEntityCoords(PlayerPedId())
        for _, player in ipairs(GetActivePlayers()) do
            if player ~= me and count < MAX then
                local id, ped = GetPlayerServerId(player), GetPlayerPed(player)
                if Player(id).state.cxMegaphone == true and ped ~= 0 and DoesEntityExist(ped)
                    and #(GetEntityCoords(ped) - origin) <= C.remoteDistance then
                    seen[id], count = true, count + 1
                    local replica = replicas[id]
                    if not replica or replica.ped ~= ped or not DoesEntityExist(replica.prop) then
                        remove(id)
                        spawn(id, ped)
                    end
                end
            end
        end
        for id in pairs(replicas) do if not seen[id] then remove(id) end end
        Wait(next(replicas) and 400 or 1000)
    end
end)

AddEventHandler('onClientResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for id in pairs(replicas) do remove(id) end
end)
