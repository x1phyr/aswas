#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd -P)"
OUTPUT_DIR="${1:-${PROJECT_DIR}/build/Release}"
SIGNING_IDENTITY="${ASWAS_SIGNING_IDENTITY:--}"
APP_NAME="aswas.app"
FINAL_APP="${OUTPUT_DIR}/${APP_NAME}"

if [[ "$SIGNING_IDENTITY" == "-" ]]; then
    timestamp=--timestamp=none
else
    # Select a valid Developer ID by its full label or fingerprint. Never
    # fall back to ad hoc when an explicit signing identity is unavailable.
    SIGNING_IDENTITY="$(security find-identity -v -p codesigning | awk '
        /"Developer ID Application: / {
            label = $0
            sub(/^[^"]*"/, "", label)
            sub(/"$/, "", label)
            id = ENVIRON["ASWAS_SIGNING_IDENTITY"]
            if (label == id || $2 == toupper(id)) { hash = $2; matches++ }
        }
        END { if (matches == 1) print hash }
    ')"
    if [[ -z "$SIGNING_IDENTITY" ]]; then
        echo "Select one valid Developer ID Application identity in the local keychain." >&2
        exit 1
    fi
    timestamp=--timestamp
fi

# Stage outside synced folders. File providers can attach Finder metadata
# between cleaning the bundle and signing it.
STAGING_DIR="$(mktemp -d "${TMPDIR:-/private/tmp}/aswas-stage.XXXXXX")"
trap 'rm -rf "$STAGING_DIR"' EXIT
STAGED_APP="${STAGING_DIR}/${APP_NAME}"
RESOURCES="${STAGED_APP}/Contents/Resources"
BINARY="${STAGED_APP}/Contents/MacOS/aswas"

build_args=(--package-path "$PROJECT_DIR" --scratch-path "$STAGING_DIR/build" -c release)
swift build "${build_args[@]}" --product aswas \
    -Xswiftc -file-prefix-map -Xswiftc "$PROJECT_DIR=." \
    -Xswiftc -DASWAS_APP_BUNDLE -Xlinker -dead_strip
BIN_PATH="$(swift build "${build_args[@]}" --show-bin-path)"

mkdir -p "${STAGED_APP}/Contents/MacOS" "$RESOURCES/Scripts" "$RESOURCES/Notices"
# Release builds can still contain absolute object file paths in Mach-O
# debug and local symbols. Only strip the packaged copy, before signing.
xcrun strip -S -x -no_code_signature_warning -o "$BINARY" "$BIN_PATH/aswas"
chmod 755 "$BINARY"
cp "$PROJECT_DIR/Configuration/Info.plist" "${STAGED_APP}/Contents/Info.plist"
printf 'APPL????' > "${STAGED_APP}/Contents/PkgInfo"
cp "$PROJECT_DIR/LICENSE" "$RESOURCES/LICENSE.txt"
cp "$PROJECT_DIR/Notices/MIT.txt" "$RESOURCES/Notices/"
cp "${PROJECT_DIR}/Sources/AswasCore/Resources/Scripts/"*.applescript "$RESOURCES/Scripts/"
for localization in en zh-Hans; do
    cp -R "${PROJECT_DIR}/Sources/AswasCore/Resources/${localization}.lproj" "$RESOURCES/"
done
xcrun actool "${PROJECT_DIR}/Assets/AppIcon/AppIcon.xcassets" \
    --compile "$RESOURCES" \
    --platform macosx \
    --minimum-deployment-target 14.0 \
    --app-icon AppIcon \
    --output-partial-info-plist "${STAGING_DIR}/asset-info.plist"
dot_clean -m "$STAGED_APP"
xattr -cr "$STAGED_APP"
chmod -R a+rX "$STAGED_APP"
plutil -lint "$STAGED_APP/Contents/Info.plist"
python3 "$SCRIPT_DIR/check-privacy.py" "$STAGED_APP"

codesign --force --options runtime "$timestamp" \
    --entitlements "$PROJECT_DIR/Configuration/aswas.entitlements" \
    --sign "$SIGNING_IDENTITY" "$STAGED_APP"
codesign --verify --deep --strict "$STAGED_APP"
if [[ "$SIGNING_IDENTITY" != "-" ]]; then
    signature="$(codesign --display --verbose=4 "$STAGED_APP" 2>&1)"
    if ! grep -q '^Authority=Developer ID Application:' <<< "$signature" ||
       ! grep -q '^Timestamp=' <<< "$signature"; then
        echo "Missing Developer ID signature or secure timestamp." >&2
        exit 1
    fi
fi

mkdir -p "$OUTPUT_DIR"
if [[ -e "$FINAL_APP" ]]; then
    mv "$FINAL_APP" "$FINAL_APP.previous-$(date +%Y%m%d%H%M%S)-$$"
fi
mv "$STAGED_APP" "$FINAL_APP"
xattr -cr "$FINAL_APP"
codesign --verify --deep --strict "$FINAL_APP"
echo "Built $FINAL_APP"
