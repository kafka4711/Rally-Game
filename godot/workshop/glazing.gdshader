shader_type spatial;
// Milchiges Profilglas streut das helle Himmelslicht. Rippen und Dichtungen bleiben lesbar.
varying vec3 world;
uniform vec3 room_origin;
void vertex() {
	world = ((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz-room_origin)/10.5;
}
void fragment() {
	float sky = smoothstep(2.7,4.6,world.y);
	float blur = 0.06*sin(world.x*3.1)+0.04*sin(world.x*6.7);
	float trees = 1.0-smoothstep(3.0+blur,3.55+blur,world.y);
	float reed = sin(world.x*177.0)*(1.0-smoothstep(0.007,0.07,fwidth(world.x)));
	vec3 glass = mix(vec3(0.46,0.57,0.57),vec3(0.78,0.89,0.97),sky);
	glass *= 1.0-0.31*trees+0.035*reed;
	ALBEDO = glass*0.44;
	EMISSION = glass*(0.62+0.55*sky);
	ROUGHNESS = 0.32;
}
