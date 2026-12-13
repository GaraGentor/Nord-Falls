class_name UnlockDialog
extends InfoDialog

## Nach dem Endboss-Sieg (battle.gd): neue Schwierigkeitsstufe bzw. Endlos-Modus freigeschaltet (Difficulty.on_final_boss_beaten).
## Muss weggeklickt werden, erst dann geht es weiter (closed).

signal closed

## So lange nach dem Erscheinen schließt ein Klick daneben noch nicht (Klicks, die noch dem Kampf galten)
const CLOSE_GRACE_MSEC := 700

var _lines: Array[String] = []
var _opened_at := 0
var _closed := false

static func open(host: Node, lines: Array[String]) -> UnlockDialog:
	var dialog := UnlockDialog.new()
	dialog._lines = lines
	return InfoDialog.present(host, dialog)

func _accent() -> Color:
	return SkillDetailPopup.GOLD

func _build(content: VBoxContainer) -> void:
	_opened_at = Time.get_ticks_msec()
	content.add_child(_title(tr("UNLOCK_TITLE"), SkillDetailPopup.GOLD))
	for line in _lines:
		var label := _note(line, IronPlate.TEXT_COLOR)
		label.modulate.a = 1.0
		content.add_child(label)

func _unhandled_input(event: InputEvent) -> void:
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
