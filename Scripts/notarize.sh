#!/bin/bash
# Explicit Developer ID distribution. Only this command uploads to Apple.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
OUTPUT_DIR="${1:-$SCRIPT_DIR/../build/Distribution}"
PROFILE="${ASWAS_NOTARY_PROFILE:-ASWAS_NOTARY}"

if [[ -z "${ASWAS_SIGNING_IDENTITY:-}" || "$ASWAS_SIGNING_IDENTITY" == "-" ]]; then
    echo "Set ASWAS_SIGNING_IDENTITY to a Developer ID Application identity. No upload performed." >&2
    exit 1
fi

STAGE="$(mktemp -d "${TMPDIR:-/private/tmp}/aswas-notary.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/aswas.app"
"$SCRIPT_DIR/build-app.sh" "$STAGE"

# Keep the signed files and executable bits, but omit local UID/GID fields
# and macOS extended attributes from both archives.
archive_app() {
    (cd "$STAGE" && /usr/bin/zip -q -X -r "$1" aswas.app)
}

# ZIP files cannot carry a stapled ticket themselves. Only send the first
# archive to Apple, then make a new one from the ticketed app for distribution.
archive_app submission.zip
python3 "$SCRIPT_DIR/check-privacy.py" "$STAGE/submission.zip"
response="$STAGE/notary.plist"
if ! xcrun notarytool submit "$STAGE/submission.zip" --keychain-profile "$PROFILE" \
        --wait --no-progress --output-format plist > "$response" ||
   [[ "$(plutil -extract status raw -o - "$response" 2>/dev/null)" != "Accepted" ]]; then
    submission_id="$(plutil -extract id raw -o - "$response" 2>/dev/null || true)"
    echo "Notarization did not succeed. No new release was published." >&2
    if [[ -n "$submission_id" ]]; then
        echo "Check notarytool info or log for submission $submission_id." >&2
    fi
    exit 1
fi

xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
archive_app aswas.zip
python3 "$SCRIPT_DIR/check-privacy.py" "$STAGE/aswas.zip"
ditto -x -k "$STAGE/aswas.zip" "$STAGE/check"
CHECK_APP="$STAGE/check/aswas.app"
codesign --verify --deep --strict "$CHECK_APP"
xcrun stapler validate "$CHECK_APP"
spctl --assess --type execute "$CHECK_APP"

mkdir -p "$OUTPUT_DIR"
mv -f "$STAGE/aswas.zip" "$OUTPUT_DIR/aswas.zip"
echo "Notarized and verified $OUTPUT_DIR/aswas.zip"
