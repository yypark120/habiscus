#!/bin/zsh
# Re-renders the creatures, hillside and app icon. build/cast.png shows all the creatures.
# One part: tools/render_art.sh 1 creatures|eyes|hill|icons
# Some times of day: tools/render_art.sh 1 all 2,3 (0 midday, 1 night, 2 morning, 3 evening)
# One creature: tools/render_art.sh 1 creatures 0,1,2,3 outdoor
# Quick draft: tools/render_art.sh 0.1 creatures (drafts don't change the app)
set -e
cd "${0:h}/.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
mkdir -p build
xcrun swiftc -O -swift-version 5 -parse-as-library -o build/art tools/render_art.swift
build/art "$@"
