#!/data/data/com.termux/files/usr/bin/bash
# Extract the outer VPN.lat.zip archive without loading its contents into memory.
set -euo pipefail

ARCHIVE="${1:-VPN.lat.zip}"
OUT_DIR="${2:-VPN.lat_extracted}"

if ! command -v unzip >/dev/null 2>&1; then
  echo "ERROR: unzip is not installed. Run: pkg install unzip" >&2
  exit 1
fi
if [[ ! -f "$ARCHIVE" ]]; then
  echo "ERROR: archive not found: $ARCHIVE" >&2
  exit 1
fi
mkdir -p "$OUT_DIR"
echo "Extracting archive to: $OUT_DIR"
unzip -o -q "$ARCHIVE" -d "$OUT_DIR"
echo "Done. APK files found:"
find "$OUT_DIR" -type f -iname '*.apk' -print
