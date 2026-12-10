#!/usr/bin/env bash
# 烘皮膚包：tools/bake-skin.sh <皮膚資料夾> [--out 資料夾] [--format rgba8|astc4] [--layout atlas|single] [--only 組名前綴]
#   輸出：--out；沒給就用 $TAIKO_PACKS/<皮膚名>/.pack（TAIKO_PACKS 可寫進 tools/local.env 或 ~/.config/taiko-pocket/local.env），兩個都沒有就報錯；格式預設 astc4、atlas（皮膚資料夾本身不寫）。
#   桌面測試用 rgba8（桌面 opengl3 也吃 ASTC，headless 不吃）；--layout single 是「每張一貼圖」的對照。
#   用法：TAIKO_SKIN_PACK_DIR=<輸出> 讓桌面的 SkinLoader 讀它；手機推到 files/Skins/<皮膚名>/.pack/。
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh
export PATH="$HOME/.local/bin:$PATH"
[ $# -ge 1 ] || { echo "用法：$0 <皮膚資料夾> [--out 資料夾] [--format rgba8|astc4] [--layout atlas|single] [--only 組名前綴]" >&2; exit 2; }
godot --headless --path . --import >/dev/null 2>&1 || true
exec godot --headless --path . -s res://tools/bake_skin.gd -- "$@"
