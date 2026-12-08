#!/usr/bin/env bash
# Configure only the selected simulator's hardware-keyboard connection.
# Quit the Simulator UI before changing its preferences; no app or device data is erased.
set -euo pipefail
UDID="${1:?usage: scripts/sim-keyboard.sh UDID [software|hardware]}"
MODE="${2:-software}"
case "$MODE" in software|hardware) ;; *) echo 'Expected software or hardware' >&2; exit 2;; esac
if pgrep -x Simulator >/dev/null 2>&1; then
  echo 'Quit Simulator (Cmd-Q), then run this command again. No simulator data is erased.' >&2
  exit 1
fi
xcrun simctl list devices -j | python3 -c 'import json,sys; u=sys.argv[1]; assert any(d["udid"]==u for a in json.load(sys.stdin)["devices"].values() for d in a), "Unknown simulator UUID"' "$UDID"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
if ! defaults export com.apple.iphonesimulator "$TMP/prefs.plist" 2>/dev/null; then
  python3 -c 'import plistlib,sys; plistlib.dump({},open(sys.argv[1],"wb"))' "$TMP/prefs.plist"
fi
python3 - "$TMP/prefs.plist" "$UDID" "$MODE" <<'PY'
import plistlib, sys
from pathlib import Path
p=Path(sys.argv[1]); prefs=plistlib.loads(p.read_bytes())
prefs.setdefault('DevicePreferences',{}).setdefault(sys.argv[2],{})['ConnectHardwareKeyboard']=sys.argv[3]=='hardware'
p.write_bytes(plistlib.dumps(prefs,fmt=plistlib.FMT_BINARY))
PY
defaults import com.apple.iphonesimulator "$TMP/prefs.plist"
echo "Simulator $UDID: $MODE keyboard preference saved. Reopen Simulator and focus a text field."
echo 'If the runtime still hides the keyboard, check I/O > Keyboard > Connect Hardware Keyboard and Toggle Software Keyboard (Cmd-K).'
