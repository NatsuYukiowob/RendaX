#!/usr/bin/env bash
# 跑全部 GUT 測試；fresh clone 沒有 .godot/，先 import 才能解析 class_name。
# GUT 遇到解析失敗的測試檔只會略過、仍 exit 0，所以另外掃輸出，有這類訊息就判失敗。
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh  # 補 TAIKO_REF_SKIN 等（沒設就讓需要參考皮膚的測試 pending）
# 測試只吃 allow-list：TAIKO_REF_SKIN（需要參考皮膚的測試用；tools/local.env.example）。其餘 TAIKO_*（皮膚、歌、檔案、包的資料夾…）
# 一律拿掉：測試自己會設定、還原它們，不吃這台機器或外層的值（例如 test_paths 要看到「沒設」的樣子）。
for _v in $(compgen -e | grep '^TAIKO_' || true); do
	case $_v in TAIKO_REF_SKIN) ;; *) unset "$_v" ;; esac
done
# 內建皮膚預設關：很多測試斷言「沒有皮膚」的退路，開著它們會拿到內建皮膚；要測內建的測試自己開（SkinPick.builtin_enabled）。
# 放在上面的 TAIKO_* 清理之後：清理會把它也拿掉。
export TAIKO_NO_BUILTIN_SKIN=1
godot --headless --path . --import >/dev/null 2>&1 || true
log=$(mktemp)
trap 'rm -f "$log"' EXIT
status=0
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://test -ginclude_subdirs -gexit 2>&1 | tee "$log" || status=$?
# 有私有夾具（＝這是擁有者的樹）卻沒給參考皮膚：那幾個測試會 pending 而不是失敗，容易被漏看 → 摘要之後大聲提醒（不改 exit code）
if [ -d test/private ] && [ -z "${TAIKO_REF_SKIN:-}" ]; then
	{
		echo "===================================================================="
		echo "tools/test.sh 警告：沒有設 TAIKO_REF_SKIN，需要參考皮膚的測試（test_aup2、test_aup2_index、"
		echo "test_chara_motion 的 real_skin／real_balloon_breaking）這次是 pending，沒有真的跑。"
		echo "設法：export TAIKO_REF_SKIN=<參考皮膚資料夾>，或寫進 ~/.config/taiko-pocket/local.env（範本：tools/local.env.example）。"
		echo "===================================================================="
	} >&2
fi
# 只比對引擎與 GUT 的固定格式；測試自己印出的 "Parse Error" 等字樣不算。
if grep -qE '^SCRIPT ERROR: Parse Error|Ignoring script res://.* because|\[GUT ERROR\].*Nothing was run' "$log"; then
	echo "tools/test.sh: 有測試檔無法載入，判定失敗" >&2
	exit 1
fi
exit "$status"
