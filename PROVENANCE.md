# Provenance

All Lua, TypeScript and Svelte in this resource was written for it. No escrowed or third-party script source was copied. The Cortex megaphone model is original (below). Other prop and animation names reference assets in the licensed GTA V runtime; nothing from them is redistributed.

| Runtime asset / API | Use | Status |
| --- | --- | --- |
| `cx_megaphone` (`stream/megaphone/`) on bone 28422 | Handheld megaphone | Original model, built from code by `props/megaphone/build.py` with the Cortex prop kit; no game geometry or textures in it. Its origin, horn axis and grip rake were measured from `prop_megaphone_01` so the same offsets fit. Hand fit checked offline on `mp_m_freemode_01` in the hold animation; not yet checked in game |
| `prop_megaphone_01` on bone 28422 | Fallback when `cx_megaphone` is missing or won't load | Offsets `0, 0, 0` / rotation `0, 0, 80`, the values community emote menus use with this prop and animation; not yet checked in game for this resource |
| `amb@world_human_mobile_film_shocking@female@base` / `base`, flag 49 | Raised pose while holding | Stock animation. The nicer `molly@megaphone` clips on this server come from a community emote pack and are not shipped |
| pma-voice `overrideProximityRange`, `clearProximityOverride`, `registerCustomSubmix`, player `submix` state bag | Range and filter | Upstream pma-voice API |
| pma-voice `setCallMuted` | Keeps the PA out of phone calls | Only on a patched pma-voice; skipped silently elsewhere. Broadcasts are refused during calls anyway |
| pma-voice `callChannel` state bag, `pma-voice:addPlayerToCall` client event | Refuses broadcasts during calls; restores a caller's call routing if a call began mid-broadcast | Upstream pma-voice state and event |
| Control 249 held with `SetControlNormal` | Keys the microphone | Same method pma-voice's radio uses |

`web/src/cortex.css` is a copy of the canonical `[cortex-test]/cortex-design/tokens.css`. `cortex-display.woff2` is Barlow Condensed (the Barlow Project Authors, SIL OFL 1.1); its licence ships as `web/dist/barlow-condensed-OFL.txt`.

No recordings ship. Operators supply their own licensed clips.
