class_name FeedbackButton
extends RefCounted

## Feedback-Formular (Google Forms) im Browser öffnen. make(): Symbol-Knopf auf Eisenplatte wie das Zahnrad,
## make_pointer(): gelber Pfeil, der rechts neben dem Knopf hin und her wippt und auf ihn zeigt.

const FORM_URL := "https://forms.gle/7Ppyd5CrStupU9pF8"
const ICON_PATH := "res://assets/ui/icons/feedback_form.svg"

static func make() -> Button:
	var button := Button.new()
	button.tooltip_text = "SELECTION_FEEDBACK"
	button.icon = load(ICON_PATH)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.expand_icon = true
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.material = RewardDialog.ICON_BUTTON_MATERIAL
	RewardDialog.clear_button_styles(button, StyleBoxEmpty.new())
	button.add_theme_color_override("icon_hover_color", RewardDialog.BUTTON_HOVER_COLOR)
	button.add_theme_color_override("icon_hover_pressed_color", RewardDialog.BUTTON_HOVER_COLOR)
	IronPlate.back(button)
	button.pressed.connect(func(): OS.shell_open(FORM_URL))
	return button

static func make_pointer() -> Control:
	return FeedbackPointer.new()


## Gelber Pixel-Pfeil nach links, wippt waagerecht. Klicks gehen durch.
class FeedbackPointer extends Control:
	const SIZE := Vector2(46, 34)
	const FILL := Color(1.0, 0.82, 0.2)
	const LIGHT := Color(1.0, 0.93, 0.55)
	const OUTLINE := Color(0.024, 0.031, 0.047)
	const BOB := 10.0
	const BOB_SECONDS := 0.45

	var _base_x := 0.0

	func _init() -> void:
		custom_minimum_size = SIZE
		size = SIZE
		mouse_filter = MOUSE_FILTER_IGNORE

	func _ready() -> void:
		_base_x = position.x
		var tween := create_tween().set_loops()
		tween.tween_property(self, "position:x", _base_x + BOB, BOB_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(self, "position:x", _base_x, BOB_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	func _draw() -> void:
		var h := SIZE.y
		var w := SIZE.x
		# Spitze links, Schaft rechts
		var arrow := PackedVector2Array([
			Vector2(0, h * 0.5), Vector2(h * 0.5, 0), Vector2(h * 0.5, h * 0.28),
			Vector2(w, h * 0.28), Vector2(w, h * 0.72), Vector2(h * 0.5, h * 0.72), Vector2(h * 0.5, h)])
		var outline := arrow.duplicate()
		outline.append(arrow[0])
		draw_colored_polygon(arrow, FILL)
		# Licht oben am Schaft
		draw_rect(Rect2(h * 0.5, h * 0.28 + 2, w - h * 0.5 - 3, 4), LIGHT)
		draw_polyline(outline, OUTLINE, 4.0)
