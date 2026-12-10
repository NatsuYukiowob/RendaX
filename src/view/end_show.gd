class_name EndShow
extends RefCounted
## 曲終演出的時間線（end 事件改成「時間的純函式」）。全部 static、沒有狀態：
## 畫面元件、聲音與 PlaySession 都只問這裡，seek／A-B 時演出自然跟著時間消失或重來
## （最後一顆音符之後的暫停→繼續例外：PlaySession 從暫停處接著播、不 seek）。
##
## - 演出起點＝最後一顆音符＋1.5 譜面秒。慢 BPM、1.5 秒內變速時是否仍以秒計：未確認。
## - 起點→全畫面開始淡黑 420 幀≈7.0s、全黑 540 幀＝9.000s，全黑 19 幀後才是成績畫面（60fps）。
## 起點是譜面時間上的一點；起點之後的長度是**實際秒**（練習變速時演出不變慢）。

## 起點在最後一顆音符（黃條／氣球用結尾）之後幾**譜面秒**
const START_DELAY := 1.5
## 起點之後幾實際秒開始淡黑
const FADE_FROM := 7.0
## 起點之後幾實際秒全黑
const BLACK_AT := 9.0
## 全黑之後再停多久（實際秒）這一局才結束
const HOLD := 19.0 / 60.0


## 演出起點（譜面秒）＝max(這條路線最晚結束的音符的 maxf(time, end_time), 這張譜最後一個分岐點的 time) ＋ START_DELAY；
## 這條路線沒有音符回 INF（沒有音符的路線不播演出，有分岐點也一樣）。
## 分岐點：目前路線的音符打完了、更晚還有分岐點 → 之後可能換到還有音符的路線，起點要等分岐點過了才算，
## 不然會先查結果、播曲終，換線後又取消。不分凍結與否（練習局凍結了也一樣等）：代價是這種譜的凍結局演出晚一點開始。
## 全掃取最大、不取 notes[-1]：負 #DELAY 會讓時間倒退，黃條沒收尾前的 1～4 也照樣登記成音符
## （tja_parser.gd 的 _cell），陣列最後一個元素不一定最晚結束；分岐點同理。O(n)：每幀要用的人自己照 playlist.revision 快取。
static func start_time(pl: Playlist) -> float:
	var last := -INF
	for n in pl.notes:
		last = maxf(last, maxf(n.time, n.end_time))
	if last == -INF:
		return INF
	for bp in pl.course.branch_points:
		last = maxf(last, bp.time)
	return last + START_DELAY


## 曲終要播哪一套（四種共用同一個起點與總長）：
## 沒過關 → &"fail"，但練習局（2026-11-15「練習局不播失敗」）→ &""（不播、照曲子結束收）；
## 過關 → 王冠 perfect＝&"dfc"（全良）、fc＝&"fc"（全連）、其餘（clear，或有 SKIPPED 音符時的 ""）＝&"clear"。
## practiced＝這一局拖過進度條／A-B（Judge.practice）而且不是自動演奏，或這一局有 seek 跳過的音符（PlaySession._skipped_notes）
static func result_of(s: Judge.Summary, practiced: bool) -> StringName:
	if not s.cleared:
		return &"" if practiced else &"fail"
	match s.crown:
		"perfect": return &"dfc"
		"fc": return &"fc"
	return &"clear"


## 從起點到演出播完（全黑＋HOLD）的實際秒數。這一局真正結束的時刻由 PlaySession.session_end() 決定：
## 跟曲子結束（最後音符＋TAIL，全部路線取最長）取較晚者。判斷「演出中」請用 start_time()＋result_of()，不要用 session_end()。
static func length() -> float:
	return BLACK_AT + HOLD
