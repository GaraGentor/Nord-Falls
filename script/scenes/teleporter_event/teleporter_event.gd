extends RewardDialog

## Ereignis Teleporter: kommt nur, wenn es auf dieser Höhe eine andere Lane gibt (Map.teleport_targets).
## Ein altes Portal reißt das Team mit: es landet auf derselben Höhe in einer anderen Lane (zufällig, wenn es mehrere
## gibt) und geht von dort aus weiter. Ausweichen geht nicht, der einzige Knopf startet die Reise.
## Das Zielfeld selbst wird nicht ausgelöst, es zählt wie schon betreten.
## Der Sprung passiert erst beim Schließen: world_map.gd setzt State.current_map_position nach dem Öffnen des
## Ereignisses noch auf das Ereignisfeld, das würde einen früheren Sprung überschreiben.

const ACCENT := Color(0.3, 0.75, 0.85)
const PORTAL_SIZE := Vector2(220, 220)
const SPIN_SPEED := 1.6

## Wirbelndes Portal aus Ringen
class Portal extends Control:
	var phase := 0.0
	var pull := 0.0

	func _process(delta: float) -> void:
		phase += delta * SPIN_SPEED * (1.0 + pull * 4.0)
		queue_redraw()

	func _draw() -> void:
		var center := size / 2
		var radius := minf(size.x, size.y) / 2
		for i in 7:
			var t := float(i) / 7.0
			var ring_radius := radius * (1.0 - t * 0.85) * (1.0 - pull * 0.6)
			var color := ACCENT.lerp(Color(0.85, 1.0, 1.0), t)
			color.a = 0.35 + 0.6 * t
			var start := phase * (1.0 + t * 2.0) + t * PI
			draw_arc(center, ring_radius, start, start + PI * 1.4, 40, color, 4.0 + t * 3.0, true)

## Feld der anderen Lane (Map.path), null = kein Ziel (nur über das Debug-Menü)
var _target = null
var _portal: Portal
var _go_button: Button

func _ready() -> void:
	use_map_layout()
	set_accent(ACCENT)
	set_title(tr("EVENT_TELEPORTER_TITLE"))
	_columns.visible = false
	var targets := Map.teleport_targets(Map.event_pos)
	_target = targets.pick_random() if not targets.is_empty() else null
	set_drag_hint("EVENT_TELEPORTER_DESC" if _target else "EVENT_TELEPORTER_BROKEN")

	_portal = Portal.new()
	_portal.custom_minimum_size = PORTAL_SIZE
	_portal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_portal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_footer(_portal)

	_go_button = plate_button(tr("EVENT_TELEPORTER_GO") if _target else tr("COMMON_OK"))
	_go_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_go_button.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	_go_button.pressed.connect(_travel)
	add_footer(_go_button)

func _travel() -> void:
	_go_button.disabled = true
	if _target == null:
		close()
		return
	var tween := create_tween()
	tween.tween_property(_portal, "pull", 1.0, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, "modulate", Color(0.6, 1.4, 1.6, 0.0), 0.8)
	await tween.finished
	var pos: Vector3 = _target._pos
	close()
	# auf dem neuen Feld der anderen Lane: von hier aus geht es weiter
	State.current_map_position = pos
