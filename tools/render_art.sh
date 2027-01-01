#!/bin/zsh
# Re-renders the creatures, hillside and app icon. build/cast.png shows all the creatures.
# One part: tools/render_art.sh 1 creatures|hill|icons
# Quick draft: tools/render_art.sh 0.1 creatures (drafts don't change the app)
set -e
cd "${0:h}/.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
mkdir -p build
xcrun swiftc -O -swift-version 5 -parse-as-library -o build/art tools/render_art.swift
build/art "$@"
