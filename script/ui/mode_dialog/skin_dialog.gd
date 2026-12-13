class_name SkinDialog
extends InfoDialog

## Aussehen des Start-Monsters wählen (Stift neben "Reise beginnen" in der Ei-Auswahl). Alle freigeschalteten Skins
## der Art (MonSkins, 0 = Original) stehen auf einem kleinen Karussell: vorne groß und in Farbe, die übrigen
## dahinter als dunkle Silhouetten. Ein Klick auf eine Silhouette dreht sie nach vorne, dabei wird sie klar und
## der bisherige Look geht als Silhouette nach hinten. "Übernehmen" merkt sich die Wahl für die Art (chosen).

signal chosen(skin: int)

const STAGE_SIZE := Vector2(560, 340)
const FIGURE_SIZE := Vector2(260, 260)
const BACK_SCALE := 0.62
## Silhouette: fast schwarz mit einem Hauch Blau, damit die Form noch zu erkennen ist
const SILHOUETTE := Color(0.09, 0.1, 0.14)
const SIDE_OFFSET := 0.33
const FRONT_FLOOR := 0.97
const BACK_FLOOR := 0.78
const SPIN_SECONDS := 0.5
const NAME_FONT_SIZE := 26

var _mon_name := ""
var _current := 0
var _stage: Control
## je Skin: {"skin", "node", "angle"}
var _figures: Array[Dictionary] = []
var _spin: Tween
var _caption: Label

static func open(host: Node, mon_name: String, current: int) -> SkinDialog:
	var dialog := SkinDialog.new()
	dialog._mon_name = mon_name
	dialog._current = current
	return InfoDialog.present(host, dialog)

func _accent() -> Color:
	return MonSkins.accent(_mon_name, maxi(_current, 1))

func _has_close_button() -> bool:
	return false

func _build(content: VBoxContainer) -> void:
	content.add_child(_title(tr("SKIN_TITLE").format({"name": Helper.mon_display_name(_mon_name)}), SkillDetailPopup.GOLD))
	_stage = Control.new()
	_stage.custom_minimum_size = STAGE_SIZE
	_stage.mouse_filter = MOUSE_FILTER_IGNORE
	content.add_child(_stage)
	_caption = _text("", IronPlate.TEXT_COLOR, NAME_FONT_SIZE)
	content.add_child(_caption)
	content.add_child(_note(tr("SKIN_HINT"), IronPlate.TEXT_COLOR))

	var skins := [0]
	skins.append_array(MonSkins.unlocked(_mon_name))
	var step := 360.0 / skins.size()
	# zwei Looks: der zweite steht schräg dahinter statt genau verdeckt hinter dem vorderen
	if skins.size() == 2:
		step = 130.0
	var front := maxi(skins.find(_current), 0)
	for i in skins.size():
		var figure := _make_figure(skins[i])
		figure.angle = wrapf((i - front) * step, -180.0, 180.0)
		_figures.append(figure)
	_place_all.call_deferred()
	_show_caption()

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	content.add_child(buttons)
	buttons.add_child(_button(tr("SKIN_CANCEL"), IronPlate.TEXT_COLOR, close))
	buttons.add_child(_button(tr("SKIN_APPLY"), SkillDetailPopup.GOLD, _apply))

func _button(text: String, color: Color, on_pressed: Callable) -> Button:
	var button := RewardDialog.plate_button(text)
	button.custom_minimum_size.x = 200
	button.focus_mode = FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_color_override("font_color", color)
	button.pressed.connect(on_pressed)
	return button

func _make_figure(skin: int) -> Dictionary:
	var image := TextureRect.new()
	Monmap.show_on(image, _mon_name, Monmap.MEDIUM, false, skin)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.size = FIGURE_SIZE
	image.pivot_offset = Vector2(FIGURE_SIZE.x / 2, FIGURE_SIZE.y)
	image.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_stage.add_child(image)
	var figure := {"skin": skin, "node": image, "angle": 0.0}
	image.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_bring_to_front(figure))
	return figure

## Dreht das Karussell, bis figure vorne steht
func _bring_to_front(figure: Dictionary) -> void:
	var turn: float = -figure.angle
	if is_zero_approx(turn):
		return
	if _spin and _spin.is_running():
		_spin.custom_step(SPIN_SECONDS)
	var starts := _figures.map(func(other): return other.angle)
	_spin = create_tween()
	_spin.tween_method(func(t: float):
		for i in _figures.size():
			_place(_figures[i], starts[i] + turn * t), 0.0, 1.0, SPIN_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for i in _figures.size():
		_figures[i].angle = wrapf(starts[i] + turn, -180.0, 180.0)
	_current = figure.skin
	_show_caption()

func _show_caption() -> void:
	_caption.text = tr("SKIN_ORIGINAL") if _current == 0 else tr("SKIN_NAME").format({"number": _current})
	_caption.add_theme_color_override("font_color", IronPlate.TEXT_COLOR if _current == 0 else MonSkins.accent(_mon_name, _current))

func _place_all() -> void:
	for figure in _figures:
		_place(figure, figure.angle)

## Vorne groß und in Farbe, nach hinten kleiner, höher und zur Silhouette abgedunkelt
func _place(figure: Dictionary, angle: float) -> void:
	var rad := deg_to_rad(angle)
	# 1 = ganz vorne, 0 = seitlich, darunter hinter der Mitte
	var depth := clampf((cos(rad) + 0.5) / 1.5, 0.0, 1.0)
	var node: Control = figure.node
	var factor := lerpf(BACK_SCALE, 1.0, depth)
	var x := STAGE_SIZE.x / 2 + sin(rad) * STAGE_SIZE.x * SIDE_OFFSET
	var floor_y := STAGE_SIZE.y * lerpf(BACK_FLOOR, FRONT_FLOOR, depth)
	node.position = Vector2(x - FIGURE_SIZE.x / 2, floor_y - FIGURE_SIZE.y)
	node.scale = Vector2.ONE * factor
	# erst kurz vor ganz vorne kommt die Farbe zurück
	node.self_modulate = SILHOUETTE.lerp(Color.WHITE, smoothstep(0.75, 1.0, depth))
	node.z_index = roundi(depth * 10)

func _apply() -> void:
	MonSkins.choose(_mon_name, _current)
	chosen.emit(_current)
	close()
