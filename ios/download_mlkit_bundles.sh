#!/usr/bin/env bash
# Downloads the ML Kit Latin OCR resource bundle required by
# google_mlkit_text_recognition on iOS. Run from the project root:
#   bash ios/download_mlkit_bundles.sh
set -euo pipefail

VERSION="9.0.2"
URL="https://github.com/d-date/google-mlkit-swiftpm/releases/download/v${VERSION}/LatinOCRResources.bundle.zip"
DEST="ios/Runner"

echo "Downloading LatinOCRResources.bundle v${VERSION}..."
curl -L -o /tmp/LatinOCRResources.bundle.zip "$URL"
rm -rf "$DEST/LatinOCRResources.bundle"
unzip -q /tmp/LatinOCRResources.bundle.zip -d "$DEST"
rm -f /tmp/LatinOCRResources.bundle.zip

echo "Done. Open ios/Runner.xcworkspace in Xcode and add"
echo "  ios/Runner/LatinOCRResources.bundle"
echo "to the Runner target's 'Copy Bundle Resources' build phase."
