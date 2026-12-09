# Cortex Megaphone

[![Cortex Megaphone](https://raw.githubusercontent.com/IEver3st/gsd-tebex-media/main/heroes/megaphone.jpg)](https://gsdmods.com/scripts/cortex-megaphone?utm_source=github&utm_medium=readme&utm_campaign=cortex-megaphone)

**[Download Latest Release (v1.0.0)](https://github.com/IEver3st/cortex-megaphone/releases/latest)** · [Product Page](https://gsdmods.com/scripts/cortex-megaphone?utm_source=github&utm_medium=readme&utm_campaign=cortex-megaphone) · [All 36 Cortex Scripts](https://gsdmods.com/scripts?utm_source=github&utm_medium=readme&utm_campaign=cortex-megaphone) · [Docs](https://gsdmods.com/docs?utm_source=github&utm_medium=readme&utm_campaign=cortex-megaphone) · [Discord](https://discord.com/invite/gsdmods)

> **Free direct download — no Tebex checkout or Asset Escrow required.** Download the ready-to-drop `cortex-megaphone-1.0.0.zip` from [GitHub Releases](https://github.com/IEver3st/cortex-megaphone/releases/latest) and extract `cortex-megaphone` into your FiveM `resources/` folder.

A handheld megaphone and a vehicle PA for pma-voice. There is no extra key to talk: take the megaphone out, or switch the PA on from the front seat of an emergency vehicle, and your normal push to talk goes through it. The megaphone carries your voice up to 80 m and the PA up to 160 m. The mouse wheel steps the reach down when you don't need the whole street. Listeners hear it through a band-pass filter.

## Requirements

- [Cortex Lib](https://github.com/IEver3st/cortex-lib/releases/latest)
- OneSync
- pma-voice
- Optional: qbx_core or qb-core for jobs, duty and item use; ox_inventory or the qb-core inventory for the item check

Other voice systems (SaltyChat, TokoVOIP, mumble-voip) are not supported.

## Install

1. Put `cortex-megaphone` in your resources and start it after Cortex Lib and pma-voice:

   ```cfg
   ensure cortex-lib
   ensure pma-voice
   ensure cortex-megaphone
   ```

2. For inventory item use, add a `megaphone` item to your inventory, not stackable. The default `Config.requireItem` expression requires the item when Qbox or QBCore is detected, including through `/megaphone`. You can replace it with `true` or `false` to override. For ox_inventory without Qbox or QBCore, set `Config.requireItem = true` to require the item. With ox_inventory (`data/items.lua`):

   ```lua
   ['megaphone'] = { label = 'Megaphone', weight = 1200, stack = false, close = true, consume = 0 },
   ```

   Copy `assets/item/megaphone.png` into `ox_inventory/web/images/` (or your inventory's image folder) for the item icon.

   On qbx_core and qb-core servers the item becomes usable automatically. On ox_inventory without a framework, add `server = { export = 'cortex-megaphone.useItem' }` to the item.

3. For the filter, pma-voice needs native audio. In your voice config:

   ```cfg
   setr voice_useNativeAudio true
   ```

   The filter also needs `voice_enableSubmix` at its default of `1` and a pma-voice version with the `registerCustomSubmix` export (upstream v7). Older pma versions keep full-range speech without the filter and print one compatibility notice. Without native audio or submix enabled, speech is also unfiltered.

4. Grant the PA to staff or a group if you want it outside the configured jobs:

   ```cfg
   add_ace group.admin cortex.megaphone.pa allow
   ```

Restart the whole server after changing items or `setr` convars.

### Without an inventory

The default `Config.requireItem` expression detects Qbox (`qbx_core`) and QBCore (`qb-core`) when the megaphone resource starts. Without either resource, `/megaphone` needs no inventory item. Installed frameworks still require the item while stopped or restarting. Replace the expression with `true` to always require an item or `false` to never require one; restart `cortex-megaphone` after changing it or adding/removing a framework.

With `Config.handheld.access = false`, anyone can use the command when no item is required. To limit command use to a group, set an ACE:

```lua
Config.requireItem = false
Config.handheld.access = { ace = 'cortex.megaphone.use' }
```

```cfg
add_ace group.police cortex.megaphone.use allow
```

## Use

| Action | Default |
| --- | --- |
| Take out / put away | Use the item, or `/megaphone` |
| Talk through it | Your normal push to talk (or voice activity) while the megaphone is out or the PA is on |
| Vehicle PA on / off | `[` in the driver or front passenger seat; controller D-pad right; or `/megaphone` |
| Reach up / down | Mouse wheel; controller D-pad up / down (the PA: while it is on) |
| Put away | Backspace; controller B |
| Play a recording | `/megaphone announce <name>` |
| Stop a recording | `/megaphone stop` |

Players can rebind every key above (PA on / off, reach up, reach down and put away, keyboard and controller) under Settings > Key Bindings > FiveM; `Config.keys` sets the defaults. The reach step is remembered per player. A controls hint (Cortex Lib, bottom right) shows the player's own keys for a few seconds after taking the megaphone out or sitting in a PA seat; `Config.legend` sets the default and how long it shows.

### Player settings

Under Cortex settings > Megaphone, each player chooses:

- **Controls**: show the hint when taken out, always, or never.
- **Megaphone tag**: show or hide the overlay at the top right.

The overlay at the top right is one tag: `MEGAPHONE | 80 M` while you hold it, `LIVE` while you talk, with the reach step underneath.

The megaphone goes away by itself when you get in a vehicle, draw a weapon, swim, die or are cuffed. With `Config.requireItem = true`, it also goes away within about three seconds of losing the item or the inventory stopping responding. In the driver or front passenger seat of a PA vehicle, the PA key switches the PA on and off, and it switches off by itself when you leave the seat. Outside a PA seat the key does nothing, so it is free for other uses.

While the megaphone is out or the PA is on, everything you say goes through it, so put it away or switch the PA off to talk normally. The radio comes first: while you talk on the radio your voice is normal, and the megaphone picks up again when you let go. If contact with the server is lost, your voice goes back to normal within about three seconds.

## Configuration

Everything is in `config.lua`:

- `Config.handheld`: range and who may use the megaphone (`access = false` means anyone with the item).
- `Config.vehicle`: PA range, access (jobs with minimum grades, `duty`, an ACE), seats, and models. With `emergencyClass = true` every emergency-class vehicle has a PA, add-on cars included.
- `Config.keys`: default keys for the PA switch, reach up / down and put away, keyboard and controller. There is no talk key: players talk on their own push to talk.
- `Config.loudness`: how loud listeners hear a broadcast (`volume`), how much of the reach plays at full volume (`full`), and the level left at the edge (`edge`).
- `Config.prop`: the megaphone in the hand. `cx_megaphone` is the Cortex megaphone streamed with this resource; `fallback` (the game's `prop_megaphone_01`, or `false`) stands in when it is missing or fails to load. Both use the same `bone`, `offset` and `rotation`.
- `Config.items`, `Config.command`, `Config.requireItem`, `Config.filter` and the animation.
- `Config.adminAce` and `Config.audit`: staff commands and the audit log (see Staff).

### Language

Set `Config.Locale` to `en`, `de`, `es`, `fr`, `it`, `nl`, `pl`, `pt-BR` or `tr`, or switch without editing files with `setr cortex_megaphone_locale de` in `server.cfg`. Notifications, key binding names, the controls hint and the overlay come from `locales/<code>.json` (flat keys, `{placeholders}`); missing keys fall back to English. To add a language, copy `en.json` and translate the values.

Every value is checked at start. A bad one prints one line in the server console naming the key, what it expects and what it uses instead, for example:

```
config.lua: Config.handheld.ranges expected ascending metres up to 200, got a table; using 15, 40, 80
```

Reach steps must be ascending metres up to 200. An access rule that doesn't parse is never treated as open: it falls back to an ACE (`cortex.megaphone.use` for the megaphone, `cortex.megaphone.pa` for the PA) until you fix it.

Jobs and duty apply when qbx_core or qb-core is running. In standalone mode those checks are skipped, so the default vehicle PA needs only a vehicle listed in `Config.vehicle.models` and a supported seat. Add the spawn names of your add-on PA vehicles to that list. To restrict it with an ACE in standalone, set `Config.vehicle.access = { ace = 'cortex.megaphone.pa' }` without a jobs table.

## Recordings

You can add prerecorded announcements. Put licensed `.ogg`, `.mp3` or `.wav` files (up to 30 seconds, 4 MB) in `web/dist/announcements/` and list them:

```lua
Config.announcements = {
    evacuate = { file = 'evacuate.ogg', durationMs = 6000, volume = 0.7 },
}
```

Everyone in range in the same routing bucket hears the clip, and players who walk in late join partway through. While a clip plays, the speaker's live voice is normal; the megaphone or PA picks it up again when the clip ends.

## Notes

- FiveM would play a broadcast no further than each listener's own pma-voice range, faded like ordinary speech. While a megaphone is out or a PA is on, each listener sets that player's volume from the distance between them (`Config.loudness`), so the broadcast plays without direction, like pma-voice's radio. Players muted by pma-voice stay muted, and radio and call volumes are left to pma-voice.
- If you run another script that sets a custom pma-voice range, the megaphone waits until that range is cleared rather than overwriting it. If one takes over while the megaphone is out, the megaphone lets go within a tenth of a second, keeps out of the way until that range is cleared, then picks up again.
- The megaphone and PA don't carry your voice during a pma-voice phone call ("Hang up the phone first." when you take it out during one). A call that starts while it is out puts your voice back to normal until the call ends. Recordings still play, since they don't go through voice chat. pma-voice keeps a caller's voice filter when it is cleared mid-call, so without this the other end of the call would keep hearing the megaphone sound.
- The server can't read a vehicle's class, so with `emergencyClass = true` the emergency class is the client's claim for players with job or ACE access. Default standalone access requires a listed model even if the client claims an emergency class. To require listed models for everyone, set `emergencyClass = false` and list your add-on models in `Config.vehicle.models`.

## Staff

Grant the staff ACE:

```cfg
add_ace group.admin cortex.megaphone.admin allow
```

| Command | What it does |
| --- | --- |
| `megaphone_list` | Who holds a megaphone, whose megaphone or PA is on (reach and seconds), who is playing a recording, and who is muted |
| `megaphone_stop <id> [minutes]` | Ends that player's broadcast or recording and puts the megaphone away. With minutes (1 to 120) they also can't use the megaphone, the PA or recordings for that long, reconnecting included |
| `megaphone_unmute <id>` | Lifts a mute early |

The commands also work from the server console. Replies go to the console or the caller's F8. Mutes last until they run out or the resource restarts.

### Audit log

Recordings played, staff stops and unmutes are logged to the server console. To send them to Discord as well, set a webhook URL:

```cfg
set cortex_megaphone_webhook "https://discord.com/api/webhooks/..."
```

`Config.audit.broadcasts = true` also logs every live megaphone and PA broadcast (who and reach). `Config.audit.console = false` keeps the console quiet and logs to Discord only.

## Exports

Client:

```lua
exports['cortex-megaphone']:toggle()          -- take out or put away
exports['cortex-megaphone']:putAway()          -- put away if out; does nothing otherwise
exports['cortex-megaphone']:isHolding()        -- true while the megaphone is in hand
exports['cortex-megaphone']:isTransmitting()   -- true while your voice is going out through the megaphone or a PA
```

For example, a cuffing script can put the megaphone away first:

```lua
if exports['cortex-megaphone']:isHolding() then exports['cortex-megaphone']:putAway() end
```

Server:

```lua
-- ox_inventory item without a framework (see Install):
-- ['megaphone'] = { label = 'Megaphone', weight = 1200, stack = false, consume = 0,
--     server = { export = 'cortex-megaphone.useItem' } },
exports['cortex-megaphone']:useItem(event, item, inventory)
```

`useItem` is the ox_inventory item callback. It takes the megaphone out for `inventory.id` on the `usingItem` event, after the same access checks as `/megaphone`.

## License

Commercial license, see `LICENSE`. Independent implementation; see `PROVENANCE.md` for the runtime assets and APIs it uses.

## More from Cortex

Cortex Megaphone is free and stays free.

> **Running Cortex Megaphone on a police or RP server?** Complete the patrol stack with [**Cortex LEO Kit**](https://gsdmods.com/scripts/cortex-leo-kit?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=leo-hook) — `MDT`, `PolCam`, `Arges`, `Radar`, `SceneKit`, `Radio`, `Caseboard`, `Whiteboard`, `Binoculars`, `Flashlight` (plus our upcoming 3D Bumper Grappler) in one lifetime purchase on the same free library.

### Standout Paid Scripts

| Script | What it adds |
| --- | --- |
| [**Cortex PolCam**](https://gsdmods.com/scripts/cortex-polcam?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=polcam) | Helicopter FLIR camera with vehicle/ped tracking, thermal/NVG & synced searchlight |
| [**Cortex MDT**](https://gsdmods.com/scripts/cortex-mdt?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=mdt) | Full police CAD/MDT with live PolCam/CCTV feeds (pairs natively with free `ALPR` & `Dispatch`) |
| [**Cortex Arges**](https://gsdmods.com/scripts/cortex-arges?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=arges) | Remote articulated patrol roof spotlights with look-to-aim, car tracking & QR remote |
| [**Cortex Caseboard**](https://gsdmods.com/scripts/cortex-caseboard?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=caseboard) & [**Whiteboard**](https://gsdmods.com/scripts/cortex-whiteboard?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=whiteboard) | Red-string detective corkboards & 28 live drawable boards everyone sees in real time |
| [**Cortex Computer**](https://gsdmods.com/scripts/cortex-computer?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=computer) | Playable in-world desktop computers & synced multi-monitor setups |
| [**New & Full Catalog →**](https://gsdmods.com/scripts?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=catalog) | Zoned Holiday Weather, Synced NYE Fireworks, 3D Police Bumper Grappler, Banking, Vending, HUD & more |

### Save with Bundles (One-Time or All-Access)

- [**Cortex LEO Kit**](https://gsdmods.com/scripts/cortex-leo-kit?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=bundle-leo) — Complete unified police stack in one lifetime purchase.
- [**Cortex Complete**](https://gsdmods.com/scripts/cortex-complete?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=bundle-complete) — 21-script Season 1 lifetime collection, zero subscription.
- [**Cortex Interface Kit**](https://gsdmods.com/scripts/cortex-interface-kit?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=bundle-interface) — HUD, Chat, Spawn, Multicharacter & Loading Screen in one design.
- [**Cortex All-Access**](https://gsdmods.com/scripts/cortex-all-access?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=bundle-all-access) — Every current paid script + every new release on day one (monthly or annual).

### Support, Updates & Seasonal Sales

- **Discord:** [discord.gg/gsdmods](https://discord.gg/gsdmods) — setup help, config presets, release pings & holiday sales
- **Docs:** [gsdmods.com/docs](https://gsdmods.com/docs?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=docs) · **Catalog:** [gsdmods.com/scripts](https://gsdmods.com/scripts?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=footer-store)

### All Free Cortex Scripts

[`cortex-lib`](https://github.com/IEver3st/cortex-lib) · [`cortex-daily`](https://github.com/IEver3st/cortex-daily) · [`cortex-echo`](https://github.com/IEver3st/cortex-echo) · [`cortex-gunsmith`](https://github.com/IEver3st/cortex-gunsmith) · [`cortex-alpr`](https://github.com/IEver3st/cortex-alpr) · [`cortex-thrusters`](https://github.com/IEver3st/cortex-thrusters) · [`cortex-pause`](https://github.com/IEver3st/cortex-pause) · [`cortex-admin`](https://github.com/IEver3st/cortex-admin-releases) · [`cortex-drone`](https://github.com/IEver3st/cortex-drone) · [`cortex-droneraces`](https://github.com/IEver3st/cortex-droneraces) · [`cortex-megaphone`](https://github.com/IEver3st/cortex-megaphone) · [`cortex-newspaper`](https://github.com/IEver3st/cortex-newspaper) · [`cortex-minigames`](https://github.com/IEver3st/cortex-minigames) · [`cortex-atmrobbery`](https://github.com/IEver3st/cortex-atmrobbery) · [`cortex-vendrobbery`](https://github.com/IEver3st/cortex-vendrobbery) · [Cortex Dispatch (Free)](https://gsdmods.com/scripts/cortex-dispatch?utm_source=github&utm_medium=social&utm_campaign=cortex-megaphone&utm_content=free-dispatch)
