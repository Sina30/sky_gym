fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'sky_gym'
author 'Sky'
description 'Gym-System im GTA-VI-Stil – eigene Props, Skills, Mitgliedschaft, Ausdauer, Ingame-Platzierung'
version '1.0.0'

this_is_a_map 'yes'

dependencies {
    'es_extended',
    'ox_lib',
    'oxmysql',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'config_map.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

client_scripts {
    'client/main.lua',
    'client/placement.lua',
    'client/test_spawn.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'stream/sky_gym_props.ytyp',
}

data_file 'DLC_ITYP_REQUEST' 'stream/sky_gym_props.ytyp'
