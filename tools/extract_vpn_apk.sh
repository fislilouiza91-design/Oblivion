#!/data/data/com.termux/files/usr/bin/bash
# Extract APK files as ZIP archives. This does not decompile or install the APK.
set -euo pipefail

APK="${1:-}"
OUT_DIR="${2:-}"

if ! command -v unzip >/dev/null 2>&1; then
  echo "ERROR: unzip is not installed. Run: pkg install unzip" >&2
  exit 1
fi

if [[ -z "$APK" ]]; then
  SEARCH_DIR="${2:-VPN.lat_extracted}"
  APK="$(find "$SEARCH_DIR" -type f -iname '*.apk' -print -quit 2>/dev/null || true)"
  OUT_DIR="${3:-}"
fi

if [[ -z "$APK" || ! -f "$APK" ]]; then
  echo "Usage: $0 /path/to/app.apk [output_directory]" >&2
  echo "Or:    $0  (auto-find first APK in VPN.lat_extracted/)" >&2
  exit 1
fi

if [[ -z "$OUT_DIR" ]]; then
  base="${APK##*/}"
  OUT_DIR="${base%.*}_extracted"
fi

mkdir -p "$OUT_DIR"
echo "Extracting APK: $APK"
echo "Output folder: $OUT_DIR"
unzip -o -q "$APK" -d "$OUT_DIR"
echo "Done. APK contents extracted (not decompiled)."
