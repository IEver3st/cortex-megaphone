-- Staff commands. Each checks Config.adminAce itself (or runs from the console),
-- so they are registered unrestricted and the one ACE in the README is all a
-- role needs. Replies go to the console or the caller's F8.
--   megaphone_list                     who holds a megaphone, has it or a PA on, or plays a recording
--   megaphone_stop <id> [minutes]      end it and put the megaphone away; minutes also mute
--   megaphone_unmute <id>              lift a mute early
local S, D = MegaphoneServer, DeviceDomain
local RESOURCE = GetCurrentResourceName()

local function operator(src) return src == 0 or IsPlayerAceAllowed(src, Config.adminAce) end

local function reply(src, text)
    if src == 0 then print(('[%s] %s'):format(RESOURCE, text))
    else TriggerClientEvent('cortex-megaphone:operator', src, text) end
end

-- A connected player's server id from a command argument, or nil.
local function target(raw)
    local id = tonumber(raw)
    if not D.integer(id, 1, 65535) or not GetPlayerName(tostring(id)) then return nil end
    return id
end

RegisterCommand('megaphone_list', function(src)
    if not operator(src) then return end
    local now, lines = GetGameTimer(), {}
    for _, raw in ipairs(GetPlayers()) do
        local id = tonumber(raw)
        local lease, clip, muted = S.leases[id], S.clipOf and S.clipOf(id), S.muted(id)
        if S.held[id] or lease or clip or muted then
            local parts = { ('%d %s:'):format(id, GetPlayerName(raw) or '?') }
            if S.held[id] then parts[#parts + 1] = 'holding' end
            if lease then
                parts[#parts + 1] = ('%s on %d m %ds'):format(lease.mode == 'vehicle' and 'PA' or 'megaphone',
                    math.floor(lease.range), math.floor(D.elapsed(now, lease.started) / 1000))
            end
            if clip then parts[#parts + 1] = ('recording %s'):format(clip.definition) end
            if muted then parts[#parts + 1] = ('muted %d min'):format(math.ceil(muted / 60)) end
            lines[#lines + 1] = table.concat(parts, ' ')
        end
    end
    if #lines == 0 then reply(src, 'nobody is using a megaphone or PA'); return end
    -- A client reply carries up to 4 KB, so a long list goes in parts.
    local chunk, size = {}, 0
    for _, line in ipairs(lines) do
        if #chunk > 0 and size + #line + 1 > 3800 then reply(src, table.concat(chunk, '\n')); chunk, size = {}, 0 end
        chunk[#chunk + 1] = line; size = size + #line + 1
    end
    reply(src, table.concat(chunk, '\n'))
end, false)

RegisterCommand('megaphone_stop', function(src, args)
    if not operator(src) then return end
    local id = target(args[1])
    local minutes = 0
    if args[2] ~= nil then minutes = tonumber(args[2]) end
    if not id or not D.integer(minutes, 0, 120) then
        reply(src, 'usage: megaphone_stop <player id> [minutes 0-120]'); return
    end
    S.stop(id, 'staff')
    if minutes > 0 then S.mute(id, minutes) end
    MegaphoneAudit.log('staff_stop', 'Megaphone stopped by staff', { Player = MegaphoneAudit.actor(id), By = MegaphoneAudit.actor(src),
        Mute = minutes > 0 and ('%d min'):format(minutes) or 'none' })
    reply(src, minutes > 0 and ('stopped %d and muted for %d min'):format(id, minutes) or ('stopped %d'):format(id))
end, false)

RegisterCommand('megaphone_unmute', function(src, args)
    if not operator(src) then return end
    local id = target(args[1])
    if not id then reply(src, 'usage: megaphone_unmute <player id>'); return end
    if not S.muted(id) then reply(src, ('%d is not muted'):format(id)); return end
    S.mute(id, 0)
    MegaphoneAudit.log('staff_unmute', 'Megaphone mute lifted', { Player = MegaphoneAudit.actor(id), By = MegaphoneAudit.actor(src) })
    reply(src, ('unmuted %d'):format(id))
end, false)
