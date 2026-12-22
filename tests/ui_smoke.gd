extends SceneTree
## Plays whole runs through the real UI code with a simple bot, to catch
## script errors in the screens. Runs go through all three acts, including shops,
## arena events and the break between acts. Prints how each run ended.
##   godot --headless --path . -s tests/ui_smoke.gd

const RUNS := 12


func _initialize() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var wins := 0
	var act_one_clears := 0
	var total_fights := 0
	for r in RUNS:
		seed(1000 + r)
		main.show_leader_pick()
		main._start_run(main.data.leaders[r % main.data.leaders.size()])
		var run = main.run
		var guard := 0
		while not run.won and not run.lost and guard < 600:
			guard += 1
			if run.act_cleared:
				main._start_next_act()
				await process_frame
			var choices: Array = run.reachable_node_ids()
			main._on_node_chosen(choices[r % choices.size()])
			await process_frame
			match run.current_kind():
				"fight", "elite", "boss":
					await _fight_and_take_reward(main)
				"shop":
					# Buy the first card we can afford, remove a Strike, then leave.
					for slot in run.shop["cards"].size():
						if run.why_cant_buy_card(slot) == "":
							main._shop_buy(slot)
							break
					if run.why_cant_buy_removal() == "":
						main._shop_pick_removal()
						main._shop_remove("strike")
					if run.why_cant_buy_heal() == "":
						main._shop_heal()
					await process_frame
					main.show_map()
				"event":
					var options: Array = run.event_options()
					var pick := r % options.size()
					while run.why_cant_choose(pick) != "":
						pick = (pick + 1) % options.size()
					var follow_up := ""
					var hurt_share := 0.0
					for effect in options[pick].get("effects", []):
						if effect["kind"] in ["fight", "remove_card", "prestige"]:
							follow_up = effect["kind"]
							hurt_share = float(effect.get("hurt_share", 0.0))
					main._choose_event(pick)
					await process_frame
					match follow_up:
						"fight":
							await _fight_and_take_reward(main)
						"remove_card":
							main._event_remove(run.deck_ids[0])
						"prestige":
							main._event_train(run.prestige_options()[0], hurt_share)
					await process_frame
				"rest":
					if r % 2 == 0 or run.prestige_options().is_empty():
						main._rest_heal()
					else:
						main._show_rest_training()
						main._train_and_continue(run.prestige_options()[0], main.show_map)
				"recruit":
					var picks: Array = run.recruit_choices()
					main._choose_replacement(picks[0])
					main._replace_with(2, picks[0])
		total_fights += run.fights_won
		if run.won:
			wins += 1
		if run.acts_cleared >= 1:
			act_one_clears += 1
		print("run %d (%s): %s in act %d after %d fights, %d gold left" % [r, run.party[0].display_name, "WON" if run.won else "lost", run.act, run.fights_won, run.gold])
	print("bot cleared act 1 in %d of %d runs and won %d, %d fights total" % [act_one_clears, RUNS, wins, total_fights])
	quit(0)


func _fight_and_take_reward(main) -> void:
	var run = main.run
	await _play_battle(main)
	var kind: String = run.battle_kind
	main._after_battle()
	if run.won or run.lost:
		return
	var cards: Array = run.card_reward_choices(kind)
	main._take_card(cards[0], kind)
	if kind == "elite" and not run.prestige_options().is_empty():
		main._train_and_continue(run.prestige_options()[0], main.show_map)
	await process_frame


func _play_battle(main) -> void:
	var b = main.run.battle
	var guard := 0
	while not b.is_over() and guard < 1000:
		guard += 1
		var played := false
		for pos in b.deck.hand.size():
			if b.why_unplayable(pos) != "":
				continue
			if b.card_needs_swap_target(b.deck.hand[pos]):
				# Only swap when the front champion is hurt badly.
				if b.active_champion().hp * 3 > b.active_champion().max_hp():
					continue
				main._on_play(pos)
				main._on_swap_target(b.swap_targets()[0])
			else:
				main._on_play(pos)
			played = true
			break
		if not played:
			main._on_end_turn()
		await process_frame
