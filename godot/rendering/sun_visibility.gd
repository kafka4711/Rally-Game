extends CompositorEffect
## Der Renderthread erhält ausschließlich einen Richtungsvektor und Renderressourcen.
var direction = Vector3.UP
var mutex = Mutex.new()
var rd: RenderingDevice
var shader: RID
var pipeline: RID
var sampler: RID

func _init():
	effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	var source = load("res://rendering/sun_visibility.glsl") as RDShaderFile
	if source: RenderingServer.call_on_render_thread(prepare.bind(source))

func prepare(source: RDShaderFile):
	rd = RenderingServer.get_rendering_device()
	if not rd: return
	shader = rd.shader_create_from_spirv(source.get_spirv())
	if not shader.is_valid(): return
	pipeline = rd.compute_pipeline_create(shader)
	sampler = rd.sampler_create(RDSamplerState.new())

func set_direction(value: Vector3):
	mutex.lock()
	direction = value
	mutex.unlock()

func binding(index: int, kind: RenderingDevice.UniformType, ids: Array) -> RDUniform:
	var uniform = RDUniform.new()
	uniform.binding = index
	uniform.uniform_type = kind
	for id in ids: uniform.add_id(id)
	return uniform

func _render_callback(_stage: int, data: RenderData):
	if not pipeline.is_valid(): return
	var buffers = data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers: return
	var size = buffers.get_internal_size()
	if size.x < 1 or size.y < 1: return
	var scene = data.get_render_scene_data()
	mutex.lock()
	var light = scene.get_cam_transform().basis.inverse()*direction
	mutex.unlock()
	var params = PackedFloat32Array([light.x,light.y,light.z,0]).to_byte_array()
	for view in buffers.get_view_count():
		var uniforms = [
			binding(0,RenderingDevice.UNIFORM_TYPE_IMAGE,[buffers.get_color_layer(view)]),
			binding(1,RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,[sampler,buffers.get_depth_layer(view)]),
			binding(2,RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER,[scene.get_uniform_buffer()])]
		var group = UniformSetCacheRD.get_cache(shader,0,uniforms)
		var commands = rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(commands,pipeline)
		rd.compute_list_bind_uniform_set(commands,group,0)
		rd.compute_list_set_push_constant(commands,params,params.size())
		rd.compute_list_dispatch(commands,ceili(size.x/8.0),ceili(size.y/8.0),1)
		rd.compute_list_end()

func _notification(what):
	if what == NOTIFICATION_PREDELETE and rd:
		if shader.is_valid(): rd.free_rid(shader)
		if sampler.is_valid(): rd.free_rid(sampler)
