extends RefCounted
## Presentation bindings. An index maps these keys to files relative to its own
## directory or res:// paths. The simulation never reads models or animations.
const Cache = preload("res://packages/map/infra/map_model_cache.gd")
const MODELS = ["king","mage","rogue","water"]
const SCALE = [1.32, 1.0, 1.0, 0.94]
const YAW = [0.0,0.0,0.0,0.0]
const PORTRAITS = ["heromountainking","heroarchmage","herowarden","summonwaterelemental"]
const ICONS = ["stormbolt","thunderclap","blizzard","summonwaterelemental","fanofknives","blink",
	"cleavingattack","unholystrength","healingsalve","berserk","innerfire","acidbomb","firebolt","bloodlust","sleep","ensnare","poisonarrow","holybolt","healingsalve","cleavingattack","innerfire",
	"stormbolt","healingsalve","berserk","fanofknives","poisonarrow","blink","acidbomb","blizzard","ensnare","blink","blizzard","sleep","innerfire","sleep","healingsalve","innerfire","firebolt","thunderclap","summonwaterelemental","blink","summonwaterelemental","sleep","stormbolt","firebolt","bloodlust","holybolt"]
const CAST = ["SpellThrow","SpellSlam","Spell","Spell","SpellSlam","Spell",
	"SpellSlam","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","SpellThrow","SpellThrow","Spell","Spell","Attack","Spell",
	"Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell","Spell"]
const IDLE = ["Stand-1","Stand1","Stand-1","Stand"]
const ATTACK = ["Attack-1","Attack-1","Attack-1","Attack"]
const EFFECT = {"heal":"heal_fx","clap":"clap","fan":"fan","ice":"ice","blink":"teleport"}
const MISSILES = {"net":"net_flight","dart":"dart_fx","hammer":"hammer","water":"splash"}
var loadout := preload("loadout.gd").new()
var cache := Cache.new()
var icons := {}
var models := {}
var ready := false
var native_colors := true
var checked_clips := {}

# Some imported rotation keys have lengths other than 1. Repair shared
# animation data before AnimationPlayer's first interpolation.
func prepare_rotations(model:Node3D) -> void:
	for p in model.find_children("*","AnimationPlayer",true,false):
		for id in p.get_animation_list():
			var clip:Animation = p.get_animation(id)
			if checked_clips.has(clip): continue
			checked_clips[clip]=true
			for track in clip.get_track_count():
				if clip.track_get_type(track) not in [Animation.TYPE_ROTATION_3D,Animation.TYPE_VALUE]: continue
				for index in clip.track_get_key_count(track):
					var q=clip.track_get_key_value(track,index)
					if q is Quaternion and not q.is_normalized():
						clip.track_set_key_value(track,index,q.normalized() if q.length_squared()>0.000001 else Quaternion.IDENTITY)

func setup() -> bool:
	loadout.demo.setup()
	var file := OS.get_environment("RTSDND_ART_INDEX")
	if file.is_empty():
		file = ProjectSettings.globalize_path("res://").path_join("../../.local/encounter/index.json").simplify_path()
	if not FileAccess.file_exists(file): return false
	var index = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not index is Dictionary: return false
	native_colors = index.get("wc3_team_colors",true)
	for key in index:
		if not index[key] is String: continue
		var path := str(index[key])
		if not path.is_absolute_path(): path = file.get_base_dir().path_join(path)
		if path.get_extension() in ["scn","tscn","glb"]:
			var scene := ResourceLoader.load(path,"PackedScene") as PackedScene
			if scene != null:
				cache.register_external_packed(key,scene)
				models[key] = true
		elif path.begins_with("res://"):
			icons[key] = load(path)
		else:
			var img := Image.load_from_file(path)
			if img != null:
				img.generate_mipmaps()
				icons[key] = ImageTexture.create_from_image(img)
	ready = MODELS.all(func(id): return models.has(id))
	return ready

func instance(key:String,side := -1) -> Node3D:
	if not models.has(key): return null
	var model := cache.instance_glb_hud(key)
	prepare_rotations(model)
	if side != -1 and native_colors: CompiledModelPresentation.apply_team(model,1-side,cache)
	model.tree_exiting.connect(Cache.release_temporary_overrides.bind(model), CONNECT_ONE_SHOT)
	return model

func portrait(face:int) -> Texture2D:
	var key:="portrait_%d"%face
	if not icons.has(key):
		var path:=loadout.folder.path_join(key+".png")
		if not FileAccess.file_exists(path): return icons.get(preload("teams.gd").CHARACTERS[face][1])
		var img:=Image.load_from_file(path)
		if not img: return null
		img.generate_mipmaps()
		icons[key]=ImageTexture.create_from_image(img)
	return icons[key]

func icon(id:int) -> Texture2D:
	return icons.get(PORTRAITS[id] if id<4 else ICONS[id-4])
