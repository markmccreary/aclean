#!/usr/bin/env bash
# iPhone Duo screenshots: boots the Duo simulator (Xcode 27.1), fills Photos
# with dated samples, runs DuoShots, saves its screenshots, and logs what the
# simulator offers for folding so the job can learn to fold and unfold.
# Usage: scripts/duo-screenshots.sh <output dir>
set -euo pipefail
OUT="$1"
mkdir -p "$OUT" samples

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devs = json.load(sys.stdin)["devices"]
best = None
for runtime, items in devs.items():
    if "iOS" not in runtime: continue
    for d in items:
        if "Duo" in d["name"]:
            best = d["udid"]
print(best or "")')
[ -n "$UDID" ] || { echo "no iPhone Duo simulator"; xcrun simctl list devices available | grep -i iphone | head -20; exit 1; }
echo "simulator $UDID"
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true

python3 scripts/make_store_samples.py samples
xcrun simctl addmedia "$UDID" samples/*.jpg

rm -rf Duo.xcresult DuoOpen.xcresult
set +e
# Folded: the app runs on the outer display.
xcodebuild test   -project ios/RollCall.xcodeproj -scheme RollCall -configuration Debug   -destination "id=$UDID" -resultBundlePath Duo.xcresult   -only-testing:RollCallUITests/DuoShots/testDuoScreens 2>&1 | tee duo.log | grep -E "error:|warning:|Test Case|TEST" | grep -v appintents
status=${PIPESTATUS[0]}

# "Unfolded": the fold itself can't be scripted (powering a display off
# crashes the simulated SpringBoard), so give the outer display the inner
# display's size instead; the app then gets the wide layout it would have open.
xcrun simctl io "$UDID" screenConfig --display=1 geometry 2007x2853 2>&1 | tail -2
sleep 6
xcrun simctl io "$UDID" screenshot --display=1 "$OUT/display-1-wide.png" 2>&1 | tail -1
TEST_RUNNER_DUO_STATE=open xcodebuild test-without-building   -project ios/RollCall.xcodeproj -scheme RollCall -configuration Debug   -destination "id=$UDID" -resultBundlePath DuoOpen.xcresult   -only-testing:RollCallUITests/DuoShots/testDuoScreens 2>&1 | tee -a duo.log | grep -E "error:|Test Case|TEST"
[ "${PIPESTATUS[0]}" = 0 ] || status=1
set -e

xcrun xcresulttool export attachments --path DuoOpen.xcresult --output-path "$OUT/raw-open" || true
xcrun xcresulttool export attachments --path Duo.xcresult --output-path "$OUT/raw" || true
python3 - "$OUT" <<'PY'
import json, os, shutil, sys
out = sys.argv[1]
for sub in ("raw", "raw-open"):
    raw = os.path.join(out, sub)
    manifest = os.path.join(raw, "manifest.json")
    if not os.path.exists(manifest): continue
    for test in json.load(open(manifest)):
        for a in test.get("attachments", []):
            name = (a.get("suggestedHumanReadableName") or a["exportedFileName"]).split("_")[0]
            shutil.copy(os.path.join(raw, a["exportedFileName"]), os.path.join(out, name + ".png"))
print(sorted(f for f in os.listdir(out) if f.endswith(".png")))
PY
# What each display shows right now, straight from the simulator.
xcrun simctl launch "$UDID" me.mccreary.shopvac >/dev/null 2>&1 || true
sleep 4
for d in 1 3; do xcrun simctl io "$UDID" screenshot --display=$d "$OUT/display-$d.png" 2>&1 | tail -1 || true; done
exit $status
