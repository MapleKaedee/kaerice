#!/bin/sh
# Capture and annotate in Satty: Enter saves to ~/Pictures/Screenshots and copies, Ctrl+C copies, Esc discards.
# Usage: screenshot.sh region|screen|window
mode=${1:-region}
dir="$HOME/Pictures/Screenshots"

case $mode in
    region) geom=$(slurp) || exit 0 ;; # Esc in slurp: no screenshot
    window) case $XDG_CURRENT_DESKTOP in
        mango* | *:mango*) geom=$(mmsg get focusing-client | jq -r '"\(.x),\(.y) \(.width)x\(.height)"') ;;
        *) geom= ;; # another compositor: the whole output
    esac ;;
    *) geom= ;;
esac

mkdir -p "$dir"
# --copy-command: Satty's own clipboard is gone once it exits. --floating-hack: Mango tiles it otherwise.
# Enter saves before it copies: the early exit after a copy skips every action after it.
if [ -n "$geom" ]; then grim -g "$geom" -; else grim -; fi |
    satty -f - --resize --floating-hack --output-filename "$dir/$(date +%Y-%m-%d_%H-%M-%S).png" --copy-command wl-copy \
        --actions-on-enter save-to-file,save-to-clipboard,exit --actions-on-escape exit --early-exit copy
