fx_version 'cerulean'
game 'gta5'
lua54 'yes'
use_experimental_fxv2_oal 'yes'

name 'cortex-megaphone'
author 'GSDMODS/CORTEX'
description 'Handheld megaphone and vehicle PA for pma-voice'
version '1.3.0'

dependencies { 'cortex-lib', '/onesync', 'pma-voice' }

shared_scripts { '@cortex-lib/init.lua', 'config.lua', 'shared/locale.lua', 'shared/domain.lua', 'shared/models.lua', 'shared/validate.lua' }
client_scripts { '@cortex-lib/presentation-client.lua', 'client/voice.lua', 'client/clips.lua', 'client/cord.lua', 'client/rig.lua', 'client/main.lua', 'client/remote.lua', 'client/hearing.lua', 'client/announcements.lua', 'client/effects.lua', 'client/menu.lua' }
server_scripts { 'server/audit.lua', 'server/main.lua', 'server/announcements.lua', 'server/effects.lua', 'server/admin.lua' }

ui_page 'web/dist/index.html'
files { 'web/dist/index.html', 'web/dist/assets/*', 'web/dist/barlow-condensed-OFL.txt', 'web/dist/announcements/*', 'locales/*.json', 'stream/megaphone/cx_megaphone.ytyp' }

-- Registers the Cortex megaphone (stream/megaphone/, built by props/megaphone/build.py).
data_file 'DLC_ITYP_REQUEST' 'stream/megaphone/cx_megaphone.ytyp'

escrow_ignore { 'config.lua', 'locales/*.json', 'shared/locale.lua', 'install/*.lua' }
