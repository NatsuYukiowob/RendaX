# RendaX のビルド

[English](BUILDING.md) | **日本語** | [繁體中文](BUILDING.zh-TW.md)

このページでは、RendaX をソースからビルドする方法、テストの実行、APK のエクスポートについて説明します。インストールして遊ぶ場合は [README](README.ja.md) をご覧ください。

RendaX は GDScript で書かれた [Godot](https://godotengine.org/) 4.7.2 のプロジェクトです。

## 必要なもの

- Godot 4.7.2（stable）。`PATH` 上で `godot` として実行でき、Android エクスポートテンプレートが入っていること
- Android SDK と JDK。Godot のエディター設定でパスを指定します（APK をエクスポートする場合のみ）
- ImageMagick 7、Python 3、Noto Sans CJK JP フォント。内蔵スキン・アイコン・CP932 テーブルを再生成する場合のみ

ツールが使うマシン固有のパスは `tools/local.env` に書きます。各変数の説明は `tools/local.env.example` にあります。

## テストの実行

```
tools/test.sh
```

サマリー行ではなく終了コードで判断してください。一部のテストはこのリポジトリに含まれないテストデータを必要とし、pending として報告されます。

## リリース APK のエクスポート

```
tools/export-apk.sh
```

スクリプトは `TAIKO_POCKET_KEYSTORE_ENV` で指定したシェルファイル（既定は `~/.config/taiko-pocket/keystore.env`）から署名設定を読み込みます。このファイルで Godot の `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`、`GODOT_ANDROID_KEYSTORE_RELEASE_USER`、`GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD` を export してください。APK は `build/` に出力されます。

## スキンを焼く

曲を始めるたびに数百枚の PNG をデコードするのはスマートフォンでは遅いため、スキンをあらかじめテクスチャパック（`<スキン名>/.pack/`）に焼いておくことができます。`tools/bake-skin.sh <スキンフォルダ> --out <出力フォルダ>` で作成します。オプションはスクリプト冒頭を参照してください。

## 構成

| パス | 内容 |
|---|---|
| `src/app/` | アプリの流れ、設定、スコア保存 |
| `src/chart/` | `.tja` パーサーと譜面データ |
| `src/library/` | 曲庫、絞り込み、zip 取り込み |
| `src/platform/` | 端末上の保存先パス |
| `src/play/` | 判定、スコア規則、クロック、分岐、練習 |
| `src/probe/` | 開発用の確認シーン（ゲームの流れには含まれません） |
| `src/skin/` | スキンの読み込み、テクスチャパック、内蔵スキン |
| `src/text/` | 文字コードのデコード（UTF-8、UTF-16、CP932） |
| `src/view/` | 各画面と表示コンポーネント |
| `data/` | レイアウトテーブル |
| `skins/default.zip` | 内蔵スキン。`tools/default_skin.py` で生成 |
| `test/` | ユニットテスト（GUT）とテストデータ |
| `tools/` | テスト、エクスポート、素材生成のスクリプト |

## フィードバック

不具合の報告やご提案は Issues へお願いします。リンクは README にあります。
このリポジトリは別の場所で開発しているプロジェクトのスナップショットを公開したものなので、プルリクエストは受け付けていません。
