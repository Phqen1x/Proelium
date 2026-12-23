extends "res://tests/test_case.gd"
## Every champion, enemy, card and encounter in res://data follows the rules.

const Rules = preload("res://scripts/combat/rules.gd")
const GameData = preload("res://scripts/run/game_data.gd")
const ArenaStage = preload("res://scripts/ui/arena_stage.gd")

const EFFECT_KINDS := ["strike", "block", "heal", "stun", "poison", "attack_bonus", "swap", "disarm", "draw", "bleed", "cleanse", "energy"]
const EVENT_EFFECT_KINDS := ["gold", "hurt_all", "heal_all", "card", "remove_card", "prestige", "fight"]
const ACTS := [1, 2, 3]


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
	check(data.events.size() >= 3)


func test_every_champion_obeys_the_stat_rules() -> void:
	for d in _data().champions.values():
		_check_fighter(d)


func test_every_enemy_obeys_the_stat_rules() -> void:
	for d in _data().enemies.values():
		_check_fighter(d)


func test_champion_lists_name_real_champions() -> void:
	var data = _data()
	check_eq(data.leaders.size(), 3)
	var lists: Array = [data.leaders, data.starters]
	for act in ACTS:
		check(data.recruits(act).size() >= 3, "act %d needs recruits" % act)
		lists.append(data.recruits(act))
	for list in lists:
		for id in list:
			check(data.champions.has(id), "unknown champion " + str(id))


func test_encounters_name_real_enemies() -> void:
	var data = _data()
	for act in ACTS:
		var pools: Dictionary = data.encounters(act)
		for pool in ["fight_easy", "fight", "elite", "boss"]:
			check(pools.has(pool), "act %d is missing pool %s" % [act, pool])
		for pool in pools:
			check(not pools[pool].is_empty(), "act %d pool %s is empty" % [act, pool])
			for group in pools[pool]:
				check(not group.is_empty())
				for id in group:
					check(data.enemies.has(id), "unknown enemy " + str(id))


func test_each_act_has_a_boss_arena_and_elite_arenas() -> void:
	var data = _data()
	for act in ACTS:
		check(not data.boss_arena_ids(act).is_empty(), "act %d has no boss arena" % act)
		check(data.normal_arena_ids(act).size() >= 2, "act %d needs elite arenas" % act)


func test_act_two_enemies_are_tougher_than_act_one() -> void:
	var data = _data()
	var best := {}
	for act in ACTS:
		var top := -1
		for pool in data.encounters(act):
			for group in data.encounters(act)[pool]:
				for id in group:
					top = maxi(top, int(data.enemies[id]["rarity"]))
		best[act] = top
		var boss_id: String = data.encounters(act)["boss"][0][0]
		check(int(data.enemies[boss_id]["rarity"]) >= Rules.Rarity.LEGENDARY, "act %d boss" % act)
	check(best[2] > best[1])
	check(best[3] >= best[2])


func test_events_use_known_effects_pools_and_arenas() -> void:
	var data = _data()
	check(not data.event_ids(2).is_empty(), "act 2 has events")
	check(not data.event_ids(3).is_empty(), "act 3 has events")
	for ev in data.events.values():
		check(ev.get("options", []).size() >= 2, ev["id"])
		var has_free_option := false
		for option in ev["options"]:
			if int(option.get("cost", 0)) == 0:
				has_free_option = true
			for effect in option.get("effects", []):
				var kind: String = effect.get("kind", "")
				check(kind in EVENT_EFFECT_KINDS, "%s has unknown effect %s" % [ev["id"], kind])
				if kind == "fight":
					for act in ev.get("acts", []):
						check(data.encounters(int(act)).has(effect.get("pool", "")), "%s fight pool" % ev["id"])
					check(data.arenas.has(effect.get("arena", "")), "%s fight arena" % ev["id"])
				if kind == "card":
					check(not data.card_ids_by_rarity(int(effect.get("rarity", 0))).is_empty(), "%s card rarity" % ev["id"])
		check(has_free_option, "%s needs an option you can always take" % ev["id"])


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


func test_every_arena_and_event_has_a_3d_look_and_its_art() -> void:
	var data = _data()
	for id in data.arenas:
		check(ArenaStage.THEMES.has(id), "no 3D theme for arena " + str(id))
	for id in data.events:
		check(ArenaStage.FEATURES.has("event_" + str(id)), "no featured prop for event " + str(id))
		check(ResourceLoader.exists("res://art/cards/event_%s.png" % id), "no art for event " + str(id))
	for id in data.cards:
		check(ResourceLoader.exists("res://art/cards/%s.png" % id), "no art for card " + str(id))


func test_every_model_the_3d_stage_names_can_be_loaded() -> void:
	var models: Array = ["wall_segment", "crowd_stand"] + ArenaStage.FEATURES.values()
	for look in ArenaStage.THEMES.values():
		models.append(look["floor"])
	for model in models:
		check(ArenaStage.mesh_of(model) != null, "missing model " + str(model))


func test_every_champion_and_enemy_has_a_model_and_a_portrait() -> void:
	var data = _data()
	for id in data.champions.keys() + data.enemies.keys():
		check(ArenaStage.mesh_of(id) != null, "no model for " + str(id))
		check(ResourceLoader.exists("res://art/cards/%s.png" % id), "no portrait for " + str(id))
