# 音檔 fixture 來源

用 ffmpeg 產生的 5 秒靜音（22050 Hz 單聲道），不含任何第三方素材。刻意 5 秒：測試斷言「已在播」時，真的音訊執行緒不能在負載下先把它播完（0.2 秒時窗口只有 200ms）。副檔名刻意用 .bin：Godot 不會把它當音訊資源 import（不產生 .import），
測試自己複製到 user:// 的假皮膚資料夾、再命名成 .ogg／.mp3 給 SkinLoader 讀。

- silence_vorbis.bin（3988 位元組，Ogg Vorbis）：`ffmpeg -f lavfi -i anullsrc=r=22050:cl=mono -t 5 -c:a libvorbis -q:a -1 silence.ogg`
- silence_mp3.bin（20271 位元組，MP3、沒有 ID3）：`ffmpeg -f lavfi -i anullsrc=r=22050:cl=mono -t 5 -c:a libmp3lame -b:a 32k -id3v2_version 0 -write_xing 0 silence.mp3`
