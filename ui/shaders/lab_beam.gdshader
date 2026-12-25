shader_type canvas_item;
render_mode unshaded;

uniform sampler2D floor_grid : filter_nearest, repeat_disable;
uniform ivec2 grid_size;
uniform vec2 world_offset;
uniform vec2 viewer;
uniform vec2 heading = vec2(1.0, 0.0);
uniform bool has_viewer = false;
uniform bool lamp_on = false;
uniform bool low_quality = false;
uniform float charge_gain = 1.0;
uniform float blackout = 0.0;
uniform bool markers = false;
uniform vec2 fixture_a;
uniform vec2 fixture_b;
uniform vec3 tint_a;
uniform vec3 tint_b;
uniform vec3 ambient_color = vec3(0.39, 0.44, 0.48);
uniform vec3 blackout_color = vec3(0.21, 0.24, 0.27);
uniform vec2 wall_fade = vec2(2.0, 8.0);
uniform vec3 beam_color = vec3(1.60, 1.35, 0.99);
varying vec2 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

bool is_floor(ivec2 cell) {
	if (any(lessThan(cell, ivec2(0))) || any(greaterThanEqual(cell, grid_size))) {
		return false;
	}
	return texelFetch(floor_grid, cell, 0).r > 0.5;
}

// Bounded supercover traversal. Only the first face can receive wall light.
float exposure(vec2 point, float distance_px, bool wall) {
	vec2 start = viewer / 48.0;
	vec2 finish = point / 48.0;
	vec2 ray = finish - start;
	ivec2 cell = ivec2(floor(start));
	ivec2 target = ivec2(floor(finish));
	ivec2 step = ivec2(sign(ray));
	vec2 stride = 1.0 / max(abs(ray), vec2(0.000001));
	vec2 edge = (vec2(cell) + max(vec2(step), vec2(0.0)) - start) * vec2(step) * stride;
	if (step.x == 0) { edge.x = 1e6; }
	if (step.y == 0) { edge.y = 1e6; }
	for (int i = 0; i < 12; i++) {
		if (all(equal(cell, target))) { return 1.0; }
		float crossing = min(edge.x, edge.y);
		if (abs(edge.x - edge.y) < 0.00001) {
			if (!is_floor(cell + ivec2(step.x, 0)) || !is_floor(cell + ivec2(0, step.y))) {
				return 0.0;
			}
			cell += step;
			edge += stride;
		} else if (edge.x < edge.y) {
			cell.x += step.x;
			edge.x += stride.x;
		} else {
			cell.y += step.y;
			edge.y += stride.y;
		}
		if (!is_floor(cell)) {
			if (wall && all(equal(cell, target))) {
				return 1.0 - smoothstep(wall_fade.x, wall_fade.y, (1.0 - crossing) * distance_px);
			}
			return 0.0;
		}
	}
	return 0.0;
}

void fragment() {
	vec2 point = world_point - world_offset;
	vec2 offset = point - viewer;
	float distance_px = length(offset);
	float near_pool = 1.0 - smoothstep(34.0, 82.0, distance_px);
	float angular = dot(heading, offset / max(distance_px, 0.001));
	float beam = 0.0;
	if (lamp_on) {
		beam = smoothstep(0.838671, 0.891007, angular)
			* (1.0 - smoothstep(100.0, 220.0, distance_px));
	}
	bool wall = !is_floor(ivec2(floor(point / 48.0)));
	vec3 practical = vec3(0.0);
	if (!markers && !low_quality && !wall && distance_px < 144.0) {
		vec2 cell = floor(point / 48.0);
		float practical_range = 1.0 - smoothstep(104.0, 144.0, distance_px);
		practical += float(all(equal(cell, floor(fixture_a / 48.0)))) * tint_a * (1.0 - smoothstep(3.0, 26.0, length(point - fixture_a)));
		practical += float(all(equal(cell, floor(fixture_b / 48.0)))) * tint_b * (1.0 - smoothstep(3.0, 26.0, length(point - fixture_b)));
		practical *= practical_range;
	}
	float seen = 0.0;
	if (has_viewer && (near_pool > 0.0 || beam > 0.0 || practical.r > 0.0) && (!wall || !low_quality)) {
		seen = exposure(point, distance_px, wall);
	}

	if (markers) {
		float sight = distance_px <= 72.0 ? 1.0 : beam;
		COLOR.a *= float(!wall) * seen * smoothstep(0.0, 0.13, sight);
		COLOR.rgb *= mix(0.70, 0.92, near_pool);
	} else {
		vec3 ambient = mix(ambient_color, blackout_color, blackout);
		ambient *= mix(0.65, 1.0, 1.0 - smoothstep(60.0, 270.0, distance_px));
		vec3 lit = vec3(0.46, 0.50, 0.51) * near_pool;
		lit += beam_color * beam * charge_gain;
		COLOR.rgb *= ambient + (lit + practical) * seen;
	}
}
