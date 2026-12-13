class_name MonSkins
extends RefCounted

## Skins: andere Farben einer Monster-Art (monster_living.gdshader, apply_skin). Skin 0 ist das Original.
##
## - Im Endlos-Modus (Endless) tauchen wilde Monster ab und zu mit Skin auf (WILD_CHANCE).
## - Ist so ein Monster im Team und fällt ein Biom-Boss, liegt wie das Ei ein Skin in der Beute (level_up.gd):
##   in die Tasche gezogen ist er für immer freigeschaltet.
## - In der Ei-Auswahl wählt der Stift neben den Aktionen den Skin des Start-Monsters (SkinDialog).
##
## Pro Art gibt es vorerst einen Skin. Er verschiebt nur das Farbband um den vorherrschenden Farbton des Bildes
## (Augen, Akzente und Grautöne bleiben), damit das Bild nicht zerfällt. Fast graue Arten bekommen dazu eine Tönung.
## Ermittelt aus den Bildern (vorherrschender Farbton im 60°-Fenster), Ziel aus einer festen Palette kräftiger
## Gegenfarben (Gold, Türkis, Violett, Pink, Karmin, Eisblau, Smaragd), mindestens 100° vom Original entfernt.

## Chance pro wildem Monster im Endlos-Modus, mit Skin aufzutauchen
const WILD_CHANCE := 0.2

## Art -> [Mitte des Farbbands (Grad), halbe Breite (Grad), Verschiebung (Grad), Tönung der Grautöne ("" = keine)]
const SKINS := {
	"1": [185, 35, 140, ""],
	"2": [15, 45, -165, ""],
	"3": [265, 45, 145, ""],
	"4": [25, 45, 140, ""],
	"5": [165, 35, 110, "8fb8ff"],
	"6": [55, 35, 110, ""],
	"7": [65, 35, 145, ""],
	"8": [15, 45, 150, ""],
	"9": [195, 45, -145, ""],
	"10": [35, 45, -120, ""],
	"11": [195, 45, 160, "ffd27a"],
	"12": [195, 45, -145, ""],
	"13": [25, 45, -110, ""],
	"14": [195, 45, 160, ""],
	"15": [235, 45, 175, "8fb8ff"],
	"16": [55, 35, -140, ""],
	"17": [25, 45, -110, ""],
	"18": [25, 45, -175, ""],
	"19": [185, 45, 140, ""],
	"20": [185, 45, 170, "8fb8ff"],
	"21": [35, 45, 130, ""],
	"22": [45, 45, -130, ""],
	"23": [5, 45, 125, ""],
	"24": [195, 35, -145, ""],
	"25": [75, 35, -110, ""],
	"26": [5, 45, 125, "ffd27a"],
	"27": [195, 35, -145, ""],
	"28": [15, 45, 150, ""],
	"29": [205, 35, 150, ""],
	"30": [15, 45, -165, ""],
	"31": [5, 45, -155, "ffd27a"],
	"33": [315, 35, -150, ""],
	"36": [15, 45, 150, ""],
	"37": [115, 35, -150, ""],
	"38": [165, 35, 160, ""],
	"39": [195, 45, -145, ""],
	"40": [15, 35, 150, "8fb8ff"],
	"41": [15, 45, -100, ""],
	"42": [255, 35, 155, ""],
	"43": [295, 35, -130, "7affd1"],
	"45": [5, 45, 160, ""],
	"46": [15, 45, -165, ""],
	"47": [205, 45, 150, ""],
	"48": [195, 35, -145, ""],
	"49": [25, 45, -110, ""],
	"50": [15, 45, -165, "8fb8ff"],
	"51": [25, 45, 105, ""],
	"52": [195, 45, 130, ""],
	"53": [175, 45, 100, ""],
	"54": [195, 35, -145, "ff8a8a"],
	"55": [205, 45, 120, ""],
	"57": [205, 45, -155, ""],
	"59": [15, 45, 115, ""],
	"60": [115, 35, 160, "8fb8ff"],
	"61": [75, 35, -110, "ffd27a"],
	"62": [215, 35, 140, ""],
	"63": [185, 35, -135, ""],
	"64": [185, 45, 140, ""],
	"66": [195, 45, -145, ""],
	"67": [15, 45, 115, ""],
	"68": [35, 45, 175, ""],
	"69": [35, 45, 130, ""],
	"70": [335, 35, -125, ""],
	"71": [35, 45, 175, ""],
	"72": [25, 35, 140, ""],
	"73": [95, 35, -130, ""],
	"74": [145, 45, -150, ""],
	"75": [165, 45, -170, ""],
	"76": [55, 45, -140, ""],
	"77": [5, 45, 125, ""],
	"78": [155, 35, 170, "7affd1"],
	"79": [345, 35, -135, ""],
	"80": [205, 45, 150, ""],
	"81": [75, 35, -160, ""],
	"82": [115, 45, -150, ""],
	"84": [355, 35, 170, "ff8a8a"],
	"85": [175, 35, 100, ""],
}
## Stärke der Tönung fast grauer Arten
const TINT_AMOUNT := 0.45

## Skin-Materialien: [Basis-Material, Art, Skin] -> Kopie mit Skin-Werten
static var _materials := {}

## Hat die Art (überhaupt) einen Skin mit dieser Nummer?
static func exists(mon_name: String, skin: int) -> bool:
	return skin >= 1 and skin <= count(mon_name)

## Anzahl Skins der Art (ohne Original)
static func count(mon_name: String) -> int:
	return 1 if SKINS.has(mon_name) else 0

## Material für ein Monsterbild: base mit den Werten des Skins (Skin 0 oder unbekannt: base selbst).
## Für jedes Basis-Material (normal, goldener Umriss, ...) entsteht pro Skin einmal eine Kopie.
static func material(base: Material, mon_name: String, skin: int) -> Material:
	if not base is ShaderMaterial or not exists(mon_name, skin):
		return base
	var key := [base.get_instance_id(), mon_name, skin]
	if _materials.has(key):
		return _materials[key]
	var skinned: ShaderMaterial = base.duplicate()
	apply(skinned, mon_name, skin)
	_materials[key] = skinned
	return skinned

## Material passend zum Monster (mit seinem Skin)
static func for_mon(base: Material, mon: Monster) -> Material:
	return base if mon == null else material(base, mon._name, mon._skin)

## Skin-Werte in ein eigenes Material schreiben (Skin 0: aus)
static func apply(target: ShaderMaterial, mon_name: String, skin: int) -> void:
	if not exists(mon_name, skin):
		target.set_shader_parameter("skin_amount", 0.0)
		return
	var entry: Array = SKINS[mon_name]
	target.set_shader_parameter("skin_amount", 1.0)
	target.set_shader_parameter("skin_center", float(entry[0]) / 360.0)
	target.set_shader_parameter("skin_width", float(entry[1]) / 360.0)
	target.set_shader_parameter("skin_shift", float(entry[2]) / 360.0)
	var tint := Color(entry[3]) if entry[3] != "" else Color(1, 1, 1)
	tint.a = TINT_AMOUNT if entry[3] != "" else 0.0
	target.set_shader_parameter("skin_tint", tint)

## Leitfarbe des Skins (für Beute und Knöpfe): die Mitte des Bands nach der Verschiebung
static func accent(mon_name: String, skin: int) -> Color:
	if not exists(mon_name, skin):
		return Color.WHITE
	var entry: Array = SKINS[mon_name]
	if entry[3] != "":
		return Color(entry[3])
	return Color.from_hsv(fposmod(float(entry[0] + entry[2]) / 360.0, 1.0), 0.65, 1.0)

# ─────────────────────────
# Freischaltung (Spielstand)

## Freigeschaltete Skins der Art (ohne Original)
static func unlocked(mon_name: String) -> Array:
	return SaveManager.save_data["skins"].get(mon_name, []).map(func(skin): return int(skin)).filter(
		func(skin): return exists(mon_name, skin))

static func is_unlocked(mon_name: String, skin: int) -> bool:
	return skin == 0 or unlocked(mon_name).has(skin)

static func unlock(mon_name: String, skin: int) -> void:
	if not exists(mon_name, skin) or is_unlocked(mon_name, skin):
		return
	var skins: Array = SaveManager.save_data["skins"].get_or_add(mon_name, [])
	skins.append(skin)
	SaveManager.save_game()

## Wieder wegnehmen (Debug-Menü, Monster-Vorschau). Die Wahl in der Ei-Auswahl fällt dann aufs Original zurück (chosen).
static func lock(mon_name: String, skin: int) -> void:
	var skins: Array = SaveManager.save_data["skins"].get(mon_name, [])
	skins.erase(skin)
	skins.erase(float(skin))
	if skins.is_empty():
		SaveManager.save_data["skins"].erase(mon_name)
	SaveManager.save_game()

## Zuletzt gewählter Skin der Art (Ei-Auswahl), 0 = Original
static func chosen(mon_name: String) -> int:
	var skin := int(SaveManager.save_data["skin_choice"].get(mon_name, 0))
	return skin if is_unlocked(mon_name, skin) else 0

static func choose(mon_name: String, skin: int) -> void:
	SaveManager.save_data["skin_choice"][mon_name] = skin
	SaveManager.save_game()

## Wildes Monster im Endlos-Teil: ab und zu mit Skin
static func roll_wild(mon: Monster) -> void:
	if Endless.skins_active() and count(mon._name) > 0 and randf() < WILD_CHANCE:
		mon._skin = 1
