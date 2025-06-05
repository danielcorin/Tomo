#!/bin/bash

create-dmg \
  --volname "Tomo" \
  --window-pos 200 120 \
  --window-size 800 400 \
  --icon-size 100 \
  --icon "Tomo.app" 200 190 \
  --hide-extension "Tomo.app" \
  --app-drop-link 600 185 \
  "Tomo.dmg" ~/Desktop/Tomo/Tomo.app
