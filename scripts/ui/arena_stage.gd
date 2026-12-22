extends SubViewportContainer
## The 3D backdrop behind every screen, built from the 2 m modular pieces in
## res://assets/models. Repeated pieces share one MultiMesh, and the viewport
## renders only when the scene or its size changes.

const MODEL_DIR := "res://assets/models/"
const CATEGORIES := ["arena", "props", "weapons", "champions", "enemies"]
const FIGHTER_SCALE := 1.5
const CAMERA_FOV := 45.0

## Per place: floor mesh, sun colour, ambient colour, sky colour and what
## stands in it. Arena ids match data/arenas.json.
const THEMES := {
	"courtyard": {"floor": "sand_tile", "sun": "ffe2b8", "ambient": "6a6a80", "sky": "1c1a26", "extras": ["banners"]},
	"ember_ring": {"floor": "sand_tile", "sun": "ffb27a", "ambient": "6b4a48", "sky": "24120f", "extras": ["braziers"]},
	"high_ground": {"floor": "floor_tile", "sun": "fff2d8", "ambient": "7b8aa8", "sky": "31486b", "extras": ["pillars", "banners"]},
	"deep_sand": {"floor": "sand_tile", "sun": "ffd899", "ambient": "8a745c", "sky": "4a3522", "extras": []},
	"crucible": {"floor": "floor_tile", "sun": "ff8a55", "ambient": "70342c", "sky": "2b0d0a", "extras": ["braziers", "braziers_front", "gate"]},
	"spike_pit": {"floor": "floor_tile", "sun": "d8dcff", "ambient": "565c78", "sky": "11131f", "extras": ["spikes"]},
	"narrow_gate": {"floor": "floor_tile", "sun": "ffe0b0", "ambient": "5c5866", "sky": "17141c", "extras": ["gate", "pillars"]},
	"grand_stage": {"floor": "floor_tile", "sun": "fff0c8", "ambient": "77668a", "sky": "22163a", "extras": ["banners", "gongs", "braziers"]},
	"blood_moon": {"floor": "sand_tile", "sun": "ff6a70", "ambient": "4a2a48", "sky": "1c0812", "extras": ["pillars", "braziers"]},
	"hall_of_crowns": {"floor": "floor_tile", "sun": "ffd27a", "ambient": "55406a", "sky": "140c22", "extras": ["throne", "pillars", "braziers", "banners"]},
}
## Places for the between-fight screens: the courtyard plus one featured prop.
const FEATURES := {
	"rest": "brazier", "recruit": "banner", "shop": "chest", "reward": "chest",
	"prestige": "training_dummy", "event_sponsor": "chest", "event_armory": "weapon_rack",
	"event_healer": "tent", "event_sparring": "training_dummy", "event_exhibition": "gong",
	"event_royal_box": "crown", "event_old_champion": "shield", "victory": "crown",
}

static var _meshes := {}

var current := ""
var _viewport: SubViewport
var _world: Node3D
var _camera: Camera3D
var _fighters: Node3D
var _fighter_key := ""
var _fighter_spots: Array = []


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)
	resized.connect(_on_resized)


static func mesh_of(model: String) -> Mesh:
	if not _meshes.has(model):
		for category in CATEGORIES:
			var path: String = MODEL_DIR + category + "/" + model + ".glb"
			if ResourceLoader.exists(path):
				var scene: Node = load(path).instantiate()
				var found := scene.find_children("*", "MeshInstance3D", true, false)
				_meshes[model] = found[0].mesh if not found.is_empty() else null
				scene.free()
				break
	return _meshes.get(model)


## Shows a place: an arena id, "courtyard", or a key of FEATURES.
func show_place(place: String) -> void:
	if place == current:
		return
	current = place
	_fighter_key = ""
	_fighter_spots = []
	if _world != null:
		_world.queue_free()
	_world = Node3D.new()
	_viewport.add_child(_world)
	var theme_id := place if THEMES.has(place) else "courtyard"
	var look: Dictionary = THEMES[theme_id]
	_add_lights(look)
	_add_camera()
	_fighters = Node3D.new()
	_world.add_child(_fighters)
	for model in _layout(look, FEATURES.get(place, "")):
		_add_multimesh(model[0], model[1])
	_redraw()


## Stands fighters in the arena. Each spot is [model id, screen x, screen y,
## turn in degrees]: x and y are fractions of the screen where the feet go, so
## they line up with the gaps in the UI at any window size.
func set_fighters(spots: Array) -> void:
	var key := str(spots)
	if key == _fighter_key:
		return
	_fighter_key = key
	_fighter_spots = spots
	_place_fighters()


func _place_fighters() -> void:
	if _fighters == null:
		return
	for child in _fighters.get_children():
		child.queue_free()
	var shape := size if size.y > 0 else Vector2(1280, 720)
	var half := tan(deg_to_rad(CAMERA_FOV) / 2.0)
	for spot in _fighter_spots:
		var mesh := mesh_of(spot[0])
		if mesh == null:
			push_warning("Missing model: " + str(spot[0]))
			continue
		# Cast a ray through that screen point onto the ground.
		var ray := _camera.transform.basis * Vector3(
			(spot[1] - 0.5) * 2.0 * half * shape.x / shape.y, (0.5 - spot[2]) * 2.0 * half, -1.0)
		var at := _camera.position + ray * (-_camera.position.y / ray.y)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		var basis := Basis(Vector3.UP, deg_to_rad(spot[3])).scaled(Vector3.ONE * FIGHTER_SCALE)
		node.transform = Transform3D(basis, at)
		_fighters.add_child(node)
	_redraw()


func _on_resized() -> void:
	_place_fighters()
	_redraw()


## [[model name, [Transform3D, ...]], ...]
func _layout(look: Dictionary, feature: String) -> Array:
	var placed := {}
	var put := func(model: String, x: float, z: float, turn: float = 0.0, y: float = 0.0, scale_by: float = 1.0):
		var basis := Basis(Vector3.UP, deg_to_rad(turn)).scaled(Vector3.ONE * scale_by)
		if not placed.has(model):
			placed[model] = []
		placed[model].append(Transform3D(basis, Vector3(x, y, z)))
	var extras: Array = look["extras"]

	for ix in range(-7, 8):
		for iz in range(-4, 5):
			# Tiles sit just below ground so things stand on y = 0.
			put.call(look["floor"], ix * 2.0, iz * 2.0, 0.0, -0.2)
	for ix in range(-6, 7):
		if not ("gate" in extras and ix >= -1 and ix <= 1):
			put.call("wall_segment", ix * 2.0, -7.0)
		put.call("crowd_stand", ix * 2.0, -8.0, 0.0, 0.9)
	for iz in range(-3, 3):
		for side in [-1.0, 1.0]:
			put.call("wall_segment", side * 12.0, iz * 2.0, 90.0)
	if "gate" in extras:
		put.call("gate", 0.0, -7.0, 0.0, 0.0, 1.5)
	if "pillars" in extras:
		for x in [-9.0, -5.0, 5.0, 9.0]:
			put.call("pillar", x, -5.6, 0.0, 0.0, 1.25)
	if "banners" in extras:
		for x in [-7.0, -3.0, 3.0, 7.0]:
			put.call("banner", x, -6.3, 0.0, 0.0, 1.2)
	if "braziers" in extras:
		for x in [-8.0, -2.6, 2.6, 8.0]:
			put.call("brazier", x, -4.6, 0.0, 0.0, 1.2)
	if "braziers_front" in extras:
		for x in [-6.0, 6.0]:
			put.call("brazier", x, -1.0)
	if "spikes" in extras:
		for x in [-9.0, -7.0, -5.0, 5.0, 7.0, 9.0]:
			for z in [-4.0, -2.0, 0.0]:
				put.call("spike_tile", x, z)
	if "gongs" in extras:
		put.call("gong", -5.0, -5.4)
		put.call("gong", 5.0, -5.4)
	if "throne" in extras:
		put.call("throne", 0.0, -5.2, 0.0, 0.0, 1.3)
	if feature != "":
		var mesh := mesh_of(feature)
		if mesh != null:
			var height: float = mesh.get_aabb().size.y
			put.call(feature, 4.4, -1.0, -20.0, 0.0, clampf(2.4 / maxf(0.1, height), 0.8, 4.0))
	var out: Array = []
	for model in placed:
		out.append([model, placed[model]])
	return out


func _add_multimesh(model: String, transforms: Array) -> void:
	var mesh := mesh_of(model)
	if mesh == null:
		push_warning("Missing model: " + model)
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	_world.add_child(node)


func _add_lights(look: Dictionary) -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(look["sky"])
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(look["ambient"])
	environment.fog_enabled = true
	environment.fog_light_color = Color(look["sky"])
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = 14.0
	environment.fog_depth_end = 30.0
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_world.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(look["sun"])
	sun.light_energy = 0.85
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-48, -32, 0)
	_world.add_child(sun)


func _add_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = CAMERA_FOV
	var from := Vector3(0, 6.0, 9.5)
	_camera.transform = Transform3D(Basis(), from).looking_at(Vector3(0, 0.8, -2.5))
	_world.add_child(_camera)


func _redraw() -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
