#!/usr/bin/env bash
# Run this on the Pi's own screen (or over VNC) to sign in to eBird once.
cd "$HOME/bird-frame" && node fetch-lifelist.mjs --login && systemctl --user start bird-frame-update
