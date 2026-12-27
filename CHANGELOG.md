# Changelog

## 1.3.0 (2026-12-27)

### Added
- `install/` folder with ready-made item entries: `install/ox_inventory_items.lua` for `ox_inventory` and `install/qb_items.lua` for QBCore's own inventory.

### Fixed
- On `ox_inventory`, taking out the megaphone with the command or key while holding a gun no longer puts it away about a third of a second later with no message. The script now puts the gun away through `ox_inventory` first so the megaphone stays out, with ammo unchanged. Drawing a gun while holding the megaphone still puts the megaphone away.
- Updated the `ox_inventory` item entry with `allowArmed = true` so players can use the megaphone item while holding a gun.
- Fixed the older `ox_inventory` item entry that had `consume = 0` on its own, which did nothing when used from the inventory on Qbox.

To update, replace the `cortex-megaphone` folder, keep your existing `config.lua` (there are no config changes), and restart the server. If you use the megaphone as an `ox_inventory` item, replace only the `megaphone` entry in `ox_inventory/data/items.lua` with the one from `install/ox_inventory_items.lua` (never overwrite the whole file) before restarting. Servers that only use the command or key do not need that step. Players coming from 1.1.0 still need to fully close and reopen FiveM once because of the old audio slots. Players coming from 1.2.0 do not.

## 1.2.0 (2026-12-24)

### Fixed
- Fixed an issue in 1.1.0 that could cause all game audio to cut in and out or turn into a constant buzz, even when nobody was using a megaphone.
- The megaphone now uses one audio mixer slot instead of four. Each model keeps its own voice filter. If two different models are used at the same time, both use the filter of the one that started last.
- Restarting the resource no longer sets up the same voice filter twice.

### Changed
- Replaced the rope on the shoulder megaphone and long range hailer with a thin rubber cable that plugs into the megaphone's socket and the bottom of the fist mic.
- The cable now moves with the player instead of trailing behind.

Replace the `cortex-megaphone` folder, keep your 1.1.0 `config.lua`, restart the server and have all players fully close and reopen FiveM.

## 1.1.0 (2026-12-23)

### Added
- Five megaphones instead of one: pistol grip, compact, shoulder, long range hailer and cheer cone, in 20 finishes. Each has its own model, reach and voice filter. The Cortex model from 1.0 is now the pistol grip's Cortex finish.
- A picker for model and finish (`]`, controller D-pad left) that previews in your hand. Your choice is remembered and other players see it.
- Animations for every model on both freemode bodies: draw, carry, raise, talk, lower and stow. The shoulder megaphone and the hailer put a corded fist mic in the other hand.
- Hold left mouse for the siren.
- Spoken police callouts from the picker. Three of them clear ambient pedestrians in front of the horn.
- Directional sound: louder in front of the horn than behind it, for megaphones and the vehicle PA. `Config.directional = false` turns it off.
- `Config.models` sets reach, access, filter, sound direction and an optional item per model. New exports `getModel`, `setModel` and `callout`.

### Changed
- The megaphone stays at your side until you talk. Set `Config.raise = 'always'`, or the player setting, to hold it up the whole time.
- Players start with the classic white finish. Set `Config.defaultModel = 'patrol:cortex'` to keep the 1.0 look.
- Clarified when the control hints appear and what the voice and range indicators show for a handheld megaphone or vehicle PA.

Existing `config.lua` files keep working: missing keys use the defaults above. `Config.handheld.access` covers all five models, and without a `Config.models` section no model reaches past your furthest `Config.handheld.ranges` step. The siren is on for everyone who can use a megaphone; `Config.siren = false` turns it off.

### Fixed
- Restarting the resource while someone holds a megaphone no longer risks a game crash: every client puts it away before the models unload.

## 1.0.0

First release.

- Handheld megaphone from the `megaphone` item or `/megaphone`, reaching 15 / 40 / 80 m. Vehicle PA from the driver and front passenger seats of emergency vehicles, add-on cars included, reaching 30 / 80 / 160 m. Steps are editable in `Config.handheld.ranges` and `Config.vehicle.ranges`, up to 200 m.
- No talk key: while the megaphone is out, your normal push to talk (or voice activity) goes through it. The vehicle PA switches on and off with its own key (`[`, controller D-pad right, or `/megaphone` in a PA seat) and goes off when you leave the seat.
- The radio, phone calls and recordings take over while they last, and the megaphone picks up again after. A call that starts mid-broadcast ends it, so the caller never keeps the megaphone filter.
- Reach steps on the mouse wheel or D-pad, remembered per player.
- Listeners set a broadcaster's volume from the distance between them: full volume through the inner half of the reach step, a fade to a quarter at the edge, silent past it. `Config.loudness` sets the volume and fade. pma-voice mutes, radio and call volumes are left alone.
- Band-pass filter for listeners on pma-voice native audio with the `registerCustomSubmix` export. Older pma-voice versions keep full-range speech and print one compatibility notice.
- The Cortex megaphone model in your hand and on other players' (ink body, paper horn, mint ring and trigger), streamed with the resource. The game's megaphone stands in if it is missing or fails to load (`Config.prop.fallback`).
- Every key is rebindable on keyboard and controller, with defaults in `Config.keys`. The controls hint shows each player's own keys.
- Player settings under Cortex settings > Megaphone: when the controls hint shows, and whether the megaphone tag is drawn.
- 9 languages (`Config.Locale` or the `cortex_megaphone_locale` convar): notifications, key binding names, the controls hint and the overlay.
- `Config.requireItem` requires the item when Qbox or QBCore is installed and not otherwise. Replace it with `true` or `false` to override.
- Runs standalone (ACE) or with qbx_core / qb-core jobs and duty; ox_inventory or qb-core item checks. Access rules that don't parse fall back to an ACE instead of opening up.
- The item is rechecked while talking. An inventory that stops answering puts the megaphone away instead of leaving it usable.
- A broadcast ends about 3 s after the server loses contact with the speaker. A script that takes over the voice range mid-broadcast keeps it: the broadcast ends instead of overwriting it.
- Cancelled or failed take-outs, script errors and restarts clear the prop, for you and for other players.
- Staff commands `megaphone_list`, `megaphone_stop <id> [minutes]` and `megaphone_unmute <id>` (ACE `cortex.megaphone.admin` or the console). A mute follows the license through reconnects.
- Audit log of recordings played and staff actions to the console, and to Discord with the `cortex_megaphone_webhook` convar. `Config.audit.broadcasts` also logs live broadcasts.
- Full config check at start: one line per bad key naming it, what it expects and the fallback.
- Optional prerecorded announcements to everyone in range, with the overlay shown for handheld and PA recordings.
