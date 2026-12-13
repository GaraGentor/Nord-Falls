extends RewardDialog

## Ereignis Hilfe vom Bund der Macht: kommt nur, wenn genau ein Monster im Team ist (Map.event_available).
## Drei wilde Monster aus dem Biom bieten ihre Hilfe an, eins davon wählt man. Es kämpft im nächsten Kampf an der
## Seite des eigenen Monsters (State.ally, battle.gd _join_ally) und geht danach wieder.
## Der Verbündete ist so stark wie das eigene Monster (gleiche Stufe), fangen, erben oder behalten lässt er sich nicht.
## Die drei sind verschiedene Arten mit eigenem Wachstum (Söldner). Klick auf eine Karte zeigt die Details.

const ACCENT := Color(0.85, 0.75, 0.35)
const CHOICES := 3
const PORTRAIT := Vector2(120, 120)

var _allies: Array[Monster] = []
var _details: MonsterInfoDialog

func _ready() -> void:
	use_map_layout()
	set_accent(ACCENT)
	set_title(tr("EVENT_ALLIANCE_TITLE"))
	set_drag_hint("EVENT_ALLIANCE_DESC")
	_columns.visible = false

	var level: int = State.mons[0]._level if not State.mons.is_empty() else State.INITIAL_LEVEL
	_allies = Helper.generate_mons({"count": CHOICES, "level": level, "biome_element": false, "species": _roll_species()})
	for ally in _allies:
		# Helfer, kein Kopfgeld-Monster
		ally._bounty = ""
		# Söldner: jeder hat sein eigenes Wachstum statt dem der Art in diesem Run
		ally._growth = Growth.new(Monmap.mon_metainfos_by_name(ally._name).preferred_stats)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 20)
	add_footer(row)
	for ally in _allies:
		row.add_child(_ally_card(ally))

	var leave := plate_button(tr("EVENT_LEAVE"))
	leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	leave.pressed.connect(close)
	add_footer(leave)

## Drei verschiedene Arten aus dem Pool des Bioms. generate_mons allein würfelt die Begleiter nie seltener als den
## ersten, bei kleinem Pool kam so oft dreimal dieselbe Art. Gibt der Pool zu wenig her, darf sich eine wiederholen.
func _roll_species() -> Array:
	var pool: Array = Map.wild_species().map(func(meta): return meta.name)
	if State.map_level < State.biome_pools.size() and not State.biome_pools[State.map_level].is_empty():
		pool = State.biome_pools[State.map_level]
	var picked := []
	for i in CHOICES:
		var options := pool.filter(func(mon_name): return not picked.has(mon_name))
		picked.append(Map.pick_wild_species(options if not options.is_empty() else pool))
	return picked

func _ally_card(ally: Monster) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Klick auf die Karte (außer auf Wählen) öffnet die Details wie im Header der Karte
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.tooltip_text = tr("EVENT_ALLIANCE_DETAILS")
	panel.gui_input.connect(_on_card_input.bind(ally))
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	IronPlate.frame(panel, box, 12, 12)
	var name_label := Label.new()
	name_label.theme = LABEL_THEME
	name_label.text = Helper.mon_battle_name(ally)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	box.add_child(name_label)
	var icon := mon_icon(ally)
	icon.custom_minimum_size = PORTRAIT
	box.add_child(icon)
	var chips := HBoxContainer.new()
	chips.alignment = BoxContainer.ALIGNMENT_CENTER
	chips.custom_minimum_size.y = 32
	add_element_chip(chips, ally._type)
	box.add_child(chips)
	box.add_child(StatsGrid.stacked_for(ally, 24, true))
	var skills := Label.new()
	skills.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skills.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	skills.custom_minimum_size.x = 220
	skills.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	skills.text = ", ".join(PackedStringArray(ally._skills.map(func(skill): return tr(skill.name))))
	box.add_child(skills)
	var choose := plate_button(tr("EVENT_ALLIANCE_CHOOSE"))
	choose.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	choose.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	choose.pressed.connect(_choose.bind(ally))
	box.add_child(choose)
	return panel

func _on_card_input(event: InputEvent, ally: Monster) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_show_details(ally)

## Details wie beim eigenen Monster (MonsterInfoDialog), neben diesem Dialog statt darin:
## beide rechnen ihren Abstand zum Header selbst, verschachtelt läge der Dialog zu tief
func _show_details(ally: Monster) -> void:
	if _details and is_instance_valid(_details):
		_details.queue_free()
	_details = MonsterInfoDialog.new(ally)
	get_parent().add_child(_details)

func _exit_tree() -> void:
	if _details and is_instance_valid(_details):
		_details.queue_free()

func _choose(ally: Monster) -> void:
	ally.unlock_skills()
	State.ally = ally
	Helper.show_unlock_message(tr("EVENT_ALLIANCE_JOINED").format({"mon": Helper.mon_battle_name(ally)}))
	close()
