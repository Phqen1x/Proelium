extends RefCounted
## One fight: your party of up to three champions against a group of enemies.
##
## Each round:
##   1. Poison, bleed and the arena hazard hit the two front fighters.
##   2. The enemy shows what it will do (its intent).
##   3. Speed roll (snowgap's d10 + Speed). If the enemy wins, it acts now.
##   4. You draw 5 cards and spend 3 energy on them.
##   5. End turn. If the enemy hasn't acted yet, it acts now.
## Block lasts until the end of the enemy's next action, so a Guard played
## after a lost speed roll still protects you next round.
##
## The UI calls play_card() and end_turn() and redraws from the public state.
## Everything random goes through `rng`, so a seed replays the same fight.

const Rules = preload("res://scripts/combat/rules.gd")
const Deck = preload("res://scripts/combat/deck.gd")

const HAND_SIZE := 5
const ENERGY_PER_ROUND := 3
## Safety net so a broken data file can never hang a fight.
const MAX_ROUNDS := 200

enum State { PLAYER_TURN, WON, LOST }

var rng: RandomNumberGenerator
var party: Array = []      ## Combatant objects, shared with the run so HP carries over
var enemies: Array = []
var active_index := 0
var enemy_index := 0
var deck = null            ## Deck
var card_defs: Dictionary = {}
var arena: Dictionary = {}
var round_num := 0
var energy := 0
var state: int = State.PLAYER_TURN
var messages: Array = []
var enemy_intent := ""     ## "attack", "skill", or "" when it can't act
var enemy_acted_this_round := false
var player_won_speed := true


func setup(p_party: Array, p_enemies: Array, deck_ids: Array, p_card_defs: Dictionary,
		p_arena: Dictionary, p_rng: RandomNumberGenerator) -> void:
	party = p_party
	enemies = p_enemies
	card_defs = p_card_defs
	arena = p_arena
	rng = p_rng
	for c in party:
		c.reset_fight_state()
	for e in enemies:
		e.reset_fight_state()
	active_index = _next_alive(party, -1)
	enemy_index = 0
	deck = Deck.new()
	deck.setup(deck_ids, rng)
	if not arena.is_empty():
		say("Arena: %s. %s" % [arena.get("name", ""), arena.get("text", "")])
	say("%s stands against you." % enemy_names())
	_begin_round()


# ---------------------------------------------------------------------------
# Queries for the UI
# ---------------------------------------------------------------------------

func active_champion():
	return party[active_index]


func active_enemy():
	return enemies[enemy_index]


func is_over() -> bool:
	return state != State.PLAYER_TURN


func enemy_names() -> String:
	var names := PackedStringArray()
	for e in enemies:
		names.append(e.display_name)
	return ", ".join(names)


func card_def(card_id: String) -> Dictionary:
	return card_defs.get(card_id, {})


func card_needs_swap_target(card_id: String) -> bool:
	for effect in card_def(card_id).get("effects", []):
		if effect.get("kind", "") == "swap":
			return true
	return false


func swap_targets() -> Array:
	var out: Array = []
	for i in party.size():
		if i != active_index and party[i].is_alive():
			out.append(i)
	return out


## Returns "" if the card in this hand slot can be played now, else why not.
func why_unplayable(hand_pos: int) -> String:
	if is_over():
		return "The fight is over."
	if hand_pos < 0 or hand_pos >= deck.hand.size():
		return "No such card."
	var d := card_def(deck.hand[hand_pos])
	if int(d.get("cost", 0)) > energy:
		return "Not enough energy."
	if card_needs_swap_target(deck.hand[hand_pos]) and swap_targets().is_empty():
		return "No benched champion can swap in."
	return ""


func intent_text() -> String:
	var e = active_enemy()
	if enemy_acted_this_round:
		return "Has already acted this round"
	if e.stunned_turns > 0:
		return "Stunned: skips its next action"
	if e.trapped:
		return "Trapped: skips its next action"
	if enemy_intent == "skill":
		return "Will use %s" % e.skill.get("title", "a skill")
	var est := Rules.average_attack_roll(e.eff_attack(), e.rarity) * Rules.type_multiplier(e.eff_attack_type(), active_champion().eff_attack_type())
	return "Will attack (about %d before your defense)" % int(round(est))


# ---------------------------------------------------------------------------
# Player actions
# ---------------------------------------------------------------------------

## Plays the card in hand slot `hand_pos`. `swap_target` is a party index, needed
## only for cards with a swap effect. Returns "" on success, else an error.
func play_card(hand_pos: int, swap_target: int = -1) -> String:
	var reason := why_unplayable(hand_pos)
	if reason != "":
		return reason
	var card_id: String = deck.hand[hand_pos]
	if card_needs_swap_target(card_id) and not (swap_target in swap_targets()):
		return "Choose a benched champion to swap in."
	var d := card_def(card_id)
	energy -= int(d.get("cost", 0))
	deck.play(hand_pos)
	say("You play %s." % d.get("name", card_id))
	for effect in d.get("effects", []):
		_apply_effect(effect, swap_target)
		if _check_end():
			return ""
	return ""


func end_turn() -> void:
	if is_over():
		return
	deck.discard_hand()
	var c = active_champion()
	if c.stunned_turns > 0:
		c.stunned_turns -= 1
	c.trapped = false
	if not enemy_acted_this_round:
		_enemy_act()
		if _check_end():
			return
	_begin_round()


# ---------------------------------------------------------------------------
# Round flow
# ---------------------------------------------------------------------------

func _begin_round() -> void:
	round_num += 1
	if round_num > MAX_ROUNDS:
		say("The crowd grows bored. The fight is called off and counts as a loss.")
		state = State.LOST
		return
	say("Round %d" % round_num)
	enemy_acted_this_round = false

	for fighter in [active_champion(), active_enemy()]:
		if fighter.disarmed_turns > 0:
			fighter.disarmed_turns -= 1
			if fighter.disarmed_turns == 0:
				say("%s recovers their weapon." % fighter.display_name)
	_tick_damage_over_time(active_champion())
	_tick_damage_over_time(active_enemy())
	_apply_arena_hazard()
	if _check_end():
		return

	_choose_enemy_intent()
	var speeds := Rules.roll_speed(
		active_champion().speed + int(arena.get("speed_bonus_player", 0)),
		active_enemy().speed + int(arena.get("speed_bonus_enemy", 0)),
		rng)
	player_won_speed = speeds[0]
	say("Speed roll: %s %d vs %s %d. %s first." % [
		active_champion().display_name, speeds[1], active_enemy().display_name, speeds[2],
		"You act" if player_won_speed else active_enemy().display_name + " acts"])
	if not player_won_speed:
		_enemy_act()
		if _check_end():
			return
	energy = ENERGY_PER_ROUND
	deck.draw(HAND_SIZE)


func _tick_damage_over_time(c) -> void:
	if c.poison_turns > 0:
		var dmg: int = c.take_damage(rng.randi_range(c.poison_min, c.poison_max))
		c.poison_turns -= 1
		say("%s takes %d poison damage." % [c.display_name, dmg])
	if c.bleed_turns > 0:
		var dmg: int = c.take_damage(rng.randi_range(c.bleed_min, c.bleed_max))
		c.bleed_turns -= 1
		say("%s bleeds for %d." % [c.display_name, dmg])


func _apply_arena_hazard() -> void:
	var base := int(arena.get("round_damage", 0))
	if base <= 0:
		return
	var dmg := base + int(arena.get("round_damage_escalation", 0)) * (round_num - 1)
	for fighter in [active_champion(), active_enemy()]:
		fighter.take_damage(dmg)
	say("%s burns both front fighters for %d." % [arena.get("name", "The arena"), dmg])


func _choose_enemy_intent() -> void:
	var e = active_enemy()
	enemy_intent = "attack"
	if e.skill.is_empty() or e.skill_cooldown > 0:
		return
	if e.skill["category"] == Rules.SkillCategory.HEAL and e.hp > e.max_hp() * 0.6:
		return
	enemy_intent = "skill"


func _enemy_act() -> void:
	enemy_acted_this_round = true
	var e = active_enemy()
	var c = active_champion()
	e.block = 0
	if e.skill_cooldown > 0:
		e.skill_cooldown -= 1
	if e.stunned_turns > 0:
		e.stunned_turns -= 1
		say("%s is stunned and skips its action." % e.display_name)
	elif e.trapped:
		e.trapped = false
		say("%s is trapped and skips its action." % e.display_name)
	elif enemy_intent == "skill":
		_enemy_use_skill(e, c)
	else:
		_attack(e, c, 0)
	for champion in party:
		champion.block = 0
	enemy_intent = ""


func _enemy_use_skill(e, c) -> void:
	var category: int = e.skill["category"]
	var level: int = e.skill["level"]
	var title: String = e.skill.get("title", "its skill")
	e.skill_cooldown = Rules.skill_cooldown_turns(category)
	match category:
		Rules.SkillCategory.HEAL:
			var est := Rules.estimate_incoming_damage(c.eff_attack(), c.rarity, c.eff_attack_type(),
				e.eff_defense(), e.rarity, e.eff_attack_type())
			var healed: int = e.heal(Rules.calculate_heal_amount(level, est))
			say("%s uses %s and heals %d." % [e.display_name, title, healed])
		Rules.SkillCategory.ATTACK_BOOST:
			var bonus := int(round(_skill_value(e) * Rules.skill_level_multiplier(level)))
			say("%s uses %s (+%d damage)." % [e.display_name, title, bonus])
			_attack(e, c, bonus)
		Rules.SkillCategory.DEFENSE_BOOST:
			e.block += int(round(_skill_value(e) * Rules.skill_level_multiplier(level)))
			say("%s uses %s and will block %d per hit." % [e.display_name, title, e.block])
			_attack(e, c, 0)
		Rules.SkillCategory.STUN:
			say("%s uses %s." % [e.display_name, title])
			_attack(e, c, 0)
			if c.is_alive():
				c.stunned_turns = maxi(c.stunned_turns, 1)
				say("%s is stunned and can't attack this turn." % c.display_name)
		Rules.SkillCategory.POISON:
			say("%s uses %s." % [e.display_name, title])
			_attack(e, c, 0)
			if c.is_alive():
				_poison(c, level)
		_:
			_attack(e, c, 0)


## Snowgap's default skill values when the data file doesn't set one.
func _skill_value(e) -> float:
	var value: float = e.skill.get("value", 0.0)
	if value > 0.0:
		return value
	return 10.0


func _apply_effect(effect: Dictionary, swap_target: int) -> void:
	var c = active_champion()
	var e = active_enemy()
	match effect.get("kind", ""):
		"strike":
			if c.stunned_turns > 0 or c.trapped:
				say("%s can't attack this turn." % c.display_name)
				return
			# Extra hits carry on to the next enemy if the first one falls.
			for i in int(effect.get("hits", 1)):
				if _check_end():
					return
				_attack(c, active_enemy(), int(effect.get("bonus", 0)))
		"block":
			c.block += int(effect.get("amount", 0))
			say("%s will block %d per hit." % [c.display_name, c.block])
		"heal":
			var est := Rules.estimate_incoming_damage(e.eff_attack(), e.rarity, e.eff_attack_type(),
				c.eff_defense(), c.rarity, c.eff_attack_type())
			var healed: int = c.heal(Rules.calculate_heal_amount(int(effect.get("level", 1)), est))
			say("%s heals %d." % [c.display_name, healed])
		"stun":
			e.stunned_turns = maxi(e.stunned_turns, int(effect.get("turns", 1)))
			say("%s is stunned." % e.display_name)
		"poison":
			_poison(e, int(effect.get("level", 1)))
		"attack_bonus":
			c.attack_bonus += int(effect.get("amount", 0))
			say("%s's next hit deals +%d." % [c.display_name, c.attack_bonus])
		"swap":
			_swap_to(swap_target)
		"disarm":
			if e.weapon_property == Rules.WeaponProperty.NONE and e.attack_type == Rules.AttackType.HAND_TO_HAND:
				say("%s has no weapon to take." % e.display_name)
			elif rng.randf() < Rules.DISARM_SUCCESS_CHANCE:
				e.disarmed_turns = Rules.DISARM_TURNS
				say("Disarmed! %s fights Hand-to-Hand for %d rounds." % [e.display_name, Rules.DISARM_TURNS])
			else:
				say("The disarm attempt fails.")
		"draw":
			deck.draw(int(effect.get("count", 1)))
		"bleed":
			if e.is_alive():
				e.bleed_turns = Rules.MAIM_BLEED_TURNS
				e.bleed_min = Rules.MAIM_BLEED_MIN
				e.bleed_max = Rules.MAIM_BLEED_MAX
				say("%s bleeds for %d rounds." % [e.display_name, Rules.MAIM_BLEED_TURNS])
		"cleanse":
			c.poison_turns = 0
			c.bleed_turns = 0
			c.stunned_turns = 0
			c.trapped = false
			say("%s shakes off poison, bleeding and stuns." % c.display_name)
		"energy":
			energy += int(effect.get("amount", 1))
			say("+%d energy." % int(effect.get("amount", 1)))
		_:
			push_warning("Unknown card effect: %s" % effect)


func _poison(target, level: int) -> void:
	var stats := Rules.poison_level_stats(level)
	target.poison_turns = stats[0]
	target.poison_min = stats[1]
	target.poison_max = stats[2]
	say("%s is poisoned for %d rounds." % [target.display_name, stats[0]])


func _swap_to(target: int) -> void:
	var old = active_champion()
	active_index = target
	say("%s steps back. %s takes the front." % [old.display_name, active_champion().display_name])


# ---------------------------------------------------------------------------
# Hits (snowgap battle_math._one_hit)
# ---------------------------------------------------------------------------

## One attack, with Dual Wield's extra hit and Ensnaring/Maim procs.
## Returns the damage dealt.
func _attack(attacker, defender, bonus: int) -> int:
	var total := 0.0
	var hits := 1
	var prop: int = attacker.eff_weapon_property()
	if prop == Rules.WeaponProperty.DUAL_WIELD and rng.randf() < Rules.DUAL_WIELD_CHANCE:
		hits = 2
		say("%s strikes twice!" % attacker.display_name)
	for i in hits:
		total += _one_hit(attacker, defender, bonus)
	attacker.attack_bonus = 0
	var dealt: int = defender.take_damage(int(floor(total)))
	say("%s hits %s for %d." % [attacker.display_name, defender.display_name, dealt])
	if prop == Rules.WeaponProperty.ENSNARING and defender.is_alive() and rng.randf() < Rules.ENSNARE_CHANCE:
		defender.trapped = true
		say("%s is ensnared and will lose a turn." % defender.display_name)
	if prop == Rules.WeaponProperty.MAIM and defender.is_alive() and rng.randf() < Rules.MAIM_CHANCE:
		defender.bleed_turns = Rules.MAIM_BLEED_TURNS
		defender.bleed_min = Rules.MAIM_BLEED_MIN
		defender.bleed_max = Rules.MAIM_BLEED_MAX
		say("%s is maimed and bleeds for %d rounds." % [defender.display_name, Rules.MAIM_BLEED_TURNS])
	return dealt


func _one_hit(attacker, defender, bonus: int) -> float:
	var base: float
	if Rules.rolls_critical_hit(attacker.crit_chance, rng):
		base = Rules.critical_hit_damage(attacker.rarity)
		say("Critical hit!")
	else:
		base = Rules.attack_roll(attacker.eff_attack(), attacker.rarity, rng)
	var atk_type: int = attacker.eff_attack_type()
	var raw := maxf(0.0, base + bonus + attacker.attack_bonus) * Rules.type_multiplier(atk_type, defender.eff_attack_type())
	raw *= float(arena.get("type_damage_multiplier", {}).get(str(atk_type), 1.0))
	var mitigated := Rules.mitigate(raw, defender.eff_defense(), defender.rarity)
	return maxf(0.0, mitigated - defender.block)


# ---------------------------------------------------------------------------
# Knockouts and the end of the fight
# ---------------------------------------------------------------------------

## Brings in the next fighter on either side after a knockout. Returns true
## when the fight is over.
func _check_end() -> bool:
	if is_over():
		return true
	if not active_enemy().is_alive():
		say("%s is defeated." % active_enemy().display_name)
		var next_enemy := _next_alive(enemies, enemy_index)
		if next_enemy < 0:
			state = State.WON
			say("Victory!")
			return true
		enemy_index = next_enemy
		say("%s steps into the arena." % active_enemy().display_name)
		_choose_enemy_intent()
	if not active_champion().is_alive():
		say("%s is knocked out." % active_champion().display_name)
		var next_champion := _next_alive(party, active_index)
		if next_champion < 0:
			state = State.LOST
			say("Your party has fallen.")
			return true
		active_index = next_champion
		say("%s takes the front." % active_champion().display_name)
	return false


## The first living fighter after `after` (wrapping around), or -1.
func _next_alive(side: Array, after: int) -> int:
	for step in range(1, side.size() + 1):
		var i := (after + step) % side.size()
		if side[i].is_alive():
			return i
	return -1


func say(text: String) -> void:
	messages.append(text)
