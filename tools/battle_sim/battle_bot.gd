extends RefCounted

## Bot für die eigene Seite im Kampf (battle.gd), gemeinsam für Kampf- und Run-Simulation.
## Spielt die Karte mit der besten Bewertung (dieselbe Bewertung wie die Gegner-KI, battle.gd _score_action),
## sonst endet der Zug. Optional versucht er zu Beginn eines Zuges zu fangen (catch_wanted).

## Mindest-Fangchance für einen Versuch
const CATCH_MIN_CHANCE := 0.45
## Fang mit vollem Team nur, wenn das Monster so viel besser ist als das schwächste Teammitglied (ohne Starter)
const CATCH_UPGRADE_FACTOR := 1.15

var random_moves := false
var catching := false
var verbose := false
## Element-Leihgaben vom Partner nutzen
var loans := false
## ausgerüstete Items einsetzen
var using_items := false
var cards_played := 0
var catch_attempts := 0
## Kombi-Element (Name ohne "ELEMENT_") -> so oft geliehen; "BOOST" = Verstärkung ohne Kombi
var loan_counts := {}
## Item-Id -> so oft eingesetzt
var item_counts := {}

## Bewertung der Gegner-KI, aber ein Schild zählt höchstens so viel wie der angekündigte Schaden auf die Geschützten
## (die Gegner-KI gibt Schilden einen festen Wert, das führt gegen harmlose Gegner zu endlosem Schildspielen).
## Buffs zählen nur halb, solange nichts angekündigt ist.
func _own_score(battle: Node, mon: Monster, skill: Dictionary, target: Monster) -> float:
	var score: float = battle._score_action(mon, skill, target)
	if not Skills.targets_friends(skill) or Skills.is_passive(skill):
		return score
	var protected: Array = battle._allies_of(target) if Skills.targets_team(skill) else [target]
	var incoming := 0.0
	for ally: Monster in protected:
		for hit in Skills.incoming_hits(ally, State.enemy_mons):
			incoming += hit.after
	if skill.get("effect", "") == "shield":
		return minf(score, incoming)
	return score if incoming > 0.0 else score * 0.5

# ─────────────────────────
# Element-Leihgabe: wie die Gegner-KI (battle.gd _plan_loans), aber ohne Würfeln: geliehen wird, wenn der
# Effekt mehr bringt, als eine Aktion des Partners wert ist (battle.gd _loan_gain / _action_worth)

func _add_best_loan(battle: Node, mon: Monster, option: Dictionary) -> void:
	for lender: Monster in State.mons:
		if lender == mon or not lender.is_alive():
			continue
		var cost: float = battle._action_worth(lender)
		for element in ElementGlyph.elements_of(lender._type):
			if not ElementLoan.can_borrow(mon, lender, element) or not ElementLoan.changes(mon, option.skill, element):
				continue
			var mask := ElementLoan.loan_nature(mon, option.skill, element)
			var share: float = battle._loan_gain(mask) if mask != 0 else battle.AI_LOAN_GAIN_BOOST
			var value: float = option.score * (1.0 + share) - cost
			if value > option.value:
				option.value = value
				option.lender = lender
				option.element = element
				option.combo = mask

static func tr_combo(mask: int) -> String:
	if mask == 0:
		return "BOOST"
	return String(ColorMap.get_combo(mask).label).trim_prefix("ELEMENT_")

# ─────────────────────────
# Items: Netz und Köder beim Fangen, alles andere in Boss-Kämpfen gleich zu Beginn (Einsatz kostet keine Aktion)

func _try_item(battle: Node, mon: Monster) -> bool:
	if not battle._item_postits.can_use.call(mon):
		return false
	var boss: bool = battle.is_boss_battle or State.is_final_boss
	for index in mon._items.size():
		var item = mon._items[index]
		if item == null:
			continue
		var use := Items.use_of(item)
		if use == Items.USE_AUTO:
			continue
		var target: Monster = null
		match item.id:
			"net", "bait":
				target = _catch_target(battle, 0.2 if item.id == "net" else 0.3)
				if target == null or not catching:
					continue
			_:
				if not boss:
					continue
				if use == Items.USE_ENEMY:
					target = _strongest_enemy()
				elif use == Items.USE_ALLY:
					target = _most_hurt_ally()
		if not Items.battle_target_ok(item, target):
			continue
		item_counts[item.id] = item_counts.get(item.id, 0) + 1
		if verbose:
			print("SIM_LOG|   Item %s auf %s" % [item.id, target._name if target else "-"])
		battle._on_use_item(mon, index, target)
		return true
	return false

func _strongest_enemy() -> Monster:
	var best: Monster = null
	for emon: Monster in State.enemy_mons:
		if emon.is_alive() and (best == null or power(emon) > power(best)):
			best = emon
	return best

func _most_hurt_ally() -> Monster:
	var best: Monster = null
	for mon: Monster in State.mons:
		if mon.is_alive() and (best == null or mon.hp_share() < best.hp_share()):
			best = mon
	return best

## Ein Schritt. Liefert true, wenn etwas passiert ist (Karte, Fang oder Zugende).
func step(battle: Node) -> bool:
	if not battle._is_own_turn() or battle.get_node("UI_Blocker").visible or battle._battle_over:
		return false
	if battle.catch_anim.visible:
		return false
	var mon: Monster = battle.active_mon
	if mon == null or not mon.is_alive():
		return false
	if using_items and _try_item(battle, mon):
		return true
	if catching and _try_catch(battle):
		return true
	var best := {}
	var options: Array = []
	for skill in mon._skills:
		if not Skills.is_playable(mon, skill) or Skills.skill_cost(mon, skill) > mon._computed_moves:
			continue
		for target in battle._candidate_targets(mon, skill):
			if not battle._is_valid_target(mon, skill, target):
				continue
			var score: float = _own_score(battle, mon, skill, target)
			var option := {"skill": skill, "target": target, "score": score, "value": score}
			if loans:
				_add_best_loan(battle, mon, option)
			options.append(option)
			if best.is_empty() or option.value > best.value:
				best = option
	if options.is_empty():
		battle._on_end_turn_pressed()
		return true
	var pick: Dictionary = options.pick_random() if random_moves else best
	if pick.has("lender"):
		ElementLoan.borrow(mon, pick.lender, pick.element)
		var label: String = tr_combo(pick.combo)
		loan_counts[label] = loan_counts.get(label, 0) + 1
	if verbose:
		print("SIM_LOG|   R%d %s spielt %s auf %s (Score %.1f%s)" % [battle.turn_wheel.round_number, mon._name,
			pick.skill.get("name", "?"), pick.target._name, pick.score,
			", leiht %s" % tr_combo(pick.combo) if pick.has("lender") else ""])
	var moves_before := mon._computed_moves
	Events.mouse_event.emit({"action": Enums.MOUSE_ACTION.PLAY_CARD, "skill": pick.skill, "mon": pick.target})
	cards_played += 1
	# Karte ließ sich nicht spielen: Zug beenden, sonst hängt der Bot
	if mon._computed_moves == moves_before and Skills.skill_cost(mon, pick.skill) > 0:
		battle._on_end_turn_pressed()
	return true

# ─────────────────────────
# Fangen: nur vor der ersten Karte des Zuges (danach ist der Knopf gesperrt), der Versuch beendet den Zug

func _try_catch(battle: Node) -> bool:
	var button: Button = battle.catch_button
	if not button.is_visible_in_tree() or button.disabled or not Tutorial.allows("bat_catch"):
		return false
	var best := _catch_target(battle, CATCH_MIN_CHANCE)
	if best == null:
		return false
	if verbose:
		print("SIM_LOG|   Fangversuch %s (Chance %.0f%%)" % [best._name, Helper.catch_chance(best) * 100])
	catch_attempts += 1
	battle.currently_selected_enemy_mon = best
	battle._on_catch_pressed()
	return true

## Gegner mit der besten Fangchance (mindestens min_chance), den das Team brauchen kann
func _catch_target(battle: Node, min_chance: float) -> Monster:
	if State.is_final_boss or not battle.catch_button.visible:
		return null
	var best: Monster = null
	var best_chance := 0.0
	for emon: Monster in State.enemy_mons:
		if not emon.is_alive() or emon._minion or State.catched_mons.has(emon):
			continue
		if not catch_wanted(emon):
			continue
		var chance := Helper.catch_chance(emon)
		if chance >= min_chance and chance > best_chance:
			best = emon
			best_chance = chance
	return best

## Lohnt sich das Monster fürs Team? Freier Platz immer, sonst nur ein deutlich stärkeres als das schwächste
static func catch_wanted(emon: Monster) -> bool:
	var team := State.mons.filter(func(mon: Monster): return mon.is_alive())
	if team.size() + State.catched_mons.size() < 2:
		return true
	var weakest := weakest_replaceable()
	if weakest != null and power(emon) > power(weakest) * CATCH_UPGRADE_FACTOR:
		return true
	# oder es trägt eine Fähigkeit, die ein Teammitglied deutlich stärker macht (im Judgement einverleiben)
	return not best_absorb(emon).is_empty()

## Schwächstes Teammitglied, das ersetzt werden darf (der Starter bleibt immer)
static func weakest_replaceable() -> Monster:
	var weakest: Monster = null
	for mon: Monster in State.mons:
		if mon == State.starter:
			continue
		if weakest == null or power(mon) < power(weakest):
			weakest = mon
	return weakest

## Grobe Stärke im eigenen Team: KP, Verteidigung und Tempo plus der bessere Angriffswert doppelt, mal den Aktionen
## pro Zug, die das Monster im Team hätte (gefangene verlieren ihre Gegner-Extras, behalten aber die Kerkermeister-Ketten)
static func power(mon: Monster) -> float:
	return mon.hp() + mon.defense() + mon.speed() + 2.0 * maxf(mon.attack(), mon.s_attack()) * own_moves(mon)

## Aktionen pro Zug als eigenes Monster: Grundwert plus gesprengte Ketten (Kerkermeister)
static func own_moves(mon: Monster) -> int:
	return Monster.BASE_MOVES + mon._upgrades

# ─────────────────────────
# Stärke einer Fähigkeit für ein Monster (Trainer, Einverleiben im Judgement)

## Ungefährer Wert pro Aktion: Schaden bzw. Schild aus den Werten des Monsters, geteilt durch Kosten und gedämpft
## durch die Abklingzeit. Flächenangriffe zählen mehr, Kombi-Elemente etwas mehr (Effekte). Nicht einsetzbar = 0.
static func skill_value(mon: Monster, skill: Dictionary) -> float:
	if not Skills.can_use(mon, skill):
		return 0.0
	var eff: Dictionary = Skills.effective_skill(mon, skill)
	var atk: float = mon.attack() if Skills.is_physical(eff) else mon.s_attack()
	var amount: float
	if Skills.is_passive(eff):
		amount = 6.0 * eff.get("tier", 1)
	elif Skills.is_damage_skill(eff):
		amount = Skills.stat_damage(atk, eff.value, eff.get("scaling", 0.0), 1.0) * Skills.hit_count(mon, eff)
		if Skills.targets_team(eff):
			amount *= 1.7
	elif eff.get("effect", "") == "shield":
		amount = Skills.shield_amount(mon, eff) * 0.6
	else:
		amount = 5.0 * eff.get("tier", 1)
	amount *= 1.0 + 0.1 * (Map.count_elements(eff.get("nature", 0)) - 1)
	var cost := maxi(Skills.skill_cost(mon, eff), 1)
	return amount / cost / (1.0 + 0.25 * eff.get("cooldown", 0))

## Schwächste Fähigkeit von mon: {"index", "value"}; mit freiem Platz index -1 und Wert 0
static func weakest_skill(mon: Monster) -> Dictionary:
	if mon._skills.size() < Skills.MAX_SKILLS:
		return {"index": -1, "value": 0.0}
	var weakest := {"index": 0, "value": INF}
	for i in mon._skills.size():
		var value := skill_value(mon, mon._skills[i])
		if value < weakest.value:
			weakest = {"index": i, "value": value}
	return weakest

## Lohnt sich skill für mon? Liefert {"index", "gain"} (index -1 = freier Platz) oder {} wenn nicht
static func learn_gain(mon: Monster, skill: Dictionary, min_factor := 1.15) -> Dictionary:
	if Skills.knows_skill(mon, skill.name) or not Skills.can_use(mon, skill):
		return {}
	var value := skill_value(mon, skill)
	var weakest := weakest_skill(mon)
	if value <= 0.0 or value < weakest.value * min_factor:
		return {}
	return {"index": weakest.index, "gain": value - weakest.value}

## Beste Fähigkeit von owner, die sich ein Teammitglied einverleiben könnte: {"target", "skill", "index", "gain"} oder {}
static func best_absorb(owner: Monster) -> Dictionary:
	var best := {}
	for target: Monster in State.mons:
		if target == owner or not target.is_alive():
			continue
		for skill in owner._skills:
			var gain := learn_gain(target, skill, 1.3)
			if not gain.is_empty() and (best.is_empty() or gain.gain > best.gain):
				best = {"target": target, "skill": skill, "index": gain.index, "gain": gain.gain}
	return best

## Fähigkeit lernen, ohne Auswahl-Dialog: freier Platz oder an Stelle index
static func teach(mon: Monster, skill: Dictionary, index: int) -> void:
	var learned := Skills.learnable_copy(skill)
	if index < 0 or index >= mon._skills.size():
		mon._skills.append(learned)
	else:
		mon._skills[index] = learned
