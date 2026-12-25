extends RefCounted

const Environments = preload("res://gameplay/environment_registry.gd")

# Local-only catalog. Paths are author-owned constants with lazy loading at use sites.
# Empty paths mean that the preview uses a grid fallback and no local sound bank.
class Profile extends RefCounted:
	var atlas := ""
	var region_atlas := ""
	var landmarks := ""
	var ambient_loop := ""
	var blackout_loop := ""
	var interaction_loop := ""
	var steps: Dictionary[StringName, int] = {}
	var primary_surface := &"concrete"
	var alternate_surface := &"metal"
	var regions: PackedStringArray
	var objective_style := ""
	var extraction_style := ""
	var floor_material := ""
	var boundary_material := ""
	var effects := &"none"
	var door_clip := "door_servo"
	var complete_clip := "fragment_complete"
	# Fixture light: normal practicals (zero disables) and the two blackout lamps.
	var practical := Vector3.ZERO
	var blackout_near := Vector3(1.08, 0.12, 0.075)
	var blackout_far := Vector3(0.80, 0.10, 0.065)
	var canopy_atlas := ""
	# How far (px) lamp light carries into blocked terrain: fade start, fade end.
	var wall_fade := Vector2(2.0, 8.0)
	var ambient := Vector3(0.39, 0.44, 0.48)
	var emergency := Vector3(0.21, 0.24, 0.27)
	var beam := Vector3(1.60, 1.35, 0.99)
	var void_color := Color("#080b0d")
	var wall := Color("#26343a")
	var floor_color := Color("#101c20")
	var seam := Color("#19292d")

	func palette() -> Dictionary:
		return {"wall": wall, "floor": floor_color, "seam": seam, "exit": Color("#8bc8a8"),
			"exit_locked": Color("#6e787a"), "terminal": Color("#5ca9e6"), "relay": Color("#d8a45d"),
			"complete": Color("#8bc8a8"), "door_closed": Color("#a33b37"), "door_open": Color("#8bc8a8")}

static func profile(id: int) -> Profile:
	var view := Profile.new()
	match id:
		Environments.Id.FACILITY:
			view.atlas = "res://assets/lab/environment/lab_atlas.png"
			view.region_atlas = "res://assets/lab/environment/sector_props.png"
			view.landmarks = "res://assets/lab/landmarks/landmarks_sheet.png"
			view.ambient_loop = "res://assets/audio/ambience/lab_hum.wav"
			view.blackout_loop = "res://assets/audio/ambience/blackout_drone.wav"
			view.interaction_loop = "res://assets/audio/sfx/machinery_loop.wav"
			view.steps = {&"concrete": 3, &"metal": 2}
			view.regions = ["Research", "Containment", "Electrical", "Medical", "Storage"]
			view.floor_material = "Concrete and steel grating"
			view.boundary_material = "Blue-grey concrete and steel"
			view.objective_style = "Research terminals and breaker cabinets"
			view.extraction_style = "Pressure bulkhead"
			view.effects = &"facility"
		Environments.Id.BUNKER:
			view.regions = ["Communications", "Barracks", "Supply", "Power", "Checkpoint"]
			view.floor_material = "Scuffed concrete and diamond plate"
			view.primary_surface = &"bunker_concrete"
			view.alternate_surface = &"bunker_plate"
			view.boundary_material = "Reinforced concrete and ribbed steel"
			view.objective_style = "Radio racks and switchgear"
			view.extraction_style = "Blast door"
			view.wall = Color("#3b342b")
			view.floor_color = Color("#211c16")
			view.seam = Color("#332b20")
			view.ambient = Vector3(0.58, 0.55, 0.45)
			view.emergency = Vector3(0.24, 0.19, 0.14)
			view.beam = Vector3(1.62, 1.34, 0.92)
			view.void_color = Color("#10110f")
			view.atlas = "res://assets/bunker/bunker_atlas.png"
			view.region_atlas = "res://assets/bunker/bunker_regions.png"
			view.landmarks = "res://assets/bunker/bunker_landmarks.png"
			view.ambient_loop = "res://assets/audio/ambience/bunker_vent.wav"
			view.blackout_loop = "res://assets/audio/ambience/bunker_blackout.wav"
			view.interaction_loop = "res://assets/audio/sfx/bunker_transformer.wav"
			view.steps = {&"bunker_concrete": 3, &"bunker_plate": 2}
			view.door_clip = "bunker_door"
			view.complete_clip = "bunker_radio"
			view.effects = &"bunker"
			view.practical = Vector3(0.55, 0.36, 0.12)
			view.blackout_near = Vector3(1.05, 0.55, 0.14)
			view.blackout_far = Vector3(0.76, 0.38, 0.10)
		Environments.Id.WOODS:
			view.regions = ["Woodland", "Cabin", "Field Station", "Rocks", "Checkpoint"]
			view.floor_material = "Soil, gravel and timber"
			view.primary_surface = &"woods_soil"
			view.alternate_surface = &"woods_timber"
			view.boundary_material = "Undergrowth, crowns and rock"
			view.objective_style = "Field radio and signal masts"
			view.extraction_style = "Evacuation gate"
			view.wall = Color("#1b2a1f")
			view.floor_color = Color("#2d271f")
			view.seam = Color("#383024")
			view.ambient = Vector3(0.50, 0.60, 0.58)
			view.emergency = Vector3(0.20, 0.26, 0.31)
			view.beam = Vector3(1.55, 1.45, 1.18)
			view.void_color = Color("#0c120f")
			view.atlas = "res://assets/woods/woods_atlas.png"
			view.region_atlas = "res://assets/woods/woods_regions.png"
			view.landmarks = "res://assets/woods/woods_landmarks.png"
			view.canopy_atlas = "res://assets/woods/woods_canopy.png"
			view.wall_fade = Vector2(6.0, 30.0)
			view.ambient_loop = "res://assets/audio/ambience/woods_wind.wav"
			view.blackout_loop = "res://assets/audio/ambience/woods_blackout.wav"
			view.interaction_loop = "res://assets/audio/sfx/woods_generator.wav"
			view.steps = {&"woods_soil": 3, &"woods_gravel": 2, &"woods_timber": 2}
			view.door_clip = "woods_gate"
			view.complete_clip = "woods_signal"
			view.effects = &"woods"
			view.blackout_near = Vector3(0.95, 0.50, 0.14)
			view.blackout_far = Vector3(0.62, 0.32, 0.10)
		_:
			return null
	return view
