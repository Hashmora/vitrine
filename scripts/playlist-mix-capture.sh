#!/bin/bash
# Capture one Mix -> Keep current order attempt on a playlist already open in Spotify.
# No preferences are changed and Apply Smart Reorder is never pressed.
set -euo pipefail
cd "$(dirname "$0")/.."

stamp=$(date +%Y%m%d-%H%M%S)
dir="out/playlist-mix-trace-$stamp"
mkdir -p "$dir"

scripts/phone.py state > "$dir/before-state.json"
if ! rg -q 'FTPViewController|Playlist.*ViewController' "$dir/before-state.json"; then
  echo "Open the target playlist in Spotify first; current screen is not a playlist." >&2
  exit 2
fi
scripts/phone.py find --id ListPlatform.ToolbarActions.MixButton > "$dir/mix-button.json"
scripts/phone.py tree > "$dir/before-tree.txt"

# Native-only Frida hooks. Keep all output, then stop after the UI capture.
frida -U -N com.spotify.client -l scripts/playlist-mix-trace.js > "$dir/frida.log" 2>&1 &
frida_pid=$!
cleanup() { kill "$frida_pid" 2>/dev/null || true; }
trap cleanup EXIT INT TERM
for _ in $(seq 1 50); do
  if rg -q "'event': 'attached'" "$dir/frida.log"; then break; fi
  if ! kill -0 "$frida_pid" 2>/dev/null; then
    cat "$dir/frida.log" >&2
    exit 3
  fi
  sleep 0.2
done
if ! rg -q "'event': 'attached'" "$dir/frida.log"; then
  echo "Frida did not attach; see $dir/frida.log" >&2
  exit 3
fi

scripts/phone.py tap --id ListPlatform.ToolbarActions.MixButton > "$dir/mix-tap.json"
for _ in $(seq 1 60); do
  scripts/phone.py tree > "$dir/after-mix-tree.txt" 2>/dev/null || true
  if rg -q 'Keep current order' "$dir/after-mix-tree.txt"; then
    scripts/phone.py tap --text 'Keep current order' > "$dir/keep-current-order.json"
    break
  fi
  sleep 0.25
done
sleep 1
scripts/phone.py state > "$dir/after-state.json" || true
scripts/phone.py tree > "$dir/after-tree.txt" || true
echo "Capture saved in $dir"
