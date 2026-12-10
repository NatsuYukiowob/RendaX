#!/usr/bin/env bash
# 匯出已簽章的 release APK 到 build/。keystore 路徑與密碼來自 keystore.env，不進 repo。
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck disable=SC1090
source "${TAIKO_POCKET_KEYSTORE_ENV:-$HOME/.config/taiko-pocket/keystore.env}"
mkdir -p build
# 先清掉舊檔，避免匯出失敗時最後的 ls 列出上一次的 APK 而誤判成功。
rm -f build/taiko-pocket.apk build/taiko-pocket.apk.idsig
godot --headless --path . --import >/dev/null 2>&1 || true
godot --headless --path . --export-release "Android" build/taiko-pocket.apk
ls -la build/taiko-pocket.apk
