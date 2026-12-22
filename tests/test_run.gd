extends "res://tests/test_case.gd"

const GameData = preload("res://scripts/run/game_data.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const ActMap = preload("res://scripts/run/act_map.gd")
const Battle = preload("res://scripts/combat/battle.gd")
const Rules = preload("res://scripts/combat/rules.gd")


func _data():
	var d = GameData.new()
	d.load_all()
	return d


func test_map_has_a_single_boss_at_the_top_and_about_fifteen_nodes() -> void:
	for seed_value in 60:
		var m = ActMap.new()
		m.generate(seeded_rng(seed_value), 1 + seed_value % 3)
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
	for seed_value in 60:
		var m = ActMap.new()
		m.generate(seeded_rng(seed_value), 1 + seed_value % 3)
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


## Walks straight up the map to the boss, winning every fight and leaving
## every shop and event without doing anything. Leaves you in the boss fight.
func _walk_to_boss(run) -> void:
	while run.current_kind() != "boss":
		var b = run.enter_node(run.reachable_node_ids()[0])
		if b != null and run.current_kind() != "boss":
			b.state = Battle.State.WON
			run.finish_battle()


func test_act_one_has_no_shops_or_events_and_act_two_has_a_shop_and_an_elite() -> void:
	for seed_value in 40:
		var m1 = ActMap.new()
		m1.generate(seeded_rng(seed_value), 1)
		var m2 = ActMap.new()
		m2.generate(seeded_rng(seed_value), 2)
		var kinds1 := {}
		var kinds2 := {}
		for n in m1.nodes:
			kinds1[n["kind"]] = true
		for n in m2.nodes:
			kinds2[n["kind"]] = true
		check(not kinds1.has("shop") and not kinds1.has("event"), "seed %d act 1" % seed_value)
		check(kinds2.has("shop"), "seed %d act 2 shop" % seed_value)
		check(kinds2.has("elite"), "seed %d act 2 elite" % seed_value)


func test_beating_the_act_one_boss_moves_you_to_act_two() -> void:
	var run = RunState.new()
	run.start(_data(), "vanguard", 3)
	_walk_to_boss(run)
	run.battle.state = Battle.State.WON
	check(run.finish_battle(), "the run goes on")
	check(run.act_cleared)
	check(not run.won)
	check_eq(run.acts_cleared, 1)
	check(run.reachable_node_ids().is_empty(), "the boss is the end of the old map")
	run.party[0].hp = 1
	var old_map = run.act_map
	run.start_next_act()
	check_eq(run.act, 2)
	check(not run.act_cleared)
	check(run.act_map != old_map)
	check_eq(run.act_map.act, 2)
	check_eq(run.current_node_id, -1)
	check_eq(run.reachable_node_ids(), run.act_map.start_node_ids())
	check_eq(run.party[0].hp, 1 + int(run.party[0].max_hp() * RunState.ACT_HEAL_SHARE))


func test_only_the_final_boss_wins_the_run() -> void:
	var data = _data()
	var run = RunState.new()
	run.start(data, "vanguard", 3)
	for act in [1, 2]:
		_walk_to_boss(run)
		run.battle.state = Battle.State.WON
		check(run.finish_battle(), "act %d is not the last" % act)
		check(run.act_cleared and not run.won)
		run.start_next_act()
	_walk_to_boss(run)
	check_eq(run.act, GameData.FINAL_ACT)
	check_eq(run.battle.active_enemy().id, data.encounters(3)["boss"][0][0])
	check(run.battle.active_enemy().is_boss)
	check(run.battle.arena.get("id", "") in data.boss_arena_ids(3))
	run.battle.state = Battle.State.WON
	check(not run.finish_battle())
	check(run.won)
	check_eq(run.acts_cleared, 3)


func test_act_two_fights_use_act_two_enemies() -> void:
	var data = _data()
	var act_two_ids := {}
	for pool in data.encounters(2):
		for group in data.encounters(2)[pool]:
			for id in group:
				act_two_ids[id] = true
	var run = RunState.new()
	run.start(data, "marksman", 11)
	_walk_to_boss(run)
	run.battle.state = Battle.State.WON
	run.finish_battle()
	run.start_next_act()
	var b = run.enter_node(run.reachable_node_ids()[0])
	check(b != null, "row 0 is always a fight")
	for e in b.enemies:
		check(act_two_ids.has(e.id), e.id)


func test_winning_pays_gold_and_act_two_pays_more() -> void:
	var run = RunState.new()
	run.start(_data(), "vanguard", 21)
	var b = run.enter_node(run.reachable_node_ids()[0])
	b.state = Battle.State.WON
	run.finish_battle()
	var band: Array = RunState.GOLD_REWARD["fight"]
	check(run.gold >= band[0] and run.gold <= band[1], "gold %d" % run.gold)
	check_eq(run.last_gold_reward, run.gold)
	run.act = 2
	run.battle_kind = "fight"
	var low := 1000
	for i in 50:
		low = mini(low, run._roll_gold("fight"))
	check(low >= int(round(band[0] * RunState.ACT_GOLD_SCALE[2])), "act 2 minimum %d" % low)


func test_act_one_rewards_never_offer_legendary_cards_but_act_two_can() -> void:
	var data = _data()
	var run = RunState.new()
	run.start(data, "skirmisher", 5)
	for i in 200:
		for card_id in run.card_reward_choices("boss"):
			check(int(data.card(card_id)["rarity"]) < Rules.Rarity.LEGENDARY, card_id)
	run.act = 2
	var saw_legendary := false
	for i in 200:
		for card_id in run.card_reward_choices("boss"):
			if int(data.card(card_id)["rarity"]) == Rules.Rarity.LEGENDARY:
				saw_legendary = true
	check(saw_legendary)


func test_act_two_recruits_come_from_the_act_two_pool() -> void:
	var data = _data()
	var run = RunState.new()
	run.start(data, "vanguard", 4)
	run.act = 2
	for i in 20:
		for id in run.recruit_choices():
			check(id in data.recruits(2), id)


func _run_at_a_shop(seed_value: int = 9):
	var run = RunState.new()
	run.start(_data(), "vanguard", seed_value)
	run.act = 2
	run.current_node_id = -1
	# Put a shop on a start node and step on it.
	var node_id: int = run.act_map.start_node_ids()[0]
	run.act_map.node_at(node_id)["kind"] = "shop"
	run.enter_node(node_id)
	return run


func test_a_shop_stocks_five_different_cards_with_prices_by_rarity() -> void:
	var run = _run_at_a_shop()
	var offers: Array = run.shop["cards"]
	check_eq(offers.size(), RunState.SHOP_CARD_RARITIES.size())
	var ids := {}
	for offer in offers:
		ids[offer["id"]] = true
		var rarity := int(run.data.card(offer["id"])["rarity"])
		check_eq(offer["price"], RunState.SHOP_CARD_PRICES[rarity])
		check(not (offer["id"] in GameData.STARTER_BASICS))
	check_eq(ids.size(), offers.size())


func test_buying_a_card_costs_gold_and_needs_enough() -> void:
	var run = _run_at_a_shop()
	run.gold = 0
	check_eq(run.buy_card(0), "Not enough gold.")
	run.gold = 500
	var deck_before: int = run.deck_ids.size()
	var price: int = run.shop["cards"][0]["price"]
	check_eq(run.buy_card(0), "")
	check_eq(run.gold, 500 - price)
	check_eq(run.deck_ids.size(), deck_before + 1)
	check_eq(run.buy_card(0), "Sold.")


func test_removing_a_card_costs_more_each_time_and_once_per_shop() -> void:
	var run = _run_at_a_shop()
	run.gold = 500
	check_eq(run.remove_price(), RunState.SHOP_REMOVE_PRICE)
	check_eq(run.buy_removal("strike"), "")
	check_eq(run.deck_ids.count("strike"), 3)
	check_eq(run.gold, 500 - RunState.SHOP_REMOVE_PRICE)
	check_eq(run.why_cant_buy_removal(), "Already used.")
	check_eq(run.remove_price(), RunState.SHOP_REMOVE_PRICE + RunState.SHOP_REMOVE_STEP)


func test_patching_up_heals_everyone_once() -> void:
	var run = _run_at_a_shop()
	run.gold = 100
	for c in run.party:
		c.hp = 1
	check_eq(run.buy_heal(), "")
	for c in run.party:
		check_eq(c.hp, 1 + int(c.max_hp() * RunState.SHOP_HEAL_SHARE))
	check_eq(run.buy_heal(), "Already used.")


func _run_at_event(event_id: String, seed_value: int = 9):
	var run = _run_at_a_shop(seed_value)
	run.shop = {}
	run.event = run.data.events[event_id]
	return run


func test_event_options_pay_and_cost_what_they_say() -> void:
	var run = _run_at_event("sponsor")
	run.gold = 0
	var hp_before: int = run.party[0].hp
	check_eq(run.why_cant_choose(1), "Not enough gold.", "Ask for gear costs 40")
	var result: Dictionary = run.choose_event_option(0)
	check_eq(result["error"], "")
	check_eq(run.gold, 60)
	check_eq(run.party[0].hp, hp_before - int(run.party[0].max_hp() * 0.1))
	check(run.event.is_empty(), "an event is used up once you choose")


func test_paid_event_options_take_the_gold_and_give_the_card() -> void:
	var run = _run_at_event("sponsor")
	run.gold = 50
	var deck_before: int = run.deck_ids.size()
	check_eq(run.choose_event_option(1)["error"], "")
	check_eq(run.gold, 10)
	check_eq(run.deck_ids.size(), deck_before + 1)
	check_eq(int(run.data.card(run.deck_ids[-1])["rarity"]), Rules.Rarity.RARE)


func test_event_follow_ups_remove_a_card_and_train_a_champion() -> void:
	var run = _run_at_event("armory")
	var result: Dictionary = run.choose_event_option(1)
	check_eq(result["next"], "remove_card")
	run.event_remove_card("guard")
	check_eq(run.deck_ids.count("guard"), 2)
	run = _run_at_event("sparring")
	result = run.choose_event_option(0)
	check_eq(result["next"], "prestige")
	var c = run.party[1]
	run.event_prestige(1, result["hurt_share"])
	check_eq(c.prestige, 1)
	check(c.hp < c.max_hp())


func test_the_exhibition_bout_is_an_extra_fight_that_pays_bonus_gold() -> void:
	var run = _run_at_event("exhibition")
	run.gold = 0
	var result: Dictionary = run.choose_event_option(0)
	check_eq(result["next"], "fight")
	check(run.battle != null)
	check_eq(run.battle_kind, "exhibition")
	check_eq(run.battle.arena.get("id", ""), "spike_pit")
	run.battle.state = Battle.State.WON
	check(run.finish_battle())
	check(run.gold >= 50 + RunState.GOLD_REWARD["fight"][0], "gold %d" % run.gold)
	check(not run.act_cleared)


func test_the_whole_run_replays_from_its_seed() -> void:
	var a = RunState.new()
	a.start(_data(), "vanguard", 99)
	var b = RunState.new()
	b.start(_data(), "vanguard", 99)
	for run in [a, b]:
		_walk_to_boss(run)
		run.battle.state = Battle.State.WON
		run.finish_battle()
		run.start_next_act()
	check_eq(a.gold, b.gold)
	check_eq(a.act_map.nodes, b.act_map.nodes)
