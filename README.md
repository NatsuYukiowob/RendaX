# RendaX

**English** | [日本語](README.ja.md) | [繁體中文](README.zh-TW.md)

**A taiko-style rhythm game for Android, made for practising on the go.**

You bring your own charts (`.tja`) and music, play on a touch drum, and use the practice tools — slow-down, A-B loop, seek — to work on the parts you cannot hit yet.

<p align="center"><img src="screenshots/play.png" alt="Play screen with the practice tools open" width="49%"> <img src="screenshots/select.png" alt="Song select screen" width="49%"></p>

The screenshots show the built-in skin. The song in them is a demo chart used for testing and is not included in the app.

RendaX is an unofficial, fan-made project. It is not affiliated with, endorsed by, or connected to Bandai Namco Entertainment Inc. or the Taiko no Tatsujin series.

## Highlights

- **Practice first.** Slow a song down to 0.50× with its pitch preserved, loop a section between two bar lines, or jump straight to any bar.
- **Touch drum.** Inside the drum circle is don, anywhere outside it is ka. A connected keyboard works too.
- **Your own songs.** Import `.zip` files inside the app: `.tja` charts with Ogg Vorbis, MP3 or WAV audio, in UTF-8, UTF-16 or Shift-JIS.
- **Scores and crowns.** Your best score and crown are kept per chart and difficulty, and the song list can bring the charts without a full combo to the top.
- **Playable right away.** A simple skin is built in, and you can use your own.
- **No permissions.** RendaX requests none.

## Before you start

- **RendaX ships with no songs.** It does not provide charts or music, and this project does not tell you where to get them. Use only files you have the right to use.
- A simple built-in skin is included, so the game is playable right after you add a song.
- Menus are in Japanese. The practice sidebar on the play screen is in Chinese. There is no language switch yet.

## Requirements

- Android 7.0 or later, 64-bit ARM device (`arm64-v8a`)
- Landscape only
- No permissions are requested

## Install

Download the APK from the [Releases page](https://github.com/NatsuYukiowob/RendaX/releases) and install it. You may have to allow installing apps from your browser or file manager.

## Adding songs

1. On the song select screen, tap **曲を追加** (bottom right).
2. Pick one or more `.zip` files in the system file picker.
3. If the zip contains loose songs rather than a full library, choose the genre folder to put them in (or 未分類).

What gets imported from a zip:

- `.tja` charts, `box.def` files, and audio files (`.ogg`, `.mp3`, `.wav`). Everything else is skipped.
- The audio file named by `WAVE:` must sit next to the `.tja` (or at the relative path it names). A song without its audio is listed greyed out and cannot be played.
- If the zip has genre folders (folders containing a `box.def`), its folder structure is kept.
- A file with the same path and different content replaces the old one.

The supported formats and the limits on zip files are listed under Reference below.

## Playing

- **Touch drum:** inside the drum circle is don, anywhere outside it is ka. Left and right are split at the centre of the drum.
- **Keyboard** (if one is connected): `F` `J` for don, `D` `K` for ka.
- **Judgement windows** (good / ok / miss): ±25 / 75 / 108 ms on Hard, Oni and Edit; ±41 / 108 / 125 ms on Easy and Normal. The windows do not widen when you slow the song down.
- **Scoring:** a fixed value per note, set so that hitting every note "good" gives about one million points. An "ok" is worth half. Each drumroll or balloon hit is worth 100.
- **Clear line:** 60% of the gauge on Easy, 70% on Normal and Hard, 80% on Oni and Edit.
- **Crowns:** clear, full combo, all good. Your best score and crown are kept per chart and difficulty.

On the song select screen you can search by title, filter by difficulty, level and played / not played, and sort to bring charts without a full combo (or without an all-good) to the top.

## Practice tools

The right-hand sidebar on the play screen has pause, the practice tools, and AUTO. The bar on the left shows your position in the song.

- **Speed:** 0.50× to 1.00× in steps of 0.05. Pitch is preserved.
- **A-B loop:** set A and B to loop a section. The points snap to bar lines.
- **Seek:** drag the position bar and release to jump to that bar.
- **Pause / resume:** resuming restarts from the bar you paused in, with a one-bar lead-in.
- **AUTO:** plays the chart for you.

**A run only counts if you play it straight through.** Changing speed, looping, seeking or pausing — including pressing Back or switching to another app — turns the run into a practice run: it shows no result screen and saves no score. In a practice run, branching charts also stay on the branch you were on. AUTO runs show a result screen but are not saved either.

## Settings

Open **設定** on the song select screen.

| Setting | Options |
|---|---|
| 太鼓 (touch drum look) | 枠 (outline) / 半透明 (translucent) / 不透明 (opaque, hides the dancers) |
| キャラクター (character) | かっちゃん / どんちゃん — changes the character's colours, if your skin has a character |
| 判定数 (judgement counter) | 表示 (show) / 非表示 (hide) |
| 遅延調整 (audio offset) | −200.00 to +200.00 ms, in steps down to 0.01 ms |

Audio latency differs from device to device. If notes and music feel out of step, adjust 遅延調整 until they line up.

## Skins

With no skin installed, RendaX uses its built-in default skin.

To use your own, put a skin folder in `Android/data/org.natsuyuki.taikopocket/files/Skins/<skin name>/`. If more than one is present, the first one by name that contains usable assets is used. Once a custom skin is picked, the built-in one is not used to fill in missing assets.

The folder structure is described under Reference below.

## Your data

Scores and settings are stored in the app's private storage. Uninstalling the app or clearing its data removes them. Songs and skins under `Android/data/org.natsuyuki.taikopocket/files/` are removed on uninstall as well.

A score is tied to the content of the chart file: if the chart is edited, it counts as a new chart.

## Reference

### Supported formats

| | Supported | Not supported |
|---|---|---|
| Chart text encoding | UTF-8 (with or without BOM), UTF-16 with BOM, Shift-JIS (CP932) | Other encodings |
| Audio | Ogg Vorbis, MP3, WAV | FLAC, AAC/M4A, Opus, WMA |
| Difficulties | Easy, Normal, Hard, Oni, Edit (ura) | Tower, Dan |
| Notes | `1`–`9` (don, ka, big notes, drumrolls, balloons) | |
| Commands | `#BPMCHANGE` `#SCROLL` `#MEASURE` `#DELAY` `#GOGOSTART` `#GOGOEND` `#BARLINEON` `#BARLINEOFF` `#SECTION` `#BRANCHSTART` `#N` `#E` `#M` `#BRANCHEND` | Any other command is ignored |
| Players | Single-player charts | Two-player charts (`#START P1` / `#START P2`) are skipped |

### Zip limitations

No encrypted, split, or self-extracting archives; only the stored and deflate methods; entries over 512 MiB are skipped. File names that are not UTF-8 are read as Shift-JIS (CP932).

### Genre folders

A genre is the outermost folder that contains a `box.def`. Every chart below it belongs to that genre; nested `box.def` files are ignored. Charts outside any genre folder appear under 未分類.

`box.def` fields that are read: `#TITLE` / `#TITLEJA` (folder name if absent), `#GENRE` (picks the colour), `#BOXEXPLANATION1`–`3` / `#BOXEXPLANATIONJA1`–`3`.

### Placing files by hand (advanced)

Songs live in `Android/data/org.natsuyuki.taikopocket/files/Songs/` on the device's shared storage. Recent Android versions hide this folder from most file managers, so the in-app import is the easy way; `adb push` works if you are comfortable with it. After adding files by hand, open the app and give it a moment: the song list is refreshed in the background.

### Skin folder

A skin folder looks like this:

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

Images are PNG. There is no written specification of the format yet; missing assets are simply not drawn, and the play screen tells you how many required assets are missing.

Decoding hundreds of PNGs every time a song starts is slow on a phone, so a skin can be pre-baked into a texture pack (`<skin name>/.pack/`). The tool that builds one is run from the source tree; see [BUILDING.md](BUILDING.md).

## Building from source

To build RendaX yourself, run its tests, or export an APK, see [BUILDING.md](BUILDING.md).

## Feedback

Bug reports and suggestions are welcome in [Issues](https://github.com/NatsuYukiowob/RendaX/issues).
This repository is a published snapshot of a project developed elsewhere, so pull requests are not accepted.

## License

RendaX is released under the [MIT License](LICENSE).

It is built with [Godot Engine](https://godotengine.org/license) and builds on other open-source work; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
