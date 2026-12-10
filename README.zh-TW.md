# RendaX

[English](README.md) | [日本語](README.ja.md) | **繁體中文**

**為了隨身練習而做的 Android 太鼓類節奏遊戲。**

譜面（`.tja`）與音樂由你自己準備，用觸控鼓面打，再用練習工具——變速、A-B 循環、跳段——專攻還打不過的段落。

<p align="center"><img src="screenshots/play.png" alt="演奏畫面（練習工具展開）" width="49%"> <img src="screenshots/select.png" alt="選曲畫面" width="49%"></p>

截圖是內建皮膚的畫面。圖中的歌是測試用的示範譜面，App 裡沒有附。

RendaX 是非官方的同人專案，與 Bandai Namco Entertainment Inc. 及 Taiko no Tatsujin 系列沒有任何隸屬、授權或合作關係。

## 特色

- **以練習為主。** 把歌放慢到 0.50× 而音高不變，在兩條小節線之間循環播放一段，或直接跳到任何一個小節。
- **觸控鼓面。** 鼓面圓圈內是咚，圓圈外都是咔。也可以外接鍵盤。
- **玩自己的歌。** 在 App 內匯入 `.zip`：`.tja` 譜面搭配 Ogg Vorbis、MP3 或 WAV 音檔，文字編碼支援 UTF-8、UTF-16 與 Shift-JIS。
- **成績與王冠。** 每張譜面的每個難度各自保留最佳分數與王冠，歌曲清單可以把還沒全連的譜面排到最前面。
- **裝好就能玩。** 內建一套簡單的皮膚，也可以換成自己的。
- **不需要權限。** RendaX 不要求任何權限。

## 開始之前

- **RendaX 不內附任何歌曲。** 本專案不提供譜面與音樂，也不說明從哪裡取得。請只使用你有權使用的檔案。
- 內建一套簡單的皮膚，加入歌曲後就能直接玩。
- 選單是日文，演奏畫面的練習側欄是中文。目前還不能切換語言。

## 系統需求

- Android 7.0 以上、64 位元 ARM 裝置（`arm64-v8a`）
- 只支援橫向
- 不要求任何權限

## 安裝

從 [Releases 頁面](https://github.com/NatsuYukiowob/RendaX/releases)下載 APK 後安裝。可能需要先允許瀏覽器或檔案管理員安裝應用程式。

## 加入歌曲

1. 在選曲畫面點右下角的 **曲を追加**。
2. 在系統的檔案選擇器選一個或多個 `.zip`。
3. 如果 zip 裡是零散的歌、不是整套曲庫，選擇要放進哪個曲種資料夾（或 未分類）。

zip 裡會被匯入的東西：

- `.tja` 譜面、`box.def`、音檔（`.ogg`、`.mp3`、`.wav`）。其他檔案一律略過。
- `WAVE:` 指定的音檔必須和 `.tja` 放在一起（或在它寫的相對路徑上）。沒有音檔的歌在清單裡是暗色、不能玩。
- zip 裡有曲種資料夾（含 `box.def` 的資料夾）時，保留原本的資料夾結構。
- 路徑相同而內容不同的檔案會覆蓋舊的。

支援的格式與 zip 的限制列在下面的「詳細說明」。

## 遊玩

- **觸控鼓面：** 鼓面圓圈內是咚，圓圈外都是咔。左右以鼓面中心為界。
- **鍵盤**（有外接時）：`F` `J` 是咚，`D` `K` 是咔。
- **判定範圍**（良／可／不可）：Hard、Oni、Edit 是 ±25／75／108 ms；Easy、Normal 是 ±41／108／125 ms。放慢速度時判定範圍不會變寬。
- **計分：** 每顆音符固定分數，全部打「良」時整首約 100 萬分。「可」是一半。連打與氣球每打一下 100 分。
- **過關線：** Easy 是魂槽的 60%，Normal 與 Hard 是 70%，Oni 與 Edit 是 80%。
- **王冠：** 過關、全連、全良。每張譜面的每個難度各自保留最佳分數與王冠。

選曲畫面可以用曲名搜尋，用難度、等級、玩過／沒玩過來篩選，也可以把還沒全連（或還沒全良）的譜面排到最前面。

## 練習工具

演奏畫面右側的側欄有暫停、練習工具與 AUTO。左側的長條是目前在歌曲中的位置。

- **速度：** 0.50× 到 1.00×，每次 0.05。音高不變。
- **A-B 循環：** 設定 A 與 B 兩點，重複播放那一段。兩點會對齊到小節線。
- **跳段：** 拖曳位置條，放開後跳到那個小節。
- **暫停／繼續：** 繼續時從暫停的那個小節重新開始，前面有一小節的預備拍。
- **AUTO：** 自動演奏。

**只有從頭到尾一次打完才算正式紀錄。** 變速、循環、跳段、暫停——包含按返回鍵或切到別的 App——都會讓這一局變成練習局：不顯示成績畫面，也不存成績。練習局裡，有分岐的譜面會固定在當下那條路線。AUTO 的局會顯示成績畫面，但同樣不存。

## 設定

在選曲畫面點 **設定**。

| 設定 | 選項 |
|---|---|
| 太鼓（觸控鼓面的外觀） | 枠（輪廓線）／半透明／不透明（不顯示舞者） |
| キャラクター（角色） | かっちゃん／どんちゃん——切換角色的配色（皮膚有角色素材時才有差別） |
| 判定数（判定數面板） | 表示（顯示）／非表示（隱藏） |
| 遅延調整（音訊延遲校正） | −200.00 到 +200.00 ms，最小可調 0.01 ms |

每台裝置的音訊延遲都不一樣。覺得音符和音樂對不上時，調整 遅延調整 到對上為止。

## 皮膚

沒有安裝皮膚時，RendaX 使用內建的預設皮膚。

要用自己的皮膚，把皮膚資料夾放到 `Android/data/org.natsuyuki.taikopocket/files/Skins/<皮膚名>/`。有多套時，依名稱排序、取第一套含有可用素材的。一旦選用了自訂皮膚，缺的素材不會用內建皮膚補上。

資料夾的結構寫在下面的「詳細說明」。

## 你的資料

成績與設定存在 App 的私有儲存空間。解除安裝或清除 App 資料就會刪掉。`Android/data/org.natsuyuki.taikopocket/files/` 底下的歌曲與皮膚也會在解除安裝時一併刪除。

成績綁在譜面檔的內容上：譜面被修改過就算另一張譜面。

## 詳細說明

### 支援的格式

| | 支援 | 不支援 |
|---|---|---|
| 譜面文字編碼 | UTF-8（有無 BOM 皆可）、有 BOM 的 UTF-16、Shift-JIS（CP932） | 其他編碼 |
| 音檔 | Ogg Vorbis、MP3、WAV | FLAC、AAC/M4A、Opus、WMA |
| 難度 | Easy、Normal、Hard、Oni、Edit（裏） | Tower、Dan |
| 音符 | `1`–`9`（咚、咔、大音符、連打、氣球） | |
| 指令 | `#BPMCHANGE` `#SCROLL` `#MEASURE` `#DELAY` `#GOGOSTART` `#GOGOEND` `#BARLINEON` `#BARLINEOFF` `#SECTION` `#BRANCHSTART` `#N` `#E` `#M` `#BRANCHEND` | 其他指令一律忽略 |
| 人數 | 單人譜面 | 雙人譜面（`#START P1`／`#START P2`）會被略過 |

### zip 的限制

不支援加密、分卷、自解壓檔；只支援 stored 與 deflate 兩種壓縮法；超過 512 MiB 的單一檔案會被略過。不是 UTF-8 的檔名當成 Shift-JIS（CP932）讀。

### 曲種資料夾

曲種＝最外層含有 `box.def` 的資料夾。它底下所有的譜面都屬於這個曲種，巢狀的 `box.def` 會被忽略。不在任何曲種資料夾裡的譜面歸在 未分類。

`box.def` 會讀的欄位：`#TITLE`／`#TITLEJA`（沒寫就用資料夾名）、`#GENRE`（決定顏色）、`#BOXEXPLANATION1`–`3`／`#BOXEXPLANATIONJA1`–`3`。

### 手動放檔（進階）

歌曲放在裝置共用儲存空間的 `Android/data/org.natsuyuki.taikopocket/files/Songs/`。新版 Android 的檔案管理員多半進不去這個資料夾，所以用 App 內匯入最省事；會用 `adb push` 的話也可以。手動放檔後開啟 App 稍等一下，歌曲清單會在背景更新。

### 皮膚資料夾

皮膚資料夾的結構：

```
<skin name>/
  Image/
    02.SongSelect/    song select screen
    03.SongLoading/   loading card
    04.EnsoGame/      play screen
    05.Result/        result screen
    99.Common/        shared assets (character, optional)
  Font/Default.otf
  Sound/              hit sounds, music, voices
```

圖片是 PNG。皮膚格式目前沒有書面規格；缺的素材就是不畫，演奏畫面會顯示必要素材缺了幾項。

在手機上每次開歌都解幾百張 PNG 很慢，所以皮膚可以預先烘成貼圖包（`<皮膚名>/.pack/`）。產生貼圖包的工具要從原始碼執行，見 [BUILDING.zh-TW.md](BUILDING.zh-TW.md)。

## 從原始碼建置

要自己建置 RendaX、執行測試或匯出 APK，請看 [BUILDING.zh-TW.md](BUILDING.zh-TW.md)。

## 回饋

歡迎在 [Issues](https://github.com/NatsuYukiowob/RendaX/issues) 回報問題或提出建議。
這個 repository 是另一處開發的專案定期發佈的快照，所以不接受 pull request。

## 授權

RendaX 以 [MIT License](LICENSE) 釋出。

它以 [Godot Engine](https://godotengine.org/license) 建置，並建立在其他開源成果之上，詳見 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
