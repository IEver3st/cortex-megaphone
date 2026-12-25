# Provenance

All Lua, TypeScript and Svelte in this resource was written for it. No escrowed or third-party script source was copied. The megaphone models and their animations are original (below). Other prop and animation names reference assets in the licensed GTA V runtime; nothing from them is redistributed.

| Runtime asset / API | Use | Status |
| --- | --- | --- |
| `cx_megaphone*` (`stream/megaphone/`) | Five megaphones in 20 finishes and the fist mic | Original models, built from code by `props/megaphone/build.py` and `art.py` with the Cortex prop kit; no game geometry or textures in them. Proportions and controls were studied from photos and datasheets of real pistol-grip, shoulder and long range hailers. The makers' names, logos and photos are not in the files; every label is ours |
| `cx_megaphone@m_*`, `cx_megaphone@f_*` (`stream/megaphone/`) | Draw, carry, raise, talk, lower and stow for each model on both freemode bodies | Original clips, authored by `props/megaphone/anim/clips.mjs` with the Cortex hand kit and attached to bones 57005 (right hand) and 18905 (left hand) with the fits in `client/clips.lua` |
| `PlayPedAmbientSpeechWithVoiceNative` with the `*_MEGAPHONE` lines | Police callouts | The game's own speech, played from the player's installed game; no audio ships |
| `VEHICLES_HORNS_SIREN_1`, `VEHICLES_HORNS_SIREN_2`, `VEHICLES_HORNS_POLICE_WARNING`, `SIRENS_AIRHORN` | Megaphone siren | The game's own sounds |
| `cx_megaphone_cable`, `cx_megaphone_cable_end` (`stream/megaphone/`) | Cable to the fist mic | Original model, written from code by `props/cable/cable.py` and textured from the fist mic |
| `prop_megaphone_01` on bone 28422 | Fallback when `cx_megaphone` is missing or won't load | Offsets `0, 0, 0` / rotation `0, 0, 80`, the values community emote menus use with this prop and animation; not yet checked in game for this resource |
| `amb@world_human_mobile_film_shocking@female@base` / `base`, flag 49 | Fallback pose when our clips are missing, or when `Config.prop.model` or `Config.anim` is customised | Stock animation. The nicer `molly@megaphone` clips on this server come from a community emote pack and are not shipped |
| pma-voice `overrideProximityRange`, `clearProximityOverride`, `registerCustomSubmix`, player `submix` state bag | Range and filter | Upstream pma-voice API |
| pma-voice `setCallMuted` | Keeps the PA out of phone calls | Only on a patched pma-voice; skipped silently elsewhere. Broadcasts are refused during calls anyway |
| pma-voice `callChannel` state bag, `pma-voice:addPlayerToCall` client event | Refuses broadcasts during calls; restores a caller's call routing if a call began mid-broadcast | Upstream pma-voice state and event |
| Control 249 held with `SetControlNormal` | Keys the microphone | Same method pma-voice's radio uses |

`web/src/cortex.css` is a copy of the canonical `[cortex-test]/cortex-design/tokens.css`. `cortex-display.woff2` is Barlow Condensed (the Barlow Project Authors, SIL OFL 1.1); its licence ships as `web/dist/barlow-condensed-OFL.txt`.

Lettering on the megaphones is baked from Barlow Condensed, Saira Stencil One, Graduate, Anton, Lobster Two and Black Ops One (SIL OFL 1.1) and Permanent Marker (Apache License 2.0). The font files stay in `props/megaphone/fonts/` and do not ship.

No recordings ship. Operators supply their own licensed clips.
