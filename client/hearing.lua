-- Hearing other players' broadcasts. FiveM caps each voice at the lesser of the
-- speaker's range and the listener's own pma-voice range, then fades it on
-- GTA's distance curve, so a megaphone would sound like ordinary talk carried a
-- little further. While someone broadcasts, this sets their volume here from
-- the distance between you (Config.loudness), which bypasses both. pma-voice
-- keeps the volume it sets for a radio or call talker and for a muted player.
local C, D, T = Config, DeviceDomain, MegaphoneModels
local RESOURCE = GetCurrentResourceName()
local TICK = 100
local me = GetPlayerServerId(PlayerId())
local live, set, watching = {}, {}, false

local function trace(message, ...)
    if C.debug == true then print(('[%s] hearing: ' .. message):format(RESOURCE, ...)) end
end

-- Whether pma-voice owns this player's volume here: talking on our radio
-- channel, on our call, or muted. Read from replicated state each time, so a
-- claim cannot outlive what pma-voice is doing.
local function claimed(id)
    local state = Player(id).state
    local radio = tonumber(LocalPlayer.state.radioChannel) or 0
    if state.radioActive == true and radio ~= 0 and tonumber(state.radioChannel) == radio then return 'radio' end
    local call = tonumber(LocalPlayer.state.callChannel) or 0
    if call ~= 0 and tonumber(state.callChannel) == call then return 'call' end
    local ok, muted = pcall(function() return exports['pma-voice']:isPlayerMuted(id) end)
    if ok and muted then return 'muted' end
end

-- The speaker's reach step is their pma-voice range; never past the furthest
-- step the server allowed for the mode.
local function reach(id, cap)
    local proximity = Player(id).state.proximity
    local distance = type(proximity) == 'table' and proximity.distance
    if D.finite(distance) and distance > 0 then return math.min(distance, cap) end
    return cap
end

-- Full volume through the inner share of the reach, a fade to the edge level
-- across the rest, nothing past it.
local function level(distance, range)
    local L = C.loudness
    if distance >= range then return 0.0 end
    local full = range * L.full
    if distance <= full then return L.volume + 0.0 end
    return L.volume * L.edge ^ ((distance - full) / (range - full))
end

local function heard(id, ped, origin)
    local at = GetEntityCoords(ped)
    local distance = D.distance(at, origin)
    if C.directional == false then return distance end
    local source = IsPedInAnyVehicle(ped, false) and 'vehicle' or T.parse(Player(id).state.cxMegaphoneStyle) or 'patrol'
    return distance / T.carry(distance, GetEntityForwardVector(ped), at, origin, source)
end

local function release(id)
    set[id] = nil
    MumbleSetVolumeOverrideByServerId(id, -1.0)
    trace('%d back to normal hearing', id)
end

-- A lease lasts as long as the megaphone is out, so the replicated bag is
-- read back every tick: an entry whose clear never arrived goes once the bag
-- is empty. A change handler runs before the bag holds the new value, hence
-- the second of grace.
local function apply()
    local now, origin = GetGameTimer(), GetEntityCoords(PlayerPedId())
    for id, entry in pairs(live) do
        local cap = Player(id).state.cxMegaphoneReach
        if D.finite(cap) and cap > 0 then entry.cap = cap end
        if not (D.finite(cap) and cap > 0) and D.elapsed(now, entry.at) > 1000 then
            live[id] = nil
        elseif not claimed(id) then
            local player, volume = GetPlayerFromServerId(id), 0.0
            local ped = player ~= -1 and GetPlayerPed(player) or 0
            if ped ~= 0 then volume = level(heard(id, ped, origin), reach(id, entry.cap)) end
            -- Written every tick: another script resetting it mid-broadcast
            -- (a pma-voice unmute, cortex-radio) is put right within a tick.
            MumbleSetVolumeOverrideByServerId(id, volume)
            if not set[id] then trace('%d broadcasting, volume %.2f', id, volume) end
            set[id] = volume
        end
    end
    for id in pairs(set) do
        if not live[id] then
            local owner = claimed(id)
            if not owner then release(id)
            -- A mute keeps pma's volume. A radio transmission or call is waited
            -- out: pma sets a volume only while this player talks on it, and
            -- not at all within 4 m on a call, so ours could outlive the call.
            elseif owner == 'muted' then set[id] = nil end
        end
    end
end

local function watch()
    if watching then return end
    watching = true
    CreateThread(function()
        while next(live) or next(set) do
            apply()
            Wait(TICK)
        end
        watching = false
    end)
end

AddStateBagChangeHandler('cxMegaphoneReach', '', function(bag, _, value)
    local id = tonumber((bag:gsub('^player:', '')), 10)
    if not id or id == me then return end
    if D.finite(value) and value > 0 then live[id] = { cap = value, at = GetGameTimer() } else live[id] = nil end
    watch()
end)

RegisterNetEvent('onPlayerDropped', function(id)
    id = tonumber(id)
    if id then live[id], set[id] = nil, nil end
end)

AddEventHandler('onClientResourceStop', function(name)
    if name ~= RESOURCE then return end
    for id in pairs(set) do
        if not claimed(id) then MumbleSetVolumeOverrideByServerId(id, -1.0) end
    end
    live, set = {}, {}
end)
