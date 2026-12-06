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
## Mitschrift eines Kampfs (run_sim --trace): Log-Zeilen landen hier statt in der Ausgabe
var log_sink = null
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
## Fähigkeit (Name) -> so oft gespielt
var skill_counts := {}
## laufender Kampf (run_sim Chronik): "Monster|Fähigkeit" -> so oft, Fangversuche {mon, chance}
var battle_usage := {}
var battle_catches: Array = []

## Fokus-Ziel (focus_fire): vor jeder Karte neu bestimmt
var focus_fire := true
## tödlichen Rückschaden der Magischen Dornen vermeiden (--off=thorns schaltet das ab, zum Testen von battle.gd)
var avoid_thorns := true
var _focus: Monster = null
const FOCUS_BONUS := 1.6
const OFF_FOCUS_FACTOR := 0.35
## Karten mit höchstens diesem Wert sind nutzlos und werden nicht gespielt
const MIN_USEFUL_SCORE := 0.5
## Buffs, die noch nicht wirken, gehen vor (so viel mehr als die beste Karte des Monsters)
const BUFF_PRIORITY := 1.5
## Schild auf ein Monster, das laut Absichten sonst fällt: Faktor auf den abgewehrten Schaden
const SAVE_FACTOR := 2.5
## Fokus: Ziele, die viel Schaden angekündigt haben, zählen bis zu so viel mehr (Anteil an den KP des Teams)
const FOCUS_WEIGHT := 0.8

## Eigene Bewertung auf Basis der Gegner-KI (battle.gd _score_action):
## - Schild: zählt nur den angekündigten Schaden, den er abfängt; fiele das Ziel sonst, deutlich mehr (SAVE_FACTOR)
## - Buff, der auf dem Ziel noch nicht wirkt: wird immer zuerst gespielt (BUFF_PRIORITY)
## - Angriff: Ziele mit viel angekündigtem Schaden werden bevorzugt (FOCUS_WEIGHT)
func _own_score(battle: Node, mon: Monster, skill: Dictionary, target: Monster) -> float:
	var score: float = battle._score_action(mon, skill, target)
	if Skills.is_passive(skill):
		return score
	if not Skills.targets_friends(skill):
		if Skills.is_damage_skill(skill):
			score *= 1.0 + FOCUS_WEIGHT * minf(_announced_damage(target) / maxf(_team_hp_left(), 1.0), 1.0)
			# Gegner, der laut Absichten ein Teammitglied erledigt: wegballern, bevor er dran ist (Initiative egal)
			if _kills(mon, skill, target):
				score += _lethal_threat(target) * SAVE_FACTOR
			# Magische Dornen: Rückschaden, der den Angreifer selbst erledigt, nur für den letzten Gegner in Kauf nehmen
			if avoid_thorns and _thorns_kill_self(battle, mon, skill, target):
				score *= 0.01
			# Fokus wie ein Spieler: pro Runde einen Gegner sicher erledigen, das andere Monster finisht
			if focus_fire and _focus != null and _focus.is_alive() and not Skills.targets_team(skill):
				if target == _focus:
					score *= FOCUS_BONUS
				elif not _kills(mon, skill, target):
					score *= OFF_FOCUS_FACTOR
		return score
	if skill.get("effect", "") == "shield":
		var protected: Array = battle._allies_of(target) if Skills.targets_team(skill) else [target]
		return _shield_worth(Skills.shield_amount(mon, skill), protected)
	if Skills.is_buff_skill(skill) or skill.get("effect", "") == "boon":
		if _buff_active(target, skill):
			return score * 0.3
		var best_attack := _best_attack_score(battle, mon)
		var cost := maxi(Skills.skill_cost(mon, skill), 1)
		if cost <= 1:
			return maxf(score, best_attack * BUFF_PRIORITY)
		# teurer Buff (Jin & Jang ...): nur, wenn der Mehrschaden der Folgezüge die verlorenen Angriffe aufwiegt
		var stat: String = skill.get("buff_stat", "")
		if stat == "atk" or stat == "s_atk":
			var gain: float = best_attack * skill.get("value", 0.0) / 100.0 * own_moves(target) * maxi(skill.get("buff_turns", 1) - 1, 1)
			return gain - (cost - 1) * best_attack
		return score / cost
	return score

## Was ein Schild der Größe amount auf diesen Monstern wert ist: abgefangener angekündigter Schaden,
## mehr, wenn ein Monster sonst fällt
func _shield_worth(amount: float, protected: Array) -> float:
	var worth := 0.0
	for ally: Monster in protected:
		var incoming := 0.0
		for hit in Skills.incoming_hits(ally, State.enemy_mons):
			incoming += hit.after
		var blocked := minf(amount, incoming)
		var left: float = ally.hp() - ally._lost_hp
		worth += blocked * (SAVE_FACTOR if incoming >= left and incoming - blocked < left else 1.0)
	return worth

## Wirkt der Buff schon auf dem Ziel?
func _buff_active(target: Monster, skill: Dictionary) -> bool:
	if skill.get("effect", "") == "boon" or skill.has("boon"):
		return target.has_boon(skill.get("boon", ""))
	var stat: String = skill.get("buff_stat", "")
	if stat == "":
		return target.is_buffed()
	if Skills.is_flat_buff(skill):
		return target.flat_bonus(stat) > 0.0
	return target._buffs.has(stat)

## Beste Angriffs-Bewertung des Monsters gerade (Maßstab für Buffs)
func _best_attack_score(battle: Node, mon: Monster) -> float:
	var best := 1.0
	for skill in mon._skills:
		if not Skills.is_damage_skill(skill) or not Skills.can_use(mon, skill):
			continue
		for target in battle._candidate_targets(mon, skill):
			best = maxf(best, battle._score_action(mon, skill, target))
	return best

## Schaden, den dieser Gegner in seinem nächsten Zug angekündigt hat (gegen das eigene Team)
func _announced_damage(emon: Monster) -> float:
	var total := 0.0
	for action in emon._intent:
		if not Skills.is_damage_skill(action.skill):
			continue
		for mon: Monster in State.mons:
			if mon.is_alive() and Skills.action_hits(action, mon):
				total += Skills.calc_damage(emon, mon, action.skill) * Skills.hit_total(emon, action.skill)
	return total

## Fokus-Ziel: der gefährlichste Gegner (größte Attacken), bevorzugt einer, den das Team in dieser Runde sicher erledigen kann
## (Restaktionen beider Monster, Abklingzeiten, Element-Faktor).
func _pick_focus(battle: Node) -> void:
	var best: Monster = null
	var best_key := -INF
	for emon: Monster in State.enemy_mons:
		if not emon.is_alive():
			continue
		var potential := 0.0
		for mon: Monster in State.mons:
			if mon.is_alive():
				potential += _turn_damage(battle, mon, emon)
		var need: float = emon.hp() - emon._lost_hp + emon.shield()
		var key: float
		# sicher erledigbare zuerst, innerhalb davon (und sonst) der mit den größten Attacken
		key = _threat(emon) + (1000000.0 if potential >= need else 0.0)
		if key > best_key:
			best_key = key
			best = emon
	if best != _focus and (verbose or log_sink != null) and best != null:
		_say("  ◎ Fokus: %s (Gefahr %.0f, %s)" % [Helper.mon_display_name(best._name), _threat(best),
			"sicher erledigbar" if best_key >= 1000000.0 else "nicht sicher erledigbar"])
	_focus = best

## Gefahr eines Gegners: angekündigter Schaden plus das, was er mit seiner stärksten Attacke pro Aktion anrichten kann
func _threat(emon: Monster) -> float:
	var best_hit := 0.0
	for skill in emon._skills:
		if not Skills.is_damage_skill(skill) or not Skills.can_use(emon, skill):
			continue
		for mon: Monster in State.mons:
			if mon.is_alive():
				var hit := Skills.calc_damage(emon, mon, skill) * Skills.hit_total(emon, skill) * (2.0 if Skills.targets_team(skill) else 1.0)
				best_hit = maxf(best_hit, hit)
	return _announced_damage(emon) + best_hit * maxi(emon._computed_moves, emon._initial_moves)

## Schaden, den mon mit seinen restlichen Aktionen dieser Runde target noch machen kann (beste Kombination)
func _turn_damage(battle: Node, mon: Monster, target: Monster) -> float:
	var actions: Array = []
	for skill in mon._skills:
		if not Skills.is_playable(mon, skill) or not Skills.is_damage_skill(skill) or Skills.targets_friends(skill):
			continue
		if not battle._is_valid_target(mon, skill, target):
			continue
		var damage := Skills.calc_damage(mon, target, skill) * Skills.hit_total(mon, skill)
		actions.append({"cost": maxi(Skills.skill_cost(mon, skill), 1), "cd": int(skill.get("cooldown", 0)), "value": damage})
	if actions.is_empty():
		return 0.0
	var ready: Array = []
	ready.resize(actions.size())
	ready.fill(0)
	return _best_turn(actions, ready, mon._computed_moves, 0).value

## Würde der Rückschaden der Magischen Dornen den Angreifer erledigen (und das Ziel ist nicht der letzte Gegner, den der
## Treffer erledigt)? Ungerade Runden prallt physischer, gerade magischer Schaden ab (BossRelics.THORNS_SHARE).
func _thorns_kill_self(battle: Node, mon: Monster, skill: Dictionary, target: Monster) -> bool:
	if not BossRelics.has(target, "magic_thorns"):
		return false
	if Skills.is_physical(skill) != (battle.turn_wheel.round_number % 2 == 1):
		return false
	var damage := Skills.calc_damage(mon, target, skill) * Skills.hit_total(mon, skill)
	var reflected := ceilf(Skills.calc_damage(mon, target, skill) * BossRelics.THORNS_SHARE) * Skills.hit_total(mon, skill)
	if roundi(mon.hp() - mon._lost_hp - reflected) > 0:
		return false
	var others_alive := State.enemy_mons.any(func(e: Monster): return e != target and e.is_alive())
	return others_alive or damage < target.hp() - target._lost_hp + target.shield()

## Erledigt der Angriff das Ziel sicher (Schaden über KP + Schild)?
func _kills(mon: Monster, skill: Dictionary, target: Monster) -> bool:
	var damage := Skills.calc_damage(mon, target, skill) * Skills.hit_total(mon, skill)
	return damage >= target.hp() - target._lost_hp + target.shield()

## KP der Teammitglieder, die dieser Gegner mit seinen angekündigten Angriffen erledigen würde (mit den Treffern der
## anderen Gegner zusammen); 0, wenn er niemanden erledigt
func _lethal_threat(emon: Monster) -> float:
	var saved := 0.0
	for ally: Monster in State.mons:
		if not ally.is_alive():
			continue
		var left: float = ally.hp() - ally._lost_hp
		var incoming := 0.0
		for hit in Skills.incoming_hits(ally, State.enemy_mons):
			incoming += hit.after
		if incoming < left:
			continue
		var own := 0.0
		for hit in Skills.incoming_hits(ally, [emon]):
			own += hit.after
		# ohne diesen Gegner überlebt das Teammitglied
		if own > 0.0 and incoming - own < left:
			saved += left
	return saved

func _team_hp_left() -> float:
	var total := 0.0
	for mon: Monster in State.mons:
		if mon.is_alive():
			total += mon.hp() - mon._lost_hp
	return total

# ─────────────────────────
# Element-Leihgabe (Fusion): wie die Gegner-KI (battle.gd _plan_loans), aber ohne Würfeln. Geliehen wird, wenn der
# Effekt mehr bringt, als eine Aktion des Partners wert ist (battle.gd _action_worth). Zusätzlich:
# - Eis: der Schild aus dem Schaden (ICE_SHIELD_SHARE für jedes Teammitglied) zählt wie ein Schild-Skill
# - ein Effekt, der das Ziel erst erledigt (Vulkan doppelt, Magma durch den Schild, Aschesturm wahrer Schaden),
#   bekommt den Kill-Bonus

func _add_best_loan(battle: Node, mon: Monster, option: Dictionary) -> void:
	for lender: Monster in State.mons:
		if lender == mon or not lender.is_alive():
			continue
		var cost: float = battle._action_worth(lender)
		for element in ElementGlyph.elements_of(lender._type):
			if not ElementLoan.can_borrow(mon, lender, element) or not ElementLoan.changes(mon, option.skill, element):
				continue
			# Wecken bewertet _wake_options
			if ElementLoan.wakes(mon, option.skill, element):
				continue
			var mask := ElementLoan.loan_nature(mon, option.skill, element)
			var share: float = battle._loan_gain(mask) if mask != 0 else battle.AI_LOAN_GAIN_BOOST
			# Zweier-Skill zur Dreier-Kombo aufwerten wie ein Spieler: Vulkan immer, die anderen zum halben Preis
			var price := cost
			if triple_planning and Map.count_elements(mask) == 3 and Map.count_elements(option.skill.get("nature", 0)) == 2:
				price = 0.0 if mask == ElementEffects.VOLCANO else cost * 0.5
			var value: float = option.score * (1.0 + share) - price
			if Skills.is_damage_skill(option.skill) and not Skills.targets_friends(option.skill):
				value += _fusion_bonus(battle, mon, option.skill, option.target, mask)
			if value > option.value:
				option.value = value
				option.lender = lender
				option.element = element
				option.combo = mask

## Wecken (ElementLoan.wakes): der Skill wird mit der Leihgabe bewertet (volle Stärke, normaler Element-Effekt),
## abzüglich der Aktion des Partners. combo = WAKE_COMBO in der Statistik.
const WAKE_COMBO := -1

func _wake_options(battle: Node, mon: Monster, skill: Dictionary) -> Array:
	var result: Array = []
	if not ElementLoan.wake_enabled or Skills.is_passive(skill) or not Skills.is_ready(skill) \
			or Skills.skill_cost(mon, skill) > mon._computed_moves or ElementLoan.loaned_mask(mon) != 0:
		return result
	for lender: Monster in State.mons:
		if lender == mon or not lender.is_alive():
			continue
		var cost: float = battle._action_worth(lender)
		for element in ElementGlyph.elements_of(lender._type):
			if not ElementLoan.can_borrow(mon, lender, element) or not ElementLoan.wakes(mon, skill, element):
				continue
			# zur Bewertung kurz leihen (ohne Aktion des Partners), danach wieder weg
			mon._loans.append({"element": element, "from": lender})
			for target in battle._candidate_targets(mon, skill):
				if not battle._is_valid_target(mon, skill, target):
					continue
				var score: float = _own_score(battle, mon, skill, target)
				result.append({"skill": skill, "target": target, "score": score, "value": score - cost,
					"lender": lender, "element": element, "combo": WAKE_COMBO})
			mon._loans.pop_back()
	return result

## Zusatzwert eines sicher auslösenden Kombi-Effekts auf einen Angriff: Eis-Schild, Finish durch den Effekt
func _fusion_bonus(battle: Node, mon: Monster, skill: Dictionary, target: Monster, mask: int) -> float:
	var hits := Skills.hit_count(mon, skill)
	var damage := Skills.calc_damage(mon, target, skill) * Skills.hit_total(mon, skill)
	var bonus := 0.0
	if mask == ElementEffects.ICE:
		var shield := damage * ElementEffects.ICE_SHIELD_SHARE
		bonus += _shield_worth(shield, State.mons.filter(func(m: Monster): return m.is_alive()))
	var left: float = target.hp() - target._lost_hp
	var shield_left := target.shield()
	var extra := 0.0
	var ignores_shield := false
	match mask:
		ElementEffects.VOLCANO:
			extra = damage * ElementEffects.VOLCANO_LOAN_CHANCE
		ElementEffects.MAGMA:
			ignores_shield = true
		ElementEffects.ASH_STORM:
			extra = target.hp() * ElementEffects.ASH_SHARE * hits
	var kills_without: bool = damage >= left + shield_left
	var kills_with: bool = damage + extra >= left + (0.0 if ignores_shield else shield_left)
	if kills_with and not kills_without:
		bonus += left * battle.AI_KILL_BONUS * (1.0 + FOCUS_WEIGHT * minf(_announced_damage(target) / maxf(_team_hp_left(), 1.0), 1.0))
	return bonus

static func tr_combo(mask: int) -> String:
	if mask == WAKE_COMBO:
		return "WAKE"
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
		if verbose or log_sink != null:
			_say("Item %s auf %s" % [item.id, target._name if target else "-"])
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
	if mon == null:
		return false
	# im eigenen Zug gefallen (z. B. Magische Dornen): battle.gd beendet den Zug selbst (_check_game_over)
	if not mon.is_alive():
		return false
	if using_items and _try_item(battle, mon):
		return true
	if catching and _try_catch(battle):
		return true
	if focus_fire:
		_pick_focus(battle)
	var best := {}
	var options: Array = []
	for skill in mon._skills:
		# Wecken: gesperrte oder schlummernde Skills mit einer Leihgabe, die alle fehlenden Elemente bringt
		if loans:
			for option in _wake_options(battle, mon, skill):
				options.append(option)
				if best.is_empty() or option.value > best.value:
					best = option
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
	# Karten ohne Nutzen (Schild ohne angekündigten Schaden, Buff, der schon wirkt ...) nicht spielen
	if not random_moves:
		options = options.filter(func(o): return o.value > MIN_USEFUL_SCORE)
	if options.is_empty():
		if verbose or log_sink != null:
			_say("  ▶ %s beendet den Zug (keine sinnvolle Karte)" % Helper.mon_display_name(mon._name))
		battle._on_end_turn_pressed()
		return true
	var pick: Dictionary = options.pick_random() if random_moves else best
	if pick.has("lender"):
		ElementLoan.borrow(mon, pick.lender, pick.element)
		var label: String = tr_combo(pick.combo)
		loan_counts[label] = loan_counts.get(label, 0) + 1
	if verbose or log_sink != null:
		_say("  ▶ %s wählt %s → %s (Score %.0f%s)" % [Helper.mon_display_name(mon._name),
			tr(pick.skill.get("name", "?")), Helper.mon_display_name(pick.target._name), pick.score,
			", leiht %s" % tr_combo(pick.combo) if pick.has("lender") else ""])
	var played: String = pick.skill.get("name", "?")
	skill_counts[played] = skill_counts.get(played, 0) + 1
	var usage_key := "%s|%s%s" % [Helper.mon_display_name(mon._name), tr(played),
		" (+%s)" % tr_combo(pick.combo) if pick.has("lender") else ""]
	battle_usage[usage_key] = battle_usage.get(usage_key, 0) + 1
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
	# ein Fangversuch kostet den ganzen Zug: nicht, wenn sonst ein Teammitglied fällt, und höchstens
	# MAX_CATCH_TRIES pro Kampf (Bosse haben oft nur 30 % Chance, danach wird gekämpft)
	if battle.get_instance_id() != _catch_battle:
		_catch_battle = battle.get_instance_id()
		_catch_tries = 0
	if _catch_tries >= MAX_CATCH_TRIES or _ally_in_danger():
		return false
	var best := _catch_target(battle, CATCH_MIN_CHANCE)
	if best == null:
		return false
	_catch_tries += 1
	battle_catches.append({"mon": best, "chance": Helper.catch_chance(best)})
	if verbose or log_sink != null:
		_say("Fangversuch %s (Chance %.0f%%)" % [best._name, Helper.catch_chance(best) * 100])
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
		# seltene Arten auch mit geringerer Chance versuchen
		var needed := min_chance * (0.5 if Monmap.rarity_of(emon._name) >= Enums.MON_RARITY.RARE and not battle.is_boss_battle else 1.0)
		if chance >= needed and chance * (1.0 + RARITY_BONUS * Monmap.rarity_of(emon._name)) > best_chance:
			best = emon
			best_chance = chance * (1.0 + RARITY_BONUS * Monmap.rarity_of(emon._name))
	return best

const MAX_CATCH_TRIES := 2
var _catch_battle := 0
var _catch_tries := 0

## Würde ein Teammitglied durch die angekündigten Angriffe fallen?
func _ally_in_danger() -> bool:
	for ally: Monster in State.mons:
		if not ally.is_alive():
			continue
		var incoming := 0.0
		for hit in Skills.incoming_hits(ally, State.enemy_mons):
			incoming += hit.after
		if incoming >= ally.hp() - ally._lost_hp:
			return true
	return false

## Lohnt sich das Monster fürs Team? Freier Platz immer, sonst nur ein deutlich stärkeres als das schwächste
static func catch_wanted(emon: Monster) -> bool:
	var team := State.mons.filter(func(mon: Monster): return mon.is_alive())
	if team.size() + State.catched_mons.size() < 2:
		return true
	# wie ein Spieler: mit vollem Team nur noch für ein echtes Upgrade fangen (jeder Fang kostet Zug und K.O.)
	if few_catches:
		var swap := replace_target(emon, FEW_CATCH_FACTOR)
		if swap.is_empty():
			return false
		return true
	if not replace_target(emon, 1.05).is_empty():
		return true
	# oder es trägt eine Fähigkeit, die ein Teammitglied deutlich stärker macht (im Judgement einverleiben)
	return not best_absorb(emon).is_empty()

## Schwächstes Teammitglied, das ersetzt werden darf (der Starter nur, wenn starter_locked aus ist)
static func weakest_replaceable() -> Monster:
	var weakest: Monster = null
	for mon: Monster in State.mons:
		if mon == State.starter and starter_locked:
			continue
		if weakest == null or power(mon) < power(weakest):
			weakest = mon
	return weakest

## Der Starter bleibt immer im Team (Standard). Mit allem freigeschaltet (--maxed) wird er wie jedes andere
## Monster ausgetauscht, sobald ein Fang stärker ist oder er zu weit hinter dem Level zurückliegt.
static var starter_locked := true
## Fangen nur für echte Upgrades (freier Platz, oder deutlich stärker als ein Teammitglied bzw. großer Level-Abstand),
## nicht mehr für Fähigkeiten zum Einverleiben
static var few_catches := true
const FEW_CATCH_FACTOR := 1.3
## Level-Rückstand, ab dem ein Teammitglied gegen einen höherstufigen Fang getauscht wird (auch über die Rolle hinweg)
const LEVEL_SWAP_GAP := 10
## Gleiche Rolle: so viel stärker muss der Fang sein; höhere Seltenheit (Episch+) reicht schon mit diesem Faktor
const ROLE_SWAP_FACTOR := 1.05
const RARE_SWAP_FACTOR := 0.95

## Rolle aus den bevorzugten Werten der Art: "tank" (KP + Vert. mindestens doppelt so hoch wie der bessere Angriff),
## sonst "atk" (physisch) oder "s_atk" (magisch)
static func role(mon: Monster) -> String:
	var pref: Dictionary = Monmap.mon_metainfos_by_name(mon._name).get("preferred_stats", {})
	var atk: float = pref.get("atk", mon.attack())
	var s_atk: float = pref.get("s_atk", mon.s_attack())
	if pref.get("hp", 0) + pref.get("def", 0) >= 2.0 * maxf(atk, s_atk):
		return "tank"
	return "atk" if atk >= s_atk else "s_atk"

static func role_label(mon: Monster) -> String:
	return {"tank": "Tank", "atk": "Phys", "s_atk": "Mag"}[role(mon)]

## Wen ersetzt candidate im Team? {"mon", "reason"} oder {} (freier Platz wird vorher geprüft).
## 1. gleiche Rolle (Tank > Tank, Phys > Phys, Mag > Mag): wenn der Fang stärker ist, bei Episch+ und höherer
##    Seltenheit schon knapp darunter
## 2. Level-Rückstand: ein Teammitglied LEVEL_SWAP_GAP+ Stufen unter dem Fang wird getauscht, wenn der Fang stärker ist
## 3. sonst das schwächste Teammitglied, wenn der Fang deutlich stärker ist (factor)
static func replace_target(candidate: Monster, factor := 1.0) -> Dictionary:
	var cand_power := power(candidate)
	var cand_rarity := Monmap.rarity_of(candidate._name)
	var best := {}
	for mon: Monster in State.mons:
		if mon == State.starter and starter_locked:
			continue
		var reason := ""
		var mon_power := power(mon)
		# Dreier-Kombos: ein Fang, der dem Team Vulkan & Co. bringt, zählt mehr, einer, der sie zerstört, weniger
		var combo := combo_swap_factor(candidate, mon)
		cand_power = power(candidate) * combo
		if combo > 1.0 and cand_power > mon_power * ROLE_SWAP_FACTOR * factor:
			reason = "Kombo x%.2f" % combo
		if reason == "" and role(mon) == role(candidate):
			var needed := ROLE_SWAP_FACTOR
			if cand_rarity >= Enums.MON_RARITY.EPIC and cand_rarity > Monmap.rarity_of(mon._name):
				needed = RARE_SWAP_FACTOR
			if cand_power > mon_power * needed * factor:
				reason = "gleiche Rolle %s" % role_label(mon)
		if reason == "" and candidate._level - mon._level >= LEVEL_SWAP_GAP and cand_power > mon_power:
			reason = "Level-Rückstand %d" % (candidate._level - mon._level)
		if reason == "":
			continue
		# lieber das schwächere Teammitglied ersetzen
		if best.is_empty() or mon_power < power(best.mon):
			best = {"mon": mon, "reason": reason}
	if best.is_empty():
		var weakest := weakest_replaceable()
		if weakest != null:
			cand_power = power(candidate) * combo_swap_factor(candidate, weakest)
		if weakest != null and cand_power > power(weakest) * CATCH_UPGRADE_FACTOR * factor:
			best = {"mon": weakest, "reason": "deutlich stärker"}
	return best

## Grobe Stärke im eigenen Team: KP, Verteidigung und Tempo plus der bessere Angriffswert doppelt, mal den Aktionen
## pro Zug, die das Monster im Team hätte (gefangene verlieren ihre Gegner-Extras, behalten aber die Kerkermeister-Ketten)
static func power(mon: Monster) -> float:
	var base: float = mon.hp() + mon.defense() + mon.speed() + 2.0 * maxf(mon.attack(), mon.s_attack()) * own_moves(mon)
	# seltene Arten bevorzugen (bessere Werte-Spannen und Ei-Attacken, legendär = +60 %)
	return base * (1.0 + RARITY_BONUS * Monmap.rarity_of(mon._name))

## Bonus pro Seltenheitsstufe auf die Stärke (gewöhnlich 0, legendär 4 Stufen)
const RARITY_BONUS := 0.2

## Aktionen pro Zug als eigenes Monster: Grundwert plus gesprengte Ketten (Kerkermeister)
static func own_moves(mon: Monster) -> int:
	return Monster.BASE_MOVES + mon._upgrades

# ─────────────────────────
# Stärke einer Fähigkeit für ein Monster (Trainer, Einverleiben im Judgement)

## Ungefährer Wert pro Aktion: Schaden bzw. Schild aus den Werten des Monsters, geteilt durch Kosten und gedämpft
## durch die Abklingzeit. Flächenangriffe zählen mehr, Kombi-Elemente etwas mehr (Effekte). Nicht einsetzbar = 0.
static func skill_value(mon: Monster, skill: Dictionary) -> float:
	var usable := usable_factor(mon, skill)
	if usable <= 0.0:
		return 0.0
	var eff: Dictionary = Skills.effective_skill(mon, skill)
	var atk: float = mon.attack() if Skills.is_physical(eff) else mon.s_attack()
	var amount: float
	if Skills.is_passive(eff):
		amount = 6.0 * eff.get("tier", 1)
	elif Skills.is_damage_skill(eff):
		amount = Skills.stat_damage(atk, eff.value, eff.get("scaling", 0.0), 1.0) * Skills.hit_total(mon, eff)
		amount *= biome_factor(eff)
		if Skills.targets_team(eff):
			amount *= 1.7
	elif eff.get("effect", "") == "shield":
		amount = Skills.shield_amount(mon, eff) * 0.6
	else:
		amount = 5.0 * eff.get("tier", 1)
	amount *= 1.0 + 0.1 * (Map.count_elements(eff.get("nature", 0)) - 1)
	amount *= triple_factor(triple_mask(mon, skill, State.mons))
	var cost := maxi(Skills.skill_cost(mon, eff), 1)
	return usable * amount / cost / (1.0 + 0.25 * eff.get("cooldown", 0))

## Wecken beim Lernen wie ein Spieler: Ein gesperrter Skill, dem genau ein Element fehlt, das ein Partner im Team hat,
## lässt sich im Kampf mit einer Leihgabe spielen (ElementLoan.wakes). Er zählt mit WAKE_LEARN_FACTOR, weil er eine
## Aktion des Partners kostet und nur mit diesem Partner geht.
const WAKE_LEARN_FACTOR := 0.5
## abschalten (--off=wake), zusammen mit ElementLoan.wake_enabled
static var wake_learning := true

## 1.0 = einsetzbar (auch schlummernd), WAKE_LEARN_FACTOR = nur mit Leihgabe eines Partners, 0 = gar nicht
static func usable_factor(mon: Monster, skill: Dictionary) -> float:
	if Skills.can_use(mon, skill):
		return 1.0
	return WAKE_LEARN_FACTOR if wakeable_by_team(mon, skill) else 0.0

static func wakeable_by_team(mon: Monster, skill: Dictionary) -> bool:
	if not wake_learning or not ElementLoan.wake_enabled or skill.is_empty() or Skills.is_passive(skill) or Skills.is_universal(skill):
		return false
	var missing: int = int(skill.get("nature", 0)) & ~mon._type
	if Map.count_elements(missing) != 1:
		return false
	return State.mons.any(func(partner: Monster): return partner != mon and partner.is_alive() and partner._type & missing)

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

## Lohnt sich skill für mon? Liefert {"index", "gain"} (index -1 = freier Platz) oder {} wenn nicht.
## Verglichen wird das ganze Set (loadout_score), damit der Grundangriff und der Tank-Schild nicht ersetzt werden.
## Ein Austausch muss mehr bringen als (min_factor - 1) mal den Wert der ersetzten Fähigkeit.
static func learn_gain(mon: Monster, skill: Dictionary, min_factor := 1.15) -> Dictionary:
	if Skills.knows_skill(mon, skill.name) or usable_factor(mon, skill) <= 0.0:
		return {}
	if skill_value(mon, skill) <= 0.0:
		return {}
	var current := loadout_score(mon, mon._skills)
	var indices: Array = [-1] if mon._skills.size() < Skills.MAX_SKILLS else range(mon._skills.size())
	var best := {}
	for i: int in indices:
		var trial: Array = mon._skills.duplicate()
		var replaced := 0.0
		if i < 0:
			trial.append(skill)
		else:
			replaced = skill_value(mon, trial[i])
			trial[i] = skill
		var gain := loadout_score(mon, trial) - current
		if gain <= 0.0 or gain <= (min_factor - 1.0) * replaced:
			continue
		if best.is_empty() or gain > best.gain:
			best = {"index": i, "gain": gain}
	return best

## Wert eines ganzen Fähigkeiten-Sets wie Spieler bauen: auf Burst. Simuliert werden die ersten BURST_TURNS Züge
## mit den Aktionen des Monsters, Abklingzeiten und Kosten; pro Zug die beste Kombination. Der erste Zug zählt am
## meisten (möglichst in Runde 1 einen Gegner wegballern), danach braucht es etwas für die Folgezüge.
## Schilde zählen beim Tank fast wie Schaden, sonst wenig. Passive kommen obendrauf.
const BURST_WEIGHTS := [1.0, 0.6, 0.4]
const TANK_SHIELD_SHARE := 0.8
const OTHER_SHIELD_SHARE := 0.3

static func loadout_score(mon: Monster, skills: Array) -> float:
	# Schilde lohnen sich vor allem für einen Partner: allein ist auch ein Tank zuerst Angreifer
	var is_tank := State.mons.size() > 1 and (role(mon) == "tank" or mon == tank())
	var moves := own_moves(mon)
	var actions: Array = []
	var total := 0.0
	for skill in skills:
		var usable := usable_factor(mon, skill)
		if usable <= 0.0:
			continue
		if Skills.is_passive(skill):
			total += skill_value(mon, skill)
			continue
		var value := usable * _action_value(mon, skill, is_tank)
		if value > 0.0:
			actions.append({"cost": maxi(Skills.skill_cost(mon, skill), 1), "cd": int(skill.get("cooldown", 0)), "value": value,
				"damage": Skills.is_damage_skill(Skills.effective_skill(mon, skill))})
	if not actions.any(func(a): return a.damage):
		# ohne einsetzbaren Angriff gewinnt das Monster keinen Kampf allein
		total -= 1000.0
	var ready: Array = []
	ready.resize(actions.size())
	ready.fill(0)
	for turn in BURST_WEIGHTS.size():
		var plan := _best_turn(actions, ready, moves, 0)
		total += BURST_WEIGHTS[turn] * plan.value
		for i in actions.size():
			ready[i] = maxi(ready[i] - 1, 0)
		for i: int in plan.used:
			ready[i] = actions[i].cd
	return total

## Beste Kombination eines Zugs: {"value", "used" (Indizes mit Abklingzeit)}; Skills ohne Abklingzeit beliebig oft
static func _best_turn(actions: Array, ready: Array, moves: int, from: int) -> Dictionary:
	var best := {"value": 0.0, "used": []}
	for i in range(from, actions.size()):
		var action: Dictionary = actions[i]
		if ready[i] > 0 or action.cost > moves:
			continue
		var rest: Dictionary
		if action.cd > 0:
			ready[i] = 1
			rest = _best_turn(actions, ready, moves - action.cost, i + 1)
			ready[i] = 0
		else:
			rest = _best_turn(actions, ready, moves - action.cost, i)
		var value: float = action.value + rest.value
		if value > best.value:
			var used: Array = rest.used.duplicate()
			if action.cd > 0:
				used.append(i)
			best = {"value": value, "used": used}
	return best

## Wert eines einzelnen Einsatzes (ohne Teilen durch Kosten/Abklingzeit, das macht die Zug-Simulation)
static func _action_value(mon: Monster, skill: Dictionary, is_tank: bool) -> float:
	var eff: Dictionary = Skills.effective_skill(mon, skill)
	var amount := 0.0
	if Skills.is_damage_skill(eff):
		var atk: float = mon.attack() if Skills.is_physical(eff) else mon.s_attack()
		amount = Skills.stat_damage(atk, eff.value, eff.get("scaling", 0.0), 1.0) * Skills.hit_total(mon, eff)
		amount *= biome_factor(eff)
		if Skills.targets_team(eff):
			amount *= 1.7
	elif eff.get("effect", "") == "shield":
		amount = Skills.shield_amount(mon, eff) * (TANK_SHIELD_SHARE if is_tank else OTHER_SHIELD_SHARE)
		if Skills.targets_team(eff):
			amount *= 1.5
	else:
		amount = 5.0 * eff.get("tier", 1)
	amount *= triple_factor(triple_mask(mon, skill, State.mons))
	return amount * (1.0 + 0.1 * (Map.count_elements(eff.get("nature", 0)) - 1))

# ─────────────────────────
# Dreier-Kombos wie ein Spieler: ein wacher Zweier-Skill (Magma, Dampf, Schlamm ...) wird mit EINEM geliehenen
# Element eines Partners zur Dreier-Kombo, vor allem Vulkan (doppelte Wirkung, auch bei Buffs und Schilden).
# Zählt beim Lernen (Trainer, Einverleiben, Belohnungen), beim Tauschen im Judgement und beim Trank.

## Aufschlag auf den Wert eines Zweier-Skills, den ein Partner zur Dreier-Kombo macht
const TRIPLE_BONUS := 0.25
const VOLCANO_BONUS := 0.8
## Judgement: so viel zählt der Kombo-Gewinn bzw. -Verlust eines Tauschs auf die Stärke des Fangs
const COMBO_SWAP_WEIGHT := 0.5
## abschalten (--off=triple), zum Vergleichen
static var triple_planning := true

## Dreier-Kombo, die ein Partner aus team mit einem Element aus skill macht (Vulkan bevorzugt), sonst 0
static func triple_mask(mon: Monster, skill: Dictionary, team: Array) -> int:
	if not triple_planning or skill.is_empty() or Skills.is_passive(skill):
		return 0
	var nature: int = skill.get("nature", 0)
	if Map.count_elements(nature) != 2 or not Skills.can_use(mon, skill) or Skills.is_dormant(mon, skill):
		return 0
	var best := 0
	for partner: Monster in team:
		if partner == mon or not partner.is_alive():
			continue
		for element in ElementGlyph.elements_of(partner._type):
			if nature & element:
				continue
			var mask: int = nature | element
			if not ElementLoan.gives_effect(skill, mask):
				continue
			if mask == ElementEffects.VOLCANO:
				return mask
			best = mask
	return best

static func triple_factor(mask: int) -> float:
	if mask == 0:
		return 1.0
	return 1.0 + (VOLCANO_BONUS if mask == ElementEffects.VOLCANO else TRIPLE_BONUS)

## Kombo-Wert eines Teams: pro Monster der beste Aufschlag eines seiner Skills (nicht pro Skill, sonst zählt
## ein Monster mit vier Zweier-Skills viermal)
static func team_combo(team: Array) -> float:
	var total := 0.0
	for mon: Monster in team:
		var best := 0.0
		for skill in mon._skills:
			best = maxf(best, triple_factor(triple_mask(mon, skill, team)) - 1.0)
		total += best
	return total

## Faktor auf die Stärke von candidate, wenn er out im Team ersetzt (Kombos, die dazukommen oder wegfallen)
static func combo_swap_factor(candidate: Monster, out: Monster) -> float:
	if not triple_planning:
		return 1.0
	var after: Array = State.mons.map(func(m: Monster): return candidate if m == out else m)
	return maxf(1.0 + COMBO_SWAP_WEIGHT * (team_combo(after) - team_combo(State.mons)), 0.3)

## Tank des Teams: das Monster mit den meisten KP plus doppelter Verteidigung
static func tank() -> Monster:
	var best: Monster = null
	for mon: Monster in State.mons:
		if best == null or mon.hp() + 2.0 * mon.defense() > best.hp() + 2.0 * best.defense():
			best = mon
	return best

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

## Element-Faktor eines Angriffs gegen das aktuelle und das nächste Biom (inklusive Relikte wie Brutaler Schlag).
## Physische Angriffe treffen immer neutral.
static func biome_factor(skill: Dictionary) -> float:
	if Skills.is_physical(skill) or State.biome_path.is_empty():
		return 1.0
	var total := 0.0
	var count := 0
	for depth in [State.map_level, State.map_level + 1]:
		var biome: int = State.biome_path[mini(depth, State.biome_path.size() - 1)]
		total += Skills.skill_element_multiplier(skill, biome)
		count += 1
	return total / count

func _say(text: String) -> void:
	if log_sink != null:
		log_sink.append(text)
	elif verbose:
		print("SIM_LOG|   ", text)
