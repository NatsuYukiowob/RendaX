# test/fixtures/tja/

這裡的譜面都是本專案自己寫的，沒有取自任何第三方。

- `plain.tja`：最小譜面（4/4、4 小節、每小節 4 個音符、無分歧／連打／氣球／GOGO），用來測不依賴譜面內容的流程。
- `balloon_empty.tja`：`BALLOON:` 清單是空的，氣球音符取 0 打。
- `balloon_roll.tja`：氣球清單跨多個氣球音符、黃條，以及くす玉（9）接續。
- `bars_gogo.tja`：`#GOGOSTART`／`#GOGOEND` 與 `#BARLINEOFF`／`#BARLINEON` 的小節狀態。
- `branch_balloon.tja`：分歧裡的氣球，每條路線有自己的打數清單（`BALLOONNOR`／`BALLOONEXP`／`BALLOONMAS`）。
- `branch_p_chain.tja`：Normal 有兩個連續的 `p` 分歧（含 `#SECTION`、`#BRANCHEND`），Oni 沒有分歧。
- `branch_play.tja`：一局流程用的分歧譜（分歧前兩小節、三條路線各 4 顆、之後共通 4 顆）。
- `branch_r_no_end.tja`：`r` 分歧（連打數決定），沒有 `#BRANCHEND`。
- `delay_negative.tja`：負的 `#DELAY` 讓小節起點提前，之後再補回。
- `double.tja`：`STYLE:Double` 的 `#START P1`／`#START P2` 兩段（應整個略過），旁邊有一般單人譜。
- `headers.tja`：檔頭欄位（`TITLEJA`、`SUBTITLE`、`OFFSET`、`DEMOSTART`、數字難度、`SCOREINIT`／`SCOREDIFF`、`COURSE:Edit`）。
- `scroll_measure.tja`：`#SCROLL`、`#BPMCHANGE`（含小節中途）、`#MEASURE` 對時間與音符狀態的影響。
- `scroll_typo.tja`：拼錯的 `#SCROL` 只產生 warning，不影響其餘內容。

第三方與個人的夾具放在 `test/private/`（不公開）；沒有它時，用到它的測試記成 pending。
