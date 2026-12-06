#!/usr/bin/env bash
# App Store screenshots: boots the 6.9-inch iPhone simulator, fills Photos
# with drawn sample pictures, runs StoreShots and saves its screenshots.
# Usage: scripts/store-screenshots.sh <output dir>
set -euo pipefail
OUT="$1"
mkdir -p "$OUT" store-samples

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devs = json.load(sys.stdin)["devices"]
best = None
for runtime, items in devs.items():
    if "iOS" not in runtime: continue
    for d in items:
        if d["name"].startswith("iPhone") and "Pro Max" in d["name"]:
            best = d["udid"]
print(best or "")')
[ -n "$UDID" ] || { echo "no Pro Max simulator"; exit 1; }
echo "simulator $UDID"
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3

python3 scripts/make_store_samples.py store-samples
xcrun simctl addmedia "$UDID" store-samples/*.jpg

rm -rf Store.xcresult
set +e
xcodebuild test \
  -project ios/RollCall.xcodeproj -scheme RollCall -configuration Debug \
  -destination "id=$UDID" -resultBundlePath Store.xcresult \
  -only-testing:RollCallUITests/StoreShots/testStoreShots 2>&1 | tee store.log | grep -E "error:|Test Case|TEST"
status=${PIPESTATUS[0]}
set -e

xcrun xcresulttool export attachments --path Store.xcresult --output-path "$OUT/raw" || true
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
exit $status
