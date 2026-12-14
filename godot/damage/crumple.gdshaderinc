uniform mat4 mesh_to_body;
uniform mat4 body_to_mesh;
uniform int dent_count = 0;
uniform vec4 anchors[8];
uniform vec4 dents[8];
uniform vec4 paint : source_color = vec4(1.0);
uniform sampler2D livery : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform float roughness = 0.6;
uniform float specular = 0.35;
uniform float cutout = 0.0;

#ifndef LENS
varying vec3 shell_m;
#endif

void vertex() {
	#ifdef LENS
	longitudinal = (mesh_to_body * vec4(VERTEX,1.0)).x;
	#else
	// Die Schmutzmaske haftet auch bei einer Verformung am ursprünglichen Blech.
	shell_m = (mesh_to_body * vec4(VERTEX,1.0)).xyz;
	#endif
	if (dent_count > 0) {
		vec3 original = (mesh_to_body * vec4(VERTEX, 1.0)).xyz;
		vec3 displaced = original;
		mat3 jacobian = mat3(1.0);
		bool affected = false;
		for (int i = 0; i < dent_count; i++) {
			vec3 offset = original - anchors[i].xyz;
			float radius2 = anchors[i].w * anchors[i].w;
			float weight = 1.0 - dot(offset, offset) / radius2;
			if (weight <= 0.0) { continue; }
			affected = true;
			vec3 push = dents[i].xyz * dents[i].w;
			displaced += push * weight * weight;
			vec3 grad = (-4.0 * weight / radius2) * offset;
			jacobian += mat3(push * grad.x, push * grad.y, push * grad.z);
		}
		if (affected) {
			VERTEX = (body_to_mesh * vec4(displaced, 1.0)).xyz;
			if (abs(determinant(jacobian)) > 0.01) {
				mat3 transform = mat3(body_to_mesh) * jacobian * mat3(mesh_to_body);
				NORMAL = normalize(transpose(inverse(transform)) * NORMAL);
			}
		}
	}
}
