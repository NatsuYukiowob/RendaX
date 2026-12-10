extends GutTest

# BuiltinSkin：把包在 APK 裡的皮膚 zip 展開成 <parent>/Default（stamp 相符就不重展、改版就整棵換、名字不安全就整次失敗）。

var _tmp := ""
var _parent := ""


func before_each() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_builtin_skin_%d" % Time.get_ticks_usec())
	_parent = _tmp.path_join("skins")


func after_each() -> void:
	WavFixture.rm_rf(_tmp)


func _zip(zname: String, entries: Dictionary) -> String:
	var p := _tmp.path_join("zips").path_join(zname)
	ZipFixture.make(p, entries)
	return p


func _read(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)


func _put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _leftovers() -> Array:
	var out := []
	for d in ["Default", "Default.tmp"]:
		if DirAccess.dir_exists_absolute(_parent.path_join(d)):
			out.append(d)
	if FileAccess.file_exists(_parent.path_join("Default.stamp")):
		out.append("Default.stamp")
	return out


func test_first_call_extracts_every_entry_and_writes_the_stamp() -> void:
	# 名字都在根：引擎的 ZIPPacker 會替子資料夾自動加目錄項（以 "/" 結尾），而目錄項算不安全；子資料夾由真的 zip 那條測
	var entries := {"a.txt": "AAA", "b.bin": PackedByteArray([0, 1, 2, 255]), "empty.txt": ""}
	var z := _zip("a.zip", entries)
	var root := BuiltinSkin.ensure(_parent, z)
	assert_eq(root, _parent.path_join("Default"))
	for n: String in entries:
		var want: Variant = entries[n]
		if want is String:
			want = (want as String).to_utf8_buffer()
		assert_eq(_read(root.path_join(n)), want, n)
		assert_true(FileAccess.file_exists(root.path_join(n)), n)
	assert_eq(FileAccess.get_file_as_string(_parent.path_join("Default.stamp")), FileAccess.get_md5(z))
	assert_ne(FileAccess.get_md5(z), "")
	assert_false(DirAccess.dir_exists_absolute(_parent.path_join("Default.tmp")))
	assert_push_warning_count(0)


func test_second_call_with_matching_stamp_does_not_rewrite() -> void:
	var z := _zip("a.zip", {"a.txt": "AAA"})
	var root := BuiltinSkin.ensure(_parent, z)
	_put(root.path_join("a.txt"), "edited")
	assert_eq(BuiltinSkin.ensure(_parent, z), root)
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "edited", "沒重展開")


func test_changed_zip_replaces_the_old_tree() -> void:
	var a := _zip("a.zip", {"a.txt": "old", "b.txt": "B"})
	var root := BuiltinSkin.ensure(_parent, a)
	var b := _zip("b.zip", {"a.txt": "new"})
	assert_eq(BuiltinSkin.ensure(_parent, b), root)
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "new")
	assert_false(FileAccess.file_exists(root.path_join("b.txt")))
	assert_eq(FileAccess.get_file_as_string(_parent.path_join("Default.stamp")), FileAccess.get_md5(b))


func test_changed_zip_replaces_a_tree_holding_hidden_entries() -> void:
	var a := _zip("a.zip", {"a.txt": "old"})
	var root := BuiltinSkin.ensure(_parent, a)
	_put(root.path_join(".hidden"), "h")
	_put(root.path_join(".cache/x"), "x")
	_put(root.path_join("sub/.dot"), "d")
	var b := _zip("b.zip", {"a.txt": "new"})
	assert_eq(BuiltinSkin.ensure(_parent, b), root)
	assert_push_warning_count(0)
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "new")
	assert_false(FileAccess.file_exists(root.path_join(".hidden")))
	assert_false(DirAccess.dir_exists_absolute(root.path_join(".cache")))
	assert_false(DirAccess.dir_exists_absolute(root.path_join("sub")))
	assert_eq(FileAccess.get_file_as_string(_parent.path_join("Default.stamp")), FileAccess.get_md5(b))


## 受害資料夾：放在測試暫存資料夾裡，連結指到它；ensure 清舊東西時不可跟著連結刪到這裡
func _victim() -> String:
	var v := _tmp.path_join("victim")
	_put(v.path_join("keep.txt"), "K")
	_put(v.path_join("deep/keep2.txt"), "K2")
	return v


func _link(at: String, target: String) -> bool:
	DirAccess.make_dir_recursive_absolute(at.get_base_dir())
	return DirAccess.open(at.get_base_dir()).create_link(target, at) == OK


func _assert_victim_intact(v: String) -> void:
	assert_eq(FileAccess.get_file_as_string(v.path_join("keep.txt")), "K", "受害資料夾的檔還在")
	assert_eq(FileAccess.get_file_as_string(v.path_join("deep/keep2.txt")), "K2", "受害資料夾的子資料夾還在")


func test_default_that_is_a_link_is_replaced_without_touching_the_target() -> void:
	var v := _victim()
	if not _link(_parent.path_join("Default"), v):
		pending("這個平台建不出符號連結")
		return
	var z := _zip("a.zip", {"a.txt": "AAA"})
	var root := BuiltinSkin.ensure(_parent, z)
	assert_eq(root, _parent.path_join("Default"))
	assert_false(DirAccess.open(_parent).is_link("Default"), "換成真的資料夾")
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "AAA")
	_assert_victim_intact(v)


func test_link_inside_old_tree_is_removed_without_touching_the_target() -> void:
	var v := _victim()
	var a := _zip("a.zip", {"a.txt": "old"})
	var root := BuiltinSkin.ensure(_parent, a)
	if not _link(root.path_join("sub/lnk"), v):
		pending("這個平台建不出符號連結")
		return
	var b := _zip("b.zip", {"a.txt": "new"})
	assert_eq(BuiltinSkin.ensure(_parent, b), root)
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "new")
	assert_false(DirAccess.dir_exists_absolute(root.path_join("sub")))
	_assert_victim_intact(v)


func test_stamp_and_tmp_that_are_links_are_replaced_without_touching_the_target() -> void:
	var v := _victim()
	if not _link(_parent.path_join("Default.tmp"), v) or not _link(_parent.path_join("Default.stamp"), v):
		pending("這個平台建不出符號連結")
		return
	var z := _zip("a.zip", {"a.txt": "AAA"})
	var root := BuiltinSkin.ensure(_parent, z)
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "AAA")
	assert_eq(FileAccess.get_file_as_string(_parent.path_join("Default.stamp")), FileAccess.get_md5(z))
	_assert_victim_intact(v)


func test_leftover_tmp_or_missing_stamp_starts_over() -> void:
	var z := _zip("a.zip", {"a.txt": "AAA"})
	_put(_parent.path_join("Default.tmp/junk.txt"), "x")
	_put(_parent.path_join("Default/half.txt"), "x")   # 沒有 stamp：不能信
	var root := BuiltinSkin.ensure(_parent, z)
	assert_eq(root, _parent.path_join("Default"))
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "AAA")
	assert_false(FileAccess.file_exists(root.path_join("half.txt")))
	assert_false(DirAccess.dir_exists_absolute(_parent.path_join("Default.tmp")))


func test_stamp_without_default_folder_starts_over() -> void:
	var z := _zip("a.zip", {"a.txt": "AAA"})
	_put(_parent.path_join("Default.stamp"), FileAccess.get_md5(z))
	var root := BuiltinSkin.ensure(_parent, z)
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "AAA")


## 引擎的 ZIPPacker 會替含 "/" 的名字自動加目錄項，且不肯寫危險名字；所以先用同長度的佔位名寫入，
## 再把 local header 與 central directory 裡的名字位元組換掉，這樣整包只有那一個項目帶指定的名字。
func _zip_patched(zname: String, entries: Dictionary, fake: String, real: String) -> String:
	var z := _zip(zname, entries)
	var bytes := _read(z)
	var fb := fake.to_utf8_buffer()
	var bb := real.to_utf8_buffer()
	var hits := 0
	for at in range(0, bytes.size() - fb.size() + 1):
		if bytes.slice(at, at + fb.size()) == fb:
			for k in bb.size():
				bytes[at + k] = bb[k]
			hits += 1
	assert_eq(hits, 2, "夾具：local header 與 central directory 各一處")
	var f := FileAccess.open(z, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return z


func _assert_unsafe(bad: String) -> void:
	var z := _zip_patched("bad.zip", {"ok.txt": "fine", "Q".repeat(bad.length()): "evil"}, "Q".repeat(bad.length()), bad)
	var zf := ZipFile.new()
	assert_eq(zf.open(z), OK, "zip 本身是好的")
	assert_true(bad in zf.names(), "zip 裡真的有這個名字：" + bad)
	zf.close()
	assert_eq(BuiltinSkin.ensure(_parent, z), "", bad)
	assert_push_warning_count(1)
	assert_eq(_leftovers(), [], bad)
	assert_false(FileAccess.file_exists(_parent.path_join("evil.txt")), bad)
	assert_false(FileAccess.file_exists(_tmp.path_join("evil.txt")), bad)


func test_dotdot_entry_name_fails() -> void:
	_assert_unsafe("../evil.txt")


func test_dotdot_in_the_middle_fails() -> void:
	_assert_unsafe("a/../evil.txt")


func test_absolute_entry_name_fails() -> void:
	_assert_unsafe("/evil.txt")


func test_backslash_entry_name_fails() -> void:
	_assert_unsafe("x\\evil.txt")


func test_directory_entry_fails() -> void:
	_assert_unsafe("dir/")


func test_corrupt_entry_fails_instead_of_writing_an_empty_file() -> void:
	var z := _zip("c.zip", {"a.txt": "HELLO-HELLO-HELLO-HELLO"})
	assert_eq(_read(z).decode_u16(8), 8, "夾具：用 deflate（壞掉的位元組才會被 CRC／解壓擋下）")
	var bytes := _read(z)
	var data_at := 30 + "a.txt".length()   # local header 之後就是資料
	bytes[data_at + 2] ^= 0xFF   # 壞一個位元組：解壓或 CRC 對不上，ZipFile.read 回空
	var f := FileAccess.open(z, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	assert_eq(BuiltinSkin.ensure(_parent, z), "")
	assert_engine_error_count(1)   # 引擎自己印的 decompress 失敗；不比對文字，訊息措辭會隨引擎版本變
	assert_push_warning_count(1)
	assert_eq(_leftovers(), [])


func test_failure_keeps_no_stale_tree_from_an_older_zip() -> void:
	var a := _zip("a.zip", {"a.txt": "old"})
	BuiltinSkin.ensure(_parent, a)
	var bad := _zip("bad.zip", {"../evil.txt": "evil"})
	assert_eq(BuiltinSkin.ensure(_parent, bad), "")
	assert_push_warning_count(1)
	assert_eq(_leftovers(), [])


func test_missing_zip_fails_with_one_warning() -> void:
	assert_eq(BuiltinSkin.ensure(_parent, _tmp.path_join("nope.zip")), "")
	assert_push_warning_count(1)
	assert_eq(_leftovers(), [])


func test_unwritable_parent_fails_with_one_warning() -> void:
	var z := _zip("a.zip", {"a.txt": "AAA"})
	_put(_parent, "I am a file")   # parent 的位置是檔案
	assert_eq(BuiltinSkin.ensure(_parent, z), "")
	assert_engine_error_count(1)   # DirAccess.make_dir_recursive 自己印的失敗；不比對文字，訊息措辭會隨引擎版本變
	assert_push_warning_count(1)


func test_default_parent_is_under_user_data_dir() -> void:
	assert_eq(BuiltinSkin.default_parent(), OS.get_user_data_dir().path_join("skins"))


func test_real_builtin_zip_extracts_and_loads_as_a_skin() -> void:
	var root := BuiltinSkin.ensure(_parent)
	assert_eq(root, _parent.path_join("Default"))
	var sk := SkinLoader.new(root)
	var want: Array[String] = [
		"Image/04.EnsoGame/Gauge/Soul_Anime.png",
		"Image/04.EnsoGame/Effects/Hit_Explosion.png",
		"Font/Default.otf",
	]
	var got := Array(sk.missing())
	got.sort()
	want.sort()
	assert_eq(got, want, "只缺那三項刻意不提供的")
	assert_not_null(sk.texture("Image/05.Result/Panel.png"))
	var z := ZipFile.new()
	assert_eq(z.open(BuiltinSkin.ZIP), OK)
	for i in z.count():
		assert_eq(FileAccess.get_size(root.path_join(z.names()[i])), z.size(i), z.names()[i])
	z.close()


func _stamp_case(keep_chars: int) -> void:
	var z := _zip("a.zip", {"a.txt": "AAA"})
	var root := BuiltinSkin.ensure(_parent, z)
	_put(root.path_join("a.txt"), "edited")
	_put(_parent.path_join("Default.stamp"), FileAccess.get_md5(z).substr(0, keep_chars))
	assert_eq(BuiltinSkin.ensure(_parent, z), root)
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "AAA", "stamp 不符：重展開")
	assert_eq(FileAccess.get_file_as_string(_parent.path_join("Default.stamp")), FileAccess.get_md5(z))


func test_empty_stamp_starts_over() -> void:
	_stamp_case(0)


func test_stamp_that_is_a_prefix_of_the_md5_starts_over() -> void:
	_stamp_case(10)


# 空路徑與相對路徑會落在目前工作目錄底下：不放罐頭，只確認呼叫後那裡沒有冒出東西（有迴歸才會出現；出現了就清掉）。
func _cwd_has(name: String) -> bool:
	return DirAccess.dir_exists_absolute(name) or FileAccess.file_exists(name)


func test_empty_parent_fails_without_touching_the_working_directory() -> void:
	var names := ["Default", "Default.tmp", "Default.stamp"]
	for n: String in names:
		if _cwd_has(n):
			pending("工作目錄底下已有 " + n + "，不動它")
			return
	var z := _zip("a.zip", {"a.txt": "AAA"})
	var got := BuiltinSkin.ensure("", z)
	var appeared: Array = names.filter(_cwd_has)
	for n: String in appeared:
		WavFixture.rm_rf(n)
		DirAccess.remove_absolute(n)
	assert_eq(got, "")
	assert_push_warning_count(1)
	assert_eq(appeared, [], "工作目錄底下沒有冒出東西")


func test_relative_parent_fails_without_touching_the_working_directory() -> void:
	var rel := "bs_rel_%d" % Time.get_ticks_usec()
	var z := _zip("a.zip", {"a.txt": "AAA"})
	var got := BuiltinSkin.ensure(rel, z)
	var appeared := _cwd_has(rel)
	WavFixture.rm_rf(rel)
	assert_eq(got, "")
	assert_push_warning_count(1)
	assert_false(appeared, "工作目錄底下沒有冒出 " + rel)


func test_scheme_parent_fails_without_touching_user_data() -> void:
	var nm := "bs_should_not_exist_%d" % Time.get_ticks_usec()
	var z := _zip("a.zip", {"a.txt": "AAA"})
	var got := BuiltinSkin.ensure("user://" + nm, z)
	var appeared := DirAccess.dir_exists_absolute(OS.get_user_data_dir().path_join(nm))
	WavFixture.rm_rf(OS.get_user_data_dir().path_join(nm))
	assert_eq(got, "")
	assert_push_warning_count(1)
	assert_false(appeared, "user data 底下沒有冒出 " + nm)


func test_default_that_is_a_file_is_replaced() -> void:
	var z := _zip("a.zip", {"a.txt": "AAA"})
	_put(_parent.path_join("Default"), "I am a file")
	var root := BuiltinSkin.ensure(_parent, z)
	assert_eq(root, _parent.path_join("Default"))
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "AAA")


func test_tmp_that_is_a_file_is_replaced() -> void:
	var z := _zip("a.zip", {"a.txt": "AAA"})
	_put(_parent.path_join("Default.tmp"), "I am a file")
	var root := BuiltinSkin.ensure(_parent, z)
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "AAA")
	assert_false(FileAccess.file_exists(_parent.path_join("Default.tmp")))


func test_stamp_that_is_a_folder_is_replaced() -> void:
	var z := _zip("a.zip", {"a.txt": "AAA"})
	_put(_parent.path_join("Default.stamp/inner.txt"), "x")
	var root := BuiltinSkin.ensure(_parent, z)
	assert_eq(FileAccess.get_file_as_string(root.path_join("a.txt")), "AAA")
	assert_eq(FileAccess.get_file_as_string(_parent.path_join("Default.stamp")), FileAccess.get_md5(z))


func test_size_ok_checks_the_file_on_disk() -> void:
	var p := _tmp.path_join("f.bin")
	_put(p, "12345")
	assert_true(BuiltinSkin._size_ok(p, 5), "大小相符")
	assert_false(BuiltinSkin._size_ok(p, 6), "檔案比預期短")
	assert_false(BuiltinSkin._size_ok(_tmp.path_join("nope.bin"), 0), "檔案不存在")
	var e := _tmp.path_join("empty.bin")
	_put(e, "")
	assert_true(BuiltinSkin._size_ok(e, 0), "空檔、預期 0")


# 實際失敗點：a 已是檔案，tmp/a 的 make_dir 回 OK，開 tmp/a/b 寫檔才失敗
func test_entry_under_a_file_fails_cleanly() -> void:
	var z := _zip_patched("n.zip", {"a": "file", "QQQ": "child"}, "QQQ", "a/b")
	assert_eq(BuiltinSkin.ensure(_parent, z), "")
	assert_push_warning_count(1)
	assert_eq(_leftovers(), [])
