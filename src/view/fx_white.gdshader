shader_type canvas_item;
// 閃白：rgb ＝ mix(素材 rgb, 白, w)，alpha 不變。說明與 GDScript 版公式在 src/view/fx_white.gd（FxWhite）；改公式要兩邊一起改。
// w 由清單項目的 "mod" 的 r 帶進來（FxComponent 檔頭）：頂點色在 vertex() 裡就是 mod，取出 w 後把頂點色的 rgb 換回白，
// fragment 的 COLOR（＝貼圖 × 頂點色）才是素材原色 × mod 的 alpha。

varying float w;

void vertex() {
	w = COLOR.r;
	COLOR.rgb = vec3(1.0);
}

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, vec3(1.0), w);
}
