extends SceneTree
## Plays whole runs through the real UI code with a simple bot, to catch
## script errors in the screens. Prints how each run ended.
##   godot --headless --path . -s tests/ui_smoke.gd

const RUNS := 12


func _initialize() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var wins := 0
	var total_fights := 0
	for r in RUNS:
		seed(1000 + r)
		main.show_leader_pick()
		main._start_run(main.data.leaders[r % main.data.leaders.size()])
		var run = main.run
		var guard := 0
		while not run.won and not run.lost and guard < 200:
			guard += 1
			var choices: Array = run.reachable_node_ids()
			main._on_node_chosen(choices[r % choices.size()])
			await process_frame
			match run.current_kind():
				"fight", "elite", "boss":
					await _play_battle(main)
					var kind: String = run.current_kind()
					main._after_battle()
					if run.won or run.lost:
						break
					var cards: Array = run.card_reward_choices(kind)
					main._take_card(cards[0], kind)
					if kind == "elite" and not run.prestige_options().is_empty():
						main._train_and_continue(run.prestige_options()[0], main.show_map)
				"rest":
					if r % 2 == 0:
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
		print("run %d (%s): %s after %d fights" % [r, run.party[0].display_name, "WON" if run.won else "lost", run.fights_won])
	print("bot won %d of %d runs, %d fights total" % [wins, RUNS, total_fights])
	quit(0)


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
