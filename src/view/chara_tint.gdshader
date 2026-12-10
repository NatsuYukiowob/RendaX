shader_type canvas_item;
// 咚醬的換色：紅臉 ↔ 青身互換，米白、黑框、嘴巴不變。
// 規則與參數的說明在 src/view/chara_tint.gd（CharaTint）；apply() 是同一個公式的 GDScript 版，改公式要兩邊一起改。
// 參數由 CharaTint.material() 從常數帶進來。
// COLOR 進來時已經是「貼圖 × 頂點色（清單的 mod）」：咚醬的 mod 只動 alpha（氣球失敗的淡出），公式對 RGB 是一次齊次，換色先後一樣。

uniform vec3 face;
uniform vec3 body;
uniform vec3 neutral;
uniform vec2 gate;

void fragment() {
	vec3 c = COLOR.rgb;
	vec3 n = normalize(neutral);
	vec3 xf = face - dot(face, n) * n;
	vec3 xb = body - dot(body, n) * n;
	float l = dot(c, n);
	float p = dot(c - l * n, normalize(xf));
	bool red = p > 0.0;
	float t = red ? p / length(xf) : -p / length(xb);
	float s = (l - t * dot(red ? face : body, n)) / length(neutral);
	float w = smoothstep(gate.x, gate.y, s / max(t, 1e-6));
	COLOR.rgb = c + w * t * (red ? body - face : face - body);
}
