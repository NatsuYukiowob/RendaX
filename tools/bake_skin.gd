extends SceneTree
## 烘皮膚包：整個皮膚 → <輸出>/*.tpk ＋ manifest.json。用 tools/bake-skin.sh 跑（參數說明在那裡）。
## 分組與格式見 tools/skin_bake.gd。印分包表與「每張一貼圖 vs 圖集」對照表（Markdown）。

const Bake := preload("res://tools/skin_bake.gd")
const MIBP := 1024.0 * 1000.0  # MiB'（dumpsys 的 1000KB）
const KBP := 1024.0
## 手機實測倍率：每張一貼圖 Graphics ≈ 資料 × 1.97，或資料＋每張 108KB'；圖集 ≈ 頁資料 × 1.015
const A_RATIO := 1.97
const A_PER_TEX := 108.0 * KBP
const D_RATIO := 1.015


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("用法：bake_skin.gd -- <皮膚資料夾> [--out 資料夾] [--format rgba8|astc4] [--layout atlas|single] [--only 組名前綴]")
		quit(2)
		return
	var root: String = args[0]
	var out := ""
	var packs := OS.get_environment("TAIKO_PACKS")
	if not packs.is_empty():
		out = packs.path_join(root.trim_suffix("/").get_file()).path_join(".pack")
	var fmt := "astc4"
	var layout := "atlas"
	var only := ""
	var i := 1
	while i < args.size():
		match args[i]:
			"--out": out = args[i + 1]
			"--format": fmt = args[i + 1]
			"--layout": layout = args[i + 1]
			"--only": only = args[i + 1]
			_:
				printerr("不認得的參數 ", args[i])
				quit(2)
				return
		i += 2
	if out.is_empty():
		printerr("沒有輸出位置：用 --out <資料夾>，或設 TAIKO_PACKS（包的上層資料夾，輸出到 $TAIKO_PACKS/<皮膚名>/.pack；見 tools/local.env.example）")
		quit(2)
		return
	if not SkinPack.FMT_NAMES.has(fmt) or not layout in ["atlas", "single"]:
		printerr("--format 只能 rgba8／astc4，--layout 只能 atlas／single")
		quit(2)
		return
	if not only.is_empty() and Bake.manifest_conflict(out, fmt):
		printerr("--only：%s 已有 manifest，但格式或頁尺寸跟這次（%s）不同（或讀不懂）→ 不能併進去。換 --out，或不帶 --only 整個重烘" % [out, fmt])
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var t0 := Time.get_ticks_msec()
	var entries := []
	var rows: Array[Dictionary] = []
	for spec: Dictionary in Bake.skin_specs(root):
		if not only.is_empty() and not String(spec["group"]).begins_with(only):
			continue
		if (spec["items"] as PackedStringArray).is_empty():
			continue
		var r := Bake.bake_group(root, spec, out, fmt, layout)
		if r.is_empty() or not r["ok"]:
			printerr("烘 %s 失敗" % spec["group"])
			quit(1)
			return
		entries.append(r["entry"])
		rows.append(r["stats"])
		print("%s：%d 張 → %d 頁，%.1f MiB'，%d ms" % [spec["group"], r["stats"]["images"], r["stats"]["pages"],
				r["stats"]["bytes"] / MIBP, r["stats"]["ms"]])
	# --only：只烘了幾組 → 併進既有的 manifest（同組取代、其餘保留），不然其他組從 manifest 消失、全部退回 PNG
	var wrote := Bake.merge_manifest(out, fmt, entries) if not only.is_empty() else Bake.write_manifest(out, fmt, entries)
	if wrote != OK:
		printerr("寫不了 manifest")
		quit(1)
		return
	_table(rows, fmt, layout)
	print("\n輸出 %s（%s、%s），共 %d 包，%.1f s" % [out, fmt, layout, entries.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0)


func _table(rows: Array[Dictionary], fmt: String, layout: String) -> void:
	print("\n## 分包表（%s、%s；資料 MiB'＝bytes ÷ 1,024,000）\n" % [fmt, layout])
	print("| 組 | 張數 | 頁數 | 包的資料 MiB' |")
	print("|---|---:|---:|---:|")
	var total := 0
	for r in rows:
		print("| %s | %d | %d | %.2f |" % [r["group"], r["images"], r["pages"], r["bytes"] / MIBP])
		total += int(r["bytes"])
	print("| 合計 | | | %.2f |" % (total / MIBP))
	print("\n## 每張一貼圖 vs 圖集（ASTC4 資料；Graphics 用手機實測倍率估：每張一貼圖 ×%.2f 或＋%d KB'／張，圖集 ×%.3f）\n"
			% [A_RATIO, int(A_PER_TEX / KBP), D_RATIO])
	print("| 組 | 張數 | 每張一貼圖 資料 | 估 Graphics（×1.97） | 估（＋108KB'／張） | 圖集 頁數 | 圖集 資料 | 估 Graphics（×1.015） |")
	print("|---|---:|---:|---:|---:|---:|---:|---:|")
	for r in rows:
		var a: float = r["per_image_astc"]
		var d: float = r["atlas_astc"]
		print("| %s | %d | %.2f | %.2f | %.2f | %d | %.2f | %.2f |" % [r["group"], r["images"], a / MIBP, a * A_RATIO / MIBP,
				(a + A_PER_TEX * int(r["images"])) / MIBP, r["pages"], d / MIBP, d * D_RATIO / MIBP])
