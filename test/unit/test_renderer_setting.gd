extends GutTest

# project.godot 的 renderer 預設是 Compatibility。
# 兩個鍵都要設：只改 rendering_method 時，引擎預設的 rendering_method.mobile="mobile" 會在手機上蓋過它。


func test_desktop_renderer_is_compatibility() -> void:
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "gl_compatibility")


func test_mobile_override_is_compatibility() -> void:
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile"), "gl_compatibility")
