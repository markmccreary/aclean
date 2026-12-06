#!/usr/bin/env bash
# Boots an iPhone simulator, fills Photos with dated sample pictures, runs the
# UI walk-through (TourTests), and saves its screenshots. CI runs this, since
# there's no Mac here.
# Usage: scripts/sim-screenshots.sh <output dir>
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
        if d["name"].startswith("iPhone") and "Pro" in d["name"] and "Max" not in d["name"]:
            best = d["udid"]
print(best or "")')
[ -n "$UDID" ] || { echo "no iPhone simulator"; exit 1; }
echo "simulator $UDID"
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3

python3 scripts/make_samples.py samples
xcrun simctl addmedia "$UDID" samples/*.jpg

rm -rf Tour.xcresult Motion.xcresult
set +e
xcodebuild test \
  -project ios/RollCall.xcodeproj -scheme RollCall -configuration Debug \
  -destination "id=$UDID" -resultBundlePath Tour.xcresult \
  -only-testing:RollCallUITests/TourTests/testTour 2>&1 | tee test.log | grep -E "error:|warning:|Test Case|passed|failed|TEST" | grep -v appintents
status=${PIPESTATUS[0]}

# The swipes again on video, to check the motion frame by frame.
xcrun simctl io "$UDID" recordVideo --codec h264 --force "$OUT/motion.mp4" &
rec=$!
sleep 2
xcodebuild test-without-building \
  -project ios/RollCall.xcodeproj -scheme RollCall -configuration Debug \
  -destination "id=$UDID" -resultBundlePath Motion.xcresult \
  -only-testing:RollCallUITests/TourTests/testZMotion 2>&1 | tee -a test.log | grep -E "error:|Test Case|TEST"
[ "${PIPESTATUS[0]}" = 0 ] || status=1
kill -INT "$rec"; wait "$rec" 2>/dev/null
ls -la "$OUT/motion.mp4" || true
set -e

xcrun xcresulttool export attachments --path Tour.xcresult --output-path "$OUT/raw" || true
python3 - "$OUT" <<'PY'
import json, os, shutil, sys
out = sys.argv[1]
raw = os.path.join(out, "raw")
manifest = os.path.join(raw, "manifest.json")
if os.path.exists(manifest):
    for test in json.load(open(manifest)):
        for a in test.get("attachments", []):
            name = a.get("suggestedHumanReadableName") or a["exportedFileName"]
            name = name.split("_")[0] if name[:2].isdigit() else name
            shutil.copy(os.path.join(raw, a["exportedFileName"]), os.path.join(out, name if name.endswith(".png") else name + ".png"))
print(sorted(f for f in os.listdir(out) if f.endswith(".png")))
PY
exit $status
