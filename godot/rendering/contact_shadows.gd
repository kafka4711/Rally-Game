extends Node3D
## Das Sonnenlicht steuert Sichtbarkeit und Richtung seines Compositor-Durchgangs.
var effect
var compositor: Compositor

static func attach(sun: DirectionalLight3D, host = null):
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus": return
	if not host:
		attach_surface(sun)
		return
	var control = new()
	control.name = "Kontaktschatten"
	control.effect = preload("res://rendering/sun_visibility.gd").new()
	if not host.compositor: host.compositor = Compositor.new()
	control.compositor = host.compositor
	var effects = host.compositor.compositor_effects
	effects.append(control.effect)
	host.compositor.compositor_effects = effects
	control.add_to_group("contact_shadows")
	control.visible = sun.get_tree().get_meta("contact_shadows",true)
	sun.add_child(control)

func _ready():
	set_notify_transform(true)
	update_resolve_stage()
	effect.set_direction(global_basis.z.normalized())
	effect.enabled = is_visible_in_tree()

func _process(_dt):
	if is_visible_in_tree(): update_resolve_stage()

func update_resolve_stage():
	# MSAA löst nach transparenten Flächen erneut auf und überschreibt die frühe HDR-Farbe.
	var stage = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT if get_viewport().msaa_3d == Viewport.MSAA_DISABLED else CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	if effect.effect_callback_type != stage: effect.effect_callback_type = stage

func _notification(what):
	if what == NOTIFICATION_TRANSFORM_CHANGED and effect:
		effect.set_direction(global_basis.z.normalized())
	if what == NOTIFICATION_VISIBILITY_CHANGED and effect:
		effect.enabled = is_visible_in_tree()

func _exit_tree():
	if compositor:
		var effects = compositor.compositor_effects
		effects.erase(effect)
		compositor.compositor_effects = effects

## Die enge Werkstatt verwendet weiterhin den kurzen Kontaktstrahl für ihr Fensterlicht.
static func attach_surface(sun: DirectionalLight3D):
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in [Vector3(-1,-1,0), Vector3(3,-1,0), Vector3(-1,3,0)]:
		surface.add_vertex(p)
	var material = ShaderMaterial.new()
	material.shader = preload("res://rendering/contact_shadows.gdshader")
	material.render_priority = Material.RENDER_PRIORITY_MIN
	surface.set_material(material)
	var pass_mesh = MeshInstance3D.new()
	pass_mesh.name = "Kontaktschatten"
	pass_mesh.mesh = surface.commit()
	pass_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pass_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	pass_mesh.add_to_group("contact_shadows")
	pass_mesh.visible = sun.get_tree().get_meta("contact_shadows",true)
	sun.add_child(pass_mesh)
	RenderingServer.instance_set_ignore_culling(pass_mesh.get_instance(), true)
