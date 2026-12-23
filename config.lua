Config = {}

Config.Locale = 'en' -- locales/<code>.json: en de es fr it nl pl pt-BR tr

-- Items that put a megaphone in your hand. Using one again puts it away. An
-- item another resource already made usable is left alone.
Config.items = { 'megaphone' }

-- `/megaphone` takes it out or puts it away; `/megaphone announce <id>` and
-- `/megaphone stop` control recordings. Set `command = false` to make the item
-- the only way in.
Config.command = 'megaphone'
-- Default: require an item when Qbox or QBCore is installed, even if stopped.
-- Replace this expression with true or false to override.
Config.requireItem = GetResourceState('qbx_core') ~= 'missing' or GetResourceState('qb-core') ~= 'missing'

-- Default keys. Players rebind every one under Settings > Key Bindings > FiveM,
-- so changing a default only affects players who never set their own.
-- Keyboard names: LBRACKET, BACK, E, F5 ...; mouse wheel: IOM_WHEEL_UP / IOM_WHEEL_DOWN;
-- controller: LUP_INDEX, LDOWN_INDEX, LRIGHT_INDEX, RRIGHT_INDEX (B) ...
-- There is no talk key: with the megaphone out or the PA on, players talk on
-- their own push to talk (or voice activity) and it goes through the megaphone.
Config.keys = {
    pa = 'LBRACKET',               -- switch the vehicle PA on or off in a supported seat
    paPad = 'LRIGHT_INDEX',        -- controller D-pad right
    putAway = 'BACK',              -- Backspace
    putAwayPad = 'RRIGHT_INDEX',   -- controller B
    reachUp = 'IOM_WHEEL_UP',      -- one reach step further
    reachDown = 'IOM_WHEEL_DOWN',  -- one reach step closer
    reachUpPad = 'LUP_INDEX',      -- controller D-pad up
    reachDownPad = 'LDOWN_INDEX',  -- controller D-pad down
    menu = 'RBRACKET',
    menuPad = 'LLEFT_INDEX',
}
Config.debug = false -- enable F8 megaphone voice traces and /cortexmegaphonediag

-- Reach steps in metres, up to 200, as many as you like in ascending order.
-- Players step through them with the mouse wheel or D-pad up / down; the last
-- step is the default and the most anyone can reach.
--
-- `ace` grants regardless of job; `jobs` maps a job name to its minimum grade;
-- `duty = true` also needs the player on duty. Jobs need qbx_core or qb-core.
-- Without either framework, job/duty restrictions are skipped. For ACE-only
-- access in standalone, use { ace = 'your.permission' } without a jobs table.
-- `access = false` means anyone.
Config.handheld = {
    ranges = { 15.0, 40.0, 80.0 },
    access = false, -- anyone; requireItem adds the inventory check when enabled
}

Config.vehicle = {
    enabled = true,
    ranges = { 30.0, 80.0, 160.0 },
    access = { ace = 'cortex.megaphone.pa', jobs = { police = 0, sheriff = 0, ambulance = 0, fire = 0 }, duty = true },
    -- Every emergency-class vehicle has a PA, add-on cars included. Set false
    -- to allow only the models below.
    -- Default standalone access always uses this model list. Add the spawn
    -- names of your add-on PA vehicles here when running without a framework.
    emergencyClass = true,
    models = { 'police', 'police2', 'police3', 'police4', 'policeb', 'policet', 'sheriff', 'sheriff2', 'fbi', 'fbi2', 'ambulance', 'firetruk' },
    seats = { [-1] = true, [0] = true }, -- driver and front passenger
    beam = 80.0,
    back = 0.5,
}

Config.defaultModel = 'patrol:classic'
Config.models = {
    patrol = { enabled = true },
    compact = { enabled = true, ranges = { 10.0, 25.0, 50.0 } },
    riot = { enabled = true, ranges = { 20.0, 60.0, 120.0 } },
    hailer = {
        enabled = true,
        ranges = { 30.0, 90.0, 180.0 },
        access = { ace = 'cortex.megaphone.hailer', jobs = { police = 0, sheriff = 0, fire = 0 }, duty = true },
    },
    cone = { enabled = true, ranges = { 8.0, 15.0, 25.0 } },
}
Config.modelMenu = true
Config.cord = true
Config.directional = true
Config.raise = 'talk'

Config.siren = { enabled = true, access = false, maxSeconds = 6, cooldown = 2 }

Config.callouts = {
    enabled = true,
    access = { ace = 'cortex.megaphone.callouts', jobs = { police = 0, sheriff = 0 }, duty = true },
    cooldown = 4,
    list = { 'stop', 'disperse', 'evacuate', 'loiter', 'pullover', 'warning', 'chase' },
    crowd = { enabled = true, distance = 35.0, limit = 24 },
}

-- Controls legend (Cortex Lib, bottom right): 'equip' shows it for `seconds`
-- after taking the megaphone out or sitting in a PA seat, 'always' while either
-- lasts, false never. This is the default; each player can change it under
-- Cortex settings > Megaphone.
Config.legend = { mode = 'equip', seconds = 7 }

-- How loud listeners hear the megaphone or PA: `volume` (0.1 to 1.0) through
-- the inner `full` share of the speaker's reach, fading to `edge` times that
-- at the reach, and silent past it. Set this way the voice plays without
-- direction, the way pma-voice plays the radio.
Config.loudness = { volume = 1.0, full = 0.5, edge = 0.25 }

-- Band-pass filter on the megaphone voice. Needs `setr voice_useNativeAudio true`;
-- without it the extra range still works, unfiltered.
-- pma-voice must also provide registerCustomSubmix for the filter (upstream v7).
-- Older versions keep the extra range and transmit without the effect.
Config.filter = { low = 380.0, high = 3600.0, mix = 0.10 }

-- The megaphone in the hand: the Cortex megaphone streamed with this resource.
-- `fallback` stands in when that model is missing or won't load (false: none);
-- both are built to the same grip, so one offset fits either.
Config.prop = {
    model = 'cx_megaphone',
    fallback = 'prop_megaphone_01',
    bone = 28422, -- right hand
    offset = { x = 0.0, y = 0.0, z = 0.0 },
    rotation = { x = 0.0, y = 0.0, z = 80.0 },
}
Config.anim = { dict = 'amb@world_human_mobile_film_shocking@female@base', clip = 'base', flag = 49 }

Config.othersSeeProp = true -- other players see the megaphone in your hand
Config.remoteDistance = 60.0

-- Optional prerecorded announcements, played from the speaker to everyone in
-- range. Put licensed .ogg/.mp3/.wav files in web/dist/announcements/ and list
-- them here, for example:
--   evacuate = { file = 'evacuate.ogg', durationMs = 6000, volume = 0.7 },
-- Then `/megaphone announce evacuate` while holding the megaphone or in a PA seat.
-- A recording replaces your live voice until it ends.
Config.announcements = {}

-- Staff: `megaphone_list` and `megaphone_stop <id> [minutes]` need this ACE (or
-- the server console). Stopping ends the broadcast or recording and puts the
-- megaphone away; minutes (up to 120) also keep that player off the megaphone
-- and the PA for that long.
Config.adminAce = 'cortex.megaphone.admin'

-- Audit log: recordings played and staff stops, to the server console and, when
-- the `cortex_megaphone_webhook` convar holds a Discord webhook URL, to Discord.
-- `broadcasts = true` also logs every live megaphone and PA broadcast.
Config.audit = { console = true, broadcasts = false }
