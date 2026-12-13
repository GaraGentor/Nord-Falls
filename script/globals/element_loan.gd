class_name ElementLoan

## Element-Leihgabe (element_leihgabe_idee.txt): Das Monster am Zug zieht ein Element seines Partners auf sich.
## Seine Fähigkeiten bekommen dieses Element für den Element-EFFEKT dazu (ElementEffects, löst dann sicher aus).
## Schaden, Element-Faktor, Kosten und Abklingzeit bleiben, wie sie sind.
##
## Regeln:
##   > Nur das eigene Monster am Zug leiht, nur vom lebenden Partner im eigenen Team.
##   > Pro geliehenem Element verliert der Partner 1 Aktion in seinem nächsten Zug (Monster._loan_debt),
##     höchstens so viele, wie er Aktionen pro Zug hat.
##   > Die Leihgabe gilt für die nächste Fähigkeit, die sie verändert. Danach (oder am Zugende) geht das Element zurück,
##     die Aktion des Partners bleibt verbraucht. Vorher zurückgeben (Kugel anklicken) erstattet die Aktion.
##   > Eine Fähigkeit verändert sich nur, wenn das Ergebnis ein Kombi-Element mit Effekt ist: kein Element, das sie
##     schon hat, höchstens Monster.MAX_ELEMENTS Elemente (Chaos bleibt dem Endboss), schlummernde Skills nie.
##     Treffer-Effekte nur bei Schadens-Skills, Vulkan (doppelte Wirkung, geliehen mit VOLCANO_LOAN_CHANCE) bei jeder Fähigkeit.
##   > Dreier-Kombis + das fehlende vierte Element: kein Chaos, stattdessen löst der eigene Dreier-Effekt sicher aus
##     (Aschesturm 100 %, Vulkan VOLCANO_LOAN_CHANCE, Sumpf POISON_LOAN_STACKS, Gewitter PARALYSIS_LOAN_POWER).
##   > Verstärkung: Hat die Fähigkeit das geliehene Element schon (Feuer-Skill + Feuer), wirkt ein Angriff oder Schild
##     BOOST stärker (fester Wert und Anteil der Karte), ohne weiteren Effekt. Höchstens einmal pro Fähigkeit,
##     auch wenn mehrere passende Elemente geliehen sind. Geht zusammen mit einem Kombi-Effekt (Luft-Skill + Luft + Feuer).
##   > Wecken: Fehlen dem Monster Elemente einer Fähigkeit (gesperrt oder schlummernd) und bringen die Leihgaben
##     ALLE fehlenden mit (Feuer-Monster + geliehenes Wasser -> Dampf-Attacke), ist sie für diesen Einsatz wach:
##     spielbar, volle Stärke, alle Elemente für den Element-Faktor, Element-Effekt mit seiner normalen Chance
##     (nicht sicher). Das ist dann die ganze Veränderung (kein Kombi-Effekt, keine Verstärkung obendrauf).
##     Fehlt nach den Leihgaben noch ein Element, ändert sich nichts. Passive und universelle Skills nie.

## Verstärkung durch ein geliehenes Element, das die Fähigkeit schon hat: +30 % Stärke
const BOOST := 0.3

## Wecken durch Leihgaben an/aus (Simulator: --off=wake, zum Vergleichen)
static var wake_enabled := true

## Eigenes Monster, das gerade am Zug ist und leihen darf (setzt battle.gd, sonst null)
static var active: Monster
## Vorschau beim Ziehen einer Kugel: dieses Element käme zu den Leihgaben von active dazu (0 = keine Vorschau)
static var preview_element := 0

## Elemente, die mon gerade geliehen hat, als Maske
static func loaned_mask(mon: Monster) -> int:
	var mask := 0
	if mon == null:
		return mask
	for loan in mon._loans:
		mask |= loan.element
	return mask

## Leihgaben plus Vorschau (für die Anzeige der Karten)
static func shown_mask(mon: Monster) -> int:
	var mask := loaned_mask(mon)
	if mon != null and mon == active:
		mask |= preview_element
	return mask

## Aktionen, die mon in einem Zug bekommt (wie Monster.reset_to_new_round, ohne Schulden)
## Gegner haben keine Kerkermeister-Verbesserungen (wie battle.gd _plan_intent)
static func moves_per_turn(mon: Monster) -> int:
	var base: int = mon._initial_moves if State.enemy_mons.has(mon) else mon._initial_moves + mon._upgrades
	return mon.cap_moves(Relics.modify("moves", base, mon) + roundi(mon.boon_value("extra_moves")))

## Kann lender noch eine Aktion verleihen?
static func can_lend_more(lender: Monster) -> bool:
	# mit Macht der Freundschaft kosten Leihgaben keine Aktion, es bleibt aber bei höchstens so vielen pro Zug
	return lender != null and lender.is_alive() and lender._loan_debt + lender._loan_free < moves_per_turn(lender)

## Wecken die Leihgaben (extra < 0: die aktuellen von mon) den Skill? Dem Monster fehlen Elemente des Skills,
## mit den Leihgaben sind alle da.
static func wakes(mon: Monster, skill: Dictionary, extra := -1) -> bool:
	if not wake_enabled or mon == null or skill.is_empty():
		return false
	if extra < 0:
		extra = loaned_mask(mon)
	if extra == 0 or Skills.is_passive(skill) or Skills.is_universal(skill) or skill.get("_dormant", false):
		return false
	var nature: int = skill.get("nature", 0)
	return nature != 0 and not Skills.covers(mon._type, nature) and Skills.covers(mon._type | extra, nature)

## Element, das sich die Kombi aus nature und extra ergibt, wenn der Skill dadurch einen Effekt bekommt, sonst 0.
## extra < 0: die aktuellen Leihgaben von mon.
static func loan_nature(mon: Monster, skill: Dictionary, extra := -1) -> int:
	if extra < 0:
		extra = loaned_mask(mon)
	if extra == 0 or skill.is_empty() or Skills.is_passive(skill) or skill.get("_dormant", false) or Skills.is_dormant(mon, skill):
		return 0
	# geweckt: das ist die ganze Veränderung
	if wakes(mon, skill, extra):
		return 0
	var nature: int = skill.get("nature", 0)
	var combined := nature | extra
	if combined == nature:
		return 0
	if Map.count_elements(combined) > Monster.MAX_ELEMENTS:
		# Dreier-Kombi + fehlendes viertes Element: kein Chaos, der eigene Dreier-Effekt löst sicher aus
		return nature if Map.count_elements(nature) == Monster.MAX_ELEMENTS and gives_effect(skill, nature) else 0
	return combined if gives_effect(skill, combined) else 0

## Wird der Skill durch die Leihgaben (extra < 0: die aktuellen von mon) verstärkt? Nur Angriffe und Schilde,
## die eines der geliehenen Elemente schon haben.
static func boosts(mon: Monster, skill: Dictionary, extra := -1) -> bool:
	if extra < 0:
		extra = loaned_mask(mon)
	if extra == 0 or skill.is_empty() or Skills.is_passive(skill) or skill.get("_dormant", false) or Skills.is_dormant(mon, skill):
		return false
	if wakes(mon, skill, extra):
		return false
	if not (Skills.is_damage_skill(skill) or skill.get("effect", "") == "shield"):
		return false
	return int(skill.get("nature", 0)) & extra != 0

## Verändern die Leihgaben (extra < 0: die aktuellen von mon) den Skill, mit Kombi-Effekt, Verstärkung oder Wecken?
static func changes(mon: Monster, skill: Dictionary, extra := -1) -> bool:
	return wakes(mon, skill, extra) or loan_nature(mon, skill, extra) != 0 or boosts(mon, skill, extra)

static func is_woken(skill: Dictionary) -> bool:
	return skill.get("_woken", false)

## Kopie des Skills, wie er geweckt wirkt: volle Stärke (mit Stufe), alle Elemente, markiert mit "_woken"
static func woken(mon: Monster, skill: Dictionary) -> Dictionary:
	var copy := skill.duplicate()
	if skill.has("per_level") and mon != null and not skill.get("_effective", false):
		copy.value = Skills.level_value(mon, skill)
	copy._effective = true
	copy._woken = true
	return copy

## Kopie des Skills mit BOOST mehr festem Wert und Anteil (Schaden bzw. Schild), markiert mit "_boosted"
static func boosted(skill: Dictionary) -> Dictionary:
	var copy := skill.duplicate()
	copy.value = skill.value * (1.0 + BOOST)
	copy.scaling = skill.get("scaling", 0.0) * (1.0 + BOOST)
	copy._boosted = true
	return copy

static func is_boosted(skill: Dictionary) -> bool:
	return skill.get("_boosted", false)

## Hat dieses Kombi-Element bei dieser Art Fähigkeit einen Effekt?
static func gives_effect(skill: Dictionary, mask: int) -> bool:
	if not ElementEffects.EFFECT_KEYS.has(mask) or mask == ElementEffects.CHAOS:
		return false
	if mask == ElementEffects.VOLCANO:
		return true
	return Skills.is_damage_skill(skill)

## Verändert eine Leihgabe von element mindestens eine Fähigkeit von mon? (zusätzlich zu den bisherigen Leihgaben)
static func changes_any(mon: Monster, extra: int) -> bool:
	for skill in mon._skills:
		if changes(mon, skill, extra):
			return true
	return false

## Darf borrower sich element von lender leihen?
static func can_borrow(borrower: Monster, lender: Monster, element: int) -> bool:
	if borrower == null or lender == null or borrower == lender or borrower != active:
		return false
	if not borrower.is_alive() or not State.mons.has(borrower) or not State.mons.has(lender):
		return false
	if not lender._type & element or loaned_mask(borrower) & element:
		return false
	return can_lend_more(lender) and changes_any(borrower, loaned_mask(borrower) | element)

static func borrow(borrower: Monster, lender: Monster, element: int) -> void:
	if not can_borrow(borrower, lender, element):
		return
	lend(borrower, lender, element)

## Leihgabe ohne die Prüfungen für den Spieler (Gegner-KI, battle.gd _take_loan prüft selbst)
static func lend(borrower: Monster, lender: Monster, element: int) -> void:
	# Macht der Freundschaft (nur das eigene Team): keine Aktion weg, dafür löst der Effekt nur mit
	# Relics.FRIENDSHIP_EFFECT_CHANCE aus (apply, display_skill)
	var free := is_free_loan(lender)
	borrower._loans.append({"element": element, "from": lender, "free": free})
	if free:
		lender._loan_free += 1
	else:
		lender._loan_debt += 1
	_changed(borrower, lender)
	Events.element_borrowed.emit()

## Macht der Freundschaft: Leihgaben aus dem eigenen Team kosten keine Aktion (dafür kein sicherer Effekt mehr, siehe friendship_chance)
static func is_free_loan(lender: Monster) -> bool:
	return lender != null and State.mons.has(lender) and Relics.works("friendship")

## Auslösechance des geliehenen Kombi-Effekts für borrower: sonst sicher (1.0), mit Macht der Freundschaft im eigenen
## Team nur Relics.FRIENDSHIP_EFFECT_CHANCE (ElementEffects.loan_chance liest das aus "_loan_chance")
static func friendship_chance(borrower: Monster) -> float:
	return Relics.FRIENDSHIP_EFFECT_CHANCE if borrower != null and State.mons.has(borrower) and Relics.works("friendship") else 1.0

## Kugel zurückgeben, bevor eine Fähigkeit sie verbraucht hat: der Partner bekommt seine Aktion zurück
static func cancel(borrower: Monster, element: int) -> void:
	for loan in borrower._loans:
		if loan.element == element:
			borrower._loans.erase(loan)
			var lender: Monster = loan.from
			if loan.get("free", false):
				lender._loan_free = maxi(lender._loan_free - 1, 0)
			else:
				lender._loan_debt = maxi(lender._loan_debt - 1, 0)
			_changed(borrower, lender)
			return

## Alle Elemente zurück an ihre Besitzer, die Aktionen bleiben verbraucht (nach der Fähigkeit oder am Zugende)
static func return_all(borrower: Monster) -> void:
	if borrower == null or borrower._loans.is_empty():
		return
	var lenders: Array = borrower._loans.map(func(loan): return loan.from)
	borrower._loans.clear()
	_changed(borrower, null)
	for lender in lenders:
		Events.monster_status_changed.emit(lender)

## Der Skill so, wie er mit den Leihgaben wirkt: Kopie mit "effect_nature" (ElementEffects) und "_loaned"
## (Effekt löst sicher aus) und/oder verstärkt ("_boosted"). Ohne passende Leihgabe der Skill selbst.
static func apply(mon: Monster, skill: Dictionary) -> Dictionary:
	if wakes(mon, skill):
		return woken(mon, skill)
	var mask := loan_nature(mon, skill)
	var boost := boosts(mon, skill)
	if mask == 0 and not boost:
		return skill
	var copy := boosted(skill) if boost else skill.duplicate()
	if mask != 0:
		copy.effect_nature = mask
		copy._loaned = true
		copy._loan_chance = friendship_chance(mon)
	return copy

## Für die Karten-Anzeige: Kopie, die wie das Kombi-Element aussieht (Farbe, Element, Effekt-Text), mit Vorschau.
## Leer, wenn sich die Karte nicht verändert.
static func display_skill(mon: Monster, skill: Dictionary) -> Dictionary:
	if wakes(mon, skill, shown_mask(mon)):
		return woken(mon, skill)
	var mask := loan_nature(mon, skill, shown_mask(mon))
	var boost := boosts(mon, skill, shown_mask(mon))
	if mask == 0 and not boost:
		return {}
	var copy := boosted(skill) if boost else skill.duplicate()
	if mask != 0:
		copy.nature = mask
		copy.effect_nature = mask
		copy._loaned = true
		copy._loan_chance = friendship_chance(mon)
	# nicht noch einmal als schlummernd behandeln (Skills.effective_skill)
	copy._effective = true
	return copy

## Wird mon bei der aktuellen Vorschau gar nicht verändert? (Karte ausgrauen, solange eine Kugel gezogen wird)
static func preview_dims(mon: Monster, skill: Dictionary) -> bool:
	return preview_element != 0 and mon == active and not changes(mon, skill, shown_mask(mon))

static func set_preview(element: int) -> void:
	if preview_element == element:
		return
	preview_element = element
	Events.element_loans_changed.emit()

static func _changed(borrower: Monster, lender: Monster) -> void:
	Events.monster_status_changed.emit(borrower)
	if lender != null:
		Events.monster_status_changed.emit(lender)
	Events.element_loans_changed.emit()
