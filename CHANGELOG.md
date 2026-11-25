# Changelog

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
