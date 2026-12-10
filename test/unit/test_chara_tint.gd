extends GutTest

# 咚醬換色：素材是紅臉青身，換色後是青臉紅身——兩個主色互換，米白、黑框、嘴巴的深紅不變。
# 這裡驗 GDScript 版（CharaTint.apply，跟 shader 同一個公式）；shader 本身 headless 跑不到。
# 期望值是測試自己的一份（素材色、換色後的顏色），不讀 CharaTint 的常數。

const FACE := Color8(246, 72, 40)  # 素材的紅臉＝換色後的紅身
const BODY := Color8(104, 190, 190)  # 素材的青身＝換色後的青臉
const CREAM := Color8(246, 238, 222)
const MOUTH := Color8(220, 20, 4)  # 嘴巴：不變（(218,21,0) → (216,20,0)）
const TOL := 1.5 / 255.0

var _settings_path := ""


func before_each() -> void:
	_settings_path = OS.get_user_data_dir().path_join("test_chara_tint_%d.json" % Time.get_ticks_usec())
	Settings.path = _settings_path


func after_each() -> void:
	Settings.path = Settings.DEFAULT_PATH
	if FileAccess.file_exists(_settings_path):
		DirAccess.remove_absolute(_settings_path)


## 寫設定檔給 Settings.path（不寫＝沒有設定檔）
func _write_settings(d: Dictionary) -> void:
	var f := FileAccess.open(_settings_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()


func _near(got: Color, want: Color, tag: String) -> void:
	for ch: String in ["r", "g", "b", "a"]:
		assert_almost_eq(float(got[ch]), float(want[ch]), TOL, "%s：%s（得 %s，應 %s）" % [tag, ch, got, want])


func test_face_and_body_swap() -> void:
	_near(CharaTint.apply(FACE), BODY, "紅臉 → 青")
	_near(CharaTint.apply(BODY), FACE, "青身 → 紅")


func test_cream_black_and_mouth_stay() -> void:
	_near(CharaTint.apply(CREAM), CREAM, "米白")
	_near(CharaTint.apply(Color.BLACK), Color.BLACK, "黑")
	_near(CharaTint.apply(Color8(52, 52, 44)), Color8(52, 52, 44), "黑框與米白混出來的灰")
	_near(CharaTint.apply(MOUTH), MOUTH, "嘴巴的深紅（比紅臉暗，不在紅臉＋米白＋黑的範圍裡）")
	_near(CharaTint.apply(MOUTH * Color(0.4, 0.4, 0.4, 1.0)), MOUTH * Color(0.4, 0.4, 0.4, 1.0), "嘴巴跟黑框的反鋸齒")


func test_blends_with_black_and_cream_follow() -> void:
	# 反鋸齒、陰影（×k）、高光（往米白混）：換色後的混色＝混色後的換色（手機 ASTC、雙線性取樣都靠這個）
	var half := Color(0.5, 0.5, 0.5, 1.0)
	_near(CharaTint.apply(FACE * half), BODY * half, "紅臉 × 0.5")
	_near(CharaTint.apply(BODY * half), FACE * half, "青身 × 0.5")
	_near(CharaTint.apply(FACE.lerp(CREAM, 0.3)), BODY.lerp(CREAM, 0.3), "紅臉往米白 30%")
	_near(CharaTint.apply(BODY.lerp(CREAM, 0.6)), FACE.lerp(CREAM, 0.6), "青身往米白 60%")


func test_alpha_and_transparent_kept() -> void:
	_near(CharaTint.apply(Color(FACE, 0.4)), Color(BODY, 0.4), "半透明：只換顏色、alpha 不動")
	_near(CharaTint.apply(Color(0, 0, 0, 0)), Color(0, 0, 0, 0), "全透明")


func test_material_takes_colours_from_constants() -> void:
	# shader 的顏色與門檻只定義在 CharaTint（GDScript 版也用它們），材質建出來時帶進去
	var m := CharaTint.material()
	assert_not_null(m.shader, "掛了 shader")
	assert_eq(m.get_shader_parameter("face"), Vector3(CharaTint.FACE.r, CharaTint.FACE.g, CharaTint.FACE.b))
	assert_eq(m.get_shader_parameter("body"), Vector3(CharaTint.BODY.r, CharaTint.BODY.g, CharaTint.BODY.b))
	assert_eq(m.get_shader_parameter("neutral"), Vector3(CharaTint.NEUTRAL.r, CharaTint.NEUTRAL.g, CharaTint.NEUTRAL.b))
	assert_eq(m.get_shader_parameter("gate"), Vector2(CharaTint.GATE_LO, CharaTint.GATE_HI))


func test_fx_for_katsu_tints_others_do_not() -> void:
	assert_eq(CharaTint.fx_for("katsu"), CharaTint.FX)
	assert_eq(CharaTint.fx_for("don"), "")
	assert_eq(CharaTint.fx_for("???"), "")


func test_fx_from_settings_reads_and_cleans() -> void:
	assert_eq(CharaTint.fx_from_settings(), CharaTint.FX, "沒有設定檔 → 預設 katsu")
	_write_settings({"chara": "don"})
	assert_eq(CharaTint.fx_from_settings(), "")
	_write_settings({"chara": "katsu"})
	assert_eq(CharaTint.fx_from_settings(), CharaTint.FX)
	_write_settings({"chara": "???"})
	assert_eq(CharaTint.fx_from_settings(), CharaTint.FX, "髒值清洗成 katsu")
	_write_settings({"chara": 5})
	assert_eq(CharaTint.fx_from_settings(), CharaTint.FX)
