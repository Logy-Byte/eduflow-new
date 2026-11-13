#!/usr/bin/env bash
#
# Sends an EduFlow Flutter Android APK file to a Telegram chat or channel.
# Requires TELEGRAM_BOT_TOKEN and TELEGRAM_CHAT_ID (or TELEGRAM_CHANNEL_ID).
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FLUTTER_DIR="$(dirname "$SCRIPT_DIR")"

BOT_TOKEN="${TELEGRAM_BOT_TOKEN:-}"
CHAT_ID="${TELEGRAM_CHAT_ID:-${TELEGRAM_CHANNEL_ID:-}}"

if [ -z "$BOT_TOKEN" ] || [ -z "$CHAT_ID" ]; then
    echo "ERROR: TELEGRAM_BOT_TOKEN and TELEGRAM_CHAT_ID (or TELEGRAM_CHANNEL_ID) must be set." >&2
    exit 1
fi

APK_PATH="${1:-}"

if [ -z "$APK_PATH" ]; then
    SEARCH_DIR="$FLUTTER_DIR/build/app/outputs/flutter-apk"
    if [ -d "$SEARCH_DIR" ]; then
        APK_PATH=$(find "$SEARCH_DIR" -type f -name "*arm64-v8a*.apk" | head -n 1)
        if [ -z "$APK_PATH" ]; then
            APK_PATH=$(find "$SEARCH_DIR" -type f -name "*release*.apk" | head -n 1)
        fi
    fi
fi

if [ -z "$APK_PATH" ] || [ ! -f "$APK_PATH" ]; then
    echo "ERROR: No APK found. Build with: cd frontend_flutter && flutter build apk --release --split-per-abi" >&2
    exit 1
fi

APK_SIZE=$(du -h "$APK_PATH" | cut -f1)
TIMESTAMP=$(date -u +'%Y-%m-%d %H:%M:%S UTC')

CAPTION=$(printf "%s\n" \
  "🎓 <b>EduFlow — School & University OS</b>" \
  "📦 <b>File Size:</b> ${APK_SIZE}" \
  "🕒 <b>Sent At:</b> ${TIMESTAMP}" \
  "✅ <b>Status:</b> Local Build Dispatched")

echo "Sending $APK_PATH ($APK_SIZE) to Telegram chat $CHAT_ID..."

curl -s -X POST "https://api.telegram.org/bot${BOT_TOKEN}/sendDocument" \
    -F "chat_id=${CHAT_ID}" \
    -F "document=@${APK_PATH}" \
    -F "parse_mode=HTML" \
    -F "caption=${CAPTION}"

echo -e "\nDispatched successfully!"
