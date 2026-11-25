-- Optional prerecorded announcements. An empty Config.announcements disables
-- this path. Each speaker plays one clip at a time to everyone in range and in
-- the same routing bucket; listeners who walk in late join at the elapsed offset.
local S, D = MegaphoneServer, DeviceDomain
local RESOURCE = GetCurrentResourceName()
local MAX_CLIPS, MAX_BYTES = 16, 4 * 1024 * 1024
local clips, serial = {}, 0

function S.announcing(src) return clips[src] ~= nil end
function S.clipOf(src) return clips[src] end

-- `mode` limits the stop to clips started from that context.
function S.stopAnnouncement(src, mode)
    local clip = clips[src]
    if not clip or (mode and clip.mode ~= mode) then return end
    clips[src] = nil
    for listener in pairs(clip.listeners) do TriggerClientEvent('cortex-megaphone:clipStop', listener, clip.id) end
end

local function refresh(src, clip)
    local speaker = GetPlayerPed(src)
    if not speaker or speaker == 0 then return false end
    local origin, now, current = GetEntityCoords(speaker), GetGameTimer(), {}
    for _, raw in ipairs(GetPlayers()) do
        local peer = tonumber(raw)
        local ped = peer and GetPlayerPed(peer)
        if ped and ped ~= 0 and GetPlayerRoutingBucket(peer) == clip.bucket and #(GetEntityCoords(ped) - origin) <= clip.range then
            current[peer] = true
            if not clip.listeners[peer] then
                local elapsed = D.elapsed(now, clip.started)
                TriggerClientEvent('cortex-megaphone:clipStart', peer, { id = clip.id, definition = clip.definition, speaker = src, mode = clip.mode,
                    range = clip.range, elapsedMs = elapsed, remainingMs = clip.durationMs - elapsed })
            end
        end
    end
    for peer in pairs(clip.listeners) do
        if not current[peer] then TriggerClientEvent('cortex-megaphone:clipStop', peer, clip.id) end
    end
    clip.listeners = current
    return true
end

S.callback('announce', function(src, data)
    local definition = D.announcement(data.id, Config.announcements)
    if not definition then return S.fail('UNKNOWN_ANNOUNCEMENT') end
    if S.muted(src) then return S.fail('MUTED') end
    if clips[src] or Player(src).state.radioActive then return S.fail('BUSY') end
    local context, code = S.context(src, data)
    if not context then return S.fail(code) end
    local count = 0
    for _ in pairs(clips) do count = count + 1 end
    if count >= MAX_CLIPS then return S.fail('CAPACITY') end
    local content = LoadResourceFile(RESOURCE, 'web/dist/announcements/' .. definition.file)
    if not content or #content > MAX_BYTES then return S.fail('ASSET_UNAVAILABLE') end
    -- The recording takes over from the live voice; the speaker arms again after it.
    if S.leases[src] then S.finish(src, 'announcement', true) end
    serial = serial + 1
    local clip = { id = ('clip-%x-%x'):format(serial, math.random(0, 0x7fffffff)), definition = data.id, mode = context.mode, level = context.level,
        vehicle = context.vehicle, emergency = context.emergency, range = context.range, bucket = GetPlayerRoutingBucket(src),
        durationMs = definition.durationMs, started = GetGameTimer(), listeners = {} }
    clips[src] = clip
    refresh(src, clip)
    if MegaphoneAudit then
        MegaphoneAudit.log('announcement', 'Recording played', { Player = MegaphoneAudit.actor(src), Recording = data.id,
            From = context.mode == 'vehicle' and 'vehicle PA' or 'megaphone', Reach = ('%d m'):format(math.floor(context.range)) })
    end
    return S.ok({ id = clip.id })
end)

S.callback('stopAnnouncement', function(src)
    S.stopAnnouncement(src)
    return S.ok()
end)

CreateThread(function()
    while true do
        Wait(500)
        for src, clip in pairs(clips) do
            if D.elapsed(GetGameTimer(), clip.started) >= clip.durationMs or Player(src).state.radioActive
                or GetPlayerRoutingBucket(src) ~= clip.bucket or not S.context(src, nil, clip) or not refresh(src, clip) then
                S.stopAnnouncement(src)
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    for _, clip in pairs(clips) do clip.listeners[src] = nil end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= RESOURCE then return end
    for src in pairs(clips) do S.stopAnnouncement(src) end
end)
