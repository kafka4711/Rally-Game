#[compute]
#version 450
// Jede 8×8-Gruppe liest einen gescherten Streifen entlang der projizierten Sonne.
// So teilen Nachbarpixel auch jenseits der ersten Schattenkaskade ihre Tiefenproben.
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0,rgba16f) uniform image2D hdr;
layout(set=0,binding=1) uniform sampler2D camera_depth;
// Die ersten zwei Matrizen des Godot-Szenenpuffers enthalten Reverse-Z und TAA-Versatz.
layout(set=0,binding=2,std140) uniform Camera { mat4 projection; mat4 inverse_projection; } cam;
layout(push_constant,std430) uniform Sun { vec4 direction_view; } sun;
const int STEPS = 48;
const int COLUMNS = STEPS+8;
const int ROWS = 20;
shared float strip[COLUMNS*ROWS];

float fetch_depth(ivec2 p,ivec2 size) {
	if (any(lessThan(p,ivec2(0))) || any(greaterThanEqual(p,size))) return 0.0;
	return texelFetch(camera_depth,p,0).r;
}
ivec2 axes(ivec2 p,bool vertical) {
	return vertical ? p.yx : p;
}
vec2 towards_sun(vec2 ndc,vec4 projected,vec2 size) {
	return (projected.xy-ndc*projected.w)*size*0.5;
}
float depth_at(ivec2 p,ivec2 base,bool vertical,int forward,float slope,ivec2 size) {
	ivec2 q = axes(p-base,vertical);
	int col = forward>0 ? q.x : 7-q.x;
	int row = q.y-int(floor(slope*float(col)))+6;
	if (col<0 || col>=COLUMNS || row<0 || row>=ROWS) return fetch_depth(p,size);
	return strip[col*ROWS+row];
}

void main() {
	ivec2 size = imageSize(hdr);
	ivec2 base = ivec2(gl_WorkGroupID.xy)*8;
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	vec2 inv_size = 1.0/vec2(size);
	vec4 projected = cam.projection*vec4(sun.direction_view.xyz,0.0);
	vec2 center_ndc = (vec2(base)+4.0)*inv_size*2.0-1.0;
	vec2 mean_ray = towards_sun(center_ndc,projected,vec2(size));
	bool vertical = abs(mean_ray.y)>abs(mean_ray.x);
	if (vertical) mean_ray=mean_ray.yx;
	int forward = mean_ray.x<0.0 ? -1 : 1;
	float slope = mean_ray.y/max(abs(mean_ray.x),0.00001);
	for (int i=int(gl_LocalInvocationIndex);i<COLUMNS*ROWS;i+=64) {
		int col=i/ROWS;
		ivec2 q=ivec2(forward>0 ? col : 7-col,i%ROWS-6+int(floor(slope*float(col))));
		strip[i]=fetch_depth(base+axes(q,vertical),size);
	}
	barrier();
	if (any(greaterThanEqual(pixel,size))) return;
	float depth = depth_at(pixel,base,vertical,forward,slope,size);
	if (depth<=0.0) return;
	vec2 ndc = (vec2(pixel)+0.5)*inv_size*2.0-1.0;
	vec4 h = cam.inverse_projection*vec4(ndc,depth,1.0);
	float view_z = -h.z/h.w;
	float range_fade = 1.0-smoothstep(650.0,1700.0,view_z);
	if (range_fade<=0.0) return;

	// Die Lichtgerade ist in projizierten Koordinaten linear. Die Steigung
	// der Tiefe je Bildpunkt gilt auch bei fast parallelem Blick zur Sonne.
	vec2 ray = towards_sun(ndc,projected,vec2(size));
	if (vertical) ray = ray.yx;
	float speed = abs(ray.x);
	if (speed<0.01) return;
	vec2 step_px = ray/speed;
	float depth_step = (projected.z-depth*projected.w)/speed;
	// Die kleinere einseitige Steigung ignoriert Tiefensprünge an Silhouetten.
	vec2 gradient;
	for (int axis=0;axis<2;axis++) {
		ivec2 unit = axis==0 ? ivec2(1,0) : ivec2(0,1);
		float minus = depth-depth_at(pixel-unit,base,vertical,forward,slope,size);
		float plus = depth_at(pixel+unit,base,vertical,forward,slope,size)-depth;
		gradient[axis] = abs(minus)<abs(plus) ? minus : plus;
	}
	float rise = depth_step-dot(gradient,vertical ? step_px.yx : step_px);
	float facing = smoothstep(0.0,max(depth*0.00006,abs(depth_step)*0.08),rise);
	if (facing<=0.0) return;
	float clip_w = 1.0/h.w;
	float world_reach = clamp(view_z*0.28,12.6,58.0);
	float reach = min(float(STEPS),speed*world_reach/max(clip_w+projected.w*world_reach,0.1));
	int count = int(floor(reach));
	if (count<1) return;
	float hard_contact = 0.0;
	vec4 lobes = vec4(0.0);
	for (int i=1;i<=count;i++) {
		float offset = step_px.y*float(i);
		int nearest = int(floor(offset+0.5));
		float fraction = offset-float(nearest);
		ivec2 sample_p = pixel+axes(ivec2(int(sign(step_px.x))*i,nearest),vertical);
		if (any(lessThan(sample_p,ivec2(0))) || any(greaterThanEqual(sample_p,size))) break;
		float d = depth_at(sample_p,base,vertical,forward,slope,size);
		float neighbor = depth_at(sample_p+axes(ivec2(0,int(sign(fraction))),vertical),base,vertical,forward,slope,size);
		// Nur innerhalb derselben Oberfläche zwischen den beiden Pixelzentren filtern.
		if (abs(neighbor-d)<d*0.009) d=mix(d,neighbor,abs(fraction));
		float ray_depth = depth+depth_step*float(i);
		float delta = (d-ray_depth)/max(depth,0.000001);
		float bias = max(0.00042,0.018/max(view_z,1.0));
		float thickness = clamp(0.78/max(view_z,1.0),0.003,0.065)+0.00023*float(i);
		float hit = smoothstep(bias,bias*2.8,delta)*(1.0-smoothstep(thickness*0.55,thickness,delta));
		vec2 edge = min(vec2(sample_p)+0.5,vec2(size-sample_p)-0.5);
		hit *= smoothstep(0.0,6.0,min(edge.x,edge.y))*(1.0-smoothstep(reach*0.74,reach+0.5,float(i)));
		if (i<=4) hard_contact = max(hard_contact,hit);
		lobes[i%4] = max(lobes[i%4],hit);
	}
	float occlusion = max(hard_contact,dot(lobes,vec4(0.25)))*range_fade*facing;
	if (occlusion<=0.001) return;
	vec4 color = imageLoad(hdr,pixel);
	color.rgb *= 1.0-vec3(0.56,0.52,0.45)*occlusion;
	imageStore(hdr,pixel,color);
}
