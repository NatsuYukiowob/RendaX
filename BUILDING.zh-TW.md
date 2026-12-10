# 建置 RendaX

[English](BUILDING.md) | [日本語](BUILDING.ja.md) | **繁體中文**

這一頁說明怎麼從原始碼建置 RendaX、執行測試與匯出 APK。要安裝來玩的話，請看 [README](README.zh-TW.md)。

RendaX 是用 GDScript 寫的 [Godot](https://godotengine.org/) 4.7.2 專案。

## 需求

- Godot 4.7.2（stable），在 `PATH` 上叫 `godot`，並裝好 Android 匯出範本
- Android SDK 與 JDK，在 Godot 的編輯器設定裡指定路徑（只有匯出 APK 才需要）
- ImageMagick 7、Python 3 與 Noto Sans CJK JP 字型，只有要重新產生內建皮膚、圖示或 CP932 對照表時才需要

工具用到的本機路徑寫在 `tools/local.env`；每個變數的說明在 `tools/local.env.example`。

## 執行測試

```
tools/test.sh
```

以結束碼為準，不要只看摘要那一行。部分測試需要不在這個 repository 裡的測試資料，會標成 pending。

## 匯出 release APK

```
tools/export-apk.sh
```

腳本會從 `TAIKO_POCKET_KEYSTORE_ENV` 指定的 shell 檔（預設 `~/.config/taiko-pocket/keystore.env`）讀簽章設定。這個檔要 export Godot 的 `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`、`GODOT_ANDROID_KEYSTORE_RELEASE_USER`、`GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD`。APK 輸出到 `build/`。

## 烘皮膚

在手機上每次開歌都解幾百張 PNG 很慢，所以皮膚可以預先烘成貼圖包（`<皮膚名>/.pack/`）。用 `tools/bake-skin.sh <皮膚資料夾> --out <輸出資料夾>` 產生，選項見該腳本的檔頭。

## 目錄結構

| 路徑 | 內容 |
|---|---|
| `src/app/` | App 流程、設定、成績儲存 |
| `src/chart/` | `.tja` 解析與譜面資料 |
| `src/library/` | 曲庫、篩選、zip 匯入 |
| `src/platform/` | 裝置上的儲存路徑 |
| `src/play/` | 判定、計分規則、時鐘、分岐、練習 |
| `src/probe/` | 開發用的探測場景（不在遊戲流程裡） |
| `src/skin/` | 皮膚載入、貼圖包、內建皮膚 |
| `src/text/` | 文字解碼（UTF-8、UTF-16、CP932） |
| `src/view/` | 各個畫面與視覺元件 |
| `data/` | 版面表 |
| `skins/default.zip` | 內建皮膚，由 `tools/default_skin.py` 產生 |
| `test/` | 單元測試（GUT）與測試資料 |
| `tools/` | 測試、匯出、素材產生腳本 |

## 回饋

歡迎在 Issues 回報問題或提出建議，連結在 README。
這個 repository 是另一處開發的專案定期發佈的快照，所以不接受 pull request。
