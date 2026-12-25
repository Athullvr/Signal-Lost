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
			view.regions = ["Storage", "Barracks", "Communications", "Maintenance"]
			view.floor_material = "Scuffed concrete and diamond plate"
			view.primary_surface = &"bunker_concrete"
			view.alternate_surface = &"bunker_plate"
			view.boundary_material = "Reinforced concrete and ribbed steel"
			view.objective_style = "Radio racks and switchgear"
			view.extraction_style = "Blast door"
			view.wall = Color("#3b342b")
			view.floor_color = Color("#211c16")
			view.seam = Color("#332b20")
			view.ambient = Vector3(0.46, 0.41, 0.34)
			view.emergency = Vector3(0.27, 0.20, 0.15)
		Environments.Id.WOODS:
			view.regions = ["Clearing", "Cabin", "Research Outpost", "Trail"]
			view.floor_material = "Soil, gravel and timber"
			view.primary_surface = &"woods_soil"
			view.alternate_surface = &"woods_timber"
			view.boundary_material = "Root banks, rock and dense vegetation"
			view.objective_style = "Field instruments and outpost relays"
			view.extraction_style = "Outdoor pickup marker"
			view.wall = Color("#252f2b")
			view.floor_color = Color("#151c18")
			view.seam = Color("#202822")
			view.ambient = Vector3(0.32, 0.39, 0.43)
			view.emergency = Vector3(0.16, 0.22, 0.27)
		_:
			return null
	return view
