#!/bin/zsh
# Builds Habiscus and installs it on the iPhone over cable or Wi-Fi. Run it every 6 days: free Apple signing lasts 7.
# Backs up everything in the app first. Usage: ./install.sh [device UDID]
set -e
cd "${0:A:h}"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
[[ -f Local.xcconfig ]] || { echo "Copy Local.example.xcconfig to Local.xcconfig and fill it in first."; exit 1; }
setting() { sed -n "s/^$1 *= *//p" Local.xcconfig | tail -1 | tr -d '[:space:]'; }
ID=$(setting PRODUCT_BUNDLE_IDENTIFIER)
PHONE="${1:-$(setting DEVICE_ID)}"

if ! xcrun devicectl list devices 2>/dev/null | grep -F "$PHONE" | grep -qvi unavailable; then
  echo "Can't reach the iPhone. Plug it in, unlock it, tap Trust, and check Settings > Privacy & Security > Developer Mode is on."
  exit 1
fi

# Over Wi-Fi the first question can go unanswered, so ask up to three times. No answer means no install.
ask() { APPS=$(xcrun devicectl device info apps --device "$PHONE" --bundle-id $ID 2>/dev/null); }
ask || ask || ask || { echo "The iPhone didn't say whether Habiscus is installed, so nothing was backed up or installed. Unlock it and try again."; exit 1; }
if [[ "$APPS" == *$ID* ]]; then
  B="backups/$(date +%Y-%m-%d-%H%M%S)"; mkdir -p "$B"
  echo "Backing up to $B"
  xcrun devicectl device copy from --device "$PHONE" --domain-type appDataContainer --domain-identifier $ID \
    --source Documents --destination "$B" >/dev/null || { echo "Backup failed, so nothing was installed."; exit 1; }
else
  echo "Habiscus isn't on this iPhone yet, so there is nothing to back up."
fi

# Set aside the app's and the widgets' cached signing profiles so Xcode issues a fresh one with a full 7 days.
for p in ~/Library/Developer/Xcode/UserData/Provisioning\ Profiles/*.mobileprovision(N); do
  if security cms -D -i "$p" 2>/dev/null | grep -qE "\.$ID(\.widgets)?<"; then mkdir -p build/old-profiles; mv "$p" build/old-profiles/; fi
done

# Release builds leave out your personal.json, so it can't end up in one you share. This one is for your own iPhone, so it keeps it.
echo "Building"
xcodebuild -project Habiscus.xcodeproj -scheme Habiscus -configuration Release -destination "id=$PHONE" \
  -derivedDataPath build/device -allowProvisioningUpdates -allowProvisioningDeviceRegistration -quiet EXCLUDED_SOURCE_FILE_NAMES= build
xcrun devicectl device install app --device "$PHONE" build/device/Build/Products/Release-iphoneos/Habiscus.app
echo "Installed. First time only: on the iPhone, Settings > General > VPN & Device Management > trust your Apple ID."
