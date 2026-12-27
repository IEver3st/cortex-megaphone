-- Holding the megaphone and the vehicle PA. pma-voice carries the voice: while
-- the megaphone is out, or the PA is switched on, this raises the proximity
-- range, so whatever the player says on their own push to talk (or voice
-- activity) goes out through it. Nothing here keys the microphone. The server
-- lease decides whether that may go on and which filter listeners apply.
local C, D, T, R, P = Config, DeviceDomain, MegaphoneModels, MegaphoneRig, MegaphonePose
local RESOURCE = GetCurrentResourceName()
local FILTER = 'cortex_megaphone'
local UNARMED = GetHashKey('WEAPON_UNARMED')
local models = D.models(C.vehicle.models)

Megaphone = { holding = false, stopped = false, announcing = nil, siren = false, families = nil }
local M = Megaphone
local rig, pose, leaving, busy, equip = nil, nil, nil, false, 0
local raiseUntil, bracing = 0, false
local pending, active, lease, token, mode = false, false, nil, 0, nil
local filterId, radioActive, canMuteCall, ackAt = nil, false, nil, 0
local filterReady, filterNotice = false, nil
local paOn, paCar, talking, asking = false, nil, false, false
local supervising, retryAt, failures, fresh, told = false, 0, 0, false, {}
local view = { visible = false }
local legendShown, legendSig, legendUntil = false, nil, 0
local setPA

-- Reach step per mode, remembered between sessions.
local levels = {}
local savedStyle = GetResourceKvpString and GetResourceKvpString('style')
M.style = C.modelMenu and T.enabled(savedStyle) and savedStyle or C.defaultModel

local function family() return (T.parse(M.style)) or 'patrol' end
local function slot(kind) return kind == 'vehicle' and 'vehicle' or T.families[family()].level end
local function ranges(kind) return kind == 'vehicle' and C.vehicle.ranges or T.ranges(family()) end
local function level(kind)
    local key, count = slot(kind), #ranges(kind)
    if not levels[key] then
        local saved = GetResourceKvpInt('level:' .. key)
        levels[key] = saved >= 1 and saved <= count and saved or count
    end
    return math.min(levels[key], count)
end

-- Weapon wheel, scroll, attack, aim, melee and phone stay off while the megaphone
-- is out, so the reach keys (key mappings, which still fire) don't also switch weapons.
local BLOCKED = { 14, 15, 16, 17, 24, 25, 27, 37, 99, 115, 140, 141, 142, 172, 173, 180, 181, 241, 242, 257, 261, 262, 263, 264 }
-- In a PA seat only the game's own uses of the reach keys go: weapon select, phone, scroll.
local WHEEL = { 14, 15, 16, 17, 99, 115, 172, 173, 180, 181, 241, 242, 261, 262 }
local K = C.keys
local PAD_NAMES = { LRIGHT_INDEX = 'RIGHT', LUP_INDEX = 'UP', LLEFT_INDEX = 'LEFT', LDOWN_INDEX = 'DOWN',
    RDOWN_INDEX = 'A', RRIGHT_INDEX = 'B', RLEFT_INDEX = 'X', RUP_INDEX = 'Y', L3_INDEX = 'L3', R3_INDEX = 'R3' }
local KEY_NAMES = { CAPITAL = 'CAPS', LBRACKET = '[', RBRACKET = ']', SEMICOLON = ';' }

-- Notification reason -> locale key (locales/<code>.json).
local text = {
    no_item = 'notify.noItem',
    no_inventory = 'notify.noInventory',
    in_call = 'notify.inCall',
    denied = 'notify.denied',
    pa_denied = 'notify.paDenied',
    unavailable = 'notify.unavailable',
    on_foot = 'notify.onFoot',
    voice = 'notify.voice',
    busy = 'notify.busy',
    no_context = 'notify.noContext',
    unknown_announcement = 'notify.unknownAnnouncement',
    staff = 'notify.staff',
    muted = 'notify.muted',
    model_denied = 'notify.modelDenied',
    callout_denied = 'notify.calloutDenied',
    cooldown = 'notify.cooldown',
}

local function notify(key, kind)
    if lib and lib.notify then lib.notify({ description = L(text[key] or text.unavailable), type = kind or 'error' }) end
end

-- Once per take-out or PA switch-on, so a lasting problem isn't repeated.
local function tell(key)
    if told[key] then return end
    told[key] = true
    notify(key)
end

local function request(name, payload)
    local ok, result = pcall(function() return lib.callback.await(RESOURCE .. ':' .. name, false, payload or {}) end)
    if not ok or type(result) ~= 'table' then return { ok = false, error = { code = 'UNKNOWN_OUTCOME' } } end
    return result
end

M.request = request
M.notify = notify

local function code(result) return type(result.error) == 'table' and result.error.code or 'UNKNOWN_OUTCOME' end

local bag
local function own(key)
    if not bag then
        local id = GetPlayerServerId(PlayerId())
        if id <= 0 then return LocalPlayer.state[key] end
        bag = 'player:' .. id
    end
    return GetStateBagValue(bag, key)
end

local function inCall()
    local channel = tonumber(own('callChannel'))
    return channel ~= nil and channel ~= 0
end

local function voiceReady()
    return GetResourceState('pma-voice') == 'started' and MumbleIsConnected()
end

-- Whether the player's microphone is sending right now, by push to talk or voice activity.
local function speaking()
    local value = MumbleIsPlayerTalking(PlayerId())
    return value == true or value == 1
end

local function keyText(label, fallback)
    local key = type(label) == 'string' and label:sub(1, 2) == 't_' and #label > 2 and label:sub(3) or fallback
    return KEY_NAMES[key] or key
end

-- The player's own binding for a key mapping, as keycap text.
local function mapped(command, fallback)
    return keyText(GetControlInstructionalButton(0, GetHashKey(command) | 0x80000000, true), fallback)
end

-- Talking is the player's own voice key: GTA's push to talk (N unless rebound).
local function talkKey(pad)
    if pad then return L('key.voice') end
    return keyText(GetControlInstructionalButton(0, 249, true), 'N')
end

local function paKey(pad)
    if pad then return mapped('cortexmegaphone_papad', PAD_NAMES[K.paPad] or K.paPad) end
    return mapped('cortexmegaphone_pa', K.pa)
end

local function putAwayKey(pad)
    if pad then return mapped('cortexmegaphone_putawaypad', PAD_NAMES[K.putAwayPad] or K.putAwayPad) end
    return mapped('cortexmegaphone_putaway', K.putAway == 'BACK' and L('key.backspace') or K.putAway)
end

-- The reach pair as one keycap row: WHEEL, UP DOWN, or the two keys, each the
-- player's own binding where it resolves and the default's name where not.
local function reachKeys(pad)
    local suffix = pad and 'pad' or ''
    local up, down = mapped('cortexmegaphone_reachup' .. suffix, false), mapped('cortexmegaphone_reachdown' .. suffix, false)
    local upDefault, downDefault = pad and K.reachUpPad or K.reachUp, pad and K.reachDownPad or K.reachDown
    if not up and not down then
        if pad and upDefault == 'LUP_INDEX' and downDefault == 'LDOWN_INDEX' then return L('key.upDown') end
        if not pad and upDefault:sub(1, 4) == 'IOM_' and downDefault:sub(1, 4) == 'IOM_' then return L('key.wheel') end
    end
    local function name(key) return pad and (PAD_NAMES[key] or key) or (key:sub(1, 4) == 'IOM_' and L('key.wheel') or key) end
    up, down = up or name(upDefault), down or name(downDefault)
    return up == down and up or up .. ' ' .. down
end

-- Player settings (Cortex settings > Megaphone): when the controls legend shows,
-- and whether the megaphone tag is drawn. Defaults follow config.lua.
local TAB = 'cortex-megaphone'
local prefs = { legend = C.legend.mode or 'off', overlay = true, raise = C.raise }
local function readPrefs()
    local function read(key, fallback)
        local ok, value = pcall(function() return exports['cortex-lib']:getTabSetting(TAB, key) end)
        if ok and value ~= nil then return value end
        return fallback
    end
    local legend = read('legend', C.legend.mode or 'off')
    prefs.legend = (legend == 'equip' or legend == 'always' or legend == 'off') and legend or (C.legend.mode or 'off')
    prefs.overlay = read('overlay', true) ~= false
    local raise = read('raise', C.raise)
    prefs.raise = (raise == 'talk' or raise == 'always') and raise or C.raise
end

local function publish(values)
    for key, value in pairs(values) do view[key] = value end
    local safe = GetSafeZoneSize()
    view.anchor = { top = (1.0 - safe) * 0.5 + 0.025, right = (1.0 - safe) * 0.5 + 0.018 }
    SendNUIMessage({ action = 'device:state', data = view })
end

-- The tag shows LIVE while the player's voice is actually going out.
function M.render(status)
    local live = active and talking
    local kind = not active and M.announcing or (mode == 'vehicle' and 'vehicle' or 'handheld')
    local range = D.reach(ranges(kind), level(kind))
    local tone = M.siren and 'siren' or M.callout and 'callout'
    publish({
        visible = prefs.overlay and (M.holding or paOn or pending or active or M.announcing ~= nil),
        status = status or tone or (live and 'broadcasting' or pending and 'pending' or M.announcing and 'announcement' or 'ready'),
        broadcasting = live, pending = pending, variant = kind,
        range = math.floor(range), level = level(kind), levels = #ranges(kind), voice = voiceReady(),
    })
end
local render = M.render

-- The overlay's words, in the active language, once per NUI load.
local OVERLAY = { 'megaphone', 'vehicle', 'live', 'playing', 'siren', 'callout', 'noVoice', 'metres', 'reach' }
local function overlayText()
    local text = {}
    for _, key in ipairs(OVERLAY) do text[key] = L('overlay.' .. key) end
    return text
end
RegisterNUICallback('deviceReady', function(_, cb) cb({ ok = true, data = { text = overlayText() } }); render() end)

-- The supported vehicle and seat the player is in, if any.
local function paVehicle(ped)
    if not C.vehicle.enabled then return nil end
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle == 0 or not NetworkGetEntityIsNetworked(vehicle) then return nil end
    local seated = false
    for seat, allowed in pairs(C.vehicle.seats) do
        if allowed and GetPedInVehicleSeat(vehicle, seat) == ped then seated = true; break end
    end
    if not seated then return nil end
    local emergency = GetVehicleClass(vehicle) == 18
    if not models[D.hash(GetEntityModel(vehicle))] and not (C.vehicle.emergencyClass and emergency) then return nil end
    return vehicle, emergency
end

-- What the player would speak through right now: the megaphone in hand, else a
-- PA seat. `kind` limits it to one of the two.
local context
function context(kind)
    local ped = PlayerPedId()
    if kind ~= 'vehicle' and M.holding and not IsPedInAnyVehicle(ped, false) then return { mode = 'handheld', level = level('handheld') } end
    if kind == 'handheld' then return end
    local vehicle, emergency = paVehicle(ped)
    if vehicle then return { mode = 'vehicle', netId = VehToNet(vehicle), emergency = emergency, level = level('vehicle') }, vehicle end
end

local function traceTalk(stage, payload, result)
    if C.debug ~= true then return end
    local ped = PlayerPedId()
    local inVehicle = IsPedInAnyVehicle(ped, false)
    local outcome = result and (result.ok and 'OK' or code(result)) or '-'
    print(('[%s][arm-diag-1] %s holding=%s pa=%s prop=%s inVehicle=%s(%s) vehicle=%s mode=%s result=%s talking=%s nui=%s'):format(
        RESOURCE, stage, tostring(M.holding), tostring(paOn), tostring(rig and rig.prop), tostring(inVehicle), type(inVehicle),
        tostring(GetVehiclePedIsIn(ped, false)), payload and payload.mode or 'none', tostring(outcome),
        tostring(speaking()), tostring(IsNuiFocused())))
    if result then
        local server = result.diagnostic
        print(('[%s][arm-diag-1] server revision=%s mode=%s held=%s vehicle=%s handheldOpen=%s qbx=%s qb=%s'):format(
            RESOURCE, type(server) == 'table' and tostring(server.revision) or 'missing',
            type(server) == 'table' and tostring(server.mode) or '-', type(server) == 'table' and tostring(server.held) or '-',
            type(server) == 'table' and tostring(server.vehicle) or '-', type(server) == 'table' and tostring(server.handheldOpen) or '-',
            type(server) == 'table' and tostring(server.qbx) or '-', type(server) == 'table' and tostring(server.qb) or '-'))
    end
end

M.context = function(kind) return context(kind) end
M.paVehicle = paVehicle

local voice = MegaphoneVoice.new({
    ready = voiceReady,
    capture = function()
        local proximity = LocalPlayer.state.proximity or {}
        return { distance = proximity.distance, custom = proximity.mode == 'Custom', proximity = D.copy(proximity),
            disabled = LocalPlayer.state.disableProximity == true, radio = radioActive or LocalPlayer.state.radioActive == true }
    end,
    muteCall = function(value)
        if canMuteCall == false or GetResourceState('pma-voice') ~= 'started' then return end
        canMuteCall = pcall(function() exports['pma-voice']:setCallMuted(value) end)
    end,
    override = function(range) exports['pma-voice']:overrideProximityRange(range + 0.0, true) end,
    restore = function(state)
        local current = LocalPlayer.state.proximity or {}
        -- Only clear the override if it is still ours (Custom at our exact range).
        if current.mode ~= 'Custom' or not lease or current.distance ~= lease.range then return end
        if GetResourceState('pma-voice') ~= 'started' then
            if D.finite(state.distance) then MumbleSetTalkerProximity(state.distance + 0.0) end
            if state.proximity then LocalPlayer.state:set('proximity', state.proximity, true) end
            return
        end
        exports['pma-voice']:clearProximityOverride()
    end,
})

-- Ends the lease and gives pma-voice its range back. While the megaphone is
-- still out or the PA on, the supervisor arms again once nothing is in the way.
local function finish()
    local old = lease
    pending, active, talking = false, false, false
    token = token + 1
    local ok, err = voice:finish()
    lease = nil
    if not ok then print(('[%s] voice restore failed: %s'):format(RESOURCE, tostring(err))) end
    if old and not M.stopped then CreateThread(function() request('finish', { id = old.id }) end) end
    if not M.stopped then render() end
end

-- What the player's voice should go through: the PA when it is on, else the
-- megaphone in hand.
local function wanted()
    if M.stopped then return nil end
    if paOn then return 'vehicle' end
    if M.holding then return 'handheld' end
end

-- One reach step up or down for whatever the player speaks through now. A live
-- lease takes the new range at once.
local function step(delta)
    local kind = wanted()
    if not kind then return end
    local now = level(kind)
    local target = math.max(1, math.min(#ranges(kind), now + delta))
    if target == now then return end
    levels[slot(kind)] = target
    SetResourceKvpInt('level:' .. slot(kind), target)
    PlaySoundFrontend(-1, 'NAV_UP_DOWN', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
    local range = D.reach(ranges(kind), target)
    if active and lease and mode == kind then
        -- Another resource that took over proximity keeps it; the lease ends
        -- rather than overwrite that range.
        local current = LocalPlayer.state.proximity or {}
        if current.mode ~= 'Custom' or current.distance ~= lease.range then finish(); return end
        if pcall(function() exports['pma-voice']:overrideProximityRange(range, true) end) then lease.range = range end
    end
    render()
end

-- Per frame while the megaphone is out: the game's own uses of the reach keys
-- (weapon wheel, phone) and the hands stay off. The steps come from the reach
-- key mappings below.
local disable = DisableControlAction
local function reachInput()
    for i = 1, #BLOCKED do disable(0, BLOCKED[i], true) end
end

local function wheelInput()
    for i = 1, #WHEEL do DisableControlAction(0, WHEEL[i], true) end
end

local function expired(now)
    return D.elapsed(now, ackAt) > (lease.leaseMs or 3000)
end

RegisterNetEvent('cortex-megaphone:renewed', function(id)
    if source ~= 65535 or not active or not lease or id ~= lease.id then return end
    local now = GetGameTimer()
    if not expired(now) then ackAt = now end
end)

local function heartbeat(current, kind)
    while active and current == token do
        Wait(1000)
        if not active or current ~= token or not lease then break end
        if kind == 'handheld' then
            TriggerServerEvent('cortex-megaphone:renew', lease.id)
        else
            local result = request('heartbeat', { id = lease.id })
            if current ~= token then break end
            local now = GetGameTimer()
            if not result.ok or expired(now) then finish(); retryAt = now + 1000; break end
            ackAt = now
        end
    end
end

-- The server said no. A lasting reason ends the session and says why; a
-- passing one is retried after a growing pause, and five in a row give up.
local function refused(kind, failure)
    local seat = failure == 'NO_PA' or failure == 'SEAT' or failure == 'NO_VEHICLE'
    failures = failures + 1
    if failure ~= 'DENIED' and failure ~= 'NO_ITEM' and failure ~= 'MUTED' and not (kind == 'vehicle' and seat) and failures < 5 then
        retryAt = GetGameTimer() + 1000 * failures
        return
    end
    local reason = failure == 'DENIED' and (kind == 'vehicle' and 'pa_denied' or 'denied') or seat and kind == 'vehicle' and 'pa_denied'
        or failure == 'NO_ITEM' and 'no_item' or failure == 'MUTED' and 'muted' or 'unavailable'
    if kind == 'vehicle' then setPA(false, true) else M.putAway('interrupted') end
    notify(reason)
end

-- Asks the server for a lease and raises the range once it is granted.
local function arm(kind)
    local payload = context(kind)
    traceTalk('arm', payload)
    if not payload then return end
    payload.filter = filterReady
    pending = true
    token = token + 1
    local current = token
    render()
    CreateThread(function()
        local result = request('begin', payload)
        traceTalk('reply', payload, result)
        if current ~= token or wanted() ~= kind then
            if result.ok then request('finish', { id = result.data.id }) end
            return
        end
        if not result.ok then
            pending = false
            render()
            refused(kind, code(result))
            return
        end
        lease, ackAt = result.data, GetGameTimer()
        local begun, reason = voice:begin(lease.range)
        if not begun then
            finish()
            retryAt = GetGameTimer() + 2000
            tell('busy')
            print(('[%s] voice: %s'):format(RESOURCE, tostring(reason)))
            return
        end
        failures, pending, active = 0, false, true
        -- A reach step taken while the lease was in flight applies now.
        local range = D.reach(ranges(kind), level(kind))
        if range ~= lease.range and pcall(function() exports['pma-voice']:overrideProximityRange(range + 0.0, true) end) then
            lease.range = range
        end
        render()
        CreateThread(function() heartbeat(current, kind) end)
    end)
end

-- What keeps the voice from going through the megaphone right now, if anything.
-- The radio and phone calls win; the megaphone arms again after them.
local function blocker()
    if not voiceReady() then return 'voice' end
    if radioActive or own('radioActive') then return 'radio' end
    if inCall() then return 'in_call' end
    if M.announcing or asking then return 'announcing' end
    if M.switching then return 'switching' end
    local proximity = own('proximity') or {}
    if proximity.mode == 'Custom' or own('disableProximity') == true then return 'busy' end
end

-- Ten times a second while the megaphone is out or the PA is on.
local function tick(kind, now)
    local ped = PlayerPedId()
    if kind == 'vehicle' and (IsEntityDead(ped) or paVehicle(ped) ~= paCar) then setPA(false, true); return end
    if active then
        local current = own('proximity') or {}
        -- Another script took over the voice range: it keeps it until it lets go.
        if current.mode ~= 'Custom' or current.distance ~= lease.range then finish(); return end
        -- The lease lapses locally too, even while a heartbeat reply is still pending.
        if expired(now) then finish(); retryAt = now + 1000; return end
        if not MumbleIsConnected() or radioActive or own('radioActive') or inCall() or M.announcing or asking
            or own('disableProximity') == true then
            finish(); return
        end
        local now_talking = speaking()
        if now_talking ~= talking then talking = now_talking; render() end
        return
    end
    if pending or now < retryAt then return end
    local reason, first = blocker(), fresh
    fresh = false
    if reason then
        if first and (reason == 'voice' or reason == 'in_call' or reason == 'busy') then tell(reason) end
        return
    end
    arm(kind)
end

-- Runs while the megaphone is out or the PA is on: arms the voice whenever
-- nothing is in the way, and in a PA seat keeps the game's wheel uses off.
local function supervise()
    if supervising then return end
    supervising = true
    CreateThread(function()
        local checked = -math.huge
        while true do
            local kind = wanted()
            if not kind then break end
            if kind == 'vehicle' then wheelInput() end
            local now = GetGameTimer()
            if now - checked >= 100 then
                checked = now
                local ok, err = pcall(tick, kind, now)
                if not ok then
                    print(('[%s] voice check: %s'):format(RESOURCE, tostring(err)))
                    if pending or active then finish() end
                    retryAt = now + 2000
                end
            end
            Wait(kind == 'vehicle' and 0 or 100)
        end
        supervising = false
        if pending or active then finish() end
    end)
end

-- A fresh take-out or PA switch-on: arm at once and report problems once.
local function session()
    told, fresh, failures, retryAt = {}, true, 0, 0
    supervise()
end

local function release()
    if pending or active then finish() end
end

function setPA(on, quiet)
    if on == paOn then return end
    if on then
        local vehicle = paVehicle(PlayerPedId())
        if not vehicle or M.holding then return end
        if pending or active then finish() end
        paOn, paCar, mode = true, vehicle, 'vehicle'
        session()
        if M.loadFeatures then M.loadFeatures() end
    else
        paOn, paCar = false, nil
        if mode == 'vehicle' then
            if pending or active then finish() end
            mode = M.holding and 'handheld' or nil
        end
    end
    if not quiet then PlaySoundFrontend(-1, on and 'SELECT' or 'BACK', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true) end
    if not M.stopped then render() end
end

local function clearHand()
    R.remove(leaving)
    leaving = nil
end

local function removeProp()
    R.remove(rig)
    rig = nil
end

local function endPose()
    if pose then pose:stop() end
    pose = nil
end

-- Always leaves an empty hand: the prop and animation go first, before anything
-- that could fail, and an orphan prop is removed even when nothing is held.
function M.putAway(reason, quiet)
    equip = equip + 1 -- also cancels a take-out still loading, and any old hold loop
    if not M.holding and not rig then return end
    local armed = mode == 'handheld' and (pending or active)
    M.holding = false
    M.pick, M.switching, M.callout, raiseUntil = nil, false, nil, 0
    if M.sirenOff then M.sirenOff() end
    M.siren = false
    if M.closeMenu then M.closeMenu() end
    local wait = reason == 'put_away' and pose and pose.prefix and pose:stow() or 0
    if wait > 0 then
        if rig then rig.steady = false end
        clearHand()
        local last, mine = pose, rig
        leaving, rig, pose = rig, nil, nil
        SetTimeout(wait, function()
            if leaving == mine then clearHand() end
            if not M.holding then last:stop(busy) end
        end)
    else
        removeProp()
        endPose()
    end
    if armed then finish() end
    if mode == 'handheld' then mode = nil end
    if not quiet then TriggerServerEvent('cortex-megaphone:put', reason) end
    if not M.stopped then render() end
end

local function blocked(ped)
    return IsPedInAnyVehicle(ped, true) or IsEntityDead(ped) or IsPedDeadOrDying(ped, true) or IsPedSwimming(ped)
        or IsPedCuffed(ped) or GetSelectedPedWeapon(ped) ~= UNARMED
end

local function holster(ped, wanted)
    if GetSelectedPedWeapon(ped) == UNARMED then return true end
    TriggerEvent('ox_inventory:disarm', true)
    SetCurrentPedWeapon(ped, UNARMED, true)
    local deadline = GetGameTimer() + 1000
    while GetSelectedPedWeapon(ped) ~= UNARMED do
        if GetGameTimer() > deadline or not wanted() then return false end
        Wait(0)
    end
    return true
end

function M.raise(ms)
    raiseUntil = math.max(raiseUntil, GetGameTimer() + ms)
end

local function updatePose(now)
    if not pose then return end
    if (active and talking) or M.announcing == 'handheld' or M.siren then M.raise(650) end
    pose:raise(prefs.raise == 'always' or bracing or now < raiseUntil)
    pose:tick(now)
    if rig then rig.steady = pose.state == 'low' or pose.state == 'talk' end
end

-- One frame with the megaphone out. Returns a reason once it has to go away.
local function holdFrame(state)
    reachInput()
    local now = GetGameTimer()
    bracing = IsDisabledControlPressed(0, 25)
    if M.sirenInput then M.sirenInput(now) end
    updatePose(now)
    if now - state.checked < 250 then return end
    state.checked = now
    local ped = PlayerPedId()
    if blocked(ped) or not R.held(rig, ped) then return 'interrupted' end
    if pose and not pose:playing() and not IsPedRagdoll(ped) and not IsPedFalling(ped) then pose:resume() end
end

-- While the megaphone is out: game controls held off every frame; four times
-- a second, put it away when the player gets in a car, draws a weapon, dies or
-- is cuffed, and restart the hold animation after a stumble. An error in here
-- puts it away instead of leaving it stuck in the hand.
local function hold(mine)
    local state = { checked = 0 }
    while M.holding and mine == equip do
        local ok, reason = pcall(holdFrame, state)
        if not ok then
            print(('[%s] hold: %s'):format(RESOURCE, tostring(reason)))
            reason = 'interrupted'
        end
        if reason then M.putAway(reason); return end
        Wait(0)
    end
end

-- The take-out after its guards. True once the megaphone is in hand; `attempt`
-- records whether the server already marked it held.
local function equipNow(mine, attempt)
    local result = request('hold', { style = M.style, pick = M.pick })
    attempt.granted = result.ok == true
    if mine ~= equip then return end -- put away or revoked meanwhile
    if not result.ok then
        local failure = code(result)
        if failure ~= 'RATE_LIMITED' then
            notify(failure == 'NO_ITEM' and 'no_item' or failure == 'DENIED' and 'denied' or failure == 'ON_FOOT' and 'on_foot'
                or failure == 'MUTED' and 'muted' or 'unavailable')
        end
        return
    end
    local granted = type(result.data) == 'table' and result.data or {}
    if T.parse(granted.style) then M.style = granted.style end
    M.accepted = M.style
    M.families = type(granted.families) == 'table' and granted.families or nil
    M.features = type(granted.features) == 'table' and granted.features or {}
    local function wanted() return mine == equip and not M.stopped end
    local model = R.load(M.style, 4000, wanted)
    local ped = PlayerPedId()
    local dict, prefix
    if model then dict, prefix = P.request(ped, model, 4000) end
    local ready = dict ~= nil and wanted() and holster(ped, wanted)
    if not ready or M.stopped or mine ~= equip or IsPedInAnyVehicle(ped, true) or IsEntityDead(ped) then
        R.free(model)
        if not ready and mine == equip and not M.stopped then notify('unavailable') end
        return
    end
    clearHand()
    rig = R.attach(ped, model)
    R.free(model)
    if not rig then return end
    R.seat(ped, rig)
    pose = P.new(ped, dict, prefix)
    pose:begin()
    M.holding = true
    return true
end

function M.takeOut()
    if M.holding or busy or M.stopped then return end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, true) then notify('on_foot'); return end
    if IsEntityDead(ped) or IsPedSwimming(ped) or IsPedCuffed(ped) or IsPedRagdoll(ped) then notify('unavailable'); return end
    busy = true
    equip = equip + 1
    if not C.modelMenu and not M.pick and not M.fixed then M.style = C.defaultModel end
    local mine, attempt = equip, {}
    local ok, done = pcall(equipNow, mine, attempt)
    busy = false
    if ok and done and mine == equip and not M.stopped then
        if paOn then setPA(false, true) end
        mode = 'handheld'
        legendUntil = GetGameTimer() + (C.legend and C.legend.seconds or 0) * 1000
        render()
        CreateThread(function() hold(mine) end)
        session()
        return
    end
    if not ok then print(('[%s] take out: %s'):format(RESOURCE, tostring(done))) end
    -- Nothing stays behind: no prop, no animation, and no held flag that would
    -- show other players a megaphone in this hand.
    if M.holding or rig then
        M.holding = false
        removeProp()
        endPose()
    end
    if attempt.granted and not M.stopped then TriggerServerEvent('cortex-megaphone:put', 'failed') end
    if not ok then notify('unavailable') end
end

function M.swap(style, pinned)
    if not T.enabled(style) or style == M.style and rig then return false end
    if M.families and not M.families[(T.parse(style))] then return false end
    local before, was = family(), rig and rig.style or M.style
    local function save() if not pinned and SetResourceKvp then SetResourceKvp('style', style) end end
    M.style = style
    if not M.holding then save(); return true end
    local mine = equip
    if family() ~= before then
        M.switching = true
        if M.sirenOff then M.sirenOff() end
        if mode == 'handheld' and (pending or active) then finish() end
    end
    local function undo()
        if M.holding and mine == equip and M.style == style then
            M.style = was
            if family() == T.parse(M.accepted) then M.switching = false end
            render()
        end
        return false
    end
    local ped = PlayerPedId()
    local model = R.load(style, 3000, function() return M.holding and mine == equip and M.style == style end)
    if not model then return undo() end
    local dict, prefix = P.request(ped, model, 3000)
    if not dict or not M.holding or mine ~= equip or M.style ~= style then R.free(model); return undo() end
    local fresh = R.attach(ped, model)
    R.free(model)
    if not fresh then return undo() end
    local old = rig
    rig = fresh
    R.seat(ped, rig)
    R.remove(old)
    if not pose or pose.prefix ~= prefix or pose.dict ~= dict then
        local past = pose
        pose = P.new(ped, dict, prefix)
        pose:resume()
        if past and past.dict ~= dict then RemoveAnimDict(past.dict) end
    end
    save()
    render()
    return true
end

function M.settled(style)
    M.accepted, M.switching, retryAt = style, false, 0
end

function M.emitter() return rig and rig.prop or PlayerPedId() end

function M.toggle()
    -- Using the item again while it is still coming out cancels the take-out.
    if M.holding or busy then M.putAway('put_away') else CreateThread(M.takeOut) end
end

-- A recording takes over from the live voice until it ends; the server drops
-- the lease too, and the supervisor arms again afterwards.
local function announce(id)
    local payload = context()
    if not payload then notify('no_context'); return end
    payload.id = id
    asking = true
    if pending or active then finish() end
    CreateThread(function()
        local result = request('announce', payload)
        asking = false
        if result.ok then return end
        local failure = code(result)
        if failure == 'UNKNOWN_ANNOUNCEMENT' then notify('unknown_announcement')
        elseif failure == 'DENIED' then notify(payload.mode == 'vehicle' and 'pa_denied' or 'denied')
        elseif failure == 'BUSY' then notify('busy')
        elseif failure == 'MUTED' then notify('muted')
        elseif failure ~= 'RATE_LIMITED' then notify('unavailable') end
    end)
end

if C.command then
    RegisterCommand(C.command, function(_, args)
        if args[1] == 'announce' then announce(args[2])
        elseif args[1] == 'stop' then CreateThread(function() request('stopAnnouncement') end)
        -- In a PA seat the command switches the PA instead.
        elseif not M.holding and not busy and (paOn or paVehicle(PlayerPedId())) then setPA(not paOn)
        else M.toggle() end
    end, false)
end

-- Every key is a mapping players can rebind. Mouse wheel and mouse buttons need
-- their own mapper; controller buttons use PAD_DIGITALBUTTONANY (what FiveM
-- accepts for D-pad and face buttons), triggers PAD_ANALOGBUTTON.
local function mapper(key)
    if key:sub(1, 4) == 'IOM_' then return 'MOUSE_WHEEL' end
    if key:sub(1, 6) == 'MOUSE_' then return 'MOUSE_BUTTON' end
    return 'keyboard'
end
local function padMapper(key) return (key == 'L2_INDEX' or key == 'R2_INDEX') and 'PAD_ANALOGBUTTON' or 'PAD_DIGITALBUTTONANY' end
local function free() return not M.stopped and not IsPauseMenuActive() and not IsNuiFocused() end
local function browsing() return M.menuOpen or GetGameTimer() - (M.menuClosedAt or -1000) < 250 end
local function putAwayPressed() if M.holding and free() and not browsing() then M.putAway('put_away') end end
local function reachPressed(delta) return function() if free() and not browsing() then step(delta) end end end
-- With no PA seat the key does nothing, so it stays free for other uses.
local function paPressed()
    if not free() then return end
    if paOn then setPA(false) elseif paVehicle(PlayerPedId()) then setPA(true) end
end

RegisterCommand('cortexmegaphone_pa', paPressed, false)
RegisterKeyMapping('cortexmegaphone_pa', L('keymap.pa'), mapper(K.pa), K.pa)
RegisterCommand('cortexmegaphone_papad', paPressed, false)
RegisterKeyMapping('cortexmegaphone_papad', L('keymap.paPad'), padMapper(K.paPad), K.paPad)
RegisterCommand('cortexmegaphone_putaway', putAwayPressed, false)
RegisterKeyMapping('cortexmegaphone_putaway', L('keymap.putAway'), mapper(K.putAway), K.putAway)
RegisterCommand('cortexmegaphone_putawaypad', putAwayPressed, false)
RegisterKeyMapping('cortexmegaphone_putawaypad', L('keymap.putAwayPad'), padMapper(K.putAwayPad), K.putAwayPad)
RegisterCommand('cortexmegaphone_reachup', reachPressed(1), false)
RegisterKeyMapping('cortexmegaphone_reachup', L('keymap.reachUp'), mapper(K.reachUp), K.reachUp)
RegisterCommand('cortexmegaphone_reachdown', reachPressed(-1), false)
RegisterKeyMapping('cortexmegaphone_reachdown', L('keymap.reachDown'), mapper(K.reachDown), K.reachDown)
RegisterCommand('cortexmegaphone_reachuppad', reachPressed(1), false)
RegisterKeyMapping('cortexmegaphone_reachuppad', L('keymap.reachUpPad'), padMapper(K.reachUpPad), K.reachUpPad)
RegisterCommand('cortexmegaphone_reachdownpad', reachPressed(-1), false)
RegisterKeyMapping('cortexmegaphone_reachdownpad', L('keymap.reachDownPad'), padMapper(K.reachDownPad), K.reachDownPad)
local function menuPressed() if free() and M.openMenu then M.openMenu() end end
RegisterCommand('cortexmegaphone_menu', menuPressed, false)
RegisterKeyMapping('cortexmegaphone_menu', L('keymap.menu'), mapper(K.menu), K.menu)
RegisterCommand('cortexmegaphone_menupad', function() if not browsing() then menuPressed() end end, false)
RegisterKeyMapping('cortexmegaphone_menupad', L('keymap.menuPad'), padMapper(K.menuPad), K.menuPad)
if C.debug == true then
    RegisterCommand('cortexmegaphonediag', function() traceTalk('snapshot', (context())) end, false)
    traceTalk('loaded', (context()))
end

RegisterNetEvent('cortex-megaphone:use', function(pick)
    pick = type(pick) == 'string' and T.families[pick] and pick or nil
    if pick and M.holding and family() ~= pick then M.putAway('put_away'); Wait(700) end
    if not M.holding and not busy then M.pick = pick end
    if M.pick and family() ~= M.pick and not M.holding and not busy then
        local saved = GetResourceKvpString and GetResourceKvpString('style:' .. M.pick)
        M.style = T.parse(saved) == M.pick and saved or T.first(M.pick)
    end
    M.toggle()
end)

RegisterNetEvent('cortex-megaphone:stop', function(reason)
    local was = M.holding
    if paOn then setPA(false, true) end
    M.putAway(reason, true)
    if reason == 'no_item' or reason == 'denied' or (reason == 'no_inventory' and was) or (reason == 'unavailable' and was) then notify(reason) end
    if reason == 'staff' or reason == 'muted' then notify(reason, 'inform') end
end)

-- Staff command replies (megaphone_list / _stop / _unmute) land in F8.
RegisterNetEvent('cortex-megaphone:operator', function(message)
    if type(message) == 'string' and #message <= 4096 then print(('[%s] %s'):format(RESOURCE, message)) end
end)

-- The server ended the lease; if it may go on, the next arm says so.
RegisterNetEvent('cortex-megaphone:interrupt', function(id)
    if not lease or lease.id ~= id then return end
    finish()
    retryAt = GetGameTimer() + 1000
end)

local tunings, tuned = {}, nil
local function tune(name)
    local values = tunings[name]
    if not filterId or not values or tuned == name then return end
    tuned = name
    SetAudioSubmixEffectParamFloat(filterId, 0, GetHashKey('freq_low'), values.low + 0.0)
    SetAudioSubmixEffectParamFloat(filterId, 0, GetHashKey('freq_hi'), values.high + 0.0)
    SetAudioSubmixEffectParamFloat(filterId, 0, GetHashKey('rm_mix'), values.mix + 0.0)
end

local function createFilter()
    local id = CreateAudioSubmix('CortexMegaphone')
    if not id or id < 0 then return nil end
    if LocalPlayer.state.cxMegaphoneFilter ~= id then
        SetAudioSubmixEffectRadioFx(id, 0)
        SetAudioSubmixEffectParamInt(id, 0, GetHashKey('default'), 1)
        SetAudioSubmixOutputVolumes(id, 0, 1.0, 1.0, 0.0, 0.0, 1.0, 1.0)
        AddAudioSubmixOutput(id, 0)
        LocalPlayer.state:set('cxMegaphoneFilter', id, false)
    end
    return id
end

local function registerFilter()
    filterReady = false
    local state = GetResourceState('pma-voice')
    if state ~= 'started' and state ~= 'starting' then return end
    if GetConvar('voice_useNativeAudio', 'false') ~= 'true' or GetConvarInt('voice_enableSubmix', 1) ~= 1 then filterId = nil; return end
    if not filterId then
        filterId = createFilter()
        if not filterId then return end
    end
    tunings[FILTER] = C.filter
    for _, name in ipairs(T.order) do
        local values, key = T.setting(name).filter, T.filterName(name)
        if type(values) == 'table' and T.setting(name).enabled ~= false then
            tunings[key] = values
            pcall(function() exports['pma-voice']:registerCustomSubmix(function() return { key, filterId } end) end)
        end
    end
    if not tuned then tune(FILTER) end
    local ok, err = pcall(function() exports['pma-voice']:registerCustomSubmix(function() return { FILTER, filterId } end) end)
    filterReady = ok
    if ok then filterNotice = nil; return end
    local message = tostring(err)
    if message:find('No such export registerCustomSubmix', 1, true) then
        message = 'pma-voice does not support custom submixes; broadcasting without the filter. Update pma-voice for the megaphone effect.'
    else
        message = 'filter registration failed; broadcasting without the filter: ' .. message
    end
    if filterNotice ~= message then
        filterNotice = message
        print(('[%s] %s'):format(RESOURCE, message))
    end
end

-- pma-voice skips clearing the filter of someone on a call with this player.
-- If a call began during their broadcast, the filter would stay on their phone
-- voice until the call ends; put pma's own call routing back instead.
local filtered, changes, me = {}, {}, GetPlayerServerId(PlayerId())
local function sharedCall(id)
    local channel = tonumber(LocalPlayer.state.callChannel) or 0
    return channel ~= 0 and tonumber(Player(id).state.callChannel) == channel
end
AddStateBagChangeHandler('submix', '', function(bag, _, value)
    local id = tonumber((bag:gsub('^player:', '')), 10)
    if not id or id == me then return end
    changes[id] = (changes[id] or 0) + 1
    if tunings[value] then filtered[id] = value; tune(value); return end
    if not filtered[id] then return end
    filtered[id] = nil
    for other, name in pairs(filtered) do
        if Player(other).state.submix == name then tune(name); break end
        filtered[other] = nil
    end
    if value ~= nil or not sharedCall(id) then return end
    local change = changes[id]
    SetTimeout(0, function()
        -- Still cleared, nothing newer arrived, and still on the same call.
        if M.stopped or changes[id] ~= change or Player(id).state.submix ~= nil or not sharedCall(id) then return end
        MumbleSetSubmixForServerId(id, -1)
        TriggerEvent('pma-voice:addPlayerToCall', id)
    end)
end)

-- The radio wins: the megaphone lets go while it transmits and arms again after.
AddEventHandler('pma-voice:radioActive', function(value)
    radioActive = value == true
    if radioActive and (pending or active) then finish() end
end)
AddEventHandler('pma-voice:registerCustomSubmixes', registerFilter)
AddEventHandler('mumbleConnected', function() release(); registerFilter() end)
AddEventHandler('mumbleDisconnected', release)
-- Qbox and qb-core send this from the server, so it must be a net event.
RegisterNetEvent('QBCore:Client:OnPlayerUnload')
AddEventHandler('QBCore:Client:OnPlayerUnload', function() release(); setPA(false, true); M.putAway('unloaded') end)

AddEventHandler('onClientResourceStart', function(name)
    if name == 'pma-voice' then canMuteCall, filterNotice = nil, nil; release(); registerFilter() end
end)

local function shut()
    M.stopped = true
    release()
    if legendShown and lib and lib.hideHelp then pcall(lib.hideHelp) end
    clearHand()
    if M.holding or rig then
        M.holding = false
        removeProp()
        endPose()
    end
end

RegisterNetEvent('cortex-megaphone:closing', shut)

AddEventHandler('onClientResourceStop', function(name)
    if name == 'pma-voice' then filterReady = false; release(); return end
    if name == RESOURCE then shut() end
end)

-- A megaphone an earlier run of this resource left on the player's hand. Ours
-- are local objects, so networked props from emote menus are left alone.
CreateThread(function()
    local ped, ours = PlayerPedId(), {}
    for _, model in ipairs(R.hashes()) do ours[D.hash(model)] = true end
    for _, object in ipairs(GetGamePool('CObject')) do
        if not (rig and (object == rig.prop or object == rig.mic)) and ours[D.hash(GetEntityModel(object))] and not NetworkGetEntityIsNetworked(object)
            and IsEntityAttachedToEntity(object, ped) then
            DetachEntity(object, false, true)
            DeleteEntity(object)
        end
    end
end)

-- Controls legend through Cortex Lib, bottom right.
local legendPad, legendKind, legendStyle, legendFeatures
local function hideLegend()
    if legendShown and lib and lib.hideHelp then pcall(lib.hideHelp) end
    legendShown, legendSig = false, nil
end

local function legendRows(pad, kind)
    local rows = {}
    if kind == 'vehicle' then rows[1] = { label = L('legend.pa'), value = paKey(pad) } end
    rows[#rows + 1] = { label = L('legend.talk'), value = talkKey(pad) }
    if #ranges(kind) > 1 then rows[#rows + 1] = { label = L('legend.reach'), value = reachKeys(pad) } end
    if kind == 'handheld' then rows[#rows + 1] = { label = L('legend.putAway'), value = putAwayKey(pad) } end
    if kind == 'handheld' and M.sirenReady and M.sirenReady() then rows[#rows + 1] = { label = L('legend.siren'), value = pad and 'R2' or L('key.fire') } end
    if M.menuReady and M.menuReady(kind) then
        rows[#rows + 1] = { label = L(kind == 'handheld' and 'legend.models' or 'legend.callouts'), value = pad and mapped('cortexmegaphone_menupad', PAD_NAMES[K.menuPad] or K.menuPad) or mapped('cortexmegaphone_menu', KEY_NAMES[K.menu] or K.menu) }
    end
    return rows
end

local function updateLegend(now, kind)
    local policy = prefs.legend
    if not kind or policy == 'off' or (policy ~= 'always' and now >= legendUntil) or not (lib and lib.showHelp) then
        hideLegend(); return
    end
    local pad = not IsUsingKeyboard(0)
    if IsPauseMenuActive() then legendKind = nil; return end
    if legendShown and legendSig and pad == legendPad and kind == legendKind
        and legendStyle == M.style and legendFeatures == M.features then return end
    legendPad, legendKind, legendStyle, legendFeatures = pad, kind, M.style, M.features
    local rows = legendRows(pad, kind)
    local parts = {}
    for i, row in ipairs(rows) do parts[i] = row.label .. ':' .. row.value end
    local sig = table.concat(parts, '|')
    if legendShown and sig == legendSig then return end
    local called, accepted = pcall(lib.showHelp, rows, { compact = false })
    if called and accepted ~= false then legendShown, legendSig = true, sig end
end

-- Which legend applies: the megaphone in hand, or a PA seat (shown for a while
-- after sitting down).
CreateThread(function()
    local seat = 0
    while not M.stopped do
        local now, kind = GetGameTimer(), nil
        if M.holding then kind = 'handheld'
        else
            local vehicle = paVehicle(PlayerPedId())
            if vehicle then
                kind = 'vehicle'
                if vehicle ~= seat then legendUntil = now + (C.legend and C.legend.seconds or 0) * 1000 end
            end
            seat = vehicle or 0
        end
        updateLegend(now, kind)
        Wait((kind or legendShown) and 250 or 750)
    end
end)

local function registerSettings()
    local rows = {
        { key = 'legend', type = 'select', label = L('settings.legend'), description = L('settings.legend.help'),
            options = { { value = 'equip', label = L('settings.legend.equip') }, { value = 'always', label = L('settings.legend.always') },
                { value = 'off', label = L('settings.legend.off') } } },
        { key = 'raise', type = 'select', label = L('settings.raise'), description = L('settings.raise.help'),
            options = { { value = 'talk', label = L('settings.raise.talk') }, { value = 'always', label = L('settings.raise.always') } } },
        { key = 'overlay', type = 'toggle', label = L('settings.overlay'), description = L('settings.overlay.help') },
    }
    pcall(function()
        exports['cortex-lib']:registerSettings(TAB, L('settings.tab'), 'cortex-megaphone:', rows, { legend = C.legend.mode or 'off', overlay = true, raise = C.raise })
    end)
    readPrefs(); legendSig = nil
    if not M.stopped then render() end
end
AddEventHandler('cortex-lib:settingsChanged', function(tabId)
    if tabId ~= TAB then return end
    readPrefs(); legendSig = nil
    if not M.stopped then render() end
end)
AddEventHandler('onClientResourceStart', function(name) if name == 'cortex-lib' then registerSettings() end end)
CreateThread(function() Wait(250); registerSettings() end)

exports('toggle', function() M.toggle() end)
exports('putAway', function() M.putAway('external') end)
exports('isHolding', function() return M.holding end)
exports('getModel', function() return M.style end)
exports('setModel', function(style)
    if type(style) == 'string' and T.families[style] then style = T.first(style) end
    if not T.enabled(style) then return false end
    M.fixed = true
    CreateThread(function() M.choose(style) end)
    return true
end)
-- True while the player's voice is going out through the megaphone or PA.
exports('isTransmitting', function() return active and talking end)

CreateThread(function() Wait(0); registerFilter() end)
