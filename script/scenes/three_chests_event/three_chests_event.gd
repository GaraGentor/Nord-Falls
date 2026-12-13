extends RewardDialog

## Ereignis Drei Truhen: drei Truhen, eine davon ist ein Mimic. Man darf genau eine öffnen (ohne Schlüssel).
## Die beiden echten Truhen enthalten Beute (Essenz, ein One-Way-Item oder einen Schlüssel), der Mimic springt
## auf und es kommt zum Kampf wie auf einem Boss-Feld (Mini-Boss samt Kiste und Couvert als Beute).
## Von außen sind alle drei gleich: welche der Mimic ist, entscheidet allein das Glück.
## Weitergehen ohne zu öffnen geht immer.

const ACCENT := Color(0.7, 0.5, 0.25)
const CHEST_TEXTURE = preload("res://assets/ui/rewards/reward_chest.png")
const STAGE_MATERIAL = preload("res://script/ui/reward_dialog/reward_stage_material.tres")
const BATTLE_SCENE := "res://script/scenes/battle/battle.tscn"
const CHEST_SIZE := Vector2(190, 190)
const CHESTS := 3
## Beute einer echten Truhe
const GOLD_MIN := 30
const GOLD_MAX := 55
const GOLD_PER_DEPTH := 10
const LOOT_WEIGHTS := {"gold": 50, "item": 35, "key": 15}

## Truhe: alle sehen gleich aus und stehen still, nur die Rolle unterscheidet sie
class Chest extends TextureButton:
	var mimic := false

	func _ready() -> void:
		# Drehpunkt unten mittig für das Wackeln beim Aufschnappen des Mimics
		pivot_offset = size * Vector2(0.5, 1.0)
		resized.connect(func(): pivot_offset = size * Vector2(0.5, 1.0))

var _chests: Array[Chest] = []
var _result: Label
var _buttons: HBoxContainer
var _opened := false

func _ready() -> void:
	use_map_layout()
	set_accent(ACCENT)
	set_title(tr("EVENT_CHESTS_TITLE"))
	set_drag_hint("EVENT_CHESTS_DESC")
	_columns.visible = false

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 40)
	add_footer(row)
	var mimic := randi() % CHESTS
	for i in CHESTS:
		var chest := Chest.new()
		chest.mimic = i == mimic
		chest.texture_normal = CHEST_TEXTURE
		chest.ignore_texture_size = true
		chest.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		chest.custom_minimum_size = CHEST_SIZE
		chest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chest.material = STAGE_MATERIAL
		chest.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		chest.pressed.connect(_open.bind(chest))
		row.add_child(chest)
		_chests.append(chest)

	_result = Label.new()
	_result.theme = LABEL_THEME
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.visible = false
	add_footer(_result)

	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 24)
	var leave := plate_button(tr("EVENT_LEAVE"))
	leave.pressed.connect(close)
	_buttons.add_child(leave)
	add_footer(_buttons)

func _open(chest: Chest) -> void:
	if _opened:
		return
	_opened = true
	for other in _chests:
		other.disabled = true
		if other != chest:
			create_tween().tween_property(other, "modulate:a", 0.35, 0.3)
	_clear_buttons()
	# die Truhe springt kurz hoch
	var tween := create_tween()
	tween.tween_property(chest, "position:y", chest.position.y - 24, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(chest, "position:y", chest.position.y, 0.2).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await tween.finished
	if chest.mimic:
		_reveal_mimic(chest)
	else:
		_give_loot()

func _give_loot() -> void:
	var kinds := LOOT_WEIGHTS.keys()
	var kind: String = kinds[Map.pick_weighted_index(range(kinds.size()), kinds.map(func(k): return LOOT_WEIGHTS[k]))]
	match kind:
		"gold":
			var gold := randi_range(GOLD_MIN, GOLD_MAX) + State.map_level * GOLD_PER_DEPTH
			State.ep += gold
			_show_result(tr("EVENT_CHESTS_GOLD").format({"amount": Helper.me_text(gold)}), Color(0.5, 0.9, 0.5))
		"item":
			var item := Items.roll_item(false, Items.TREASURE_RARITY_WEIGHTS)
			Items.add_to_bag(item)
			_show_result(tr("EVENT_CHESTS_ITEM").format({"item": Items.title(item)}), Color(0.5, 0.9, 0.5))
		"key":
			State.keys += 1
			_show_result(tr("EVENT_CHESTS_KEY"), Color(0.5, 0.9, 0.5))
	var ok := plate_button(tr("COMMON_OK"))
	ok.pressed.connect(close)
	_buttons.add_child(ok)

func _reveal_mimic(chest: Chest) -> void:
	chest.modulate = Color(1.3, 0.6, 0.6)
	var shake := create_tween()
	for i in 6:
		shake.tween_property(chest, "rotation", 0.12 * (1 if i % 2 == 0 else -1), 0.05)
	shake.tween_property(chest, "rotation", 0.0, 0.05)
	_show_result(tr("EVENT_CHESTS_MIMIC"), Color(0.95, 0.4, 0.35))
	# der Mimic lässt einen nicht einfach gehen
	var fight := plate_button(tr("EVENT_CONFRONTATION_FIGHT"))
	fight.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	fight.pressed.connect(_fight)
	_buttons.add_child(fight)

func _fight() -> void:
	# ein einzelner Gegner wie auf einem Boss-Feld: Stufe und Aktionen eines Mini-Bosses, Kiste und Couvert als Beute
	State.is_map_boss = true
	Map.pending_enemies = Helper.generate_mons({"count": 1})
	Map.pending_relics = []
	SceneLoader.change_scene(BATTLE_SCENE)

func _show_result(text: String, color: Color) -> void:
	_result.text = text
	_result.add_theme_color_override("font_color", color)
	_result.visible = true

func _clear_buttons() -> void:
	for child in _buttons.get_children():
		_buttons.remove_child(child)
		child.queue_free()
