extends "res://tests/test_case.gd"
## Every champion, enemy, card and encounter in res://data follows the rules.

const Rules = preload("res://scripts/combat/rules.gd")
const GameData = preload("res://scripts/run/game_data.gd")

const EFFECT_KINDS := ["strike", "block", "heal", "stun", "poison", "attack_bonus", "swap", "disarm", "draw"]


func _data():
	var d = GameData.new()
	d.load_all()
	return d


func _check_fighter(d: Dictionary) -> void:
	var who: String = d["id"]
	var rarity := int(d["rarity"])
	check_eq(Rules.validate_stat_points(int(d["attack"]), int(d["defense"]), int(d["health"]), rarity), "", who)
	check_eq(Rules.validate_speed(int(d["speed"])), "", who)
	check_eq(Rules.validate_attack_type_for_rarity(int(d["attack_type"]), rarity), "", who)
	check_eq(Rules.validate_weapon_property(int(d.get("weapon_property", 0)), int(d["attack_type"]), rarity), "", who)


func test_data_files_load() -> void:
	var data = _data()
	check(data.champions.size() >= 10)
	check(data.enemies.size() >= 6)
	check(data.cards.size() >= 15)
	check(data.arenas.size() >= 2)


func test_every_champion_obeys_the_stat_rules() -> void:
	for d in _data().champions.values():
		_check_fighter(d)


func test_every_enemy_obeys_the_stat_rules() -> void:
	for d in _data().enemies.values():
		_check_fighter(d)


func test_champion_lists_name_real_champions() -> void:
	var data = _data()
	check_eq(data.leaders.size(), 3)
	for list in [data.leaders, data.starters, data.recruits]:
		for id in list:
			check(data.champions.has(id), "unknown champion " + str(id))


func test_encounters_name_real_enemies() -> void:
	var data = _data()
	for pool in ["fight_easy", "fight", "elite", "boss"]:
		check(data.encounters.has(pool), "missing pool " + pool)
		for group in data.encounters.get(pool, []):
			for id in group:
				check(data.enemies.has(id), "unknown enemy " + str(id))


func test_cards_use_known_effects_and_the_starter_deck_is_real() -> void:
	var data = _data()
	for card in data.cards.values():
		check(int(card["cost"]) >= 0 and int(card["cost"]) <= 3, card["id"])
		check(not card.get("effects", []).is_empty(), card["id"])
		for effect in card["effects"]:
			check(effect.get("kind", "") in EFFECT_KINDS, "%s has unknown effect %s" % [card["id"], effect])
	check_eq(data.starter_deck.size(), 10)
	for id in data.starter_deck:
		check(data.cards.has(id), "unknown starter card " + str(id))
