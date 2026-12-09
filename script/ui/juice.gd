extends RefCounted

## Kleine Spielgefühl-Bausteine für Screens außerhalb des Kampfs (Judgement, Letzter Wille):
## Pop, Lichtblitz, Wackeln, Hit-Stop. Der Kampf hat seinen eigenen Juice (battle_juice.gd).
## Alle Tweens laufen in echter Zeit, damit sie auch während eines Hit-Stops weiterlaufen.
## Einbinden mit preload("res://script/ui/juice.gd").

const HIT_STOP_SCALE := 0.03

## node springt von from_scale auf normale Größe (mit Überschwingen). keep_pivot: der Drehpunkt bleibt, wie er ist
## (z. B. an den Füßen), sonst wird von der Mitte aus skaliert.
static func pop(node: CanvasItem, from_scale := Vector2(1.2, 1.2), seconds := 0.4, keep_pivot := false) -> void:
	if node == null or not node.is_inside_tree():
		return
	if node is Control and not keep_pivot:
		node.pivot_offset = node.size / 2
	node.scale = from_scale
	node.create_tween().set_ignore_time_scale(true) \
		.tween_property(node, "scale", Vector2.ONE, seconds).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## node leuchtet kurz hell auf (self_modulate, damit eigene Transparenz-Tweens auf modulate unberührt bleiben)
static func glow(node: CanvasItem, color := Color(1.9, 1.7, 1.2), seconds := 0.45) -> void:
	if node == null or not node.is_inside_tree():
		return
	node.self_modulate = color
	node.create_tween().set_ignore_time_scale(true) \
		.tween_property(node, "self_modulate", Color.WHITE, seconds).set_ease(Tween.EASE_OUT)

## Farbfläche über parent, die ausblendet
static func flash(parent: Control, color := Color(1.0, 0.95, 0.8, 0.6), seconds := 0.45) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = color
	parent.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tween := rect.create_tween().set_ignore_time_scale(true)
	tween.tween_property(rect, "color:a", 0.0, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(rect.queue_free)

## node wackelt und kehrt an seine Position zurück. Nur für Nodes, die kein Container gerade anordnet.
static func shake(node: CanvasItem, pixels := 10.0, seconds := 0.35) -> void:
	if node == null or not node.is_inside_tree():
		return
	var rest: Vector2 = node.position
	var tween := node.create_tween().set_ignore_time_scale(true)
	var steps := 8
	for i in steps:
		var strength := pixels * (1.0 - float(i) / steps)
		tween.tween_property(node, "position", rest + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength,
			seconds / (steps + 1))
	tween.tween_property(node, "position", rest, seconds / (steps + 1))

## Kurz einfrieren (Engine.time_scale), kehrt zurück, wenn es vorbei ist. Stellt die alte Geschwindigkeit nur
## zurück, wenn sie in der Zwischenzeit niemand anders geändert hat.
static func hit_stop(tree: SceneTree, seconds := 0.1) -> void:
	if tree == null:
		return
	var before := Engine.time_scale
	Engine.time_scale = HIT_STOP_SCALE
	await tree.create_timer(seconds, true, false, true).timeout
	if is_equal_approx(Engine.time_scale, HIT_STOP_SCALE):
		Engine.time_scale = before
