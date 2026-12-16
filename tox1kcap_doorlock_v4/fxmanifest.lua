fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'tox1kcap_doorlock_v4'
author 'TOX1KCAP'
description 'TOX1KCAP Door Admin V4 - ESX Legacy'
version '4.0.0'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js'
}

shared_scripts {
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    'server/main.lua'
}

dependencies {
    'es_extended'
}
