shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform vec4 vignette_color : source_color = vec4(0.62, 0.035, 0.12, 1.0);

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float edge = max(abs(centered.x), abs(centered.y));
	float radius_fade = smoothstep(0.25, 1.05, edge);
	float alpha = intensity * pulse * radius_fade;
	COLOR = vec4(vignette_color.rgb, alpha);
}
