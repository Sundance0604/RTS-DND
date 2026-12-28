extends RefCounted
## Shared assembly for the draft and battlefield. Save catalog names, never file paths or row indices.
const B = preload("teams.gd")
const Gear = preload("../motion/equipment.gd")
const Wardrobe = preload("../motion/outfits.gd")
const Male = preload("../motion/himbo.gd")
const Demo = preload("showcase/catalog.gd")
var demo := Demo.new()
const GRIP = [Gear.HEAVY,Gear.STAFF,Gear.DUAL,-1,Gear.SHIELD,Gear.DUAL]
const LIBRARY = ["Darius","Soraka","Akali","","Leona","Akali"]
const ARMOR = ["Myrmidon_FIRE","Myrmidon_WATER","Myrmidon_AIR","","ElfPally"]
const CAST = {
	B.HAMMER:"Spell3",B.CLAP:"Spell1",B.CLEAVE:"Spell1",B.POWER_HIT:"Spell2",B.WIND:"Channel_Wndup",B.HASTE:"Spell2",
	B.ICE:"Spell1",B.SUMMON:"Spell4",B.BLESS:"Spell4",B.GREASE:"Spell3",B.MAGIC:"Spell1",B.ENLARGE:"Spell2",B.HOLD:"Spell3",B.HEAL:"Spell2",
	B.NET:"Spell3",B.DART:"Spell1_0",B.FAN:"Spell1_0",B.BLINK:"Spell4_Dash1",
	B.LAY_HANDS:"Spell2",B.DIVINE_SMITE:"Spell1",B.SMITE_EVIL:"Spell4",
	B.CHARGE:"Spell3",B.MUTAGEN:"Channel_Wndup",B.OVERLOAD:"Spell2",B.DANCE:"Spell4_Dash1",B.HOOK:"Spell3",B.VEIL:"Spell2",B.MINE:"Spell2",B.FROST:"Spell1",B.WEB:"Spell3",B.INVIS:"Spell2",B.SLEET:"Spell4",B.PHANTASM:"Spell4",B.SHIELD:"Spell2",B.SLEEP:"Spell3",B.FALSE_LIFE:"Spell2",B.ARMOR:"Spell2",B.BURN:"Spell1",B.THUNDER:"Spell3",B.DECOY:"Spell3",B.MIST:"Spell2",B.MIRROR:"Spell2",B.DARK:"Spell3",B.COUNTER:"Spell1",B.FIREBALL:"Spell4",B.QUICKEN:"Spell2",B.DISPEL:"Spell3"
}
const ARMOR_NAMES = {"ElfPally":"精灵圣铠","Myrmidon_AIR":"风元素","Myrmidon_FIRE":"火元素","Myrmidon_WATER":"水元素",
	"Robe":"法袍","Leather":"皮甲","DrowLeather":"卓尔皮甲","HalfPlate":"半身板甲","PlateMail":"全身板甲",
	"Breastplate":"胸甲","ChainMail":"锁甲","RingMail":"环甲","Scalemail":"鳞甲","StuddedLeather":"镶钉皮甲",
	"Bandit":"游侠装","ChainShirt":"链甲衫","Hide":"兽皮甲","Monk":"武僧服","Padded":"衬甲","Splint":"板条甲"}
# A sky reflection keeps the metal readable against a solid camera background.
static func light_metal(env:Environment) -> void:
	var sky:=Sky.new()
	var sky_mat:=ProceduralSkyMaterial.new()
	sky_mat.sky_top_color=Color("bddafa")
	sky_mat.sky_horizon_color=Color("f4e5ce")
	sky_mat.ground_horizon_color=Color("95a8bb")
	sky_mat.ground_bottom_color=Color("25364c")
	sky.sky_material=sky_mat
	env.sky=sky
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY

var base:PackedScene
var textures := {}
var folder := ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()

static func armor_name(id:String) -> String:
	if ARMOR_NAMES.has(id): return ARMOR_NAMES[id]
	var kind:=id.get_slice("_",0)
	return str(ARMOR_NAMES.get(kind,kind))+id.trim_prefix(kind).replace("_"," ")

func create(face:int, side:int, selection:Dictionary) -> Dictionary:
	var info:Array=B.CHARACTERS[face]
	var role:int=info[3]
	var male:bool=info[4].ends_with("Masc")
	var hero:String=LIBRARY[role]
	var library_path:=folder.path_join(hero.to_lower()+("_m.res" if male else ".res"))
	if not FileAccess.file_exists(library_path) or not FileAccess.file_exists(folder.path_join("warrior.scn")): return {}
	if male and not FileAccess.file_exists(ProjectSettings.globalize_path(Male.PATH).simplify_path()): return {}
	if not base: base=load(folder.path_join("warrior.scn"))
	if not base: return {}
	var model:=base.instantiate() as Node3D
	var result:=assemble(model,role,info[4],side,selection,load(library_path))
	if result.is_empty(): model.free()
	return result

func assemble(model:Node3D,role:int,head:String,side:int,selection:Dictionary,library:AnimationLibrary) -> Dictionary:
	if not library: return {}
	var male:=head.ends_with("Masc")
	var gear:=Gear.new()
	var armor:=Wardrobe.new()
	for reader in [gear,armor.images,armor.packs]:
		reader.combat=true
		reader.encounter_textures=textures
	var rig:Skeleton3D=model.get_node("Skeleton3D")
	var steel:=Color("79a8e3" if side==0 else "e36b5a")
	var gold:=Color("efbf71")
	var leather:=Color("614239")
	# PackedScene materials otherwise bleed team dyes into subsequent instances.
	for part in ["ElfPally","ElfPallyArms","ElfPallyLegs","hood"]:
		var node:MeshInstance3D=rig.get_node(part)
		var mat:ShaderMaterial=node.material_override.duplicate()
		node.material_override=mat
		if part=="hood":
			mat.set_shader_parameter("fabric",Color("203953" if side==0 else "642535"))
		else:
			mat.set_shader_parameter("dye_amount",1.0)
			mat.set_shader_parameter("steel",steel)
			mat.set_shader_parameter("accent",gold)
			mat.set_shader_parameter("leather",leather)
	if male and not Male.prepare(model,gear,false): return {}
	if not gear.setup(rig) or gear.choices.head.is_empty(): return {}
	if demo.enabled:
		armor.preview_sets=true
		armor.allowed_preview=Demo.SUITS
	armor.setup(rig,false)
	gear.configure(GRIP[role])
	gear.tint(steel,gold)
	if role==B.PALADIN:
		gear.choices.weapon=gear.weapons.filter(func(item):return item.slot=="blade")
		gear.choices.shield=gear.shields.filter(func(item):return item.has("mesh"))
	var choices:={"armor":[]}
	var current:={}
	if not male: choices.armor.append(["ElfPally",armor_name("ElfPally")])
	for row in armor.sets:
		var suit:=Demo.SUITS.find(row.name) if demo.enabled else -1
		choices.armor.append([row.name,Demo.TITLES[suit] if suit>=0 else armor_name(row.name)])
	if choices.armor.is_empty(): return {}
	var default_armor:String=["Myrmidon_FIRE","Myrmidon_WATER","Myrmidon_AIR","","Myrmidon_FIRE"][role] if male else ARMOR[role]
	var chosen:=pick(choices.armor,selection.get("armor",""),default_armor)
	if not armor.equip(chosen+int(male)): return {}
	current.armor=choices.armor[chosen][0]
	armor.tint(steel,gold,leather,false)
	armor.toggle_skirt(role in [B.MAGE,B.PALADIN] or (demo.enabled and current.armor in Demo.SUITS))
	if demo.enabled and current.armor in Demo.SUITS: demo.replace_suit(rig,current.armor)
	for slot in ["head","helmet","weapon","shield"]:
		var options:=[]
		for item in gear.choices[slot]:
			var label:=gear.caption(item)
			if item.has("empty"): label="不佩戴"
			elif slot=="head": label=item.name
			elif slot=="helmet": label=label.get_slice("  ·  ",1)
			options.append([item.get("name",""),label])
		var regular_count:=options.size()
		if demo.enabled and slot=="helmet" and not male:
			for i in Demo.SUITS.size(): options.append([Demo.helm_id(i),Demo.HELMS[i]])
		if options.is_empty(): return {}
		var preset:String=head if slot=="head" else Gear.PRESETS[gear.mode].get(slot,"")
		var index:=pick(options,selection.get(slot,preset),preset)
		if index>=regular_count:
			if not gear.equip(slot,0): return {}
			demo.equip_helmet(rig,index-regular_count,side)
		elif not gear.equip(slot,index): return {}
		if slot!="head" and options.size()>1:
			choices[slot]=options
			current[slot]=options[index][0]
	var player:AnimationPlayer=model.get_node("AnimationPlayer")
	if player.add_animation_library(LIBRARY[role],library)!=OK: return {}
	return {"model":model,"choices":choices,"current":current}

static func pick(rows:Array,wanted:String,preset:String) -> int:
	var fallback:=0
	for i in rows.size():
		if rows[i][0]==wanted: return i
		if rows[i][0]==preset: fallback=i
	return fallback
