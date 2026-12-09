class_name WorldEaterDialog
extends InfoDialog

## Hinweis nach dem Sieg über den Endboss (WorldEater): beim ersten Mal, dass der Weltenfresser künftig gefangen werden
## kann, danach als Signal, dass gleich der Bonus-Kampf kommt (Titel und Text als Übersetzungs-Keys). Zeigt den
## Weltenfresser und das mythische Ei. Muss weggeklickt werden, erst dann geht der
## Kampf weiter (closed).

signal closed

const IMAGE_SIZE := 150.0
## So lange nach dem Erscheinen schließt ein Klick daneben noch nicht (Klicks, die noch dem Outro galten)
const CLOSE_GRACE_MSEC := 700

var _opened_at := 0
var _closed := false
var _title_key := "WORLD_EATER_UNLOCK_TITLE"
var _text_key := "WORLD_EATER_UNLOCK_TEXT"

static func open(host: Node, title_key := "WORLD_EATER_UNLOCK_TITLE", text_key := "WORLD_EATER_UNLOCK_TEXT") -> WorldEaterDialog:
	var dialog := WorldEaterDialog.new()
	dialog._title_key = title_key
	dialog._text_key = text_key
	return InfoDialog.present(host, dialog)

func _accent() -> Color:
	return Items.RARITY_COLORS[Items.Rarity.MYTHIC]

func _build(content: VBoxContainer) -> void:
	_opened_at = Time.get_ticks_msec()
	content.add_child(_title(tr(_title_key), SkillDetailPopup.GOLD))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	content.add_child(row)
	var boss := TextureRect.new()
	boss.custom_minimum_size = Vector2.ONE * IMAGE_SIZE
	boss.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	boss.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	Monmap.show_on(boss, WorldEater.species(), int(IMAGE_SIZE))
	row.add_child(boss)
	# das Ei im Look der Items (lebende Pixel), schwebt leicht
	var egg := Items.icon(Items.make(WorldEater.EGG_ITEM))
	egg.custom_minimum_size = Vector2.ONE * IMAGE_SIZE
	row.add_child(egg)
	_float(egg)

	var text := _note(tr(_text_key), IronPlate.TEXT_COLOR)
	text.modulate.a = 1.0
	content.add_child(text)

func _float(node: Control) -> void:
	var tween := node.create_tween().set_loops()
	tween.tween_property(node, "position:y", -8.0, 1.1).as_relative().set_trans(Tween.TRANS_SINE)
	tween.tween_property(node, "position:y", 8.0, 1.1).as_relative().set_trans(Tween.TRANS_SINE)

func _unhandled_input(event: InputEvent) -> void:
	# Leertaste/Enter schließen wie der Knopf, Esc wie gewohnt
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		close()
		return
	super(event)

func close() -> void:
	if _closed or Time.get_ticks_msec() - _opened_at < CLOSE_GRACE_MSEC:
		return
	_closed = true
	closed.emit()
	super()
