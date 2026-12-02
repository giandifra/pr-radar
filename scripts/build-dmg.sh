#!/usr/bin/env bash
set -euo pipefail

APP_NAME="PRRadar"
DIST_DIR="dist"
APP_BUNDLE="${DIST_DIR}/${APP_NAME}.app"
DMG_STAGING="${DIST_DIR}/dmg_staging"
DMG_FILENAME="${1:-${APP_NAME}.dmg}"
DMG_PATH="${DIST_DIR}/${DMG_FILENAME}"

if [ ! -d "${APP_BUNDLE}" ]; then
    echo "${APP_BUNDLE} not found, building app first..."
    bash scripts/build-app.sh
fi

echo "Preparing DMG staging folder..."
rm -rf "${DMG_STAGING}" "${DMG_PATH}"
mkdir -p "${DMG_STAGING}"

cp -R "${APP_BUNDLE}" "${DMG_STAGING}/"
ln -s /Applications "${DMG_STAGING}/Applications"

if [ -f "README.md" ]; then
    cp "README.md" "${DMG_STAGING}/README.md"
fi

echo "Creating ${DMG_PATH}..."
hdiutil create \
    -volname "${APP_NAME}" \
    -srcfolder "${DMG_STAGING}" \
    -ov \
    -format UDZO \
    "${DMG_PATH}"

rm -rf "${DMG_STAGING}"
echo "Done! Created ${DMG_PATH}"
