// A sheet of paper with a cut-out printed on each side, bendable three ways.
// Vertices are in the part's local space with the pivot at the origin.
//   bend: curves the sheet within its own plane along its length (elbows, knees, sway)
//   curl: curves the sheet toward (+) / away from (-) the camera along its length
//   wrap: rolls the sheet across its width like a cylinder (edges back, middle forward)
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D front_tex : source_color, filter_linear_mipmap;
uniform sampler2D back_tex : source_color, filter_linear_mipmap;
uniform bool has_back = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 axis = vec2(0.0, -1.0);  // unit direction from pivot toward the tip
uniform float length = 1.0;           // metres from pivot to tip
uniform float width = 1.0;            // metres across
uniform float bend = 0.0;             // radians over the whole length
uniform float curl = 0.0;
uniform float wrap = 0.0;             // radians over the whole width
uniform float layer_offset = 0.0;     // stacking nudge toward whoever is looking

// Bend coordinate s (along) by `angle` spread over `len`. t is the offset
// toward the centre of the bend. Returns (new_along, new_toward_centre).
vec2 arc(float s, float t, float angle, float len) {
	if (abs(angle) < 0.0005) {
		return vec2(s, t);
	}
	float r = len / angle;
	float a = s / r;
	return vec2((r - t) * sin(a), r - (r - t) * cos(a));
}

void vertex() {
	vec2 perp = vec2(-axis.y, axis.x);
	float s = dot(VERTEX.xy, axis);
	float t = dot(VERTEX.xy, perp);
	float z = VERTEX.z;

	// Wrap across the width (centre stays put, edges fold back).
	vec2 w = arc(t, -z, wrap, width);
	t = w.x;
	z = -w.y;

	// Only the part beyond the pivot bends; anything behind it stays rigid.
	float back_part = min(s, 0.0);
	float sp = max(s, 0.0);
	vec2 c = arc(sp, z, curl, length);
	z = c.y;
	vec2 b = arc(c.x, t, bend, length);
	s = b.x + back_part;
	t = b.y;

	// Nudge layers toward the viewer so stacking holds from either side.
	vec3 origin_v = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 normal_v = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	float side = dot(normal_v, -origin_v) >= 0.0 ? 1.0 : -1.0;

	VERTEX = vec3(axis * s + perp * t, z + layer_offset * side);
}

void fragment() {
	vec4 c = (FRONT_FACING || !has_back) ? texture(front_tex, UV) : texture(back_tex, UV);
	ALBEDO = c.rgb * tint.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
