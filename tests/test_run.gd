extends "res://tests/test_case.gd"

const GameData = preload("res://scripts/run/game_data.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const ActMap = preload("res://scripts/run/act_map.gd")
const Battle = preload("res://scripts/combat/battle.gd")


func _data():
	var d = GameData.new()
	d.load_all()
	return d


func test_map_has_a_single_boss_at_the_top_and_about_fifteen_nodes() -> void:
	for seed_value in 30:
		var m = ActMap.new()
		m.generate(seeded_rng(seed_value))
		check(m.nodes.size() >= 13 and m.nodes.size() <= 19, "node count %d" % m.nodes.size())
		var bosses := 0
		var elites := 0
		for n in m.nodes:
			if n["kind"] == "boss":
				bosses += 1
			if n["kind"] == "elite":
				elites += 1
		check_eq(bosses, 1)
		check(elites >= 1, "every act has an elite")
		check_eq(m.node_at(m.boss_node_id())["kind"], "boss")


func test_every_map_node_is_reachable_and_every_path_reaches_the_boss() -> void:
	for seed_value in 30:
		var m = ActMap.new()
		m.generate(seeded_rng(seed_value))
		var seen := {}
		var frontier: Array = m.start_node_ids().duplicate()
		while not frontier.is_empty():
			var id = frontier.pop_back()
			if seen.has(id):
				continue
			seen[id] = true
			var n: Dictionary = m.node_at(id)
			if n["kind"] != "boss":
				check(not n["next"].is_empty(), "node %d is a dead end" % id)
			for nxt in n["next"]:
				check_eq(m.node_at(nxt)["row"], n["row"] + 1, "links only go one row up")
				frontier.append(nxt)
		check_eq(seen.size(), m.nodes.size(), "seed %d" % seed_value)


func test_a_new_run_has_the_leader_in_front_three_champions_and_the_starter_deck() -> void:
	var data = _data()
	var run = RunState.new()
	run.start(data, "marksman", 123)
	check_eq(run.party.size(), 3)
	check_eq(run.party[0].id, "marksman")
	check_eq(run.deck_ids.size(), 10)
	check_eq(run.reachable_node_ids(), run.act_map.start_node_ids())


func test_entering_a_fight_node_builds_a_battle_and_moves_you_there() -> void:
	var run = RunState.new()
	run.start(_data(), "vanguard", 5)
	var first: int = run.reachable_node_ids()[0]
	var b = run.enter_node(first)
	check(b != null)
	check_eq(run.current_node_id, first)
	check_eq(run.reachable_node_ids(), run.act_map.node_at(first)["next"])


func test_you_cannot_jump_to_an_unreachable_node() -> void:
	var run = RunState.new()
	run.start(_data(), "vanguard", 5)
	check(run.enter_node(run.act_map.boss_node_id()) == null)
	check_eq(run.current_node_id, -1)


func test_winning_revives_knocked_out_champions_with_a_little_hp() -> void:
	var run = RunState.new()
	run.start(_data(), "vanguard", 8)
	var b = run.enter_node(run.reachable_node_ids()[0])
	run.party[1].hp = 0
	b.state = Battle.State.WON
	check(run.finish_battle())
	check(run.party[1].hp >= 1)
	check_eq(run.fights_won, 1)


func test_rewards_offer_three_different_cards_that_exist() -> void:
	var data = _data()
	var run = RunState.new()
	run.start(data, "skirmisher", 77)
	for kind in ["fight", "elite", "boss"]:
		var picks: Array = run.card_reward_choices(kind)
		check_eq(picks.size(), 3, kind)
		for card_id in picks:
			check(data.cards.has(card_id))
			check_eq(picks.count(card_id), 1)


func test_rest_heals_and_prestige_raises_stats() -> void:
	var run = RunState.new()
	run.start(_data(), "vanguard", 3)
	var c = run.party[0]
	c.hp = 10
	run.rest_heal()
	check_eq(c.hp, 10 + int(c.max_hp() * RunState.REST_HEAL_SHARE))
	var atk_before: int = c.eff_attack()
	run.prestige(0)
	check_eq(c.prestige, 1)
	check(c.eff_attack() > atk_before)


func test_recruit_offers_champions_not_already_in_the_party() -> void:
	var run = RunState.new()
	run.start(_data(), "vanguard", 3)
	var picks: Array = run.recruit_choices()
	check_eq(picks.size(), 2)
	run.recruit(picks[0], 2)
	check_eq(run.party[2].id, picks[0])


func test_beating_the_boss_wins_the_run() -> void:
	var run = RunState.new()
	run.start(_data(), "vanguard", 3)
	# Walk straight up the map to the boss.
	while run.current_kind() != "boss":
		var b = run.enter_node(run.reachable_node_ids()[0])
		if b != null:
			b.state = Battle.State.WON
			run.finish_battle()
	run.battle.state = Battle.State.WON
	check(not run.finish_battle())
	check(run.won)
