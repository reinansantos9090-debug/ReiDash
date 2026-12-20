extends Node3D
## ReiDash - corrida infinita com os personagens do ReiAnix.
## O jogador fica perto da origem e o mundo vem em direcao a ele.

const LANES := [-2.2, 0.0, 2.2]
const GRAVITY := 32.0
const JUMP_VELOCITY := 12.0
const CHARACTERS := [
	{name = "Feliz", file = "play_raposa", color = Color(0.12, 0.55, 0.95)},
	{name = "Filmando", file = "filmando", color = Color(0.92, 0.3, 0.45)},
	{name = "Assistindo", file = "cinema_raposa", color = Color(0.55, 0.35, 0.9)},
	{name = "Divertido", file = "pipoca_raposa", color = Color(0.98, 0.62, 0.15)},
	{name = "Estiloso", file = "video_raposa", color = Color(0.15, 0.8, 0.65)},
	{name = "Sonhando", file = "tablet_raposa", color = Color(0.95, 0.5, 0.8)},
]

var lane := 1
var character := 0
var player: Node3D
var body_parts := {}
var run_time := 0.0
var velocity_y := 0.0
var sliding := 0.0
var speed := 15.0
var distance := 0.0
var coins := 0
var best := 0
var alive := false
var started := false
var spawn_timer := 0.0
var items: Array = []
var scenery: Array = []
var dashes: Array = []
var hud: Label
var menu: Control
var gameover: Control
var gameover_label: Label
var char_buttons: Array = []
var touch_start := Vector2.ZERO
var touch_active := false
var swipe_done := false
var rng := RandomNumberGenerator.new()
var cam: Camera3D
var magnet_t := 0.0
var shield := false
var sneakers_t := 0.0
var multi_t := 0.0
var score := 0.0
var stumble_cd := 0.0
var invuln_t := 0.0
var revived := false
var input_buffer := ""
var buffer_t := 0.0
var shake := 0.0
var bank := 0
var sfx := {}
var music_player: AudioStreamPlayer
var scenario := 0
var chaser: Node3D
var chaser_t := 0.0
var paused := false
var pause_btn: Button
var menu_info: Label
var unlocked: Array = [true, false, false, false, false, false]
var env_ref: Environment
var sky_mat_ref: ProceduralSkyMaterial

func _ready() -> void:
	rng.randomize()
	_load_best()
	_build_environment()
	_build_track()
	_build_player()
	_build_ui()
	_apply_character()
	for sname in ["coin", "jump", "slide", "crash", "power"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://assets/sfx/%s.wav" % sname)
		add_child(p)
		sfx[sname] = p
	music_player = AudioStreamPlayer.new()
	var music: AudioStreamWAV = load("res://assets/sfx/music.wav")
	music.loop_mode = AudioStreamWAV.LOOP_FORWARD
	music.loop_end = music.data.size() / 2
	music_player.stream = music
	music_player.volume_db = -14.0
	add_child(music_player)
	_build_chaser()
	var dust := GPUParticles3D.new()
	dust.amount = 42
	dust.lifetime = 0.55
	dust.position = Vector3(0, 0.12, 0.45)
	var dm := ParticleProcessMaterial.new()
	dm.direction = Vector3(0, 0.45, 1)
	dm.spread = 32.0
	dm.initial_velocity_min = 1.2
	dm.initial_velocity_max = 2.6
	dm.gravity = Vector3(0, 0.6, 0)
	dm.scale_min = 0.7
	dm.scale_max = 1.6
	dust.process_material = dm
	var dust_mesh := SphereMesh.new()
	dust_mesh.radius = 0.09
	dust_mesh.height = 0.18
	dust_mesh.material = _mat(Color(1, 0.95, 0.88, 0.75))
	dust.draw_pass_1 = dust_mesh
	player.add_child(dust)

# ---------- utilidades ----------
func _mat(color: Color, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
	var outline := StandardMaterial3D.new()
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.albedo_color = Color(0.09, 0.07, 0.14)
	outline.cull_mode = BaseMaterial3D.CULL_FRONT
	outline.grow_enabled = true
	outline.grow_amount = 0.034
	m.next_pass = outline
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

func _tex_mat(path: String, uv := Vector3(1, 1, 1)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path)
	m.uv1_scale = uv
	m.roughness = 0.9
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, emission := 0.0) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = _mat(color, emission)
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(inst)
	return inst

func _sphere(parent: Node3D, radius: float, pos: Vector3, color: Color, scale_v := Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 24
	mesh.rings = 16
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = _mat(color)
	inst.position = pos
	inst.scale = scale_v
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(inst)
	return inst

func _capsule(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = _mat(color)
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(inst)
	return inst

func _load_best() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://reidash.cfg") == OK:
		best = int(cfg.get_value("recordes", "distancia", 0))
		character = clampi(int(cfg.get_value("personagem", "indice", 0)), 0, CHARACTERS.size() - 1)
		bank = int(cfg.get_value("banco", "moedas", 0))
		for i in range(CHARACTERS.size()):
			unlocked[i] = bool(cfg.get_value("desbloqueados", str(i), i == 0))

func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("recordes", "distancia", best)
	cfg.set_value("personagem", "indice", character)
	cfg.set_value("banco", "moedas", bank)
	for i in range(CHARACTERS.size()):
		cfg.set_value("desbloqueados", str(i), unlocked[i])
	cfg.save("user://reidash.cfg")

# ---------- cenario ----------
func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -32, 0)
	sun.light_energy = 1.08
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.55, 0.95)
	sky_mat.sky_horizon_color = Color(0.75, 0.88, 1.0)
	sky_mat.ground_bottom_color = Color(0.3, 0.45, 0.35)
	sky_mat.ground_horizon_color = Color(0.75, 0.88, 1.0)
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	sky_mat_ref = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.34
	e.fog_enabled = true
	e.fog_light_color = Color(0.78, 0.88, 1.0)
	e.fog_density = 0.0022
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.tonemap_exposure = 0.64
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.5
	e.adjustment_contrast = 1.14
	env.environment = e
	env_ref = e
	add_child(env)
	cam = Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 4.7, 7.4), Vector3(0, 1.0, -10))
	cam.fov = 68.0
	var petals := GPUParticles3D.new()
	petals.amount = 140
	petals.lifetime = 6.0
	petals.position = Vector3(0, 9, -25)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(14, 1, 35)
	pm.direction = Vector3(0.25, -1, 0.35)
	pm.spread = 28.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.8
	pm.gravity = Vector3(0, -0.55, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	petals.process_material = pm
	var petal_mesh := SphereMesh.new()
	petal_mesh.radius = 0.09
	petal_mesh.height = 0.18
	petal_mesh.radial_segments = 8
	petal_mesh.rings = 6
	petal_mesh.material = _mat(Color(1.0, 0.72, 0.85), 0.35)
	petals.draw_pass_1 = petal_mesh
	add_child(petals)
	# Nuvens
	for i in range(14):
		var cloud := Node3D.new()
		cloud.position = Vector3(rng.randf_range(-26, 26), rng.randf_range(13, 20), rng.randf_range(-110, -25))
		add_child(cloud)
		for j in range(4):
			_sphere(cloud, rng.randf_range(1.2, 2.2), Vector3(j * 1.5 - 2.2, rng.randf_range(-0.3, 0.3), 0),
				Color(1, 1, 1), Vector3(1.25, 0.55, 0.8)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_track() -> void:
	# Rua anime com textura, calcadas e grama florida
	var road := _box(self, Vector3(8.4, 0.2, 150), Vector3(0, -0.1, -58), Color.WHITE)
	road.material_override = _tex_mat("res://assets/road.png", Vector3(1, 18, 1))
	_box(self, Vector3(2.2, 0.26, 150), Vector3(-5.3, -0.07, -58), Color(0.72, 0.7, 0.68))
	_box(self, Vector3(2.2, 0.26, 150), Vector3(5.3, -0.07, -58), Color(0.72, 0.7, 0.68))
	var grass_l := _box(self, Vector3(30, 0.14, 150), Vector3(-21, -0.13, -58), Color.WHITE)
	grass_l.material_override = _tex_mat("res://assets/grass.png", Vector3(6, 30, 1))
	var grass_r := _box(self, Vector3(30, 0.14, 150), Vector3(21, -0.13, -58), Color.WHITE)
	grass_r.material_override = _tex_mat("res://assets/grass.png", Vector3(6, 30, 1))
	# Faixas tracejadas que se movem (sensacao de velocidade)
	for i in range(56):
		var sleeper := _box(self, Vector3(0.16, 0.03, 1.6), Vector3(-1.1 if i % 2 == 0 else 1.1, 0.02, 8 - i * 2.5), Color(1, 0.95, 0.75), 0.3)
		sleeper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dashes.append(sleeper)
	for x in [-1.1, 1.1]:
		for i in range(0):
			var d := _box(self, Vector3(0.14, 0.02, 2.0), Vector3(x, 0.015, 8 - i * 5.0), Color(0.98, 0.9, 0.45), 0.25)
			d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dashes.append(d)
	var palette := [Color(0.96, 0.6, 0.62), Color(0.45, 0.72, 0.96), Color(0.6, 0.88, 0.62),
		Color(0.98, 0.8, 0.42), Color(0.78, 0.62, 0.95), Color(0.5, 0.9, 0.84), Color(0.98, 0.7, 0.85)]
	for i in range(26):
		for side in [-1, 1]:
			var z := 10.0 - i * 6.0
			var roll := rng.randf()
			if roll < 0.5:
				scenery.append(_make_building(side, z, palette[rng.randi() % palette.size()]))
			elif roll < 0.72:
				scenery.append(_make_tree(side, z))
			elif roll < 0.86:
				scenery.append(_make_stall(side, z))
			else:
				scenery.append(_make_lamp(side, z))
		if i % 9 == 4:
			scenery.append(_make_arch(10.0 - i * 6.0))

func _make_building(side: int, z: float, color: Color) -> Node3D:
	var root := Node3D.new()
	var h := rng.randf_range(6.5, 14.0)
	var w := rng.randf_range(3.4, 4.6)
	root.position = Vector3(side * rng.randf_range(8.1, 9.2), 0, z)
	add_child(root)
	var facades := ["facade_pink", "facade_blue", "facade_mint", "facade_cream", "facade_lilac"]
	var building := _box(root, Vector3(w, h, 4.2), Vector3(0, h / 2.0, 0), Color.WHITE)
	building.material_override = _tex_mat("res://assets/%s.png" % facades[rng.randi() % facades.size()])
	_box(root, Vector3(w + 0.35, 0.4, 4.55), Vector3(0, h + 0.2, 0), color.darkened(0.15))
	_sphere(root, w * 0.32, Vector3(0, h + 0.55, 0), color, Vector3(1.25, 0.5, 1.25))
	return root

func _make_tree(side: int, z: float) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(side * 6.6, 0, z)
	add_child(root)
	var trunk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.16
	cyl.bottom_radius = 0.24
	cyl.height = 1.9
	trunk.mesh = cyl
	trunk.material_override = _mat(Color(0.45, 0.3, 0.18))
	trunk.position.y = 0.95
	trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(trunk)
	# Copa de sakura
	var pink := Color(0.98, 0.68, 0.82)
	_sphere(root, 1.25, Vector3(0, 2.75, 0), pink)
	_sphere(root, 0.9, Vector3(0.75, 2.3, 0.3), pink.lightened(0.08))
	_sphere(root, 0.85, Vector3(-0.7, 2.35, -0.25), pink.darkened(0.05))
	return root

func _make_lamp(side: int, z: float) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(side * 4.7, 0, z)
	add_child(root)
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.07
	cyl.bottom_radius = 0.09
	cyl.height = 3.6
	pole.mesh = cyl
	pole.material_override = _mat(Color(0.25, 0.27, 0.32))
	pole.position.y = 1.8
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(pole)
	_box(root, Vector3(1.0, 0.1, 0.1), Vector3(-side * 0.45, 3.62, 0), Color(0.25, 0.27, 0.32))
	_sphere(root, 0.24, Vector3(-side * 0.9, 3.5, 0), Color(1.0, 0.9, 0.55)).material_override = _mat(Color(1.0, 0.9, 0.55), 1.4)
	return root

func _make_arch(z: float) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(0, 0, z)
	add_child(root)
	var red := Color(0.92, 0.28, 0.32)
	for side in [-1, 1]:
		var pillar := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.32
		cyl.bottom_radius = 0.38
		cyl.height = 6.4
		pillar.mesh = cyl
		pillar.material_override = _mat(red)
		pillar.position = Vector3(side * 5.1, 3.2, 0)
		pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(pillar)
		_sphere(root, 0.42, Vector3(side * 5.1, 6.55, 0), Color(0.98, 0.8, 0.3))
	_box(root, Vector3(12.4, 0.38, 0.5), Vector3(0, 7.3, 0), red)
	_box(root, Vector3(10.6, 0.3, 0.42), Vector3(0, 6.45, 0), red.darkened(0.12))
	_box(root, Vector3(0.4, 0.85, 0.42), Vector3(0, 6.9, 0), Color(0.98, 0.8, 0.3))
	for i in range(7):
		var x := -4.5 + i * 1.5
		var lamp := _sphere(root, 0.24, Vector3(x, 5.95, 0), Color(1.0, 0.62, 0.35), Vector3(1, 1.2, 1))
		lamp.material_override = _mat(Color(1.0, 0.62, 0.35), 0.9)
	return root

func _make_stall(side: int, z: float) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(side * 6.4, 0, z)
	add_child(root)
	var colors := [Color(0.95, 0.4, 0.45), Color(0.2, 0.7, 0.95), Color(0.98, 0.72, 0.2), Color(0.45, 0.85, 0.5)]
	var c: Color = colors[rng.randi() % colors.size()]
	_box(root, Vector3(2.4, 1.1, 1.6), Vector3(0, 0.55, 0), Color(0.98, 0.94, 0.86))
	for i in range(5):
		_box(root, Vector3(0.58, 0.14, 2.1), Vector3(-1.16 + i * 0.58, 2.05, 0), c if i % 2 == 0 else Color.WHITE)
	for px in [-1.05, 1.05]:
		for pz in [-0.8, 0.8]:
			var post := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.06
			cyl.bottom_radius = 0.06
			cyl.height = 2.0
			post.mesh = cyl
			post.material_override = _mat(Color(0.5, 0.35, 0.22))
			post.position = Vector3(px, 1.0, pz)
			root.add_child(post)
	# Doces coloridos na bancada
	for i in range(6):
		_sphere(root, 0.21, Vector3(-0.85 + (i % 3) * 0.85, 1.28, -0.35 + (i / 3) * 0.7),
			colors[rng.randi() % colors.size()])
	# Cartaz com avatar do ReiAnix
	var posters := ["play_raposa", "filmando", "cinema_raposa", "pipoca_raposa", "video_raposa", "tablet_raposa"]
	var poster := _box(root, Vector3(0.08, 1.5, 1.5), Vector3(-side * 1.28, 1.55, 0), Color.WHITE)
	poster.material_override = _tex_mat("res://assets/%s.png" % posters[rng.randi() % posters.size()])
	return root

# ---------- personagem (boneco do ReiAnix) ----------
func _build_player() -> void:
	player = Node3D.new()
	add_child(player)
	var skin := Color(1.0, 0.85, 0.7)
	var hair := Color(0.78, 0.83, 0.98)
	# Pernas com tenis (animadas na corrida)
	for side in [-1, 1]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.2, 0.78, 0)
		player.add_child(leg)
		_capsule(leg, 0.15, 0.72, Vector3(0, -0.3, 0), Color(0.2, 0.22, 0.34))
		_box(leg, Vector3(0.26, 0.16, 0.46), Vector3(0, -0.68, -0.07), Color(0.98, 0.4, 0.42))
		_box(leg, Vector3(0.28, 0.07, 0.48), Vector3(0, -0.76, -0.07), Color.WHITE)
		body_parts["leg%d" % side] = leg
	# Corpo (moletom, cor muda por personagem)
	var torso := _capsule(player, 0.42, 1.05, Vector3(0, 1.18, 0), Color(0.12, 0.55, 0.95))
	body_parts["torso"] = torso
	_box(player, Vector3(0.52, 0.3, 0.14), Vector3(0, 0.92, -0.38), Color(0, 0, 0, 0.0)).visible = false
	# Mochila
	body_parts["backpack"] = _box(player, Vector3(0.56, 0.72, 0.3), Vector3(0, 1.22, 0.44), Color(0.98, 0.72, 0.2))
	# Bracos animados
	for side in [-1, 1]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.48, 1.48, 0)
		player.add_child(arm)
		var sleeve := _capsule(arm, 0.14, 0.66, Vector3(0, -0.28, 0), Color(0.12, 0.55, 0.95))
		_sphere(arm, 0.14, Vector3(0, -0.62, 0), skin)
		body_parts["arm%d" % side] = arm
		body_parts["sleeve%d" % side] = sleeve
	# Cabeca, cabelo, orelhas de raposa e fone
	_sphere(player, 0.46, Vector3(0, 2.02, 0), skin)
	_sphere(player, 0.49, Vector3(0, 2.16, 0.08), hair, Vector3(1.04, 0.9, 1.04))
	_sphere(player, 0.34, Vector3(0, 2.38, -0.14), hair, Vector3(1.2, 0.62, 0.95))
	for spike in range(5):
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.01
		cm.bottom_radius = 0.14
		cm.height = 0.5
		cone.mesh = cm
		cone.material_override = _mat(hair)
		cone.position = Vector3(-0.32 + spike * 0.16, 2.52, 0.05)
		cone.rotation_degrees = Vector3(-18, 0, -22 + spike * 11)
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		player.add_child(cone)
	# Cachecol voando e rabo de raposa
	var scarf := _box(player, Vector3(0.62, 0.2, 0.62), Vector3(0, 1.62, 0), Color(0.95, 0.35, 0.45))
	scarf.rotation_degrees = Vector3(8, 0, 0)
	body_parts["scarf"] = _box(player, Vector3(0.3, 0.1, 0.85), Vector3(0.18, 1.55, 0.62), Color(0.95, 0.35, 0.45))
	_sphere(player, 0.3, Vector3(0, 0.72, 0.55), Color.WHITE, Vector3(0.85, 0.85, 1.7))
	_sphere(player, 0.2, Vector3(0, 0.78, 0.95), Color(0.98, 0.62, 0.35), Vector3(0.8, 0.8, 1.2))
	for side in [-1, 1]:
		var ear := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.24, 0.42, 0.12)
		ear.mesh = prism
		ear.material_override = _mat(Color.WHITE)
		ear.position = Vector3(side * 0.3, 2.48, 0.02)
		ear.rotation_degrees = Vector3(0, 0, side * -14)
		ear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		player.add_child(ear)
		var phone := _capsule(player, 0.17, 0.4, Vector3(side * 0.42, 2.0, 0), Color(0.1, 0.12, 0.2))
		phone.rotation_degrees = Vector3(0, 0, 90)
		_sphere(player, 0.09, Vector3(side * 0.52, 2.0, 0), Color(0.2, 0.85, 1.0)).material_override = _mat(Color(0.2, 0.85, 1.0), 1.2)
	# Olhos e bochechas (de costas para a camera, aparecem ao virar/pular)
	for side in [-1, 1]:
		_sphere(player, 0.055, Vector3(side * 0.15, 2.0, -0.38), Color(0.12, 0.1, 0.16), Vector3(1, 1.5, 0.5))
		_sphere(player, 0.09, Vector3(side * 0.26, 1.88, -0.34), Color(0.98, 0.62, 0.68), Vector3(1, 0.65, 0.4))

func _apply_character() -> void:
	var c: Dictionary = CHARACTERS[character]
	body_parts.torso.material_override = _mat(c.color)
	body_parts["sleeve-1"].material_override = _mat(c.color)
	body_parts["sleeve1"].material_override = _mat(c.color)
	body_parts.backpack.material_override = _mat(c.color.lightened(0.35))
	for i in range(char_buttons.size()):
		var b: Button = char_buttons[i]
		b.modulate = Color(1, 1, 1) if i == character else Color(0.72, 0.72, 0.78)
	_save()

# ---------- interface ----------
func _label(parent: Control, text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 3)
	parent.add_child(l)
	return l

func _panel(parent: Control) -> PanelContainer:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.24, 0.82)
	style.corner_radius_top_left = 36
	style.corner_radius_top_right = 36
	style.corner_radius_bottom_left = 36
	style.corner_radius_bottom_right = 36
	style.content_margin_left = 42
	style.content_margin_right = 42
	style.content_margin_top = 36
	style.content_margin_bottom = 36
	p.add_theme_stylebox_override("panel", style)
	parent.add_child(p)
	return p

func _build_chaser() -> void:
	chaser = Node3D.new()
	add_child(chaser)
	var fur := Color(0.96, 0.55, 0.25)
	_capsule(chaser, 0.42, 1.15, Vector3(0, 1.05, 0), Color(0.2, 0.45, 0.3))
	_sphere(chaser, 0.46, Vector3(0, 1.95, 0), fur)
	for side in [-1, 1]:
		var ear := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = 0.18
		cone.height = 0.5
		ear.mesh = cone
		ear.material_override = _mat(fur)
		ear.position = Vector3(side * 0.28, 2.45, 0)
		chaser.add_child(ear)
		_capsule(chaser, 0.14, 0.75, Vector3(side * 0.55, 1.15, 0), fur)
		_capsule(chaser, 0.16, 0.8, Vector3(side * 0.24, 0.42, 0), Color(0.16, 0.2, 0.32))
	_sphere(chaser, 0.22, Vector3(0, 1.82, 0.4), Color(1, 0.92, 0.85), Vector3(1, 0.75, 1))
	chaser.position = Vector3(0, 0, 4.6)
	chaser.visible = false

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(28, 22)
	hud.add_theme_font_size_override("font_size", 42)
	hud.add_theme_color_override("font_color", Color.WHITE)
	hud.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	hud.add_theme_constant_override("shadow_offset_x", 2)
	hud.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(hud)
	# Menu inicial com os personagens do ReiAnix
	menu = CenterContainer.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(menu)
	var panel := _panel(menu)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	panel.add_child(vbox)
	_label(vbox, "ReiDash", 92, Color(0.55, 0.9, 1.0))
	_label(vbox, "Corrida infinita com os personagens do ReiAnix", 30, Color(0.88, 0.92, 1.0))
	_label(vbox, "Escolha seu personagem", 34)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	vbox.add_child(grid)
	for i in range(CHARACTERS.size()):
		var c: Dictionary = CHARACTERS[i]
		var cell := VBoxContainer.new()
		grid.add_child(cell)
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 150)
		b.icon = load("res://assets/%s.png" % c.file)
		b.expand_icon = true
		b.pressed.connect(func() -> void:
			if unlocked[i]:
				character = i
				_apply_character()
			elif bank >= i * 100:
				bank -= i * 100
				unlocked[i] = true
				character = i
				_save()
				_apply_character()
				sfx.power.play()
			_update_menu_info())
		cell.add_child(b)
		char_buttons.append(b)
		_label(cell, c.name, 28)
	var play := Button.new()
	play.text = "JOGAR"
	play.custom_minimum_size = Vector2(340, 92)
	play.add_theme_font_size_override("font_size", 48)
	var play_style := StyleBoxFlat.new()
	play_style.bg_color = Color(0.12, 0.72, 0.42)
	play_style.corner_radius_top_left = 28
	play_style.corner_radius_top_right = 28
	play_style.corner_radius_bottom_left = 28
	play_style.corner_radius_bottom_right = 28
	play.add_theme_stylebox_override("normal", play_style)
	play.add_theme_stylebox_override("hover", play_style)
	play.add_theme_stylebox_override("pressed", play_style)
	play.pressed.connect(_start_run)
	vbox.add_child(play)
	menu_info = _label(vbox, "", 28, Color(0.8, 0.86, 1.0))
	_update_menu_info()
	pause_btn = Button.new()
	pause_btn.text = "II"
	pause_btn.position = Vector2(620, 18)
	pause_btn.custom_minimum_size = Vector2(72, 72)
	pause_btn.add_theme_font_size_override("font_size", 36)
	pause_btn.visible = false
	pause_btn.pressed.connect(func() -> void:
		paused = not paused
		pause_btn.text = ">" if paused else "II")
	layer.add_child(pause_btn)
	# Tela de fim de jogo
	gameover = CenterContainer.new()
	gameover.set_anchors_preset(Control.PRESET_FULL_RECT)
	gameover.visible = false
	layer.add_child(gameover)
	var gpanel := _panel(gameover)
	var gvbox := VBoxContainer.new()
	gvbox.add_theme_constant_override("separation", 18)
	gpanel.add_child(gvbox)
	_label(gvbox, "Fim de jogo!", 64, Color(1.0, 0.75, 0.45))
	gameover_label = _label(gvbox, "", 38)
	var again := Button.new()
	again.text = "JOGAR DE NOVO"
	again.custom_minimum_size = Vector2(380, 88)
	again.add_theme_font_size_override("font_size", 42)
	again.add_theme_stylebox_override("normal", play_style)
	again.add_theme_stylebox_override("hover", play_style)
	again.add_theme_stylebox_override("pressed", play_style)
	again.pressed.connect(_start_run)
	gvbox.add_child(again)
	var revive := Button.new()
	revive.text = "REVIVER (1x)"
	revive.custom_minimum_size = Vector2(380, 80)
	revive.add_theme_font_size_override("font_size", 38)
	revive.pressed.connect(func() -> void:
		if revived:
			return
		revived = true
		alive = true
		invuln_t = 2.5
		speed = 15.0
		gameover.visible = false
		pause_btn.visible = true
		chaser_t = 3.0
		chaser.visible = true
		if not music_player.playing:
			music_player.play())
	gvbox.add_child(revive)
	var back := Button.new()
	back.text = "Personagens"
	back.custom_minimum_size = Vector2(380, 72)
	back.add_theme_font_size_override("font_size", 36)
	back.pressed.connect(func() -> void:
		gameover.visible = false
		menu.visible = true
		started = false)
	gvbox.add_child(back)
	_update_hud()

func _update_menu_info() -> void:
	if menu_info:
		menu_info.text = "Deslize: pista, pulo e deslize\nRecorde: %dm   Moedas guardadas: %d\nMissao: corra %dm e pegue 50 moedas\nPersonagem bloqueado: toque para comprar" % [best, bank, best + 200]

func _update_hud() -> void:
	var extra := ""
	if shield: extra += "  ESCUDO"
	if magnet_t > 0.0: extra += "  IMA %ds" % int(magnet_t)
	if sneakers_t > 0.0: extra += "  TENIS %ds" % int(sneakers_t)
	if multi_t > 0.0: extra += "  x2 %ds" % int(multi_t)
	hud.text = "Moedas: %d   %dm   %d pts%s" % [coins, int(distance), int(score), extra]
	hud.visible = started

# ---------- jogo ----------
func _start_run() -> void:
	for item in items:
		item.node.queue_free()
	items.clear()
	lane = 1
	velocity_y = 0.0
	sliding = 0.0
	speed = 15.0
	distance = 0.0
	coins = 0
	score = 0.0
	magnet_t = 0.0
	shield = false
	sneakers_t = 0.0
	multi_t = 0.0
	stumble_cd = 0.0
	invuln_t = 0.0
	revived = false
	alive = true
	if not music_player.playing:
		music_player.play()
	started = true
	spawn_timer = 0.8
	player.position = Vector3.ZERO
	player.rotation = Vector3.ZERO
	player.scale = Vector3.ONE
	menu.visible = false
	gameover.visible = false
	paused = false
	pause_btn.visible = true
	pause_btn.text = "II"
	chaser_t = 3.2
	chaser.visible = true
	_update_hud()

func _hit() -> void:
	if invuln_t > 0.0:
		return
	if shield:
		shield = false
		invuln_t = 1.6
		shake = 0.35
		sfx.power.play()
		Input.vibrate_handheld(80)
		return
	if stumble_cd <= 0.0:
		stumble_cd = 6.0
		invuln_t = 1.4
		shake = 0.45
		speed = maxf(speed * 0.55, 13.0)
		sfx.crash.play()
		Input.vibrate_handheld(120)
		return
	_die()

func _die() -> void:
	alive = false
	shake = 0.8
	sfx.crash.play()
	Input.vibrate_handheld(250)
	bank += coins
	_save()
	if int(distance) > best:
		best = int(distance)
		_save()
	gameover_label.text = "%s correu %dm\nMoedas: %d    Recorde: %dm" % [
		CHARACTERS[character].name, int(distance), coins, best]
	gameover.visible = true
	pause_btn.visible = false
	chaser.visible = false

func _spawn_row() -> void:
	var free_lane := rng.randi() % 3
	for l in range(3):
		var roll := rng.randf()
		if l != free_lane and roll < 0.74:
			var kind := "barrier" if rng.randf() < 0.42 else ("block" if rng.randf() < 0.55 else "car")
			var node := Node3D.new()
			node.position = Vector3(LANES[l], 0, -72)
			add_child(node)
			if kind == "barrier":
				for cx in [-1.15, 1.15]:
					var cone := MeshInstance3D.new()
					var cm := CylinderMesh.new()
					cm.top_radius = 0.05
					cm.bottom_radius = 0.3
					cm.height = 0.75
					cone.mesh = cm
					cone.material_override = _mat(Color(0.98, 0.45, 0.12))
					cone.position = Vector3(cx, 0.38, 0.55)
					cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					node.add_child(cone)
					_box(node, Vector3(0.42, 0.14, 0.42), Vector3(cx, 0.42, 0.55), Color.WHITE)
				_box(node, Vector3(1.8, 0.8, 0.32), Vector3(0, 0.55, 0), Color(0.98, 0.52, 0.14))
				for i in range(4):
					_box(node, Vector3(0.3, 0.82, 0.34), Vector3(-0.66 + i * 0.44, 0.55, 0), Color.WHITE)
				for side in [-1, 1]:
					_box(node, Vector3(0.16, 0.55, 0.16), Vector3(side * 0.75, 0.27, 0), Color(0.3, 0.3, 0.35))
			elif kind == "car":
				var car_colors := [Color(0.15, 0.55, 0.95), Color(0.95, 0.35, 0.4), Color(0.2, 0.8, 0.55), Color(0.98, 0.7, 0.15), Color(0.7, 0.45, 0.95)]
				var cc: Color = car_colors[rng.randi() % car_colors.size()]
				_sphere(node, 1.0, Vector3(0, 0.72, -2.2), cc, Vector3(0.98, 0.62, 2.6))
				_sphere(node, 0.85, Vector3(0, 1.32, -2.5), Color(0.55, 0.8, 0.98), Vector3(0.95, 0.72, 1.55))
				_sphere(node, 0.8, Vector3(0, 1.42, -2.55), cc, Vector3(1.0, 0.55, 1.5))
				for side in [-1, 1]:
					_sphere(node, 0.2, Vector3(side * 0.62, 0.78, 0.32), Color(1, 0.95, 0.6)).material_override = _mat(Color(1, 0.95, 0.6), 1.5)
					for wz in [0.05, -4.3]:
						var wheel := MeshInstance3D.new()
						var cyl := CylinderMesh.new()
						cyl.top_radius = 0.42
						cyl.bottom_radius = 0.42
						cyl.height = 0.28
						wheel.mesh = cyl
						wheel.material_override = _mat(Color(0.12, 0.12, 0.16))
						wheel.position = Vector3(side * 0.88, 0.42, wz)
						wheel.rotation_degrees = Vector3(0, 0, 90)
						wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
						node.add_child(wheel)
						_sphere(node, 0.18, Vector3(side * 1.03, 0.42, wz), Color(0.9, 0.92, 0.96), Vector3(0.35, 1, 1))
				items.append({node = node, kind = kind, lane = l, passed = false})
				continue
			else:
				_box(node, Vector3(1.85, 2.15, 0.85), Vector3(0, 1.08, 0), Color(0.48, 0.3, 0.78))
				_box(node, Vector3(1.9, 0.34, 0.9), Vector3(0, 1.95, 0), Color(0.98, 0.85, 0.25), 0.35)
				_box(node, Vector3(1.2, 0.9, 0.06), Vector3(0, 1.05, 0.46), Color(0.35, 0.2, 0.6))
			items.append({node = node, kind = kind, lane = l, passed = false})
		elif l == free_lane and rng.randf() < 0.16:
			var kinds := ["magnet", "shield", "sneakers", "multi"]
			var pk: String = kinds[rng.randi() % kinds.size()]
			var pnode := Node3D.new()
			pnode.position = Vector3(LANES[l], 1.15, -72)
			add_child(pnode)
			var pcolors := {"magnet": Color(0.95, 0.25, 0.35), "shield": Color(0.25, 0.75, 0.98), "sneakers": Color(0.35, 0.9, 0.45), "multi": Color(0.98, 0.8, 0.2)}
			_sphere(pnode, 0.52, Vector3.ZERO, pcolors[pk]).material_override = _mat(pcolors[pk], 0.9)
			_sphere(pnode, 0.3, Vector3(0, 0, 0.38), Color.WHITE).material_override = _mat(Color.WHITE, 0.7)
			items.append({node = pnode, kind = pk, lane = l, passed = false})
		elif roll < 0.68:
			var arc := rng.randf() < 0.35
			var zig := rng.randf() < 0.3
			for i in range(7 if zig else 5):
				var node := Node3D.new()
				var y := 0.95 + (sin(float(i) / 4.0 * PI) * 1.15 if arc else 0.0)
				var xoff := (0.55 if i % 2 == 0 else -0.55) if zig else 0.0
				node.position = Vector3(LANES[l] + xoff, y, -72 - i * 2.0)
				add_child(node)
				var coin := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.38
				cyl.bottom_radius = 0.38
				cyl.height = 0.1
				coin.mesh = cyl
				coin.material_override = _mat(Color(1.0, 0.84, 0.2), 0.55)
				coin.rotation_degrees = Vector3(90, 0, 0)
				node.add_child(coin)
				_sphere(node, 0.16, Vector3(0, 0, 0.06), Color(1.0, 0.95, 0.55)).material_override = _mat(Color(1.0, 0.95, 0.55), 0.8)
				items.append({node = node, kind = "coin", lane = l, passed = false})

func _animate_player(delta: float) -> void:
	if alive:
		run_time += delta * (7.0 + speed * 0.28)
	var swing := sin(run_time) * (0.95 if player.position.y == 0.0 else 0.35)
	body_parts["leg-1"].rotation.x = swing
	body_parts["leg1"].rotation.x = -swing
	body_parts["arm-1"].rotation.x = -swing * 0.85
	body_parts["arm1"].rotation.x = swing * 0.85
	if alive and player.position.y == 0.0 and sliding <= 0.0:
		player.position.y = absf(sin(run_time)) * 0.07
	player.rotation.z = clampf((LANES[lane] - player.position.x) * -0.14, -0.3, 0.3)
	player.rotation.x = 0.55 if sliding > 0.0 else (0.12 if alive else 0.0)
	if body_parts.has("scarf"):
		body_parts.scarf.rotation.x = sin(run_time * 1.4) * 0.35 - 0.15

func _process(delta: float) -> void:
	if paused:
		return
	# Cenario sempre se movendo no menu (vitrine) e no jogo
	var world_speed := speed if alive else 6.0
	for d in dashes:
		d.position.z += world_speed * delta
		if d.position.z > 10.0:
			d.position.z -= 140.0
	for s in scenery:
		s.position.z += world_speed * delta
		if s.position.z > 16.0:
			s.position.z -= 156.0
	if not alive:
		_animate_player(delta)
		return
	speed = minf(speed + delta * 0.4, 36.0)
	distance += speed * delta
	score += speed * delta * (2.0 if multi_t > 0.0 else 1.0)
	magnet_t = maxf(magnet_t - delta, 0.0)
	sneakers_t = maxf(sneakers_t - delta, 0.0)
	multi_t = maxf(multi_t - delta, 0.0)
	stumble_cd = maxf(stumble_cd - delta, 0.0)
	invuln_t = maxf(invuln_t - delta, 0.0)
	buffer_t = maxf(buffer_t - delta, 0.0)
	if buffer_t <= 0.0:
		input_buffer = ""
	cam.fov = lerpf(cam.fov, 66.0 + (speed - 15.0) * 0.55, minf(delta * 2.0, 1.0))
	if shake > 0.0:
		shake = maxf(shake - delta * 1.8, 0.0)
		cam.position.y = 4.7 + rng.randf_range(-shake, shake) * 0.35
	else:
		cam.position.y = 4.7
	player.visible = invuln_t <= 0.0 or int(invuln_t * 10.0) % 2 == 0
	if stumble_cd > 4.6:
		chaser_t = maxf(chaser_t, 2.2)
	chaser_t = maxf(chaser_t - delta, 0.0)
	chaser.visible = chaser_t > 0.0
	if chaser.visible:
		chaser.position.x = lerpf(chaser.position.x, player.position.x * 0.85, minf(delta * 5.0, 1.0))
		chaser.position.z = lerpf(chaser.position.z, 3.4 if chaser_t > 1.2 else 6.5, minf(delta * 2.2, 1.0))
		chaser.position.y = absf(sin(run_time * 1.15)) * 0.12
	var new_scenario := int(distance / 600.0) % 3
	if new_scenario != scenario:
		scenario = new_scenario
		match scenario:
			0:
				sky_mat_ref.sky_top_color = Color(0.25, 0.55, 0.95)
				env_ref.fog_light_color = Color(0.78, 0.88, 1.0)
			1:
				sky_mat_ref.sky_top_color = Color(0.95, 0.5, 0.35)
				env_ref.fog_light_color = Color(1.0, 0.72, 0.55)
			2:
				sky_mat_ref.sky_top_color = Color(0.1, 0.12, 0.38)
				env_ref.fog_light_color = Color(0.35, 0.3, 0.62)
	player.position.x = lerpf(player.position.x, LANES[lane], minf(delta * 17.0, 1.0))
	if player.position.y > 0.0 or velocity_y > 0.0:
		velocity_y -= GRAVITY * (0.72 if velocity_y > 0.0 else 1.45) * delta
		player.position.y = maxf(player.position.y + velocity_y * delta, 0.0)
		if player.position.y == 0.0:
			velocity_y = 0.0
	if sliding > 0.0:
		sliding -= delta
		player.scale.y = lerpf(player.scale.y, 0.52, minf(delta * 16.0, 1.0))
	else:
		player.scale.y = lerpf(player.scale.y, 1.0, minf(delta * 16.0, 1.0))
	_animate_player(delta)
	cam.position.x = lerpf(cam.position.x, player.position.x * 0.5, minf(delta * 8.0, 1.0))
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		_spawn_row()
		spawn_timer = rng.randf_range(17.0, 25.0) / speed
	var to_remove: Array = []
	for item in items:
		item.node.position.z += speed * delta
		if item.kind == "coin" and magnet_t > 0.0 and item.node.position.z > -14.0:
			item.node.position.x = lerpf(item.node.position.x, player.position.x, minf(delta * 7.0, 1.0))
			item.node.position.y = lerpf(item.node.position.y, player.position.y + 1.0, minf(delta * 7.0, 1.0))
		if item.kind == "coin":
			item.node.rotation.y += delta * 4.5
		var z: float = item.node.position.z
		if item.kind == "car" and item.lane == lane and z > -0.7 and z < 5.2:
			_hit()
			return
		if not item.passed and z > -0.7 and z < 0.7 and item.lane == lane:
			if item.kind == "coin":
				if absf(item.node.position.y - (player.position.y + 1.0)) < 1.25:
					item.passed = true
					coins += 1
					score += 10.0
					sfx.coin.pitch_scale = 1.0 + minf(coins % 12, 11) * 0.04
					sfx.coin.play()
					to_remove.append(item)
			elif item.kind == "barrier":
				if player.position.y < 0.8:
					_hit()
					return
				item.passed = true
			elif item.kind in ["magnet", "shield", "sneakers", "multi"]:
				item.passed = true
				to_remove.append(item)
				sfx.power.play()
				Input.vibrate_handheld(50)
				match item.kind:
					"magnet": magnet_t = 9.0
					"shield": shield = true
					"sneakers": sneakers_t = 9.0
					"multi": multi_t = 12.0
			elif item.kind == "block":
				if sliding <= 0.0:
					_hit()
					return
				item.passed = true
		if not item.passed and z > 0.8 and item.kind in ["barrier", "block", "car"] and absf(LANES[item.lane] - player.position.x) < 2.6:
			item.passed = true
			score += 25.0
		if z > 30.0:
			to_remove.append(item)
	for item in to_remove:
		item.node.queue_free()
		items.erase(item)
	_update_hud()

func _move(dir: int) -> void:
	if alive:
		lane = clampi(lane + dir, 0, 2)

func _jump() -> void:
	if alive and player.position.y <= 0.08:
		sliding = 0.0
		velocity_y = JUMP_VELOCITY * (1.32 if sneakers_t > 0.0 else 1.0)
		player.position.y = 0.02
		sfx.jump.play()

func _slide() -> void:
	if alive:
		if player.position.y > 0.1:
			velocity_y = -24.0
		sliding = 0.7
		sfx.slide.play()

func _handle_swipe(swipe: Vector2) -> void:
	if not alive:
		return
	if swipe.length() < 24.0:
		_jump()
	elif absf(swipe.x) > absf(swipe.y):
		_move(1 if swipe.x > 0 else -1)
	elif swipe.y < 0:
		_jump()
	else:
		_slide()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT, KEY_A: _move(-1)
			KEY_RIGHT, KEY_D: _move(1)
			KEY_UP, KEY_W, KEY_SPACE:
				if alive: _jump()
				elif started: _start_run()
			KEY_DOWN, KEY_S: _slide()
	elif event is InputEventScreenTouch:
		if event.pressed:
			touch_start = event.position
			touch_active = true
			swipe_done = false
		else:
			if touch_active and not swipe_done:
				_handle_swipe(event.position - touch_start)
			touch_active = false
	elif event is InputEventScreenDrag:
		if touch_active:
			var drag: Vector2 = event.position - touch_start
			if drag.length() >= 28.0:
				_handle_swipe(drag)
				touch_start = event.position
				swipe_done = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			touch_start = event.position
			touch_active = true
			swipe_done = false
		else:
			if touch_active and not swipe_done:
				_handle_swipe(event.position - touch_start)
			touch_active = false
	elif event is InputEventMouseMotion and touch_active:
		var mdrag: Vector2 = event.position - touch_start
		if mdrag.length() >= 28.0:
			_handle_swipe(mdrag)
			touch_start = event.position
			swipe_done = true
