# 示範曲夾具（Ice Cream Truck）

公開版測試用的成績與重播夾具。檔案逐位元組不可動（編輯器、git 的換行轉換都不行）；`test_demo_fixtures.gd` 會逐檔檢查下表八個檔的 md5（改一個位元組就紅；表裡的 md5 改動時要連同那個測試一起改），`.gitattributes` 對這個資料夾設了 `-text`。

| 檔 | md5 | 來源 |
|---|---|---|
| `ice_cream_truck.tja` | `9792378670f1fce02940cb4326fa2f66` | 示範曲譜面（UTF-8 BOM＋CRLF）的逐位元組副本 |
| `fail.replay.json` | `5cebdb3b2ae984904dc8e952f891ccb5` | 人打，Android 手機，2026-12-09，oni，失敗的一局 |
| `fail.result.json` | `0dfa270d0a86b2d2b86dce920c32b320` | 同上，同一局寫下的成績 |
| `fc.replay.json` | `0ac27fef53b50c0c5859ef3aaf1d8717` | 人打，Android 手機，2026-12-09，oni，全連的一局 |
| `fc.result.json` | `514fbbe2959e3e016e92d0f414119adf` | 同上，同一局寫下的成績 |
| `clear.replay.json` | `8c7e8f23262417a1ecd936c2bc8a30f0` | 人打，Android 手機，2026-12-09，oni，過關的一局 |
| `clear.result.json` | `520ecef5f8d1509b028cf73bd8ad10cf` | 同上，同一局寫下的成績 |
| `auto.result.json` | `cf1a8844eebd12e2fb224904ad99ca19` | 自動演奏（全良腳本）在桌面無頭模式跑完示範曲 oni 的成績，2026-12-09 產生；不是人打的 |

六個錄檔是原檔只改檔名；錄檔裡的 `chart` 欄位只是記錄，程式不拿它找檔。

## `auto.result.json` 怎麼產生

用與 `test_demo_fixtures.gd` 的 `test_autoplay_reproduces_auto_result` 相同的流程：`PlaySession` 開自動演奏、無頭（沒有音訊）、60fps 合成時鐘跑完 oni，`ResultData.settle()` 得成績，再照 `PlayMain` 補曲名、副標、難度、等級、ノルマ，最後 `JSON.stringify(to_dict(), "\t")` 寫檔（鍵字母序，與錄檔格式相同）。`kind` 是 `auto`（不是 `formal`），`balloon_col` 是 -1。

有測試釘住重現的欄位（重播三局與自動演奏都逐欄比）：score、good、ok、bad、roll_hits、max_combo、gauge、crown、result、rank、kind。`auto.result.json` 的曲名、副標、難度、等級、ノルマ等其餘欄位是產生時照遊戲結算補上的，沒有測試重現；`test_fixture_kinds_are_what_their_names_say` 會對照譜面與規則檢查曲名、副標、難度、等級、ノルマ與 kind（是檢查，不是重現）。

之後若自動演奏的行為改了、這份檔跟著要重產，那條測試會先紅；重產要有理由，不是為了讓測試變綠。

## 授權與作者

- 譜面與錄檔：作者自寫自錄。
- 音源：口述為 CC0；音源的作者標示還沒定，所以音檔（`.ogg`）沒有放進 repo，測試也不需要它。
- 作者標示確定之前，這個資料夾不當成已定稿的授權聲明。
