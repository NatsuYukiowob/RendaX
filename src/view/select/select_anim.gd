class_name SelectAnim
extends RefCounted
## 選曲畫面的動畫時間軸（純邏輯，不碰節點、不畫、不讀牆鐘）：收事件與「現在時間」，params(now) 吐這一幀的參數包。
## 中間條開闔、黃框光暈、背景捲動、おに／裏交替；
## 換層與決定的時間軸（start／advance）。
## 時間常數都在 data/layout.json 的 select_anim_*。

enum Kind { NONE, ENTER_BOX, EXIT_BOX, OPEN_COURSES, CLOSE_COURSES, DECIDE }

## 參數包的全部鍵與「靜止、中間條全開」時的值。params() 一律回這組鍵（缺的補 REST），SelectDraw 只讀這些鍵
const REST := {
	"e": 1.0,            # 中間條展開量（只管中間條身體的高度）
	"chip_a": 1.0,       # 中間條的難度格與「音源なし」（內面淡色板、左側王冠段位不淡；曲種箱的說明字、「全 N 曲」牌是 chip_a×box_a）
	"sub_a": 1.0,        # 中間條副標
	"title_a": 1.0,      # 中間條曲名／箱名（開闔時不淡，換層時才動）
	"frame_a": 1.0,      # 黃框（Selected 第 0 格）
	"frame_white": 0.0,  # 黃框閃白的量（0 黃、1 白）
	"glow_a": 1.0,       # 光暈層的透明度（＝三角波 × frame_a）
	"alt_ura": false,    # おに／裏交替：這一相是裏
	"list_a": 1.0, "box_a": 1.0,   # box_a：曲種箱的說明字、「全 N 曲」牌、Box 角色圖（內面板不淡）
	"box_w": 1.0, "away_inner": 0.0, "away_outer": 0.0,
	"panel_a": 1.0, "best_a": 1.0, "best_big": 1.0, "cursor_a": 1.0, "cursor_dy": 0.0,
	"card_white": 0.0,   # 選中卡黃底（Cursor_Effect）的閃白量
	"badge_a": 0.5, "badge_white": 0.0,   # badge_a 已含 panel_a
	"pop_dx": 0.0,       # 曲種層 Box 角色圖往外的位移（px；右隻 +、左隻 −）：展開開始後照 select_anim_pop_dx 的關鍵影格，之後 0
}

## data/layout.json 必須有的鍵
const KEYS: Array[String] = [
	"select_anim_speed",
	"select_anim_close_chip", "select_anim_close_sub", "select_anim_close_frame",
	"select_anim_close_height_at", "select_anim_close_height",
	"select_anim_open_delay", "select_anim_open_height", "select_anim_move",
	"select_anim_open_chip_at", "select_anim_open_chip", "select_anim_open_sub_at", "select_anim_open_sub",
	"select_anim_glow_period", "select_anim_glow_min", "select_anim_bg_px_s", "select_anim_alt_period",
]

## 換層與決定的時間鍵（secs 除以 select_anim_speed）；select_anim_cursor_drop 是 px、不在這裡
const SCALED: Array[String] = [
	"select_anim_blink_period", "select_anim_white_at", "select_anim_white_hold", "select_anim_frame_fade",
	"select_anim_box_fade_at", "select_anim_box_fade", "select_anim_fly_outer_at", "select_anim_fly_outer",
	"select_anim_fly_inner_at", "select_anim_fly_inner", "select_anim_shrink_at", "select_anim_shrink",
	"select_anim_grow_at", "select_anim_grow", "select_anim_slide_inner_at", "select_anim_slide_outer_at", "select_anim_slide",
	"select_anim_enter_chip_at", "select_anim_enter_chip", "select_anim_enter_end",
	"select_anim_list_fade_at", "select_anim_list_fade", "select_anim_panel_in_at", "select_anim_panel_in",
	"select_anim_best_swap_at", "select_anim_best_swap", "select_anim_cursor_at", "select_anim_cursor",
	"select_anim_back_panel_out", "select_anim_back_list_in",
	"select_anim_badge_rise", "select_anim_badge_fall", "select_anim_badge_solid_at",
	"select_anim_start_motion", "select_anim_decide",
]

const BLINKS := 4   ## 決定時選中卡黃底閃的次數

const BG_W := 960.0   ## 背景一個週期的寬（px，基準座標）

var _l: Layout
var _speed := 1.0

# 開闔的狀態（params 只讀不改）
var _full := true          ## reset 之後：全開，直到下一次開始收
var _at_rest := true
var _open_t := INF         ## 這次展開的時刻（停住＋open_delay；移動中 INF）
var _phase_t := 0.0        ## 光暈的相位起點＝這次黃框出現的時刻（OPEN／CLOSE_COURSES 播完時重設在 done）
var _alt_t := 0.0          ## おに／裏交替的原點＝曲名層這次黃框出現的時刻；換層段中不寫，OPEN／CLOSE_COURSES 播完也不重設（2026-12-07）
var _close_t := 0.0        ## 開始收的時刻
var _close_phase := 0.0    ## 收的那段沿用的光暈相位（上一次黃框出現的時刻）
var _close_alt := 0.0      ## 收的那段沿用的交替原點
var _v0 := {"e": 0.0, "chip_a": 0.0, "sub_a": 0.0, "frame_a": 0.0}   ## 開始收那一刻的值
var _has_center := false
var _center := 0

# 背景
var _bg_t0 := 0.0
var _bg_phase := 0.0

# 換層與決定（start 記下；params 只讀）
var _seg := Kind.NONE     ## 這一段的種類；ENTER／EXIT／OPEN／CLOSE 在 advance 回報 done 時清成 NONE，DECIDE 留著（停在末值）
var _busy := false        ## advance 回報 done 之前 true
var _seg_t := 0.0         ## 開始的時刻
var _seg_speed := 1.0     ## start 當時的倍率
var _flip_t := INF        ## flip 的時刻（DECIDE 沒有＝INF）
var _done_t := 0.0
var _sent := 0            ## 已回報幾個事件（0：都還沒；1：flip；2：done）


## 從版面讀；select_anim_speed 缺、≤0 → 1.0（不報錯）
static func from_layout(l: Layout) -> SelectAnim:
	var a := SelectAnim.new()
	a._l = l
	var s := l.number("select_anim_speed")
	a._speed = s if s > 0.0 else 1.0
	a.reset(0.0)
	return a


## 工具用：改倍率（≤0 或非數字 → 1.0）；正在播的那一段不受影響（start 記了當時的倍率），下一次 start 起生效
func set_anim_speed(v: float) -> void:
	_speed = v if v > 0.0 else 1.0   # NAN > 0 為 false → 1.0


## 某個鍵的值（SCALED 的鍵已除以 select_anim_speed，其他照原值）
func secs(key: String) -> float:
	return _l.number(key) / _speed if SCALED.has(key) else _l.number(key)


## 這一段用的時間鍵：除以 start 當時的倍率
func _ts(key: String) -> float:
	return _l.number(key) / _seg_speed


## 開始一段換層或決定（Kind 不是 NONE）。正在播一段時不接受、回 false。start() 記下當時的 speed，這一段都用它
func start(k: Kind, now: float) -> bool:
	if _busy or k == Kind.NONE:
		return false
	_seg = k
	_busy = true
	_seg_t = now
	_seg_speed = _speed
	_sent = 0
	var flip := INF
	var done := 0.0
	match k:
		Kind.ENTER_BOX:
			flip = _ts("select_anim_shrink_at") + _ts("select_anim_shrink")
			done = _ts("select_anim_enter_end")
		Kind.EXIT_BOX:
			flip = _exit_w1() - _ts("select_anim_grow_at")
			done = _exit_w1() - _ts("select_anim_box_fade_at")
		Kind.OPEN_COURSES:
			flip = _ts("select_anim_list_fade_at") + _ts("select_anim_list_fade")
			done = maxf(_ts("select_anim_cursor_at") + _ts("select_anim_cursor"), maxf(
					_ts("select_anim_best_swap_at") + _ts("select_anim_best_swap"),
					_ts("select_anim_panel_in_at") + _ts("select_anim_panel_in")))
		Kind.CLOSE_COURSES:
			flip = _ts("select_anim_back_panel_out")
			done = flip + _ts("select_anim_back_list_in")
		Kind.DECIDE:
			done = _ts("select_anim_decide")
	_flip_t = now + flip
	_done_t = now + done
	return true


## 有一段沒播完（advance 回報 &"done" 之前都是 true）
func busy() -> bool:
	return _busy


func kind() -> Kind:
	return _seg if _busy else Kind.NONE


## 上次 advance 到 now 之間跨過的到期事件，依時間先後、每個只回一次：&"flip"（DECIDE 沒有）、&"done"。
## 跨過 done 時 kind 回 NONE；ENTER／EXIT／OPEN／CLOSE 的 done 等同在 done 那一刻 reset()（OPEN／CLOSE 留著交替原點）
func advance(now: float) -> Array[StringName]:
	var out: Array[StringName] = []
	if not _busy:
		return out
	if _sent == 0 and now >= _flip_t:
		out.append(&"flip")
		_sent = 1
	if now >= _done_t:   # flip 一定早於 done，上面已經先回了
		out.append(&"done")
		_sent = 2
		_busy = false
		if _seg != Kind.DECIDE:
			var keep := _keeps_alt()
			_seg = Kind.NONE
			reset(_done_t, keep)
	return out


## EXIT_BOX 的長度基準 W1：進箱裡清單滑入與中間條淡入都結束的時刻（倒著播的起點）
func _exit_w1() -> float:
	return maxf(_ts("select_anim_slide_outer_at") + _ts("select_anim_slide"),
			_ts("select_anim_enter_chip_at") + _ts("select_anim_enter_chip"))


## 靜止、中間條全開；光暈與交替的相位從 now 起算（keep_alt：交替原點不動）；同時清掉記住的中間索引（沒在播的話也清掉 DECIDE 留著的末值）
func reset(now: float, keep_alt := false) -> void:
	if not _busy:
		_seg = Kind.NONE
	_full = true
	_at_rest = true
	_open_t = INF
	_phase_t = now
	if not keep_alt:
		_alt_t = now
	_has_center = false


## 這一段的交替跟原本的時鐘走、播完不重設原點：開／關難度面板與決定（一條 90 幀的時鐘穿過這三段）
func _keeps_alt() -> bool:
	return _seg == Kind.OPEN_COURSES or _seg == Kind.CLOSE_COURSES or _seg == Kind.DECIDE


## 每幀一次：清單停住了沒（list_at_rest 的結果）與中間那條的索引。
## snap_t＝這次移動的吸附起點（清單開始朝某個整數位置收的時刻；點相鄰的條＝點擊當下），自上次開始移動以來沒有就 NAN。
## 停住時展開的時刻＝max(停住, snap_t＋select_anim_move＋select_anim_open_delay)；snap_t 是 NAN＝停住＋open_delay（移動起點後約 35 幀）
func list_update(now: float, at_rest: bool, center: int, snap_t: float = NAN) -> void:
	var cur := _list_params(now)
	if at_rest != _at_rest:
		if at_rest:
			_open_t = now + secs("select_anim_open_delay") if is_nan(snap_t) \
					else maxf(now, snap_t + secs("select_anim_move") + secs("select_anim_open_delay"))
			_phase_t = _open_t
			if not _busy:   # 換層段中（flip 那一幀 current_scroll 換層、中間索引會變）不動交替原點
				_alt_t = _open_t
		else:
			_begin_close(now, cur)
			_open_t = INF
		_at_rest = at_rest
	# 中間那條換了而身體還開著：立刻歸零（否則展開的身體會跳到下一條）
	if _has_center and center != _center and float(cur["e"]) > 0.0:
		_begin_close(now, {"e": 0.0, "chip_a": 0.0, "sub_a": 0.0, "frame_a": 0.0})
		if at_rest:
			_open_t = now + secs("select_anim_open_delay")
			_phase_t = _open_t
			if not _busy:
				_alt_t = _open_t
	_center = center
	_has_center = true


func _begin_close(now: float, v: Dictionary) -> void:
	if _opening(now):
		_close_phase = _phase_t
		_close_alt = _alt_t
	_full = false
	_close_t = now
	_v0 = {"e": float(v["e"]), "chip_a": float(v["chip_a"]), "sub_a": float(v["sub_a"]), "frame_a": float(v["frame_a"])}


func _opening(now: float) -> bool:
	return _full or (_at_rest and now >= _open_t)


## 「停在某一條上」：離最近的整數條不到 1px、而且這一幀移動不到 0.5px（基準座標）
static func list_at_rest(pos: float, prev_pos: float) -> bool:
	return absf(pos - roundf(pos)) * ListScroll.PITCH < 1.0 and absf(pos - prev_pos) * ListScroll.PITCH < 0.5


## 這一幀的參數包（不比較前後兩幀、不改內部狀態）。
## 換層或決定播的期間依 now−start 給時間軸的值；翻前／翻後哪一邊看 advance() 回報過 &"flip" 沒有（＝模型翻了沒），不看 now：
## 同一幀裡時鐘讀了不只一次（_process 給 advance 一次、重畫又讀一次）時，畫的那一邊才會跟模型對得上。
## 翻過之後 now 已過 done（還沒 advance）時給「done 那一刻 reset」之後的值
func params(now: float) -> Dictionary:
	if _seg == Kind.NONE:
		return _list_params(now)
	var flipped := _sent >= 1
	if now >= _done_t and flipped and _seg != Kind.DECIDE:   # DECIDE 播完停在末值
		return _glow_alt(REST.duplicate(), now, _done_t, _alt_t if _keeps_alt() else _done_t)   # reset(done) 之後＝全開、相位從 done 起算
	var t := now - _seg_t
	var p := REST.duplicate()
	p["glow_a"] = 0.0
	if _keeps_alt():   # 交替照原本的時鐘（e 是 REST 的 1）；ENTER／EXIT 段內固定 false
		_alt_on(p, now, _alt_t)
	match _seg:
		Kind.ENTER_BOX:
			_blink(p, t)
			_enter(p, t, not flipped)
		Kind.EXIT_BOX:   # 進箱的後半段倒著播、不閃：翻前畫曲名層那一半、翻後畫曲種層那一半
			_enter(p, _exit_w1() - t, flipped)
			p["frame_a"] = 0.0
			p["frame_white"] = 0.0
		Kind.OPEN_COURSES:
			_blink(p, t)
			if not flipped:
				p["list_a"] = 1.0 - _u(t, _ts("select_anim_list_fade_at"), _ts("select_anim_list_fade"))
			else:
				p["panel_a"] = _u(t, _ts("select_anim_panel_in_at"), _ts("select_anim_panel_in"))
				p["badge_a"] = 0.5 * float(p["panel_a"])
				p["best_big"] = _u(t, _ts("select_anim_best_swap_at"), _ts("select_anim_best_swap"))
				var c := _u(t, _ts("select_anim_cursor_at"), _ts("select_anim_cursor"))
				p["cursor_a"] = c
				p["cursor_dy"] = -_l.number("select_anim_cursor_drop") * (1.0 - _out_quad(c))
		Kind.CLOSE_COURSES:
			if not flipped:
				var a := 1.0 - _u(t, 0.0, _ts("select_anim_back_panel_out"))
				p["panel_a"] = a
				p["cursor_a"] = a
				p["best_a"] = a
				p["badge_a"] = 0.5 * a
			else:
				var a := _u(t, _ts("select_anim_back_panel_out"), _ts("select_anim_back_list_in"))
				p["list_a"] = a
				p["best_a"] = a
		Kind.DECIDE:
			var bp := _ts("select_anim_blink_period")
			p["card_white"] = _tri(t / bp) if t < BLINKS * bp else 0.0
			var rise := _ts("select_anim_badge_rise")
			p["badge_white"] = _u(t, 0.0, rise) if t < rise else 1.0 - _u(t, rise, _ts("select_anim_badge_fall"))
			p["badge_a"] = 0.5 if t < _ts("select_anim_badge_solid_at") else 1.0
	return p


## 共用的閃（ENTER_BOX、OPEN_COURSES）：黃框黃↔白閃到 white_at 變實心白，white_at＋white_hold 之後淡出
func _blink(p: Dictionary, t: float) -> void:
	p["frame_white"] = _tri(t / maxf(_ts("select_anim_blink_period"), 0.001)) if t < _ts("select_anim_white_at") else 1.0
	p["frame_a"] = 1.0 - _u(t, _ts("select_anim_white_at") + _ts("select_anim_white_hold"), _ts("select_anim_frame_fade"))


## 進箱在 t 的換層鍵；genres＝畫曲種層那一半（進箱翻前、返回翻後），否則畫曲名層那一半
func _enter(p: Dictionary, t: float, genres: bool) -> void:
	if genres:
		var fade := 1.0 - _u(t, _ts("select_anim_box_fade_at"), _ts("select_anim_box_fade"))
		p["box_a"] = fade
		p["title_a"] = fade   # chip_a 留 1：畫面那邊曲種層的說明字與「全 N 曲」牌是 chip_a×box_a
		p["away_outer"] = pow(_u(t, _ts("select_anim_fly_outer_at"), _ts("select_anim_fly_outer")), 3.0)
		p["away_inner"] = pow(_u(t, _ts("select_anim_fly_inner_at"), _ts("select_anim_fly_inner")), 3.0)
		p["box_w"] = 1.0 - _out_quad(_u(t, _ts("select_anim_shrink_at"), _ts("select_anim_shrink")))
	else:
		var g := _ts("select_anim_grow_at")
		p["box_w"] = 0.0 if t < g else pow(_u(t, g, _ts("select_anim_grow")), 2.0)
		p["away_inner"] = pow(1.0 - _u(t, _ts("select_anim_slide_inner_at"), _ts("select_anim_slide")), 3.0)
		p["away_outer"] = pow(1.0 - _u(t, _ts("select_anim_slide_outer_at"), _ts("select_anim_slide")), 3.0)
		var c := _u(t, _ts("select_anim_enter_chip_at"), _ts("select_anim_enter_chip"))
		p["chip_a"] = c
		p["sub_a"] = c
		p["title_a"] = c
		p["frame_a"] = 0.0


## 開闔的參數包（沒有換層或決定時的 params）
func _list_params(now: float) -> Dictionary:
	var p := REST.duplicate()
	var phase: float
	var alt: float
	if _opening(now):
		phase = _phase_t
		alt = _alt_t
		if not _full:
			var t := now - _open_t
			p["e"] = _out_quad(_u(t, 0.0, secs("select_anim_open_height")))
			p["chip_a"] = _u(t, secs("select_anim_open_chip_at"), secs("select_anim_open_chip"))
			p["sub_a"] = _u(t, secs("select_anim_open_sub_at"), secs("select_anim_open_sub"))
			p["pop_dx"] = _pop_dx(t)
	else:
		phase = _close_phase
		alt = _close_alt
		var t := now - _close_t
		p["chip_a"] = float(_v0["chip_a"]) * (1.0 - _u(t, 0.0, secs("select_anim_close_chip")))
		p["sub_a"] = float(_v0["sub_a"]) * (1.0 - _out_quad(_u(t, 0.0, secs("select_anim_close_sub"))))
		p["frame_a"] = float(_v0["frame_a"]) * (1.0 - _u(t, 0.0, secs("select_anim_close_frame")))
		p["e"] = float(_v0["e"]) * (1.0 - _u(t, secs("select_anim_close_height_at"), secs("select_anim_close_height")))
	return _glow_alt(p, now, phase, alt)


## 展開開始後 t 秒的 Box 角色圖位移：select_anim_pop_dx 每 1/60 秒一格（第 0 格＝黃框出現那一刻）、格間線性、最後一格之後＝最後一格（0）。
## 固定 60fps 的格、不吃 select_anim_speed
func _pop_dx(t: float) -> float:
	var keys: Variant = _l.values.get("select_anim_pop_dx")
	if not keys is Array or keys.is_empty():
		return 0.0
	var f := maxf(t, 0.0) * 60.0
	var i := floori(f)
	if i >= keys.size() - 1:
		return float(keys[-1])
	return lerpf(float(keys[i]), float(keys[i + 1]), f - i)


## 光暈自 phase、交替自 alt 起算
func _glow_alt(p: Dictionary, now: float, phase: float, alt: float) -> Dictionary:
	var since := now - phase
	var tri := absf(2.0 * fposmod(since / maxf(secs("select_anim_glow_period"), 0.001), 1.0) - 1.0)   # 週期 ≤0（缺鍵）不除 0
	p["glow_a"] = float(p["frame_a"]) * (1.0 - (1.0 - secs("select_anim_glow_min")) * (1.0 - tri))
	_alt_on(p, now, alt)
	return p


## おに／裏交替：原點 alt 起每 select_anim_alt_period（不吃倍率）換一相，第一相おに；中間條沒全開（e＜1）＝おに
func _alt_on(p: Dictionary, now: float, alt: float) -> void:
	var since := now - alt
	p["alt_ura"] = float(p["e"]) >= 1.0 and since >= 0.0 \
			and posmod(floori(since / maxf(secs("select_anim_alt_period"), 0.001)), 2) == 1


## 背景：setup 時呼叫；phase_px＝那一刻的相位（出圖用，平常 0）
func start_bg(now: float, phase_px: float = 0.0) -> void:
	_bg_t0 = now
	_bg_phase = phase_px


## 背景往左捲了多少（0 ≤ 回傳 < 960，px，基準座標）
func bg_offset(now: float) -> float:
	return fposmod(_bg_phase + (now - _bg_t0) * secs("select_anim_bg_px_s"), BG_W)


## 段內進度 0..1（夾住）：自 at 起 dur 秒；dur ≤ 0＝瞬切（at 起 1）
static func _u(t: float, at: float, dur: float) -> float:
	if dur <= 0.0:
		return 1.0 if t >= at else 0.0
	return clampf((t - at) / dur, 0.0, 1.0)


## 三角波：frac(x) 0 → 0、0.5 → 1、1 → 0
static func _tri(x: float) -> float:
	return 1.0 - absf(2.0 * fposmod(x, 1.0) - 1.0)


static func _out_quad(u: float) -> float:
	return 1.0 - (1.0 - u) * (1.0 - u)
