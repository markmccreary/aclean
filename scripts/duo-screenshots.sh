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
echo "--- fold-related simctl commands:"
xcrun simctl help 2>&1 | grep -i -E "fold|posture|hinge|display|screen" || true
xcrun simctl io help 2>&1 | grep -i -E "fold|posture|hinge|display" || true
xcrun simctl help io 2>&1 | sed -n "/screenConfig/,/^$/p" | head -40 || true
echo "---"
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
echo "--- io help (screenConfig part):"; xcrun simctl help io 2>&1 | sed -n '/screenConfig \[/,$p' | head -80 || true
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true

python3 scripts/make_store_samples.py samples
xcrun simctl addmedia "$UDID" samples/*.jpg

rm -rf Duo.xcresult
set +e
xcodebuild test \
  -project ios/RollCall.xcodeproj -scheme RollCall -configuration Debug \
  -destination "id=$UDID" -resultBundlePath Duo.xcresult \
  -only-testing:RollCallUITests/DuoShots/testDuoScreens 2>&1 | tee duo.log | grep -E "error:|warning:|Test Case|TEST" | grep -v appintents
status=${PIPESTATUS[0]}
set -e

xcrun xcresulttool export attachments --path Duo.xcresult --output-path "$OUT/raw" || true
python3 - "$OUT" <<'PY'
import json, os, shutil, sys
out = sys.argv[1]
raw = os.path.join(out, "raw")
manifest = os.path.join(raw, "manifest.json")
if os.path.exists(manifest):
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
