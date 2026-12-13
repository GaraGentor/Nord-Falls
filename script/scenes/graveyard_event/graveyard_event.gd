extends RewardDialog

## Ereignis Geisterfriedhof: kommt nur, wenn in diesem Run schon ein eigenes Monster gegangen ist, ohne wiederbelebt
## zu werden (State.fallen_souls, judgement.gd _to_graveyard). Sein Geist erscheint (der zuletzt gefallene zuerst)
## und bietet zwei Wege an:
## - Zweiter Letzter Wille: links liegt sein ganzer Nachlass (Trophäen, vergebene Elemente, Attacken, wie im
##   LastWillScreen). Eine Sache davon auf ein Monster ziehen, es erbt sie.
## - Kampf: der Geist stellt sich als Mini-Boss (Boss-Feld, seine eigene Stufe). Besiegt oder gefangen kommt er nach
##   dem Kampf als neuer Fang ins Judgement und kann zurück ins Team (battle.gd _reclaim_ghost).
## Jeder Geist kommt nur einmal: schon beim Erscheinen verlässt er den Friedhof.

const ACCENT := Color(0.55, 0.85, 1.0)
const SOUL_TINT := Color(0.55, 0.85, 1.0, 0.62)
const LAST_WILL_SCREEN = preload("res://script/scenes/judgment/last_will_screen.gd")
const GemField = preload("res://script/scenes/gems/gems.gd")
## zur Laufzeit geladen wie im LastWillScreen (treasure.gd hängt über das Element-Overlay am Judgement)
const TREASURE_SCRIPT := "res://script/scenes/treasure/treasure.gd"
const BATTLE_SCENE := "res://script/scenes/battle/battle.tscn"
const GHOST_SIZE := Vector2(110, 110)

var _ghost: Monster

func _ready() -> void:
	use_map_layout()
	set_accent(ACCENT)
	set_title(tr("EVENT_GRAVEYARD_TITLE"))
	_ghost = State.fallen_souls.pop_back() if not State.fallen_souls.is_empty() else null
	if _ghost == null:
		set_drag_hint("EVENT_GRAVEYARD_EMPTY")
		_columns.visible = false
		var ok := plate_button(tr("COMMON_OK"))
		ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ok.pressed.connect(close)
		add_footer(ok)
		return
	set_drag_hint(tr("EVENT_GRAVEYARD_DESC").format({"mon": Helper.mon_battle_name(_ghost)}))
	show_fixed_targets(State.mons, false)
	for gift in LAST_WILL_SCREEN.gifts_of(_ghost):
		_add_gift(gift)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 24)
	var ghost := mon_icon(_ghost)
	ghost.custom_minimum_size = GHOST_SIZE
	ghost.modulate = SOUL_TINT
	footer.add_child(ghost)
	var leave := plate_button(tr("EVENT_LEAVE"))
	leave.pressed.connect(close)
	footer.add_child(leave)
	var fight := plate_button(tr("EVENT_GRAVEYARD_FIGHT"))
	fight.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	fight.tooltip_text = tr("EVENT_GRAVEYARD_FIGHT_HINT")
	fight.pressed.connect(_fight)
	footer.add_child(fight)
	add_footer(footer)
	# der Geist schwebt
	var bob := create_tween().set_loops()
	bob.tween_property(ghost, "modulate:a", 0.35, 1.2).set_trans(Tween.TRANS_SINE)
	bob.tween_property(ghost, "modulate:a", SOUL_TINT.a, 1.2).set_trans(Tween.TRANS_SINE)

func _add_gift(gift: Dictionary) -> void:
	var can_take := func(mon: Monster) -> bool: return LAST_WILL_SCREEN.gift_reason(gift, mon) == ""
	var takers := func() -> Array: return State.mons.filter(can_take)
	var reason := func(mon: Monster) -> String: return LAST_WILL_SCREEN.gift_reason(gift, mon)
	match gift.kind:
		"skill":
			add_skill_card(gift.skill, _learn.bind(gift.skill))
		"gems":
			add_mon_card(LAST_WILL_SCREEN.gift_name(gift), tr("GEM_DESC").format({
				"stat": tr(GemField.STATS[gift.stat].stat).trim_suffix(":"), "value": gift.shown}),
				GemField.gem_icon(gift.stat), tr("GEM_CHOOSE_MON"), takers, _give.bind(gift), reason)
		"element":
			add_mon_card(LAST_WILL_SCREEN.gift_name(gift), "", load(TREASURE_SCRIPT).potion_art(gift.element), tr("GEM_CHOOSE_MON"),
				takers, _give.bind(gift), reason)

func _give(mon: Monster, gift: Dictionary) -> void:
	match gift.kind:
		"gems":
			mon.add_gem(gift.stat, gift.bonus, gift.count)
		"element":
			mon.gain_element(gift.element)
	_inherited(mon, gift)

func _learn(mon: Monster, skill: Dictionary) -> void:
	if await learn_skill(skill, mon, self):
		_inherited(mon, {"kind": "skill", "skill": skill})

func _inherited(mon: Monster, gift: Dictionary) -> void:
	Helper.show_unlock_message(tr("LAST_WILL_INHERITED").format({"mon": Helper.mon_battle_name(mon), "gift": LAST_WILL_SCREEN.gift_name(gift)}))
	close()

## Geschlossen wird erst, wenn das Erbe angekommen ist (Skills: nach der Auswahl, welcher vergessen wird)
func _taken(_card: RewardCard) -> void:
	pass

func _fight() -> void:
	# der Geist steht wieder auf, mit allem, was er im Leben hatte
	_ghost._lost_hp = 0
	Events.damage_animation_done.emit.call_deferred(_ghost)
	_ghost._revived = true
	State.ghost_mon = _ghost
	State.is_map_boss = true
	var enemies: Array[Monster] = [_ghost]
	Map.pending_enemies = enemies
	Map.pending_relics = []
	SceneLoader.change_scene(BATTLE_SCENE)
