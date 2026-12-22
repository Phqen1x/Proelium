extends "res://tests/test_case.gd"
## Port of snowgap's tests/test_battle_rules.py (the parts the roguelike uses).

const Rules = preload("res://scripts/combat/rules.gd")
const R = Rules.Rarity
const T = Rules.AttackType
const W = Rules.WeaponProperty


func test_max_health_formula() -> void:
	for pair in [[0, 100], [50, 150], [100, 200], [300, 400]]:
		check_eq(Rules.max_health(pair[0]), pair[1], "for health %d" % pair[0])


func test_effective_max_health_applies_prestige_before_converting_to_hp_pool() -> void:
	check_eq(Rules.effective_max_health(100, 0), Rules.max_health(100))
	check_eq(Rules.effective_max_health(100, 1), Rules.max_health(110))


func test_effective_max_health_adds_bond_health_bonus_on_top_of_prestige() -> void:
	check_eq(Rules.effective_max_health(100, 1, 5), Rules.max_health(115))


func test_attack_roll_lands_within_its_rarity_band_without_jitter() -> void:
	var rng := seeded_rng()
	for rarity in Rules.RARITY_STAT_POINTS:
		var band: Array = Rules.RARITY_DAMAGE_RANGE[rarity]
		check_near(Rules.attack_roll(0, rarity, rng, 0.0), band[0])
		check_near(Rules.attack_roll(Rules.RARITY_STAT_POINTS[rarity], rarity, rng, 0.0), band[1])


func test_attack_roll_reaches_band_ceiling_before_spending_the_full_attack_budget() -> void:
	var budget: int = Rules.RARITY_STAT_POINTS[R.COMMON]
	var two_thirds := int(ceil(budget * Rules.ATTACK_BUDGET_SHARE_FOR_MAX_DAMAGE))
	check_near(Rules.average_attack_roll(two_thirds, R.COMMON), Rules.RARITY_DAMAGE_RANGE[R.COMMON][1])


func test_attack_roll_jitter_is_bounded_at_plus_minus_one() -> void:
	var rng := seeded_rng(7)
	var avg := Rules.average_attack_roll(40, R.COMMON)
	for i in 500:
		var hit := Rules.attack_roll(40, R.COMMON, rng)
		check(hit >= avg - 1.0 and hit <= avg + 1.0, "hit %f outside avg +/- 1" % hit)


func test_mitigate_scales_with_defenders_own_rarity_budget() -> void:
	check_near(Rules.mitigate(100.0, 100, R.COMMON), 100.0 * (1 - Rules.MAX_DEFENSE_MITIGATION))
	check_near(Rules.mitigate(100.0, 0, R.COMMON), 100.0)
	check_near(Rules.mitigate(100.0, 50, R.COMMON), 100.0 * (1 - 0.5 * Rules.MAX_DEFENSE_MITIGATION))


func test_mitigate_never_reduces_more_than_the_cap_even_over_budget() -> void:
	check_near(Rules.mitigate(100.0, 9999, R.COMMON), 100.0 * (1 - Rules.MAX_DEFENSE_MITIGATION))


func test_boost_value_range_uses_health_range_for_health_and_stat_range_otherwise() -> void:
	check_eq(Rules.boost_value_range("attack", R.LEGENDARY), Rules.BOOST_STAT_VALUE_RANGE[R.LEGENDARY])
	check_eq(Rules.boost_value_range("defense", R.LEGENDARY), Rules.BOOST_STAT_VALUE_RANGE[R.LEGENDARY])
	check_eq(Rules.boost_value_range("health", R.LEGENDARY), Rules.BOOST_HEALTH_VALUE_RANGE[R.LEGENDARY])


func test_type_multiplier_super_effective_matchups() -> void:
	for pair in [[T.FORCE_MELEE, T.DEXTEROUS_MELEE], [T.DEXTEROUS_MELEE, T.LONG_RANGE], [T.LONG_RANGE, T.FORCE_MELEE],
			[T.FORCE_MELEE, T.HAND_TO_HAND], [T.DEXTEROUS_MELEE, T.HAND_TO_HAND], [T.LONG_RANGE, T.HAND_TO_HAND]]:
		check_near(Rules.type_multiplier(pair[0], pair[1]), Rules.SUPER_EFFECTIVE_MULTIPLIER, 0.0001, str(pair))


func test_type_multiplier_weak_matchups() -> void:
	for pair in [[T.DEXTEROUS_MELEE, T.FORCE_MELEE], [T.LONG_RANGE, T.DEXTEROUS_MELEE], [T.FORCE_MELEE, T.LONG_RANGE],
			[T.HAND_TO_HAND, T.FORCE_MELEE], [T.HAND_TO_HAND, T.DEXTEROUS_MELEE], [T.HAND_TO_HAND, T.LONG_RANGE]]:
		check_near(Rules.type_multiplier(pair[0], pair[1]), Rules.WEAK_MULTIPLIER, 0.0001, str(pair))


func test_type_multiplier_same_type_is_neutral() -> void:
	for t in [T.FORCE_MELEE, T.DEXTEROUS_MELEE, T.LONG_RANGE, T.HAND_TO_HAND]:
		check_near(Rules.type_multiplier(t, t), 1.0)


func test_type_multiplier_accepts_custom_bonus_and_penalty() -> void:
	check_near(Rules.type_multiplier(T.FORCE_MELEE, T.DEXTEROUS_MELEE, 2.0, 0.5), 2.0)
	check_near(Rules.type_multiplier(T.DEXTEROUS_MELEE, T.FORCE_MELEE, 2.0, 0.5), 0.5)


func test_disarm_turns_a_card_into_hand_to_hand_with_no_weapon_property() -> void:
	check_eq(Rules.effective_attack_type(T.LONG_RANGE, false), T.LONG_RANGE)
	check_eq(Rules.effective_attack_type(T.LONG_RANGE, true), T.HAND_TO_HAND)
	check_eq(Rules.effective_weapon_property(W.MAIM, false), W.MAIM)
	check_eq(Rules.effective_weapon_property(W.MAIM, true), W.NONE)


func test_hand_to_hand_only_on_common_and_uncommon() -> void:
	check_eq(Rules.validate_attack_type_for_rarity(T.HAND_TO_HAND, R.COMMON), "")
	check_eq(Rules.validate_attack_type_for_rarity(T.HAND_TO_HAND, R.UNCOMMON), "")
	for r in [R.RARE, R.LEGENDARY, R.ILLUSTRIOUS]:
		check(Rules.validate_attack_type_for_rarity(T.HAND_TO_HAND, r) != "")


func test_weapon_property_rules() -> void:
	check_eq(Rules.validate_weapon_property(W.NONE, T.FORCE_MELEE, R.COMMON), "")
	check(Rules.validate_weapon_property(W.MAIM, T.FORCE_MELEE, R.RARE) != "", "below Legendary")
	check(Rules.validate_weapon_property(W.DUAL_WIELD, T.FORCE_MELEE, R.LEGENDARY) != "", "dual wield needs dexterous")
	check_eq(Rules.validate_weapon_property(W.DUAL_WIELD, T.DEXTEROUS_MELEE, R.LEGENDARY), "")
	check(Rules.validate_weapon_property(W.ENSNARING, T.FORCE_MELEE, R.LEGENDARY) != "", "ensnaring needs long range")
	check_eq(Rules.validate_weapon_property(W.ENSNARING, T.LONG_RANGE, R.ILLUSTRIOUS), "")
	for t in [T.FORCE_MELEE, T.DEXTEROUS_MELEE, T.LONG_RANGE]:
		check_eq(Rules.validate_weapon_property(W.MAIM, t, R.LEGENDARY), "")


func test_stat_points_budget_per_rarity() -> void:
	for pair in [[R.COMMON, 100], [R.UNCOMMON, 150], [R.RARE, 200], [R.LEGENDARY, 250], [R.ILLUSTRIOUS, 300]]:
		check_eq(Rules.validate_stat_points(pair[1], 0, 0, pair[0]), "")
		var err := Rules.validate_stat_points(pair[1] + 1, 0, 0, pair[0])
		check(err.contains(str(pair[1])), "error should name the budget: " + err)


func test_stat_points_budget_is_a_total_pooled_across_all_three_stats() -> void:
	check_eq(Rules.validate_stat_points(34, 33, 33, R.COMMON), "")
	check(Rules.validate_stat_points(50, 50, 1, R.COMMON) != "")


func test_validate_speed() -> void:
	for s in [1, 2, 3, 4, 5]:
		check_eq(Rules.validate_speed(s), "")
	for s in [-1, 0, 6, 10]:
		check(Rules.validate_speed(s).contains("between 1 and 5"))


func test_roll_speed_returns_won_and_rolls() -> void:
	var rng := seeded_rng(3)
	var r := Rules.roll_speed(3, 3, rng)
	check(r[0] is bool)
	check(r[1] >= 4 and r[1] <= 13)
	check(r[2] >= 4 and r[2] <= 13)


func test_roll_speed_favors_higher_speed_without_being_guaranteed() -> void:
	var rng := seeded_rng(11)
	var wins := 0
	for i in 5000:
		if Rules.roll_speed(5, 1, rng)[0]:
			wins += 1
	var rate := wins / 5000.0
	check(rate > 0.75 and rate < 0.88, "speed 5 vs 1 won %f" % rate)
	wins = 0
	for i in 5000:
		if Rules.roll_speed(3, 3, rng)[0]:
			wins += 1
	rate = wins / 5000.0
	check(rate > 0.44 and rate < 0.56, "equal speed won %f" % rate)


func test_rolls_critical_hit_respects_the_chance() -> void:
	var rng := seeded_rng(5)
	for i in 100:
		check(not Rules.rolls_critical_hit(0.0, rng))
		check(Rules.rolls_critical_hit(100.0, rng))


func test_critical_hit_damage_is_the_rarity_band_ceiling_times_the_multiplier() -> void:
	for rarity in Rules.RARITY_DAMAGE_RANGE:
		check_near(Rules.critical_hit_damage(rarity), Rules.RARITY_DAMAGE_RANGE[rarity][1] * Rules.CRITICAL_HIT_MULTIPLIER)


func test_heal_restores_a_percentage_of_expected_incoming_damage() -> void:
	check_eq(Rules.calculate_heal_amount(1, 20.0), 23)
	check_eq(Rules.calculate_heal_amount(2, 20.0), 30)
	check_eq(Rules.calculate_heal_amount(3, 20.0), 40)
	check_eq(Rules.calculate_heal_amount(9, 20.0), 40, "level clamps to 3")


func test_poison_level_stats_and_cooldowns() -> void:
	check_eq(Rules.poison_level_stats(1), [3, 2, 5])
	check_eq(Rules.poison_level_stats(3), [4, 6, 10])
	check_eq(Rules.skill_cooldown_turns(Rules.SkillCategory.POISON), 5)
	check_eq(Rules.skill_cooldown_turns(Rules.SkillCategory.HEAL), 3)


func test_estimate_incoming_damage_uses_average_type_and_mitigation() -> void:
	var raw := Rules.average_attack_roll(100, R.RARE) * Rules.SUPER_EFFECTIVE_MULTIPLIER
	var expected := Rules.mitigate(raw, 50, R.COMMON)
	check_near(Rules.estimate_incoming_damage(100, R.RARE, T.FORCE_MELEE, 50, R.COMMON, T.DEXTEROUS_MELEE), expected)
