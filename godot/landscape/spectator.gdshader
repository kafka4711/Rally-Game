shader_type spatial;
// Alle Winkel hängen an der Simulationszeit. So friert die Menge in der Pause ein.
uniform vec3 jackets[12];
uniform vec3 denim[5];
uniform vec3 faces[6];

// Je drei Texel bilden die Zeilen der Bindematrix eines Knochens.
// Linearfilterung interpoliert zwischen den vorberechneten Posen.
uniform sampler2D poses : filter_linear, repeat_disable;

mat4 skin(float bone, float frame, vec2 pixel) {
	vec2 uv = (vec2(3.0*bone,frame)+vec2(0.5))*pixel;
	vec2 dx = vec2(pixel.x,0.0);
	return transpose(mat4(textureLod(poses,uv,0.0),textureLod(poses,uv+dx,0.0),
		textureLod(poses,uv+dx*2.0,0.0),vec4(0,0,0,1)));
}

mat4 pose_at(vec2 bones, float weight, float frame, vec2 pixel) {
	mat4 m = skin(bones.x,frame,pixel);
	if (weight < 0.999) m = m*weight + skin(bones.y,frame,pixel)*(1.0-weight);
	return m;
}

void vertex() {
	int seed = int(INSTANCE_CUSTOM.w+0.5);
	int fabric = int(UV2.x+0.5);
	vec3 dye = vec3(1.0);
	if (fabric == 1) dye = jackets[seed%12];
	if (fabric == 2) dye = denim[(seed/12)%5];
	if (fabric == 3) dye = faces[(seed/60)%6];
	vec3 tint = COLOR.rgb*dye;
	COLOR.rgb = OUTPUT_IS_SRGB ? tint : pow(tint,vec3(2.2));

	vec2 pixel = 1.0/vec2(textureSize(poses,0));
	mat4 pose = pose_at(UV,COLOR.a,INSTANCE_CUSTOM.x,pixel);
	float blend = INSTANCE_CUSTOM.z;
	if (blend>0.0) pose = pose*(1.0-blend)+pose_at(UV,COLOR.a,INSTANCE_CUSTOM.y,pixel)*blend;
	VERTEX = (pose*vec4(VERTEX,1.0)).xyz;
	NORMAL = normalize(mat3(pose)*NORMAL);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = UV2.y;
	SPECULAR = mix(0.52,0.18,ROUGHNESS);
}
