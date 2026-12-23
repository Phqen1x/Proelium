extends "res://tests/test_case.gd"

const Rules = preload("res://scripts/combat/rules.gd")
const Combatant = preload("res://scripts/combat/combatant.gd")
const Battle = preload("res://scripts/combat/battle.gd")
const GameData = preload("res://scripts/run/game_data.gd")


func _fighter(overrides: Dictionary = {}):
	var d := {"id": "f", "name": "Fighter", "rarity": 0, "attack": 50, "defense": 20, "health": 30,
		"speed": 3, "attack_type": 0, "crit_chance": 0.0}
	d.merge(overrides, true)
	return Combatant.from_dict(d)


func _cards() -> Dictionary:
	var data = GameData.new()
	data.load_all()
	return data.cards


func _battle(party: Array, foes: Array, deck: Array, seed_value: int = 1, arena: Dictionary = {}):
	var b = Battle.new()
	b.setup(party, foes, deck, _cards(), arena, seeded_rng(seed_value))
	return b


func _hand_pos(b, card_id: String) -> int:
	return b.deck.hand.find(card_id)


func test_a_new_fight_starts_on_round_one_with_a_full_hand_and_energy() -> void:
	var b = _battle([_fighter()], [_fighter({"name": "Foe"})], ["strike", "strike", "strike", "strike", "strike", "guard"])
	check_eq(b.round_num, 1)
	check_eq(b.deck.hand.size(), Battle.HAND_SIZE)
	check_eq(b.energy, Battle.ENERGY_PER_ROUND)
	check_eq(b.state, Battle.State.PLAYER_TURN)


func test_strike_damages_the_front_enemy() -> void:
	var foe = _fighter({"name": "Foe", "health": 300})
	var b = _battle([_fighter()], [foe], ["strike", "strike", "strike", "strike", "strike"])
	var before: int = foe.hp
	check_eq(b.play_card(0), "")
	check(foe.hp < before, "strike should deal damage")
	check_eq(b.energy, Battle.ENERGY_PER_ROUND - 1)


func test_cards_cost_energy_and_you_cannot_overspend() -> void:
	var b = _battle([_fighter()], [_fighter({"health": 300})], ["power_strike", "power_strike", "power_strike", "power_strike", "power_strike"])
	check_eq(b.play_card(0), "")
	check_eq(b.play_card(0), "Not enough energy.")
	check_eq(b.energy, 1)


func test_one_hit_matches_the_snowgap_formula_without_randomness() -> void:
	var b = _battle([_fighter()], [_fighter({"health": 300})], ["guard"])
	var attacker = _fighter({"attack": 100, "rarity": 1, "attack_type": Rules.AttackType.FORCE_MELEE})
	var defender = _fighter({"defense": 50, "attack_type": Rules.AttackType.DEXTEROUS_MELEE})
	var rng := seeded_rng(9)
	b.rng = rng
	var avg := Rules.average_attack_roll(100, 1)
	var expected_min := Rules.mitigate((avg - 1.0) * 1.3, 50, 0)
	var expected_max := Rules.mitigate((avg + 1.0) * 1.3, 50, 0)
	for i in 50:
		var hit: float = b._one_hit(attacker, defender, 0)
		check(hit >= expected_min - 0.001 and hit <= expected_max + 0.001, "hit %f" % hit)


func test_block_removes_a_flat_amount_from_each_hit() -> void:
	var b = _battle([_fighter()], [_fighter({"health": 300})], ["guard"])
	var attacker = _fighter({"attack": 100, "rarity": 1})
	var defender = _fighter()
	b.rng = seeded_rng(4)
	var unblocked: float = b._one_hit(attacker, defender, 0)
	defender.block = 10
	b.rng = seeded_rng(4)
	var blocked: float = b._one_hit(attacker, defender, 0)
	check_near(blocked, maxf(0.0, unblocked - 10.0), 0.001)


func test_stun_makes_the_enemy_skip_its_action() -> void:
	var champion = _fighter({"speed": 5, "health": 300})
	var foe = _fighter({"name": "Foe", "speed": 1, "health": 300})
	# Concussive Blow costs 2; a deck of only that card guarantees it's in hand.
	var b = _battle([champion], [foe], ["concussive_blow", "concussive_blow", "concussive_blow", "concussive_blow", "concussive_blow"], 2)
	if b.enemy_acted_this_round:
		return  # The enemy won the speed roll on this seed; the next test covers stun timing.
	var hp_before: int = champion.hp
	check_eq(b.play_card(0), "")
	check(foe.stunned_turns > 0)
	b.end_turn()
	check_eq(foe.stunned_turns, 0, "stun is used up")
	check(champion.hp >= hp_before - 0, "champion took no hit from the stunned enemy")


func test_stun_on_enemy_always_skips_its_next_action() -> void:
	var champion = _fighter({"health": 300})
	var foe = _fighter({"name": "Foe", "health": 300})
	var b = _battle([champion], [foe], ["strike"], 3)
	foe.stunned_turns = 1
	b.enemy_acted_this_round = false
	var before: int = champion.hp
	b._enemy_act()
	check_eq(champion.hp, before)
	check_eq(foe.stunned_turns, 0)


func test_poison_ticks_at_the_start_of_each_round() -> void:
	var foe = _fighter({"name": "Foe", "health": 300})
	var b = _battle([_fighter({"health": 300})], [foe], ["toxic_barb", "toxic_barb", "toxic_barb", "toxic_barb", "toxic_barb"])
	check_eq(b.play_card(0), "")
	check_eq(foe.poison_turns, 3)
	var before: int = foe.hp
	b.end_turn()
	check_eq(foe.poison_turns, 2)
	check(foe.hp <= before - 2, "poison deals at least 2")


func test_swap_needs_a_target_and_changes_the_front_champion() -> void:
	var a = _fighter({"name": "A", "health": 300})
	var c = _fighter({"name": "C", "health": 300})
	var b = _battle([a, c], [_fighter({"health": 300})], ["tag_out", "tag_out", "tag_out", "tag_out", "tag_out"])
	check(b.play_card(0) != "", "swap without a target is refused")
	check_eq(b.play_card(0, 1), "")
	check_eq(b.active_index, 1)


func test_knocking_out_the_front_enemy_brings_in_the_next_one_and_then_you_win() -> void:
	var first = _fighter({"name": "First", "health": 0})
	var second = _fighter({"name": "Second", "health": 0})
	var b = _battle([_fighter({"health": 300})], [first, second], ["flurry", "flurry", "flurry", "flurry", "flurry"], 5)
	first.hp = 1
	second.hp = 1
	if b.is_over():
		return
	b.play_card(0)
	check(not first.is_alive())
	check_eq(b.state, Battle.State.WON, "flurry's second hit finishes the second enemy")


func test_losing_every_champion_loses_the_fight() -> void:
	var champion = _fighter()
	var b = _battle([champion], [_fighter({"attack": 100, "health": 300})], ["guard"])
	champion.hp = 1
	b._enemy_act()
	b._check_end()
	check_eq(b.state, Battle.State.LOST)


func test_arena_hazard_escalates_each_round() -> void:
	var champion = _fighter({"health": 300})
	var foe = _fighter({"health": 300})
	var arena := {"name": "Test", "round_damage": 3, "round_damage_escalation": 1}
	var b = _battle([champion], [foe], ["guard"], 1, arena)
	var foe_after_round_one: int = foe.hp
	check_eq(foe.max_hp() - foe_after_round_one, 3, "round 1 deals the base damage")
	b.end_turn()
	check_eq(foe_after_round_one - foe.hp, 4, "round 2 deals one more")


func test_boss_uses_legend_boss_multipliers() -> void:
	var boss = _fighter({"health": 90, "attack": 100, "defense": 60, "rarity": 3})
	var plain_hp: int = boss.max_hp()
	boss.make_boss()
	check_eq(boss.max_hp(), int(round(plain_hp * Rules.BOSS_HP_MULTIPLIER)))
	check_eq(boss.hp, boss.max_hp())
	check_eq(boss.eff_attack(), 150)
	check_eq(boss.eff_defense(), 90)


func test_the_same_seed_replays_the_same_fight() -> void:
	var logs: Array = []
	for attempt in 2:
		var b = _battle([_fighter({"health": 200}), _fighter({"name": "B", "health": 200})],
			[_fighter({"name": "Foe", "health": 200})],
			["strike", "strike", "guard", "rally", "toxic_barb", "mend", "tag_out"], 42)
		for r in 5:
			if b.is_over():
				break
			var pos := 0
			while pos < b.deck.hand.size() and not b.is_over():
				if b.why_unplayable(pos) == "" and not b.card_needs_swap_target(b.deck.hand[pos]):
					b.play_card(pos)
				else:
					pos += 1
			b.end_turn()
		logs.append(b.messages)
	check_eq(logs[0], logs[1])


func test_heal_never_goes_over_max_hp() -> void:
	var champion = _fighter()
	var b = _battle([champion], [_fighter({"attack": 100})], ["second_wind", "second_wind", "second_wind", "second_wind", "second_wind"])
	champion.hp = champion.max_hp() - 1
	b.play_card(0)
	check_eq(champion.hp, champion.max_hp())


func test_a_fight_played_to_the_end_always_finishes() -> void:
	var data = GameData.new()
	data.load_all()
	for seed_value in 20:
		var party: Array = []
		for id in ["vanguard", "brawler", "warden"]:
			party.append(Combatant.from_dict(data.champions[id]))
		var foes: Array = [Combatant.from_dict(data.enemies["raider"]), Combatant.from_dict(data.enemies["slinger"])]
		var b = Battle.new()
		b.setup(party, foes, data.starter_deck, data.cards, {}, seeded_rng(seed_value))
		var guard := 0
		while not b.is_over() and guard < 500:
			guard += 1
			var played := false
			for pos in b.deck.hand.size():
				if b.why_unplayable(pos) != "":
					continue
				var target := -1
				if b.card_needs_swap_target(b.deck.hand[pos]):
					target = b.swap_targets()[0]
				if b.play_card(pos, target) == "":
					played = true
					break
			if not played:
				b.end_turn()
		check(b.is_over(), "seed %d did not finish" % seed_value)


func test_rending_cut_makes_the_enemy_bleed() -> void:
	var foe = _fighter({"name": "Foe", "health": 300})
	var b = _battle([_fighter()], [foe], ["rending_cut", "rending_cut", "rending_cut", "rending_cut", "rending_cut"])
	check_eq(b.play_card(0), "")
	check_eq(foe.bleed_turns, Rules.MAIM_BLEED_TURNS)
	check_eq(foe.bleed_min, Rules.MAIM_BLEED_MIN)
	check_eq(foe.bleed_max, Rules.MAIM_BLEED_MAX)


func test_purge_cures_poison_bleed_and_stun() -> void:
	var hero = _fighter({"health": 300})
	var b = _battle([hero], [_fighter({"health": 300})], ["purge", "purge", "purge", "purge", "purge"])
	hero.poison_turns = 3
	hero.bleed_turns = 2
	hero.stunned_turns = 1
	hero.trapped = true
	check_eq(b.play_card(0), "")
	check_eq(hero.poison_turns, 0)
	check_eq(hero.bleed_turns, 0)
	check_eq(hero.stunned_turns, 0)
	check(not hero.trapped)
	check_eq(b.energy, Battle.ENERGY_PER_ROUND, "Purge costs nothing")


func test_adrenaline_adds_energy_and_draws_a_card() -> void:
	var b = _battle([_fighter()], [_fighter({"health": 300})], ["adrenaline", "strike", "strike", "strike", "strike", "strike", "strike"])
	var pos := _hand_pos(b, "adrenaline")
	if pos < 0:
		# The shuffle left it in the draw pile; put it in hand for the test.
		b.deck.hand[0] = "adrenaline"
		pos = 0
	var hand_before: int = b.deck.hand.size()
	check_eq(b.play_card(pos), "")
	check_eq(b.energy, Battle.ENERGY_PER_ROUND + 1)
	check_eq(b.deck.hand.size(), hand_before, "played one, drew one")


func test_whirlwind_hits_three_times() -> void:
	var foe = _fighter({"name": "Foe", "health": 300, "defense": 0})
	var b = _battle([_fighter()], [foe], ["whirlwind", "whirlwind", "whirlwind", "whirlwind", "whirlwind"])
	check_eq(b.play_card(0), "")
	var hits := 0
	for line in b.messages:
		if str(line).begins_with("Fighter hits Foe"):
			hits += 1
	check_eq(hits, 3)
