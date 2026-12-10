extends GutTest
## PrivateFixtures：路徑拼法，與「私有夾具不在就 pending」。

## 假的 GutTest：只記 pending() 被叫幾次、帶什麼訊息，不動真的測試計數。
class FakeTest:
	extends GutTest
	var pending_msgs: Array[String] = []

	func pending(text := "") -> void:
		pending_msgs.append(text)


func test_path_joins_under_private_dir() -> void:
	assert_eq(PrivateFixtures.path("tja/x"), "res://test/private/tja/x")


func test_missing_reports_pending_for_absent_fixture() -> void:
	var fake := FakeTest.new()
	autofree(fake)
	assert_true(PrivateFixtures.missing(fake, "tja/__no_such_fixture__.tja"))
	assert_eq(fake.pending_msgs, ["沒有私有夾具：tja/__no_such_fixture__.tja"])


func test_missing_agrees_with_exists() -> void:
	# 私有夾具在不在都對：在 → false 且不 pending；不在 → true 且 pending 一次
	var fake := FakeTest.new()
	autofree(fake)
	var absent := PrivateFixtures.missing(fake, "tja")
	assert_eq(absent, not PrivateFixtures.exists("tja"))
	assert_eq(fake.pending_msgs.size(), 1 if absent else 0)
